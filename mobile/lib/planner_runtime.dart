import 'planner_account_coordinator.dart';
import 'planner_api_client.dart';
import 'planner_auth_api.dart';
import 'planner_documents.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';
import 'planner_sync_coordinator.dart';

import 'planner_access_client.dart';
import 'planner_access_document.dart';
import 'planner_access_store.dart';
import 'planner_access_verifier.dart';

class PlannerWorkspace {
  final PlannerAccount account;
  final PlannerRepository repository;
  final PlannerDocuments documents;
  final PlannerSyncCoordinator sync;

  PlannerWorkspace._({
    required this.account,
    required this.repository,
    required this.documents,
    required this.sync,
  });

  @override
  String toString() => 'PlannerWorkspace(redacted)';
}

// Raised when a signed local document does not permit using the planner.
// Authentication has already succeeded; this is NOT a credential failure and
// it never deletes or resets local data.
class PlannerAccessRequired implements Exception {
  final PlannerAccessDecision decision;

  const PlannerAccessRequired(this.decision);

  PlannerAccessProblem get problem =>
      decision.problem ?? PlannerAccessProblem.noDocument;

  @override
  String toString() => 'PlannerAccessRequired(${problem.name})';
}

// App-level owner of the supplied storage and API client.
//
// Screens must cancel repository stream subscriptions before switching or
// closing. Do not retain/use an old workspace after a switch starts.
class PlannerRuntime {
  final PlannerStorage storage;
  final PlannerApiClient? client;
  final String deviceId;

  late final PlannerAccountCoordinator? _accounts;
  late final PlannerSyncApi? _syncApi;

  // The access gate exists in every build. Only the network refresher needs a
  // configured server, so offline use is always governed by a stored document.
  late final PlannerAccessStore _accessStore;
  late final PlannerAccessClient? _accessClient;

  PlannerWorkspace? _workspace;
  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;
  bool _closing = false;

  PlannerRuntime({
    required this.storage,
    required this.client,
    required String deviceId,
  }) : deviceId = PlannerRecordKey(
          'devices',
          deviceId,
        ).id {
    final connected = client;
    _accounts = connected == null
        ? null
        : PlannerAccountCoordinator(
            storage: storage,
            auth: PlannerAuthApi(client: connected),
          );

    _syncApi = connected == null ? null : PlannerSyncApi(client: connected);

    final verifier = PlannerEd25519Verifier();
    _accessStore = PlannerAccessStore(
      storage: storage,
      verifier: verifier,
    );
    _accessClient = connected == null
        ? null
        : PlannerAccessClient(
            api: connected,
            store: _accessStore,
            verifier: verifier,
          );
  }

  // The same runtime with no server at all: storage still opens, and the
  // stored signed document still governs the account. No refresh is possible.
  PlannerRuntime.local({
    required this.storage,
    required String deviceId,
  })  : client = null,
        deviceId = PlannerRecordKey(
          'devices',
          deviceId,
        ).id {
    _accounts = null;
    _syncApi = null;
    final verifier = PlannerEd25519Verifier();
    _accessStore = PlannerAccessStore(
      storage: storage,
      verifier: verifier,
    );
    _accessClient = null;
  }

  bool get connected => client != null;

  static const PlannerStorageFailure _noServer = PlannerStorageFailure(
    'No planner server is configured in this build.',
  );

  PlannerAccountCoordinator get _connectedAccounts =>
      _accounts ?? (throw _noServer);

  PlannerSyncApi get _connectedApi => _syncApi ?? (throw _noServer);

  PlannerWorkspace? get workspace => _workspace;

  PlannerAccessClient? get accessClient => _accessClient;

  int get nowSeconds =>
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

  /// Entitlements are bound to karbaran.id, never to the username text.
  String accountIdOf(PlannerWorkspace workspace) =>
      workspace.account.serverUserId.toString();

  /// The offline decision. A broken local record is fail-closed: no document.
  Future<PlannerAccessDecision> accessDecisionFor(
    PlannerWorkspace workspace,
  ) async {
    final accountId = accountIdOf(workspace);
    try {
      return await _accessStore.decision(
        accountId,
        nowSeconds: nowSeconds,
      );
    } catch (_) {
      return plannerAccessDecision(
        document: null,
        accountId: accountId,
        deviceNowSeconds: nowSeconds,
        highWaterSeconds: 0,
      );
    }
  }

  Future<void> requirePlannerAccess(PlannerWorkspace workspace) async {
    final decision = await accessDecisionFor(workspace);
    if (!decision.allowed) throw PlannerAccessRequired(decision);
  }

  Future<String?> sessionTokenFor(PlannerWorkspace workspace) async {
    try {
      final session = await storage.readSession(
        workspace.account.localId,
      );
      return session?.accessToken;
    } catch (_) {
      // No usable session: a refresh is skipped, never faked.
      return null;
    }
  }

  /// Called after a successful ONLINE login. This is the only client-side
  /// trigger that may start the 240-hour trial on the server, exactly once.
  /// Best effort: a network failure must not turn a good login into a failure.
  Future<PlannerAccessRefreshResult?> refreshAfterLogin(
    PlannerWorkspace workspace,
  ) async {
    final refresher = _accessClient;
    if (refresher == null) return null;
    final token = await sessionTokenFor(workspace);
    if (token == null || token.isEmpty) return null;
    try {
      return await refresher.refreshAfterLogin(
        accountId: accountIdOf(workspace),
        accessToken: token,
        nowSeconds: nowSeconds,
      );
    } catch (_) {
      return null;
    }
  }

  /// Automatic trigger (app start / foreground). Throttled by file 68.
  Future<PlannerAccessRefreshResult?> refreshOnResume(
    PlannerWorkspace workspace,
  ) async {
    final refresher = _accessClient;
    if (refresher == null) return null;
    final token = await sessionTokenFor(workspace);
    try {
      return await refresher.refreshOnResume(
        accountId: accountIdOf(workspace),
        accessToken: token,
        nowSeconds: nowSeconds,
      );
    } catch (_) {
      return null;
    }
  }

  Future<T> _serial<T>(
    Future<T> Function() operation,
  ) {
    if (_closing) {
      return Future<T>.error(
        const PlannerStorageFailure(
          'The planner runtime is closed.',
        ),
      );
    }

    final result = _tail.then<T>(
      (_) => operation(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );

    return result;
  }

  Future<void> _detach() async {
    final previous = _workspace;
    if (previous == null) return;

    _workspace = null;

    await previous.sync.close();
    await previous.repository.close();
  }

  PlannerWorkspace _attach(
    PlannerAccountWorkspace verified,
  ) {
    final repository = PlannerRepository(
      storage: storage,
      accountId: verified.account.localId,
      deviceId: deviceId,
    );

    final result = PlannerWorkspace._(
      account: verified.account,
      repository: repository,
      documents: PlannerDocuments(
        repository: repository,
      ),
      sync: PlannerSyncCoordinator(
        repository: repository,
        accounts: _connectedAccounts,
        api: _connectedApi,
      ),
    );

    _workspace = result;
    return result;
  }

  // Offline startup only: no online-session lookup, HTTP or license clock.
  // No active account is a normal state, not permission to invent local data.
  Future<PlannerWorkspace?> restore() {
    return _serial(() async {
      await _detach();

      final verified = await _connectedAccounts.restoreActive();

      if (verified == null) return null;

      final workspace = _attach(verified);

      // One throttled refresh at most every 15 minutes. With no usable session
      // (browser memory-only credentials) this makes no network call at all.
      await refreshOnResume(workspace);

      return workspace;
    });
  }

  Future<List<PlannerStoredAccount>> cachedAccounts() {
    return _serial(
      () => _connectedAccounts.listCachedAccounts(),
    );
  }

  Future<PlannerWorkspace> openOffline(
    String localId,
  ) {
    return _serial(() async {
      await _detach();

      final workspace = _attach(
        await _connectedAccounts.openOffline(localId),
      );

      await refreshOnResume(workspace);

      return workspace;
    });
  }

  // First verification is online. Later restore/openOffline remain offline.
  // Passwords are passed through only; this runtime never stores/logs them.
  Future<PlannerWorkspace> signIn({
    required String username,
    required String password,
  }) {
    return _serial(() async {
      await _detach();

      final login = await _connectedAccounts.signIn(
        username: username,
        password: password,
      );

      final workspace = _attach(login.workspace);

      // A successful login is the trigger that asks the server for the signed
      // document. The server starts the trial once; we never compute a period.
      await refreshAfterLogin(workspace);

      return workspace;
    });
  }

  Future<PlannerSyncRun> synchronize() {
    return _serial(() async {
      final current = _workspace;

      if (current == null) {
        throw const PlannerStorageFailure(
          'No planner account is open.',
        );
      }

      // No sync for an expired or undocumented account, even if a caller
      // reaches this method directly.
      await requirePlannerAccess(current);

      return current.sync.synchronize();
    });
  }

  Future<void> signOut() {
    return _serial(() async {
      final id = _workspace?.account.localId;

      if (id == null) {
        throw const PlannerStorageFailure(
          'No open account. '
          'Reload stored account state before signing out.',
        );
      }

      await _detach();

      // Credential cleanup failures are surfaced, never reported as success.
      // Account profiles, records and the outbox are retained.
      await _connectedAccounts.signOut(id);
    });
  }

  // Every owned resource gets a close attempt, even if an earlier one fails.
  // A caller must handle errors; close never silently resets damaged storage.
  Future<void> close() {
    final existing = _closeFuture;
    if (existing != null) return existing;

    _closing = true;

    final result = _tail.then<void>((_) async {
      Object? firstError;
      StackTrace? firstStack;

      Future<void> attempt(
        Future<void> Function() action,
      ) async {
        try {
          await action();
        } catch (error, stack) {
          firstError ??= error;
          firstStack ??= stack;
        }
      }

      await attempt(_detach);
      final openAccounts = _accounts;
      if (openAccounts != null) await attempt(openAccounts.close);
      final openAccess = _accessClient;
      if (openAccess != null) await attempt(openAccess.close);
      final openClient = client;
      if (openClient != null) await attempt(openClient.close);
      await attempt(storage.close);

      final error = firstError;

      if (error != null) {
        Error.throwWithStackTrace(
          error,
          firstStack!,
        );
      }
    });

    _closeFuture = result;
    return result;
  }
}
