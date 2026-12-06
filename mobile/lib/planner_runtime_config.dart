// File 64 of 65. The one place that says where the server is.
//
// The address is not written into the app. It is read, once, from a value the
// build supplies. Until a real HTTPS address is supplied, the app runs without
// a server and says so; local data still opens and saves.

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'planner_api_client.dart';
import 'planner_http.dart';

import 'planner_http_unavailable.dart'
    if (dart.library.io) 'planner_http_io.dart'
    as native_http;

import 'planner_http_unavailable.dart'
    if (dart.library.js_interop) 'planner_http_web.dart'
    as browser_http;

import 'planner_storage.dart';
import 'planner_storage_factory.dart';

abstract final class PlannerRuntimeConfig {
  static String? get rawBaseUrl {
    const value = String.fromEnvironment('PLANNER_API_BASE_URL');
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static bool get localHttpAllowed => _allowInsecureLocalhost;

  static bool get hasServer {
    final value = rawBaseUrl;
    if (value == null) return false;
    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      return false;
    }
    final host = uri.host.toLowerCase();
    if (host == 'example.com' || host.endsWith('.example.com')) return false;
    if (host == 'example.org' || host.endsWith('.example.org')) return false;
    if (host == 'example.net' || host.endsWith('.example.net')) return false;
    return true;
  }

  static Uri? get baseUri {
    final value = rawBaseUrl;
    if (value == null) return null;
    final uri = Uri.parse(value);
    if (!uri.hasAuthority || uri.host.isEmpty) {
      throw const FormatException(
        'PLANNER_API_BASE_URL must include a host, for example https://server.example.',
      );
    }
    if (uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'PLANNER_API_BASE_URL must not contain a user name or password.',
      );
    }
    if (uri.hasQuery || uri.hasFragment) {
      throw const FormatException(
        'PLANNER_API_BASE_URL must not contain a query or a fragment.',
      );
    }
    final insecure = uri.scheme == 'http' &&
        localHttpAllowed &&
        _isLoopback(uri.host);
    if (uri.scheme != 'https' && !insecure) {
      throw const FormatException(
        'PLANNER_API_BASE_URL must use https.',
      );
    }
    return uri.replace(
      path: uri.path.replaceFirst(RegExp(r'/+$'), ''),
    );
  }

  static bool _isLoopback(String host) {
    final value = host.toLowerCase();
    return value == 'localhost' ||
        value == '127.0.0.1' ||
        value == '::1' ||
        value == '10.0.2.2';
  }

  static bool get _allowInsecureLocalhost => const bool.fromEnvironment(
        'PLANNER_ALLOW_INSECURE_LOCALHOST',
      );
}

// The storage layer for this platform, wrapped but not opened. The first real
// operation opens it, and it is the same local database the app has used.
PlannerStorage createPlannerStorageForApp() => PlannerStorage(
      engine: createPlannerStorageEngine(),
      allowInsecureDevelopment: PlannerRuntimeConfig.localHttpAllowed,
    );

// The API client for the supplied address, or null when no address was
// supplied. A null client means: no login, no sync, local data only.
PlannerApiClient? createPlannerApiClientForApp() {
  final uri = PlannerRuntimeConfig.baseUri;
  if (uri == null) return null;
  return PlannerApiClient(
    baseUri: uri,
    transport: _createTransport(),
    allowInsecureLocalhost: PlannerRuntimeConfig.localHttpAllowed,
  );
}

PlannerHttpTransport _createTransport() {
  if (kIsWeb) return browser_http.PlannerWebHttpTransport();
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.windows) {
    return native_http.PlannerIoHttpTransport();
  }
  throw UnsupportedError(
    'No supported HTTP transport exists on this platform.',
  );
}

// The device identifier the sync layer keeps per installation. It is created by
// file 65 the first time and stored with the app's own preferences.
String createPlannerDeviceIdForApp() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

// A short, non-secret description for an about line. It says whether a server
// is configured, never its address.
String describePlannerServer() => PlannerRuntimeConfig.hasServer
    ? 'سرور تنظیم شده است'
    : 'سرور تنظیم نشده است؛ داده ها فقط روی همین دستگاه ذخیره می شوند';