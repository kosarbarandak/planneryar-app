// File 69 of the access client. The ONLY file that talks to
// /mobile/v1/access/refresh, and the orchestrator that ties files 66-68
// together.
//
// Rules enforced here:
//  * A refresh is requested after a successful online login. The server is the
//    only place that starts the 240-hour trial, exactly once; this file never
//    invents a period, a start time or an expiry.
//  * Only the SIGNED token in the response is used. The unsigned "access"
//    object and "server_now" in the same response are deliberately ignored:
//    an unsigned network answer can never extend or shorten anything.
//  * No duplicate concurrent request: an in-flight request per account is
//    shared by all callers.
//  * Automatic triggers (start / foreground) are throttled by file 68;
//    failures back off and a 429's Retry-After is honoured and capped.
//  * A failed request never deletes the stored document and never grants
//    access. The result ALWAYS carries a PlannerAccessDecision, so the caller
//    cannot forget to check permission.

import 'dart:async';

import 'planner_access_document.dart';
import 'planner_access_store.dart';
import 'planner_api_client.dart';
import 'planner_http.dart';

const List<String> plannerAccessRefreshPath = <String>[
  'mobile',
  'v1',
  'access',
  'refresh',
];

enum PlannerAccessRefreshCode {
  ok,
  throttled,
  authFailed,
  noEntitlement,
  conflict,
  rateLimited,
  serverUnavailable,
  invalidResponse,
  invalidDocument,
  storeFailed,
  network,
  timeout,
}

class PlannerAccessRefreshResult {
  final PlannerAccessRefreshCode code;
  final PlannerAccessDecision decision;
  final PlannerAccessDocument? document;

  /// Non-null when the server's document was authentic but file 66 refused to
  /// replace the stored one (for example wouldExtendTrial).
  final String? replacementProblem;
  final int retryAfterSeconds;

  const PlannerAccessRefreshResult({
    required this.code,
    required this.decision,
    required this.document,
    required this.replacementProblem,
    required this.retryAfterSeconds,
  });

  bool get success => code == PlannerAccessRefreshCode.ok;

  String get issueCode => 'access_refresh_${code.name}';
}

class PlannerAccessClient {
  final PlannerApiClient api;
  final PlannerAccessStore store;
  final PlannerAccessSignatureVerifier verifier;
  final Duration timeout;

  final Map<String, Future<PlannerAccessRefreshResult>> _inFlight = {};

  PlannerAccessClient({
    required this.api,
    required this.store,
    required this.verifier,
    this.timeout = const Duration(seconds: 20),
  });

  /// The current, offline-capable answer. Never throws for a broken local
  /// record: it returns "no document" instead, which is fail-closed.
  Future<PlannerAccessDecision> decision(
    String accountId, {
    required int nowSeconds,
  }) =>
      _currentDecision(accountId, nowSeconds);

  Future<PlannerAccessLocalState> state(String accountId) =>
      store.load(accountId);

  Future<void> noteClock(
    String accountId, {
    required int nowSeconds,
  }) async {
    try {
      await store.noteClock(accountId, nowSeconds: nowSeconds);
    } catch (_) {
      // A clock observation is best effort. A failure must not be reported as
      // permission and must not delete anything.
    }
  }

  /// Explicit user action: a successful online login. It may bypass the
  /// 15-minute automatic throttle, but not the 30-second hard floor.
  Future<PlannerAccessRefreshResult> refreshAfterLogin({
    required String accountId,
    required String accessToken,
    required int nowSeconds,
  }) =>
      _refresh(
        accountId: accountId,
        accessToken: accessToken,
        nowSeconds: nowSeconds,
        force: true,
      );

  /// Automatic trigger: app start / returning to foreground. Throttled.
  /// A null/empty token simply skips the network and uses the stored document.
  Future<PlannerAccessRefreshResult> refreshOnResume({
    required String accountId,
    required String? accessToken,
    required int nowSeconds,
  }) async {
    if (accessToken == null || accessToken.isEmpty) {
      return PlannerAccessRefreshResult(
        code: PlannerAccessRefreshCode.throttled,
        decision: await _currentDecision(accountId, nowSeconds),
        document: null,
        replacementProblem: null,
        retryAfterSeconds: 0,
      );
    }
    return _refresh(
      accountId: accountId,
      accessToken: accessToken,
      nowSeconds: nowSeconds,
      force: false,
    );
  }

  Future<PlannerAccessRefreshResult> _refresh({
    required String accountId,
    required String accessToken,
    required int nowSeconds,
    required bool force,
  }) async {
    final existing = _inFlight[accountId];
    if (existing != null) return existing;

    final future = _doRefresh(
      accountId: accountId,
      accessToken: accessToken,
      nowSeconds: nowSeconds,
      force: force,
    );
    _inFlight[accountId] = future;

    try {
      return await future;
    } finally {
      if (identical(_inFlight[accountId], future)) {
        _inFlight.remove(accountId);
      }
    }
  }

  Future<PlannerAccessRefreshResult> _doRefresh({
    required String accountId,
    required String accessToken,
    required int nowSeconds,
    required bool force,
  }) async {
    final bool reserved;
    try {
      reserved = await store.reserveAttempt(
        accountId,
        nowSeconds: nowSeconds,
        force: force,
      );
    } catch (_) {
      return _result(
        PlannerAccessRefreshCode.storeFailed,
        accountId,
        nowSeconds,
      );
    }

    if (!reserved) {
      return _result(
        PlannerAccessRefreshCode.throttled,
        accountId,
        nowSeconds,
      );
    }

    final PlannerHttpResponse response;
    try {
      response = await api.request(
        method: 'POST',
        path: plannerAccessRefreshPath,
        accessToken: accessToken,
        timeout: timeout,
      );
    } on PlannerHttpFailure catch (error) {
      final code = switch (error.kind) {
        PlannerHttpFailureKind.timeout =>
          PlannerAccessRefreshCode.timeout,
        PlannerHttpFailureKind.closed =>
          PlannerAccessRefreshCode.serverUnavailable,
        _ => PlannerAccessRefreshCode.network,
      };
      await _finish(accountId, nowSeconds, success: false, problem: code.name);
      return _result(code, accountId, nowSeconds);
    } catch (_) {
      const code = PlannerAccessRefreshCode.invalidResponse;
      await _finish(accountId, nowSeconds, success: false, problem: code.name);
      return _result(code, accountId, nowSeconds);
    }

    if (response.statusCode == 200) {
      return _accept(
        response,
        accountId: accountId,
        nowSeconds: nowSeconds,
      );
    }

    final code = _statusCode(response.statusCode);
    final retryAfter = _retryAfter(response);
    await _finish(
      accountId,
      nowSeconds,
      success: false,
      problem: code.name,
      retryAfterSeconds: retryAfter,
    );
    return _result(
      code,
      accountId,
      nowSeconds,
      retryAfterSeconds: retryAfter,
    );
  }

  Future<PlannerAccessRefreshResult> _accept(
    PlannerHttpResponse response, {
    required String accountId,
    required int nowSeconds,
  }) async {
    final Object? decoded;
    try {
      decoded = response.decodeJson();
    } on PlannerHttpFailure {
      return _failedDocument(accountId, nowSeconds);
    }

    if (decoded is! Map || decoded['schema'] != 1) {
      return _failedDocument(accountId, nowSeconds);
    }

    final document = decoded['document'];
    if (document is! Map || document['token'] is! String) {
      return _failedDocument(accountId, nowSeconds);
    }

    // The unsigned "access" and "server_now" fields are intentionally not
    // read at all. They cannot change a decision.
    final token = document['token'] as String;

    final PlannerAccessDocument verified;
    try {
      verified = await PlannerAccessDocument.verify(
        token,
        verifier: verifier,
      );
    } on PlannerAccessFailure {
      return _failedDocument(accountId, nowSeconds);
    }

    if (verified.subject != accountId) {
      return _failedDocument(accountId, nowSeconds);
    }

    final PlannerAccessReplacement replacement;
    try {
      replacement = await store.acceptDocument(
        accountId,
        verified,
        nowSeconds: nowSeconds,
      );
    } catch (_) {
      const code = PlannerAccessRefreshCode.storeFailed;
      await _finish(accountId, nowSeconds, success: false, problem: code.name);
      return _result(code, accountId, nowSeconds);
    }

    await _finish(accountId, nowSeconds, success: true);

    return PlannerAccessRefreshResult(
      code: PlannerAccessRefreshCode.ok,
      decision: await _currentDecision(accountId, nowSeconds),
      document: replacement.document,
      replacementProblem: replacement.problem?.name,
      retryAfterSeconds: 0,
    );
  }

  Future<PlannerAccessRefreshResult> _failedDocument(
    String accountId,
    int nowSeconds,
  ) async {
    const code = PlannerAccessRefreshCode.invalidDocument;
    await _finish(accountId, nowSeconds, success: false, problem: code.name);
    return _result(code, accountId, nowSeconds);
  }

  Future<void> _finish(
    String accountId,
    int nowSeconds, {
    required bool success,
    String? problem,
    int retryAfterSeconds = 0,
  }) async {
    try {
      await store.finishAttempt(
        accountId,
        nowSeconds: nowSeconds,
        success: success,
        problem: problem,
        retryAfterSeconds: retryAfterSeconds,
      );
    } catch (_) {
      // Bookkeeping must never turn a completed refresh into a crash.
    }
  }

  Future<PlannerAccessRefreshResult> _result(
    PlannerAccessRefreshCode code,
    String accountId,
    int nowSeconds, {
    int retryAfterSeconds = 0,
  }) async {
    return PlannerAccessRefreshResult(
      code: code,
      decision: await _currentDecision(accountId, nowSeconds),
      document: null,
      replacementProblem: null,
      retryAfterSeconds: retryAfterSeconds,
    );
  }

  Future<PlannerAccessDecision> _currentDecision(
    String accountId,
    int nowSeconds,
  ) async {
    try {
      return await store.decision(accountId, nowSeconds: nowSeconds);
    } catch (_) {
      // Corrupt or unavailable local state: no document, no access.
      return plannerAccessDecision(
        document: null,
        accountId: accountId,
        deviceNowSeconds: nowSeconds,
        highWaterSeconds: 0,
      );
    }
  }

  static PlannerAccessRefreshCode _statusCode(int status) {
    if (status == 401 || status == 403) {
      return PlannerAccessRefreshCode.authFailed;
    }
    if (status == 404) return PlannerAccessRefreshCode.noEntitlement;
    if (status == 409) return PlannerAccessRefreshCode.conflict;
    if (status == 429) return PlannerAccessRefreshCode.rateLimited;
    if (status >= 500) {
      return PlannerAccessRefreshCode.serverUnavailable;
    }
    return PlannerAccessRefreshCode.invalidResponse;
  }

  static int _retryAfter(PlannerHttpResponse response) {
    final text = response.headers['retry-after'];
    if (text == null) return 0;
    final value = int.tryParse(text.trim());
    if (value == null || value < 0) return 0;
    return value > plannerAccessMaxRetryAfterSeconds
        ? plannerAccessMaxRetryAfterSeconds
        : value;
  }

  /// Waits for in-flight work without cancelling it. No local data is removed.
  Future<void> close() async {
    final pending = List<Future<PlannerAccessRefreshResult>>.from(
      _inFlight.values,
    );
    _inFlight.clear();
    for (final future in pending) {
      try {
        await future;
      } catch (_) {
        // Already reported to its own caller.
      }
    }
  }
}
