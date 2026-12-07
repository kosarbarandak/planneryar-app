import 'dart:async';

import 'planner_auth_api.dart';
import 'planner_models.dart';
import 'planner_storage.dart';

enum PlannerAccountFailureKind {
  invalidServerProfile,
  accountNotFound,
  differentServer,
  duplicateAccountBinding,
  closed,
}

class PlannerAccountFailure implements Exception {
  final PlannerAccountFailureKind kind;

  const PlannerAccountFailure(this.kind);

  @override
  String toString() {
    return 'PlannerAccountFailure(${kind.name})';
  }
}

class PlannerAccountWorkspace {
  final PlannerAccount account;
  final PlannerSnapshot snapshot;

  const PlannerAccountWorkspace._(
    this.account,
    this.snapshot,
  );

  @override
  String toString() {
    return 'PlannerAccountWorkspace(redacted)';
  }
}

class PlannerAccountLoginResult {
  final PlannerAccountWorkspace workspace;
  final PlannerCredentialPersistence credentialPersistence;

  const PlannerAccountLoginResult._(
    this.workspace,
    this.credentialPersistence,
  );

  @override
  String toString() {
    return 'PlannerAccountLoginResult(redacted)';
  }
}

// First access requires online verification.
//
// Later offline access reads only a previously verified profile
// and its own snapshot. No token or network request is required.
//
// Profile, vault and active-pointer writes are separate operations.
// Selection is last. Success is returned only after all steps succeed.
//
// Failed operations are never automatically retried or compensated
// by deleting local data.
class PlannerAccountCoordinator {
  final PlannerStorage storage;
  final PlannerAuthApi auth;
  final Uri server;

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;

  bool _closing = false;

  PlannerAccountCoordinator({
    required this.storage,
    required this.auth,
  }) : server = auth.client.baseUri.replace(
         path: auth.client.baseUri.path.replaceFirst(
           RegExp(r'/+$'),
           '',
         ),
       ) {
    if (server.scheme == 'http' &&
        (!storage.allowInsecureDevelopment ||
            !auth.client.allowInsecureLocalhost)) {
      throw const FormatException(
        'Local HTTP requires explicit development configuration.',
      );
    }
  }

  Future<T> _serial<T>(
    Future<T> Function() operation,
  ) {
    if (_closing) {
      return Future<T>.error(
        const PlannerAccountFailure(
          PlannerAccountFailureKind.closed,
        ),
      );
    }

    final result = _tail.then<T>(
      (_) => operation(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<PlannerStoredAccount> _boundAccount(
    String localId,
  ) async {
    final stored = await storage.readAccount(localId);

    if (stored == null) {
      throw const PlannerAccountFailure(
        PlannerAccountFailureKind.accountNotFound,
      );
    }

    if (stored.account.server != server) {
      throw const PlannerAccountFailure(
        PlannerAccountFailureKind.differentServer,
      );
    }

    return stored;
  }

  Future<List<PlannerStoredAccount>> _accountsForServer() async {
    final accounts = await storage.listAccounts();

    return List<PlannerStoredAccount>.unmodifiable(
      accounts.where(
        (item) => item.account.server == server,
      ),
    );
  }

  PlannerStoredAccount? _uniqueBinding(
    List<PlannerStoredAccount> accounts,
    int serverUserId,
  ) {
    final matches = accounts.where(
      (item) => item.account.serverUserId == serverUserId,
    ).toList();

    if (matches.length > 1) {
      throw const PlannerAccountFailure(
        PlannerAccountFailureKind.duplicateAccountBinding,
      );
    }

    return matches.isEmpty ? null : matches.single;
  }

  Future<List<PlannerStoredAccount>> listCachedAccounts() {
    return _serial(_accountsForServer);
  }

  Future<PlannerAccountWorkspace?> restoreActive() {
    return _serial(() async {
      final id = await storage.currentAccountId();

      if (id == null) return null;

      final stored = await storage.readAccount(id);

      if (stored == null) {
        throw const PlannerAccountFailure(
          PlannerAccountFailureKind.accountNotFound,
        );
      }

      // A server change must not silently open another server's data.
      if (stored.account.server != server) {
        return null;
      }

      final snapshot = await storage.readSnapshot(id);

      return PlannerAccountWorkspace._(
        stored.account,
        snapshot,
      );
    });
  }

  Future<PlannerAccountWorkspace> openOffline(
    String localId,
  ) {
    return _serial(() async {
      final stored = await _boundAccount(localId);
      final snapshot = await storage.readSnapshot(localId);

      await storage.selectAccount(localId);

      return PlannerAccountWorkspace._(
        stored.account,
        snapshot,
      );
    });
  }

  Future<PlannerAccountLoginResult> signIn({
    required String username,
    required String password,
  }) {
    return _serial(() async {
      final verified = await auth.login(
        username: username,
        password: password,
      );

      final userId = int.tryParse(
        verified.serverUserId,
      );

      if (userId == null ||
          userId < 1 ||
          userId > plannerMaxSafeInteger ||
          userId.toString() != verified.serverUserId) {
        throw const PlannerAccountFailure(
          PlannerAccountFailureKind.invalidServerProfile,
        );
      }

      final accounts = await _accountsForServer();
      final previous = _uniqueBinding(
        accounts,
        userId,
      );

      final localId = previous?.account.localId ??
          plannerNewId();

      final PlannerAccount profile;
      final PlannerSession session;

      try {
        final account = PlannerAccount(
          localId: localId,
          serverUserId: userId,
          server: server,
          username: verified.username,
          displayName: verified.displayName.isEmpty
              ? verified.username
              : verified.displayName,
          birthday: verified.birthday ?? '',
          verifiedAtUtc: verified.verifiedAtUtc,
          preferences: previous?.account.preferences ??
              const {},
          allowInsecureDevelopment:
              storage.allowInsecureDevelopment,
        );

        // Validate the persisted representation as well.
        profile = PlannerAccount.fromJson(
          account.toJson(),
          allowInsecureDevelopment:
              storage.allowInsecureDevelopment,
        );

        session = PlannerSession(
          accessToken: verified.accessToken,
          expiresAtUtc: verified.tokenExpiresAtUtc,
        );
      } on FormatException {
        throw const PlannerAccountFailure(
          PlannerAccountFailureKind.invalidServerProfile,
        );
      }

      // Detect unreadable existing data before changing its profile
      // or vault. Never replace an unreadable snapshot with empty data.
      if (previous != null) {
        await storage.readSnapshot(localId);
      }

      await storage.saveAccount(
        profile,
        expectedStorageRevision: previous?.storageRevision,
      );

      final persistence = await storage.saveSession(
        localId,
        session,
      );

      final confirmed = _uniqueBinding(
        await _accountsForServer(),
        userId,
      );

      if (confirmed == null ||
          confirmed.account.localId != localId) {
        throw const PlannerAccountFailure(
          PlannerAccountFailureKind.duplicateAccountBinding,
        );
      }

      final snapshot = await storage.readSnapshot(localId);

      // Activate only after profile, credential and snapshot checks.
      await storage.selectAccount(localId);

      return PlannerAccountLoginResult._(
        PlannerAccountWorkspace._(
          confirmed.account,
          snapshot,
        ),
        persistence,
      );
    });
  }

  // Only for preparing online work.
  //
  // An expired or unreadable credential must not prevent the
  // offline workspace from being opened.
  Future<PlannerSession?> onlineSession(
    String localId,
  ) {
    return _serial(() async {
      await _boundAccount(localId);

      final session = await storage.readSession(localId);

      return session == null || session.needsOnlineLogin
          ? null
          : session;
    });
  }

  // Local sign-out keeps all local records.
  // It does not claim to revoke the server session while offline.
  Future<void> signOut(String localId) {
    return _serial(() async {
      await _boundAccount(localId);
      await storage.signOut(localId);
    });
  }

  // Drain this coordinator before closing shared HTTP/storage objects.
  // Sync may use those same objects, so they are not closed here.
  Future<void> close() {
    final existing = _closeFuture;

    if (existing != null) {
      return existing;
    }

    _closing = true;

    final result = _tail.then<void>((_) {});

    _closeFuture = result;
    return result;
  }
}