import 'package:flutter/foundation.dart';

import 'planner_storage.dart';

import 'planner_storage_unavailable.dart'
    if (dart.library.io) 'planner_storage_android.dart'
    as android_storage;

import 'planner_storage_unavailable.dart'
    if (dart.library.io) 'planner_storage_windows.dart'
    as windows_storage;

import 'planner_storage_unavailable.dart'
    if (dart.library.js_interop) 'planner_storage_web.dart'
    as browser_storage;

// Creates an adapter only.
// Opening storage is an explicit separate operation.
//
// Browser detection comes first, regardless of its host OS.
PlannerStorageEngine createPlannerStorageEngine() {
  if (kIsWeb) {
    return browser_storage.PlannerWebStorageEngine();
  }

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return android_storage.PlannerAndroidStorageEngine();

    case TargetPlatform.windows:
      return windows_storage.PlannerWindowsStorageEngine();

    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      throw const PlannerStorageFailure(
        'Persistent storage is not configured for this platform. '
        'No memory fallback was used.',
      );
  }
}