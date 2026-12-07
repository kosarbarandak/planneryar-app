import 'planner_http.dart';

import 'planner_http_unavailable.dart'
    if (dart.library.io) 'planner_http_io.dart'
    as native_http;

import 'planner_http_unavailable.dart'
    if (dart.library.js_interop) 'planner_http_web.dart'
    as browser_http;

// No network operation starts when this factory is called.
// It only selects and constructs the appropriate transport.
PlannerHttpTransport createPlannerHttpTransport() {
  const isBrowser = bool.fromEnvironment(
    'dart.library.js_interop',
  );

  const hasNativeIo = bool.fromEnvironment(
    'dart.library.io',
  );

  if (isBrowser) {
    return browser_http.PlannerWebHttpTransport();
  }

  if (hasNativeIo) {
    return native_http.PlannerIoHttpTransport();
  }

  throw UnsupportedError(
    'No supported HTTP transport exists on this platform.',
  );
}