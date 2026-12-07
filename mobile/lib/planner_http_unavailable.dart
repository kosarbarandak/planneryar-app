import 'planner_http.dart';

// Conditional-import fallback only.
// Android and Windows select planner_http_io.dart.
// Browsers select planner_http_web.dart.
abstract class _PlannerUnavailableHttpTransport
    implements PlannerHttpTransport {
  bool _closed = false;

  @override
  Future<PlannerHttpResponse> send(
    PlannerHttpRequest request,
  ) async {
    if (_closed) {
      throw const PlannerHttpFailure(
        PlannerHttpFailureKind.closed,
      );
    }

    throw UnsupportedError(
      'HTTP transport is not available on this platform.',
    );
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}

// These names match the real adapters so conditional imports
// can be checked by the compiler on every platform without
// importing dart:io into browser builds or JavaScript interop
// into native builds.
final class PlannerIoHttpTransport
    extends _PlannerUnavailableHttpTransport {}

final class PlannerWebHttpTransport
    extends _PlannerUnavailableHttpTransport {}