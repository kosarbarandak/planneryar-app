import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'planner_models.dart';

enum PlannerSmsFailureKind {
  unsupported,
  unavailable,
  permissionRequired,
  permissionBusy,
  permissionFailed,
  closed,
  invalidArguments,
  storageFailed,
  invalidResponse,
}

class PlannerSmsFailure implements Exception {
  final PlannerSmsFailureKind kind;

  const PlannerSmsFailure(this.kind);

  @override
  String toString() {
    return 'PlannerSmsFailure(${kind.name})';
  }
}

class PlannerSmsPermission {
  final bool granted;
  final bool shouldShowRationale;

  const PlannerSmsPermission._(
    this.granted,
    this.shouldShowRationale,
  );
}

class PlannerQueuedSms {
  final String sourceId;
  final String accountId;
  final String sender;
  final String body;
  final DateTime receivedAtUtc;

  const PlannerQueuedSms._({
    required this.sourceId,
    required this.accountId,
    required this.sender,
    required this.body,
    required this.receivedAtUtc,
  });

  @override
  String toString() => 'PlannerQueuedSms(redacted)';
}

class PlannerSmsReceiverFailure {
  final String code;
  final DateTime atUtc;

  const PlannerSmsReceiverFailure._(
    this.code,
    this.atUtc,
  );
}

class PlannerSmsBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.planneryar.planner_flutter/sms_v1',
  );

  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-'
    r'[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  bool get supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  Never _invalid() {
    throw const PlannerSmsFailure(
      PlannerSmsFailureKind.invalidResponse,
    );
  }

  String _account(String value) {
    return PlannerRecordKey('accounts', value).id;
  }

  Future<Object?> _call(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    if (!supported) {
      throw const PlannerSmsFailure(
        PlannerSmsFailureKind.unsupported,
      );
    }

    try {
      return await _channel.invokeMethod<Object?>(
        method,
        args,
      );
    } on MissingPluginException {
      throw const PlannerSmsFailure(
        PlannerSmsFailureKind.unavailable,
      );
    } on PlatformException catch (error) {
      final kind = switch (error.code) {
        'sms_permission_required' =>
          PlannerSmsFailureKind.permissionRequired,
        'sms_permission_busy' =>
          PlannerSmsFailureKind.permissionBusy,
        'sms_permission_failed' =>
          PlannerSmsFailureKind.permissionFailed,
        'sms_closed' => PlannerSmsFailureKind.closed,
        'sms_invalid_arguments' =>
          PlannerSmsFailureKind.invalidArguments,
        'sms_storage_failed' =>
          PlannerSmsFailureKind.storageFailed,
        _ => PlannerSmsFailureKind.unavailable,
      };

      // Never expose native exception details or raw SMS contents.
      throw PlannerSmsFailure(kind);
    }
  }

  DateTime _date(Object? value) {
    if (value is! int ||
        value <= 0 ||
        value > 8640000000000000) {
      _invalid();
    }

    return DateTime.fromMillisecondsSinceEpoch(
      value,
      isUtc: true,
    );
  }

  Future<PlannerSmsPermission> permissionStatus() async {
    final raw = await _call('permissionStatus');

    if (raw is! Map ||
        raw['granted'] is! bool ||
        raw['shouldShowRationale'] is! bool) {
      _invalid();
    }

    return PlannerSmsPermission._(
      raw['granted'] as bool,
      raw['shouldShowRationale'] as bool,
    );
  }

  // Call only after explicit user action, not at startup/in background.
  Future<bool> requestPermission() async {
    final raw = await _call('requestPermission');

    if (raw is! bool) {
      _invalid();
    }

    return raw;
  }

  // Null account disables new capture without deleting pending messages.
  Future<void> configure({
    required String? accountId,
    required List<String> senders,
  }) async {
    final id = accountId == null
        ? null
        : _account(accountId);

    final frozen = List<String>.unmodifiable(senders);

    if (frozen.length > 200 ||
        frozen.any(
          (value) =>
              value.trim().isEmpty ||
              value.length > 200 ||
              value.contains('\u0000'),
        )) {
      throw const FormatException(
        'Invalid SMS sender allowlist.',
      );
    }

    final raw = await _call(
      'configure',
      {
        'accountId': id,
        'senders': frozen,
      },
    );

    if (raw != null) {
      _invalid();
    }
  }

  Future<List<PlannerQueuedSms>> peek({
    required String accountId,
    int limit = 100,
  }) async {
    final id = _account(accountId);

    if (limit < 1 || limit > 100) {
      throw const FormatException(
        'Invalid SMS page size.',
      );
    }

    final raw = await _call(
      'peek',
      {
        'accountId': id,
        'limit': limit,
      },
    );

    if (raw is! List || raw.length > limit) {
      _invalid();
    }

    final result = <PlannerQueuedSms>[];
    final seen = <String>{};

    for (final item in raw) {
      if (item is! Map) {
        _invalid();
      }

      final source = item['id'];
      final sender = item['sender'];
      final body = item['body'];

      if (source is! String ||
          _uuid.stringMatch(source) != source ||
          !seen.add(source) ||
          item['accountId'] != id ||
          sender is! String ||
          sender.trim().isEmpty ||
          sender.length > 200 ||
          body is! String ||
          body.isEmpty ||
          body.length > 16000) {
        _invalid();
      }

      result.add(
        PlannerQueuedSms._(
          sourceId: source,
          accountId: id,
          sender: sender,
          body: body,
          receivedAtUtc: _date(
            item['receivedAtMillis'],
          ),
        ),
      );
    }

    return List<PlannerQueuedSms>.unmodifiable(
      result,
    );
  }

  // Only after confirmed import/already-present, or an explicitly counted
  // unsupported result. Never ACK an exception or uncertain save.
  Future<void> acknowledge({
    required String accountId,
    required List<String> sourceIds,
  }) async {
    final id = _account(accountId);
    final ids = List<String>.unmodifiable(sourceIds);

    if (ids.length > 100 ||
        ids.toSet().length != ids.length ||
        ids.any(
          (value) =>
              _uuid.stringMatch(value) != value,
        )) {
      throw const FormatException(
        'Invalid SMS acknowledgement IDs.',
      );
    }

    final raw = await _call(
      'acknowledge',
      {
        'accountId': id,
        'ids': ids,
      },
    );

    if (raw != null) {
      _invalid();
    }
  }

  Future<PlannerSmsReceiverFailure?> receiverFailure() async {
    final raw = await _call('receiverFailure');

    if (raw == null) {
      return null;
    }

    if (raw is! Map) {
      _invalid();
    }

    final code = raw['code'];

    const allowed = {
      'sms_decode_failed',
      'sms_parts_invalid',
      'sms_sender_invalid',
      'sms_body_invalid',
      'sms_queue_write_failed',
      'sms_worker_unavailable',
    };

    if (code is! String || !allowed.contains(code)) {
      _invalid();
    }

    return PlannerSmsReceiverFailure._(
      code,
      _date(raw['atMillis']),
    );
  }

  Future<void> clearReceiverFailure() async {
    final raw = await _call(
      'clearReceiverFailure',
    );

    if (raw != null) {
      _invalid();
    }
  }
}