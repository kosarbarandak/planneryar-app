import 'dart:async';

import 'package:flutter/foundation.dart';

import 'planner_access_client.dart';
import 'planner_access_document.dart';
import 'planner_access_store.dart';
import 'planner_account_coordinator.dart';
import 'planner_auth_api.dart';
import 'planner_conflict_resolver.dart';
import 'planner_documents.dart';
import 'planner_finance_adapter.dart';
import 'planner_http.dart';
import 'planner_models.dart';
import 'planner_notifications.dart';
import 'planner_reminder_plan.dart';
import 'planner_reminder_texts.dart';
import 'planner_runtime.dart';
import 'planner_sms_bridge.dart';
import 'planner_sms_controller.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';
import 'planner_sync_coordinator.dart';
import 'planner_windows_notifications.dart';

enum PlannerAppPhase {
  needsLogin,
  loading,
  ready,
  accessRequired,
  failed,
  closed,
}

class PlannerAppIssue {
  final String operation;
  final String code;

  const PlannerAppIssue(this.operation, this.code);

  @override
  String toString() => 'PlannerAppIssue($operation, $code)';
}

String _issueCode(Object error) {
  if (error is PlannerConcurrentWrite) return 'concurrent_write';
  if (error is PlannerStorageFailure) return 'storage_failed';
  if (error is PlannerAccessRequired) return 'access_${error.problem.name}';
  if (error is PlannerAccessFailure) return error.code;
  if (error is PlannerAccessStoreFailure) return error.issueCode;
  if (error is PlannerAccountFailure) return 'account_${error.kind.name}';
  if (error is PlannerAuthFailure) return 'auth_${error.kind.name}';
  if (error is PlannerHttpFailure) return 'http_${error.kind.name}';
  if (error is PlannerSyncFailure) return 'sync_${error.kind.name}';
  if (error is PlannerSmsFailure) return 'sms_${error.kind.name}';
  if (error is PlannerNotificationFailure) {
    return 'reminder_${error.kind.name}';
  }
  if (error is FormatException || error is ArgumentError) {
    return 'invalid_data';
  }
  return 'operation_failed';
}

// Owns the supplied runtime.
//
// Widgets serialize their own state before saveState and retain the
// returned localRevision. No sample-data fallback, blind autosave,
// startup permission prompt, or automatic network sync.
//
// Screens must flush/confirm unsaved input before account switching.
class PlannerAppController extends ChangeNotifier {
  final PlannerRuntime runtime;
  final PlannerSmsBridge smsBridge;
  final PlannerNotifications notifications;
  final PlannerWindowsNotifications windowsNotifications;

  PlannerAppPhase _phase = PlannerAppPhase.needsLogin;
  PlannerAppIssue? _issue;
  final Map<String, PlannerAppIssue> _featureIssues = {};
  PlannerWorkspace? _workspace;
  PlannerAccessDecision? _accessDecision;
  PlannerAccessRefreshResult? _lastRefresh;
  PlannerWorkspace? _pendingWorkspace;
  PlannerFinanceAdapter? _finance;
  PlannerSmsController? _sms;
  PlannerSmsDrain? _lastSmsDrain;
  StreamSubscription<PlannerSnapshot>? _subscription;

  int _dataVersion = 0;
  int _workspaceEpoch = 0;
  bool _busy = false;
  bool _closing = false;
  bool _disposed = false;

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;

  bool _contextsReady = false;
  List<PlannerReminderContext> _contexts = const [];
  Set<PlannerReminderTopic> _visibleTopics =
      Set.of(PlannerReminderTopic.values);

  PlannerAppController({
    required this.runtime,
    PlannerSmsBridge? smsBridge,
    PlannerNotifications? notifications,
    PlannerWindowsNotifications? windowsNotifications,
  }) : smsBridge = smsBridge ?? PlannerSmsBridge(),
       notifications = notifications ?? PlannerNotifications(),
       windowsNotifications =
           windowsNotifications ?? PlannerWindowsNotifications();

  PlannerAppPhase get phase => _phase;
  bool get busy => _busy;
  PlannerAccount? get account => _workspace?.account;
  int get dataVersion => _dataVersion;
  int get workspaceEpoch => _workspaceEpoch;
  PlannerAppIssue? get issue => _issue;

  /// True whenever the last access decision denied planner use. The UI draws
  /// the access screen over the planner in this state so unfinished form text
  /// is not thrown away.
  bool get accessDenied => _accessDecision?.allowed == false;

  PlannerAccessDecision? get accessDecision => _accessDecision;

  PlannerAccessRefreshResult? get lastAccessRefresh => _lastRefresh;

  List<PlannerAppIssue> get featureIssues {
    return List<PlannerAppIssue>.unmodifiable(
      _featureIssues.values,
    );
  }

  PlannerSmsDrain? get lastSmsDrain => _lastSmsDrain;
  bool get smsCaptureActive => _sms?.enabled ?? false;
  bool get smsSupported => smsBridge.supported;

  bool get remindersSupported {
    return notifications.supported ||
        windowsNotifications.supported;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void clearIssue() {
    _issue = null;
    _notify();
  }

  Future<T> _serial<T>(
    String operation,
    Future<T> Function() action,
  ) {
    if (_closing) {
      return Future<T>.error(
        const PlannerStorageFailure(
          'The app controller is closed.',
        ),
      );
    }

    final result = _tail.then<T>((_) async {
      _busy = true;
      _notify();

      try {
        return await action();
      } catch (error) {
        _issue = PlannerAppIssue(
          operation,
          _issueCode(error),
        );
        rethrow;
      } finally {
        _busy = false;
        _notify();
      }
    });

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  PlannerWorkspace _current() {
    final current = _workspace;

    if (current == null ||
        _phase != PlannerAppPhase.ready) {
      throw const PlannerStorageFailure(
        'No ready account workspace.',
      );
    }

    return current;
  }

  void _checkWorkspace(PlannerWorkspace expected) {
    if (!identical(_workspace, expected) ||
        _phase != PlannerAppPhase.ready) {
      throw const PlannerConcurrentWrite();
    }
  }

  // Re-check the signed document before any write. A denial keeps the phase
  // and the widget tree intact (unsaved form text survives), but every later
  // write re-checks the same decision: there is no return to normal use.
  Future<void> _requireAccess(PlannerWorkspace target) async {
    final decision = await runtime.accessDecisionFor(target);
    _accessDecision = decision;

    if (!decision.allowed) {
      _notify();
      throw PlannerAccessRequired(decision);
    }
  }

  Future<void> _feature(
    String name,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      _featureIssues.remove(name);
    } catch (error) {
      // Visible feature failure, not permission to erase offline data.
      _featureIssues[name] = PlannerAppIssue(
        name,
        _issueCode(error),
      );
    }

    _notify();
  }

  Future<void> _cancelReminders() async {
    if (notifications.supported) {
      await notifications.cancel();
    }

    if (windowsNotifications.supported) {
      await windowsNotifications.cancel();
    }
  }

  Future<void> _unlisten() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  Future<void> _beforeSwitch() async {
    // Stop old capture BEFORE selecting another account.
    // If this fails, the existing workspace remains accessible.
    final sms = _sms;

    if (sms != null) {
      await sms.close(disableCapture: true);
      _sms = null;
    } else if (smsBridge.supported) {
      await smsBridge.configure(
        accountId: null,
        senders: const [],
      );
    }

    await _cancelReminders();
    await _unlisten();

    _workspace = null;
    _finance = null;
    _contextsReady = false;
    _contexts = const [];
    _visibleTopics = Set.of(
      PlannerReminderTopic.values,
    );
    _lastSmsDrain = null;
    _featureIssues.clear();
    _accessDecision = null;
    _lastRefresh = null;
    _pendingWorkspace = null;
  }

  Future<void> _attach(
    PlannerWorkspace workspace,
  ) async {
    final snapshot = await workspace.repository.read();

    _workspaceEpoch++;
    _workspace = workspace;
    _finance = PlannerFinanceAdapter(
      documents: workspace.documents,
    );
    _dataVersion = snapshot.version;

    _subscription = workspace.repository.changes.listen(
      (next) {
        if (!identical(_workspace, workspace)) return;

        _dataVersion = next.version;

        // Widgets reload only when not dirty/saving.
        // Never overwrite unfinished form input.
        _notify();
      },
      onError: (Object error, StackTrace _) {
        _issue = PlannerAppIssue(
          'repository',
          _issueCode(error),
        );
        _notify();
      },
    );

    _phase = PlannerAppPhase.ready;
    _notify();

    await _resumeFeatures();
  }

  Future<void> _open(
    Future<PlannerWorkspace?> Function() action,
  ) async {
    _phase = PlannerAppPhase.loading;
    _notify();

    try {
      final workspace = await action();

      if (workspace == null) {
        _phase = PlannerAppPhase.needsLogin;

        await _feature('sms', () async {
          if (smsBridge.supported) {
            await smsBridge.configure(
              accountId: null,
              senders: const [],
            );
          }
        });

        await _feature(
          'reminders',
          _cancelReminders,
        );
      } else {
        final decision = await runtime.accessDecisionFor(workspace);
        _accessDecision = decision;

        if (!decision.allowed) {
          // Authentication succeeded; only planner use is withheld. No
          // repository subscription, no background capture, no planner
          // screen, and no deletion of any local data.
          _pendingWorkspace = workspace;
          _phase = PlannerAppPhase.accessRequired;
          _notify();
        } else {
          await _attach(workspace);
        }
      }
    } catch (_) {
      _phase = PlannerAppPhase.failed;
      rethrow;
    }
  }

  // Foreground resume already resolves a pending access screen by calling
  // refreshAccess() (see resume() below). The first open stopped at that
  // screen instead, so the user had to press «بروزرسانی وضعیت دسترسی» once.
  // This applies the same accepted refresh to the first open, with no new
  // entitlement path, no second trial clock and no change to stored data.
  // It runs after _serial has finished, so it never deadlocks the queue,
  // and it is attempted at most once per operation. Fail-closed is kept:
  // a missing, invalid or expired signed document still leaves the access
  // screen in place with its own retry button.
  Future<void> _settlePendingAccess61() async {
    if (_closing || _phase != PlannerAppPhase.accessRequired) return;
    try {
      await refreshAccess();
    } catch (_) {
      // No silent grant, no deletion, no invented trial, no retry storm.
    }
  }

  Future<void> restore() {
    return _serial('restore', () async {
      if (_workspace != null) {
        await _beforeSwitch();
      }

      // No token lookup or network request in runtime restore.
      await _open(runtime.restore);
    }).then<void>((_) => _settlePendingAccess61());
  }

  Future<List<PlannerStoredAccount>> cachedAccounts() {
    return _serial(
      'accounts',
      runtime.cachedAccounts,
    );
  }

  Future<void> openOffline(String localId) {
    return _serial('open_offline', () async {
      await _beforeSwitch();

      try {
        await _open(
          () => runtime.openOffline(localId),
        );
      } catch (_) {
        if (_workspace == null) _phase = PlannerAppPhase.needsLogin;
        rethrow;
      }
    }).then<void>((_) => _settlePendingAccess61());
  }

  Future<void> signIn({
    required String username,
    required String password,
  }) {
    return _serial('sign_in', () async {
      await _beforeSwitch();

      try {
        await _open(
          () => runtime.signIn(
            username: username,
            password: password,
          ),
        );
      } catch (_) {
        if (_workspace == null) _phase = PlannerAppPhase.needsLogin;
        rethrow;
      }
    }).then<void>((_) => _settlePendingAccess61());
  }

  Future<void> signOut() {
    return _serial('sign_out', () async {
      // The access screen has no ready workspace, but sign-out must still work.
      if (_phase != PlannerAppPhase.accessRequired) _current();
      await _beforeSwitch();

      try {
        await runtime.signOut();
        _phase = PlannerAppPhase.needsLogin;
      } catch (_) {
        _phase = PlannerAppPhase.failed;
        rethrow;
      }
    });
  }

  /// The button on the access screen. An explicit user action may bypass the
  /// 15-minute automatic throttle; if an admin upgraded the account, this is
  /// how the new signed document arrives.
  Future<void> refreshAccess() {
    return _serial('refresh_access', () async {
      final workspace = _pendingWorkspace ?? _workspace;
      if (workspace == null) {
        _phase = PlannerAppPhase.needsLogin;
        _notify();
        return;
      }

      _lastRefresh = await runtime.refreshAfterLogin(workspace);
      final decision = await runtime.accessDecisionFor(workspace);
      _accessDecision = decision;

      if (decision.allowed) {
        _pendingWorkspace = null;
        if (_workspace == null) {
          await _attach(workspace);
        } else {
          _phase = PlannerAppPhase.ready;
          _notify();
        }
      } else {
        _phase = PlannerAppPhase.accessRequired;
        _notify();
      }
    });
  }

  /// Leave the access screen and authenticate again (needed after a browser
  /// reload, where the session token is memory-only). Never deletes records.
  Future<void> backToLogin() {
    return _serial('access_back_to_login', () async {
      try {
        await runtime.signOut();
      } catch (_) {
        // A credential-cleanup failure must not trap the user here.
      }
      _pendingWorkspace = null;
      _accessDecision = null;
      _lastRefresh = null;
      _phase = PlannerAppPhase.needsLogin;
      _notify();
    });
  }

  Future<PlannerDocument?> readState(
    PlannerArea area, {
    String id = 'state',
  }) {
    final target = _current();

    return _serial('read_state', () async {
      _checkWorkspace(target);
      return target.documents.read(area, id);
    });
  }

  void _checkFeatureSettings(
    String id,
    Map<String, Object?> data,
  ) {
    if (id != 'sms' && id != 'reminders') return;

    if (data['schema'] is! int ||
        data['schema'] != 1 ||
        data['enabled'] is! bool) {
      throw const FormatException(
        'Invalid feature preferences.',
      );
    }

    if (id == 'sms') {
      final senders = data['senders'];

      if (senders is! List ||
          senders.length > 200 ||
          (data['enabled'] == true && senders.isEmpty) ||
          senders.any(
            (value) =>
                value is! String ||
                value.trim().isEmpty ||
                value.length > 200 ||
                value.contains('\u0000'),
          )) {
        throw const FormatException(
          'Invalid SMS sender preferences.',
        );
      }
    } else {
      final hour = data['hour'];
      final minute = data['minute'];
      final topics = data['topics'];
      final variation = data['variation'];

      if (hour is! int ||
          hour < 0 ||
          hour > 23 ||
          minute is! int ||
          minute < 0 ||
          minute > 59 ||
          topics is! List ||
          topics.toSet().length != topics.length ||
          topics.any(
            (name) => !PlannerReminderTopic.values.any(
              (topic) => topic.name == name,
            ),
          ) ||
          variation is! int ||
          variation < 0 ||
          variation >= PlannerReminderTexts.count) {
        throw const FormatException(
          'Invalid daily reminder preferences.',
        );
      }
    }
  }

  Future<PlannerDocument> saveState({
    required PlannerArea area,
    String id = 'state',
    required int expectedLocalRevision,
    required Map<String, Object?> data,
  }) {
    final target = _current();

    // Freeze before queueing, not after later widget edits.
    final frozen = PlannerSyncWrite(
      collection: 'planner.${area.name}.v1',
      id: id,
      expectedServerRevision: 0,
      deleted: false,
      data: data,
    ).data;

    if (area == PlannerArea.settings) {
      _checkFeatureSettings(id, frozen);
    }

    return _serial('save_state', () async {
      _checkWorkspace(target);
      await _requireAccess(target);

      final saved = await target.documents.save(
        area: area,
        id: id,
        expectedLocalRevision: expectedLocalRevision,
        data: frozen,
      );

      if (area == PlannerArea.settings && id == 'sms') {
        await _feature('sms', _resumeSms);
      }

      if (area == PlannerArea.settings &&
          id == 'reminders') {
        await _feature(
          'reminders',
          _resumeReminders,
        );
      }

      return saved;
    });
  }

  Future<PlannerFinanceBundle> readFinance() {
    final target = _current();

    return _serial('read_finance', () async {
      _checkWorkspace(target);
      return _finance!.read();
    });
  }

  Future<PlannerDocument> saveFinance({
    required int expectedLocalRevision,
    required Map<String, Object?> state,
  }) {
    final target = _current();

    final frozen = PlannerSyncWrite(
      collection: 'planner.finance.v1',
      id: 'ledger',
      expectedServerRevision: 0,
      deleted: false,
      data: state,
    ).data;

    return _serial('save_finance', () async {
      _checkWorkspace(target);
      await _requireAccess(target);

      return _finance!.saveLedger(
        expectedLocalRevision: expectedLocalRevision,
        state: frozen,
      );
    });
  }

  Map<String, Object?> financeStateOf(
    PlannerDocument ledger,
  ) {
    _current();
    return _finance!.stateOf(ledger);
  }

  Future<PlannerFinanceSms> classifySms({
    required PlannerFinanceSms message,
    required String? categoryId,
    required String? accountId,
    required String note,
    required bool hidden,
  }) {
    final target = _current();

    return _serial('classify_sms', () async {
      _checkWorkspace(target);
      await _requireAccess(target);

      return _finance!.classifySms(
        message: message,
        categoryId: categoryId,
        accountId: accountId,
        note: note,
        hidden: hidden,
      );
    });
  }

  Future<PlannerSyncRun> synchronize() {
    final target = _current();

    return _serial('synchronize', () async {
      _checkWorkspace(target);
      await _requireAccess(target);

      final result = await runtime.synchronize();
      await _resumeFeatures();

      return result;
    });
  }

  Future<void> _resumeSms() async {
    final workspace = _current();

    final document = await workspace.documents.read(
      PlannerArea.settings,
      'sms',
    );

    var enabled = false;
    var senders = <String>[];

    if (document != null) {
      final data = document.data;

      if (document.deleted) {
        throw const FormatException(
          'Deleted SMS preferences.',
        );
      }

      _checkFeatureSettings('sms', data);

      enabled = data['enabled'] as bool;
      senders = (data['senders'] as List).cast<String>();
    }

    if (!smsBridge.supported) {
      if (enabled) {
        throw const PlannerSmsFailure(
          PlannerSmsFailureKind.unsupported,
        );
      }
      return;
    }

    final previous = _sms;

    if (previous != null) {
      await previous.close(disableCapture: true);
    }

    _sms = null;

    if (!enabled) {
      _lastSmsDrain = null;
      _featureIssues.remove('sms_format');

      await smsBridge.configure(
        accountId: null,
        senders: const [],
      );

      return;
    }

    final controller = PlannerSmsController(
      documents: workspace.documents,
      bridge: smsBridge,
      allowedSenders: senders,
    );

    await controller.enable();

    _sms = controller;
    _lastSmsDrain = await controller.drain();

    if (_lastSmsDrain!.needsFormatReview) {
      _featureIssues['sms_format'] =
          const PlannerAppIssue(
            'sms_format',
            'unsupported_sms_format',
          );
    } else {
      _featureIssues.remove('sms_format');
    }

    final receiverFailure =
        await smsBridge.receiverFailure();

    if (receiverFailure != null) {
      throw const PlannerSmsFailure(
        PlannerSmsFailureKind.storageFailed,
      );
    }
  }

  Future<void> _resumeReminders() async {
    final document = await _current().documents.read(
      PlannerArea.settings,
      'reminders',
    );

    if (document == null) {
      await _cancelReminders();
      return;
    }

    if (document.deleted) {
      throw const FormatException(
        'Deleted reminder preferences.',
      );
    }

    final data = document.data;
    _checkFeatureSettings('reminders', data);

    final enabled = data['enabled'] as bool;
    final hour = data['hour'] as int;
    final minute = data['minute'] as int;
    final variation = data['variation'] as int;

    final topics = <PlannerReminderTopic>{
      for (final name in data['topics'] as List)
        PlannerReminderTopic.values.singleWhere(
          (topic) => topic.name == name,
        ),
    };

    if (!enabled) {
      await _cancelReminders();
      return;
    }

    if (!remindersSupported) {
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.unsupported,
      );
    }

    if (!_contextsReady) {
      // Keep the last valid plan until this account's UI data is decoded.
      if (notifications.supported) {
        await notifications.refresh();

        if (!(await notifications.permissionStatus()).enabled) {
          throw const PlannerNotificationFailure(
            PlannerNotificationFailureKind.permissionRequired,
          );
        }
      }

      if (windowsNotifications.supported) {
        await windowsNotifications.refresh();
      }

      return;
    }

    final plan = PlannerReminderPlan.build(
      enabled: true,
      now: DateTime.now(),
      hour: hour,
      minute: minute,
      enabledTopics: topics.intersection(
        _visibleTopics,
      ),
      contexts: _contexts,
      generalText: (day) => PlannerReminderTexts.forDay(
        day,
        variation: variation,
      ),
    );

    if (notifications.supported) {
      await notifications.replace(
        accountId: _current().account.localId,
        reminders: plan,
      );

      final permission =
          await notifications.permissionStatus();

      if (!permission.enabled) {
        throw const PlannerNotificationFailure(
          PlannerNotificationFailureKind.permissionRequired,
        );
      }
    }

    if (windowsNotifications.supported) {
      final status = await windowsNotifications.replace(
        accountId: _current().account.localId,
        reminders: plan,
      );

      if (plan.isNotEmpty && !status.taskRegistered) {
        throw const PlannerNotificationFailure(
          PlannerNotificationFailureKind.storageFailed,
        );
      }
    }
  }

  Future<void> _resumeFeatures() async {
    await _feature('sms', _resumeSms);
    await _feature('reminders', _resumeReminders);
  }

  Future<void> resume() {
    if (_phase == PlannerAppPhase.accessRequired) return refreshAccess();

    final target = _current();

    return _serial('resume', () async {
      _checkWorkspace(target);

      // One throttled refresh on foreground. A failure leaves the stored
      // document in charge; it never grants access by itself.
      _lastRefresh = await runtime.refreshOnResume(target);
      _accessDecision = await runtime.accessDecisionFor(target);
      _notify();

      if (_accessDecision?.allowed ?? false) {
        await _resumeFeatures();
      }
    });
  }

  Future<void> setReminderContexts({
    required String accountId,
    required List<PlannerReminderContext> contexts,
    required Set<PlannerReminderTopic> visibleTopics,
  }) {
    final target = _current();

    final frozen =
        List<PlannerReminderContext>.unmodifiable(
          contexts,
        );

    final topics =
        Set<PlannerReminderTopic>.unmodifiable(
          visibleTopics,
        );

    return _serial('reminder_contexts', () async {
      _checkWorkspace(target);

      if (target.account.localId != accountId) {
        throw const PlannerConcurrentWrite();
      }

      _contexts = frozen;
      _visibleTopics = topics;
      _contextsReady = true;

      await _feature(
        'reminders',
        _resumeReminders,
      );
    });
  }

  // Explicit user actions only, never automatic startup prompts.
  Future<bool> requestSmsPermission() {
    return _serial('sms_permission', () async {
      _current();

      final granted = await smsBridge.requestPermission();

      if (granted) {
        await _feature('sms', _resumeSms);
      }

      return granted;
    });
  }

  Future<bool> requestNotificationPermission() {
    return _serial('reminder_permission', () async {
      _current();

      if (windowsNotifications.supported) {
        await windowsNotifications.status();
        return true;
      }

      final granted =
          await notifications.requestPermission();

      if (granted) {
        await _feature(
          'reminders',
          _resumeReminders,
        );
      }

      return granted;
    });
  }

  Future<void> applyFeatureSettings() {
    final target = _current();

    return _serial('feature_settings', () async {
      _checkWorkspace(target);
      await _resumeFeatures();
    });
  }

  Future<void> resolveConflict({
    required PlannerRecordKey key,
    required Future<PlannerConflictChoice?> Function(
      PlannerConflictReview review,
    ) choose,
  }) {
    final target = _current();

    return _serial('resolve_conflict', () async {
      _checkWorkspace(target);
      await _requireAccess(target);

      final sync = target.sync;

      final resolver = PlannerConflictResolver(
        repository: target.repository,
        accounts: sync.accounts,
        api: sync.api,
        sync: sync,
      );

      Object? firstError;
      StackTrace? firstStack;

      try {
        final review = await resolver.prepare(key);
        final choice = await choose(review);

        if (choice != null) {
          await resolver.apply(
            review: review,
            choice: choice,
          );
        }
      } catch (error, stack) {
        firstError = error;
        firstStack = stack;
      }

      // prepare closed the old sync coordinator.
      // Reopen on success, failure and cancel.
      try {
        final sms = _sms;

        if (sms != null) {
          await sms.close();
        }

        _sms = null;
        await _unlisten();

        _workspace = null;
        _finance = null;
        _contextsReady = false;
        _contexts = const [];

        _phase = PlannerAppPhase.loading;
        _notify();

        final reopened = await runtime.openOffline(
          target.account.localId,
        );
        await _attach(reopened);

        _accessDecision = await runtime.accessDecisionFor(reopened);
        if (!(_accessDecision!.allowed)) {
          _phase = PlannerAppPhase.accessRequired;
          _notify();
        }
      } catch (error, stack) {
        _phase = PlannerAppPhase.failed;
        firstError ??= error;
        firstStack ??= stack;
      }

      final error = firstError;

      if (error != null) {
        Error.throwWithStackTrace(
          error,
          firstStack!,
        );
      }
    });
  }

  // Normal shutdown preserves background capture/reminders.
  // Do not close/dispose merely on pause; call resume when active again.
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

      await attempt(_unlisten);

      final sms = _sms;

      if (sms != null) {
        await attempt(
          () => sms.close(),
        );
      }

      await attempt(runtime.close);

      _phase = PlannerAppPhase.closed;
      _notify();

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

  @override
  void dispose() {
    _disposed = true;

    // Explicit awaited close() is preferred.
    // Last-resort owner cleanup:
    unawaited(
      close().then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {
          debugPrint(
            'Planner shutdown failed; reload stored state on restart.',
          );
        },
      ),
    );

    super.dispose();
  }
}