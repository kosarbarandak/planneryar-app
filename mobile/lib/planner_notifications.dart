import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'planner_models.dart';

enum PlannerNotificationFailureKind {
  unsupported,
  unavailable,
  permissionRequired,
  permissionBusy,
  permissionFailed,
  settingsUnavailable,
  closed,
  invalidArguments,
  storageFailed,
  invalidResponse,
}

class PlannerNotificationFailure implements Exception {
  final PlannerNotificationFailureKind kind;

  const PlannerNotificationFailure(this.kind);

  @override
  String toString() {
    return 'PlannerNotificationFailure(${kind.name})';
  }
}

class PlannerNotificationPermission {
  final bool runtimePermissionRequired;
  final bool permissionGranted;
  final bool enabled;
  final bool shouldShowRationale;

  const PlannerNotificationPermission._({
    required this.runtimePermissionRequired,
    required this.permissionGranted,
    required this.enabled,
    required this.shouldShowRationale,
  });
}

class PlannerReminder {
  final String id;
  final DateTime atUtc;
  final String title;
  final String body;

  PlannerReminder({
    required String id,
    required DateTime atUtc,
    required String title,
    required String body,
  }) : id = PlannerRecordKey('reminders', id).id,
       atUtc = atUtc.toUtc(),
       title = _text(title, 120),
       body = _text(body, 1000) {
    final millis = this.atUtc.millisecondsSinceEpoch;

    if (millis <= 0 || millis > plannerMaxSafeInteger) {
      throw const FormatException(
        'Invalid reminder timestamp.',
      );
    }
  }

  static String _text(
    String value,
    int maximum,
  ) {
    if (value.trim().isEmpty ||
        value.length > maximum ||
        value.contains('\u0000')) {
      throw const FormatException(
        'Invalid reminder text.',
      );
    }

    return value;
  }

  Map<String, Object?> toNative() {
    return Map<String, Object?>.unmodifiable({
      'id': id,
      'atMillis': atUtc.millisecondsSinceEpoch,
      'title': title,
      'body': body,
    });
  }

  @override
  String toString() => 'PlannerReminder(redacted)';
}

// Android adapter only. No fake browser/Windows scheduling success.
// The daily planner must supply one contextual reminder per day.
class PlannerNotifications {
  static const MethodChannel _channel = MethodChannel(
    'com.planneryar.planner_flutter/notifications_v1',
  );

  bool get supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  Never _invalid() {
    throw const PlannerNotificationFailure(
      PlannerNotificationFailureKind.invalidResponse,
    );
  }

  Future<Object?> _call(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    if (!supported) {
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.unsupported,
      );
    }

    try {
      return await _channel.invokeMethod<Object?>(
        method,
        args,
      );
    } on MissingPluginException {
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.unavailable,
      );
    } on PlatformException catch (error) {
      final kind = switch (error.code) {
        'reminder_permission_required' =>
          PlannerNotificationFailureKind.permissionRequired,
        'reminder_permission_busy' =>
          PlannerNotificationFailureKind.permissionBusy,
        'reminder_permission_failed' =>
          PlannerNotificationFailureKind.permissionFailed,
        'reminder_settings_unavailable' =>
          PlannerNotificationFailureKind.settingsUnavailable,
        'reminder_closed' =>
          PlannerNotificationFailureKind.closed,
        'reminder_invalid_arguments' =>
          PlannerNotificationFailureKind.invalidArguments,
        'reminder_storage_failed' =>
          PlannerNotificationFailureKind.storageFailed,
        _ => PlannerNotificationFailureKind.unavailable,
      };

      // Never forward native messages/details containing private data.
      throw PlannerNotificationFailure(kind);
    }
  }

  Future<PlannerNotificationPermission> permissionStatus() async {
    final raw = await _call('permissionStatus');

    if (raw is! Map ||
        raw['runtimePermissionRequired'] is! bool ||
        raw['permissionGranted'] is! bool ||
        raw['enabled'] is! bool ||
        raw['shouldShowRationale'] is! bool) {
      _invalid();
    }

    return PlannerNotificationPermission._(
      runtimePermissionRequired:
          raw['runtimePermissionRequired'] as bool,
      permissionGranted:
          raw['permissionGranted'] as bool,
      enabled:
          raw['enabled'] as bool,
      shouldShowRationale:
          raw['shouldShowRationale'] as bool,
    );
  }

  // Explicit user action only, never startup/resume.
  Future<bool> requestPermission() async {
    final raw = await _call('requestPermission');

    if (raw is! bool) {
      _invalid();
    }

    return raw;
  }

  Future<void> replace({
    required String accountId,
    required List<PlannerReminder> reminders,
  }) async {
    final account = PlannerRecordKey(
      'accounts',
      accountId,
    ).id;

    final frozen = List<PlannerReminder>.unmodifiable(
      reminders,
    );

    if (frozen.length > 400) {
      throw const FormatException(
        'Too many scheduled reminders.',
      );
    }

    final ids = <String>{};
    final times = <int>{};

    for (final reminder in frozen) {
      if (!ids.add(reminder.id) ||
          !times.add(
            reminder.atUtc.millisecondsSinceEpoch,
          )) {
        throw const FormatException(
          'Duplicate reminder identity/time.',
        );
      }
    }

    final ordered = List<PlannerReminder>.of(frozen)
      ..sort(
        (a, b) => a.atUtc.compareTo(b.atUtc),
      );

    final raw = await _call(
      'replace',
      {
        'accountId': account,
        'entries': ordered
            .map((item) => item.toNative())
            .toList(),
      },
    );

    if (raw != null) {
      _invalid();
    }
  }

  // Cancel before account switch/sign-out or when reminders are disabled.
  // Do not cancel merely because the app is paused/closed.
  Future<void> cancel() async {
    final raw = await _call('cancel');

    if (raw != null) {
      _invalid();
    }
  }

  // Recheck permission/rearm the saved plan without a permission prompt.
  Future<void> refresh() async {
    final raw = await _call('refresh');

    if (raw != null) {
      _invalid();
    }
  }

  // Explicit user action only, for example when Android blocks the channel.
  Future<void> openSettings() async {
    final raw = await _call('openSettings');

    if (raw != null) {
      _invalid();
    }
  }
}