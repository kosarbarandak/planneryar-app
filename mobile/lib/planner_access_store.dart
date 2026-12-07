// File 68 of the access client. Durable local state for ONE server account:
// the last valid signed document plus the anti-retry-storm bookkeeping.
//
// It uses the app's existing PlannerStorageEngine (IndexedDB on web, SQLite on
// Windows/Android). No new storage package, no new table, no change to
// planner.db, and no change to the working login/account/snapshot code.
//
// The existing engines only accept keys in the profile/ or snapshot/ namespace.
// Rather than editing their validators, this file owns one reserved snapshot
// key per account: planner.v1/snapshot/access.v1.<server user id>. Account
// local ids are plannerNewId() UUIDs, so they can never equal that reserved
// key, and no existing code lists snapshot keys.
//
// Fail-closed rules:
//  * A missing record means "no document", never "start a new period".
//  * An unreadable/corrupt record is reported and NEVER overwritten or
//    recreated. It grants no access either.
//  * A stored token is re-verified on every read. Local tampering is useless.
//  * Deleting a record is not part of this API. Signing out keeps the data.

import 'dart:async';
import 'dart:convert';

import 'planner_access_document.dart';
import 'planner_storage.dart';

const int plannerAccessStateSchema = 1;

/// Automatic triggers (app start / returning to foreground) may not refresh
/// more often than this. An explicit user action can bypass it, see [force].
const int plannerAccessMinRefreshSeconds = 15 * 60;

/// Even an explicit action cannot hammer the endpoint faster than this.
const int plannerAccessForceFloorSeconds = 30;

const int plannerAccessMaxBackoffSeconds = 60 * 60;
const int plannerAccessFirstBackoffSeconds = 60;

/// A server-supplied Retry-After cannot freeze the client indefinitely.
const int plannerAccessMaxRetryAfterSeconds = 60 * 60;

/// Only persist a new clock high-water mark when it moved by at least this.
/// Avoids a write on every keystroke while keeping rollback protection.
const int plannerAccessClockWriteStepSeconds = 60;

const String _keyPrefix = 'planner.v1/snapshot/access.v1.';
const int _maxSafeInteger = 9007199254740991;

class PlannerAccessStoreFailure implements Exception {
  final String code;

  const PlannerAccessStoreFailure(this.code);

  String get issueCode => 'access_$code';

  @override
  String toString() => 'PlannerAccessStoreFailure($code)';
}

class PlannerAccessLocalState {
  final String accountId;
  final PlannerAccessDocument? document;
  final int highWaterSeconds;
  final int lastAttemptSeconds;
  final int nextAllowedSeconds;
  final int backoffSeconds;
  final int failures;

  /// Problem code of the last refresh, or null after a success.
  final String? lastProblem;

  /// 0 means "no stored record yet" (create-only CAS on the first write).
  final int storageRevision;

  const PlannerAccessLocalState({
    required this.accountId,
    required this.document,
    required this.highWaterSeconds,
    required this.lastAttemptSeconds,
    required this.nextAllowedSeconds,
    required this.backoffSeconds,
    required this.failures,
    required this.lastProblem,
    required this.storageRevision,
  });

  static PlannerAccessLocalState empty(String accountId) =>
      PlannerAccessLocalState(
        accountId: accountId,
        document: null,
        highWaterSeconds: 0,
        lastAttemptSeconds: 0,
        nextAllowedSeconds: 0,
        backoffSeconds: 0,
        failures: 0,
        lastProblem: null,
        storageRevision: 0,
      );

  PlannerAccessLocalState copyWith({
    PlannerAccessDocument? document,
    int? highWaterSeconds,
    int? lastAttemptSeconds,
    int? nextAllowedSeconds,
    int? backoffSeconds,
    int? failures,
    String? lastProblem,
    bool clearProblem = false,
    int? storageRevision,
  }) =>
      PlannerAccessLocalState(
        accountId: accountId,
        document: document ?? this.document,
        highWaterSeconds: highWaterSeconds ?? this.highWaterSeconds,
        lastAttemptSeconds: lastAttemptSeconds ?? this.lastAttemptSeconds,
        nextAllowedSeconds: nextAllowedSeconds ?? this.nextAllowedSeconds,
        backoffSeconds: backoffSeconds ?? this.backoffSeconds,
        failures: failures ?? this.failures,
        lastProblem:
            clearProblem ? null : (lastProblem ?? this.lastProblem),
        storageRevision: storageRevision ?? this.storageRevision,
      );

  int secondsUntilRefreshAllowed(int nowSeconds) {
    final remaining = nextAllowedSeconds - nowSeconds;
    return remaining > 0 ? remaining : 0;
  }
}

class PlannerAccessStore {
  final PlannerStorage storage;
  final PlannerAccessSignatureVerifier verifier;

  Future<void> _tail = Future<void>.value();

  PlannerAccessStore({
    required this.storage,
    required this.verifier,
  });

  String _key(String accountId) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$')
        .hasMatch(accountId)) {
      throw const PlannerAccessStoreFailure('invalid_account');
    }
    return '$_keyPrefix$accountId';
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then<T>((_) => operation());
    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<PlannerAccessLocalState> load(String accountId) =>
      _serial(() => _read(accountId));

  /// Verify + decide in one read. The clock high-water mark is advanced here,
  /// so a rolled-back device clock cannot make an expired trial look active.
  Future<PlannerAccessDecision> decision(
    String accountId, {
    required int nowSeconds,
  }) =>
      _serial(() async {
        final state = await _read(accountId);
        final result = plannerAccessDecision(
          document: state.document,
          accountId: accountId,
          deviceNowSeconds: nowSeconds,
          highWaterSeconds: state.highWaterSeconds,
        );

        final highWater = result.highWaterSeconds;
        if (highWater >=
            state.highWaterSeconds +
                plannerAccessClockWriteStepSeconds) {
          await _write(
            accountId,
            state.copyWith(highWaterSeconds: highWater),
          );
        }
        return result;
      });

  /// Store a document received from the server. The replacement rules of file
  /// 66 are enforced here, so a network answer cannot extend a trial.
  /// A successful refresh clears the backoff and starts the 15-minute quiet
  /// period.
  Future<PlannerAccessReplacement> acceptDocument(
    String accountId,
    PlannerAccessDocument incoming, {
    required int nowSeconds,
  }) =>
      _serial(() async {
        final state = await _read(accountId);
        final now = _observed(nowSeconds, state.highWaterSeconds);
        final replacement = PlannerAccessDocument.chooseReplacement(
          current: state.document,
          incoming: incoming,
        );

        await _write(
          accountId,
          state.copyWith(
            document: replacement.document,
            highWaterSeconds: now,
            lastAttemptSeconds: now,
            nextAllowedSeconds: now + plannerAccessMinRefreshSeconds,
            backoffSeconds: 0,
            failures: 0,
            clearProblem: replacement.accepted,
            lastProblem: replacement.problem?.name,
          ),
        );
        return replacement;
      });

  /// Atomically check the throttle AND reserve this attempt in one CAS, so
  /// two callers cannot both pass the check before either writes.
  /// [force] is only for an explicit user action (successful login, manual
  /// refresh button); automatic triggers must pass force: false.
  Future<bool> reserveAttempt(
    String accountId, {
    required int nowSeconds,
    bool force = false,
  }) =>
      _serial(() async {
        final state = await _read(accountId);
        final now = _observed(nowSeconds, state.highWaterSeconds);

        final floor = force
            ? state.lastAttemptSeconds + plannerAccessForceFloorSeconds
            : state.nextAllowedSeconds;

        if (now < floor) return false;

        await _write(
          accountId,
          state.copyWith(
            highWaterSeconds: now,
            lastAttemptSeconds: now,
            nextAllowedSeconds: now + plannerAccessMinRefreshSeconds,
          ),
        );
        return true;
      });

  /// Record the outcome. Failure doubles the backoff; the 15-minute floor
  /// reserved by reserveAttempt is never shortened.
  Future<void> finishAttempt(
    String accountId, {
    required int nowSeconds,
    required bool success,
    int retryAfterSeconds = 0,
    String? problem,
  }) =>
      _serial(() async {
        final state = await _read(accountId);
        final now = _observed(nowSeconds, state.highWaterSeconds);

        if (success) {
          await _write(
            accountId,
            state.copyWith(
              highWaterSeconds: now,
              nextAllowedSeconds: now + plannerAccessMinRefreshSeconds,
              backoffSeconds: 0,
              failures: 0,
              clearProblem: true,
            ),
          );
          return;
        }

        final failures = state.failures + 1;
        final backoff = state.backoffSeconds == 0
            ? plannerAccessFirstBackoffSeconds
            : (state.backoffSeconds * 2 > plannerAccessMaxBackoffSeconds
                ? plannerAccessMaxBackoffSeconds
                : state.backoffSeconds * 2);
        final retryAfter = retryAfterSeconds < 0
            ? 0
            : (retryAfterSeconds > plannerAccessMaxRetryAfterSeconds
                ? plannerAccessMaxRetryAfterSeconds
                : retryAfterSeconds);

        var nextAllowed = state.nextAllowedSeconds;
        if (now + backoff > nextAllowed) nextAllowed = now + backoff;
        if (now + retryAfter > nextAllowed) {
          nextAllowed = now + retryAfter;
        }

        await _write(
          accountId,
          state.copyWith(
            highWaterSeconds: now,
            nextAllowedSeconds: nextAllowed,
            backoffSeconds: backoff,
            failures: failures,
            lastProblem: _problem(problem),
          ),
        );
      });

  /// Called when the app returns to the foreground, before any decision is
  /// shown. Keeps the last observed clock close to real time without writing
  /// on every frame.
  Future<void> noteClock(
    String accountId, {
    required int nowSeconds,
  }) =>
      _serial(() async {
        final state = await _read(accountId);
        final now = _observed(nowSeconds, state.highWaterSeconds);
        if (now >=
            state.highWaterSeconds +
                plannerAccessClockWriteStepSeconds) {
          await _write(
            accountId,
            state.copyWith(highWaterSeconds: now),
          );
        }
      });

  int _observed(int nowSeconds, int highWaterSeconds) {
    final now = nowSeconds < 0 ? 0 : nowSeconds;
    return now > highWaterSeconds ? now : highWaterSeconds;
  }

  static String? _problem(String? value) {
    if (value == null || value.isEmpty) return 'refresh_failed';
    if (value.length > 64 || !RegExp(r'^[A-Za-z0-9_]+$').hasMatch(value)) {
      return 'refresh_failed';
    }
    return value;
  }

  Future<PlannerAccessLocalState> _read(String accountId) async {
    // Ownership stays with PlannerStorage: this guarantees the engine is open
    // and that a later storage.close() closes it too.
    await storage.initialize();

    final key = _key(accountId);
    final row = await storage.engine.read(key);
    if (row == null) return PlannerAccessLocalState.empty(accountId);

    final Object? decoded;
    try {
      decoded = jsonDecode(row.value);
    } on FormatException {
      throw const PlannerAccessStoreFailure('corrupt_state');
    }

    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const PlannerAccessStoreFailure('corrupt_state');
    }
    final map = Map<String, Object?>.from(decoded);

    const fields = <String>{
      'schema',
      'accountId',
      'token',
      'highWaterSeconds',
      'lastAttemptSeconds',
      'nextAllowedSeconds',
      'backoffSeconds',
      'failures',
      'lastProblem',
    };
    if (map.length != fields.length ||
        map.keys.any((key) => !fields.contains(key)) ||
        map['schema'] != plannerAccessStateSchema ||
        map['accountId'] != accountId) {
      throw const PlannerAccessStoreFailure('corrupt_state');
    }

    final token = map['token'];
    PlannerAccessDocument? document;
    if (token != null) {
      if (token is! String) {
        throw const PlannerAccessStoreFailure('corrupt_state');
      }
      try {
        document = await PlannerAccessDocument.verify(
          token,
          verifier: verifier,
        );
      } on PlannerAccessFailure {
        // A tampered local token grants nothing, but the record is NOT
        // deleted or recreated: fail closed and keep the evidence.
        throw const PlannerAccessStoreFailure('invalid_token');
      }
      if (document.subject != accountId) {
        throw const PlannerAccessStoreFailure('wrong_account');
      }
    }

    final lastProblem = map['lastProblem'];
    if (lastProblem != null &&
        (lastProblem is! String ||
            lastProblem.length > 64 ||
            !RegExp(r'^[A-Za-z0-9_]+$').hasMatch(lastProblem))) {
      throw const PlannerAccessStoreFailure('corrupt_state');
    }

    return PlannerAccessLocalState(
      accountId: accountId,
      document: document,
      highWaterSeconds: _integer(map['highWaterSeconds']),
      lastAttemptSeconds: _integer(map['lastAttemptSeconds']),
      nextAllowedSeconds: _integer(map['nextAllowedSeconds']),
      backoffSeconds: _integer(map['backoffSeconds']),
      failures: _integer(map['failures']),
      lastProblem: lastProblem as String?,
      storageRevision: row.revision,
    );
  }

  static int _integer(Object? value) {
    if (value is! int || value < 0 || value > _maxSafeInteger) {
      throw const PlannerAccessStoreFailure('corrupt_state');
    }
    return value;
  }

  Future<void> _write(
    String accountId,
    PlannerAccessLocalState state,
  ) async {
    await storage.initialize();

    final text = jsonEncode(<String, Object?>{
      'schema': plannerAccessStateSchema,
      'accountId': accountId,
      'token': state.document?.token,
      'highWaterSeconds': state.highWaterSeconds,
      'lastAttemptSeconds': state.lastAttemptSeconds,
      'nextAllowedSeconds': state.nextAllowedSeconds,
      'backoffSeconds': state.backoffSeconds,
      'failures': state.failures,
      'lastProblem': state.lastProblem,
    });

    final ok = await storage.engine.compareAndSwap(
      key: _key(accountId),
      expectedRevision:
          state.storageRevision == 0 ? null : state.storageRevision,
      value: text,
    );
    if (!ok) {
      throw const PlannerAccessStoreFailure('write_conflict');
    }
  }
}
