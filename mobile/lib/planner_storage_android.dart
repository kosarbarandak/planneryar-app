import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'planner_models.dart';
import 'planner_storage.dart';

// Android transport only. The matching Kotlin bridge implements SQLite and
// Android Keystore. This adapter never substitutes in-memory data storage.
class PlannerAndroidStorageEngine implements PlannerStorageEngine {
  static const String channelName =
      'com.planneryar.planner_flutter/storage';

  static const int protocolVersion = 1;

  final MethodChannel _channel;
  final Duration operationTimeout;

  Future<void> _tail = Future<void>.value();

  bool _opened = false;
  bool _secureSecrets = false;

  PlannerAndroidStorageEngine({
    this.operationTimeout = const Duration(seconds: 30),
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(channelName) {
    if (operationTimeout <= Duration.zero) {
      throw ArgumentError.value(
        operationTimeout,
        'operationTimeout',
      );
    }
  }

  @override
  bool get supportsSecureSecrets => _opened && _secureSecrets;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then<T>((_) => operation());

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<Object?> _call(
    String method, [
    Map<String, Object?> arguments = const {},
  ]) async {
    try {
      return await _channel
          .invokeMethod<Object?>(method, arguments)
          .timeout(operationTimeout);
    } on MissingPluginException {
      throw const PlannerStorageFailure(
        'Android storage bridge is missing. Add the native files and rebuild the APK.',
      );
    } on TimeoutException {
      // Never retry a timed-out CAS automatically. Its native transaction
      // may already have committed. Reload before another write.
      throw const PlannerStorageFailure(
        'Storage operation timed out. It may already have committed; reload before retrying.',
      );
    } on PlatformException catch (error) {
      // Never expose native exception messages, SQL values or secret payloads.
      switch (error.code) {
        case 'storage_corrupt':
          throw const PlannerStorageFailure(
            'Local storage cannot be read. Existing data has not been reset.',
          );

        case 'storage_busy':
          throw const PlannerStorageFailure(
            'Local storage is busy. Reload before trying again.',
          );

        case 'storage_full':
          throw const PlannerStorageFailure(
            'Device storage is full. Free some space before saving again.',
          );

        case 'storage_schema':
          throw const PlannerStorageFailure(
            'Unsupported local database version. Existing data must be preserved.',
          );

        case 'credential_unavailable':
          throw const PlannerStorageFailure(
            'Secure credentials are unavailable. Online login may be required; local records remain.',
          );

        case 'credential_invalidated':
          throw const PlannerStorageFailure(
            'Saved credentials cannot be decrypted. Online login is required; local records remain.',
          );

        case 'invalid_argument':
          throw const PlannerStorageFailure(
            'The native storage request was rejected as invalid.',
          );

        default:
          throw const PlannerStorageFailure(
            'Native storage operation failed. Existing records must not be reset.',
          );
      }
    }
  }

  Map<String, Object?> _map(Object? value) {
    if (value is! Map ||
        value.keys.any((key) => key is! String)) {
      throw const PlannerStorageFailure(
        'Invalid native storage response.',
      );
    }

    return Map<String, Object?>.from(value);
  }

  String _publicKey(String key) {
    final valid = key == 'planner.v1/meta/active' ||
        RegExp(
          r'^planner\.v1/(profile|snapshot)/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
        ).hasMatch(key);

    if (!valid) {
      throw const FormatException(
        'Invalid public storage key.',
      );
    }

    return key;
  }

  String _secretKey(String key) {
    if (!RegExp(
      r'^planner\.v1/credential/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
    ).hasMatch(key)) {
      throw const FormatException(
        'Invalid credential storage key.',
      );
    }

    return key;
  }

  void _checkSize(String value, int limit) {
    if (utf8.encode(value).length > limit) {
      throw const PlannerStorageFailure(
        'Storage value exceeds the size limit.',
      );
    }
  }

  Future<void> _openNative() async {
    if (_opened) return;

    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      throw const PlannerStorageFailure(
        'This storage engine is for installed Android apps only.',
      );
    }

    final reply = _map(
      await _call('storage.open', {
        'protocol': protocolVersion,
      }),
    );

    if (reply['protocol'] is! int ||
        reply['protocol'] != protocolVersion ||
        reply['storage'] != 'sqlite' ||
        reply['atomicCas'] != true ||
        reply['secureSecrets'] is! bool) {
      throw const PlannerStorageFailure(
        'Android storage capabilities do not match the required protocol.',
      );
    }

    _secureSecrets = reply['secureSecrets'] as bool;
    _opened = true;
  }

  @override
  Future<void> open() => _serial(_openNative);

  @override
  Future<PlannerStoredValue?> read(String key) =>
      _serial(() async {
        _publicKey(key);

        await _openNative();

        final raw = await _call(
          'storage.read',
          {'key': key},
        );

        if (raw == null) return null;

        final reply = _map(raw);
        final revision = reply['revision'];
        final value = reply['value'];

        if (revision is! int ||
            revision < 1 ||
            revision > plannerMaxSafeInteger ||
            value is! String) {
          throw const PlannerStorageFailure(
            'Invalid stored row response.',
          );
        }

        _checkSize(value, plannerMaxSnapshotBytes);

        return PlannerStoredValue(
          revision: revision,
          value: value,
        );
      });

  @override
  Future<List<String>> listKeys(String prefix) =>
      _serial(() async {
        if (prefix != 'planner.v1/profile/' &&
            prefix != 'planner.v1/snapshot/') {
          throw const FormatException(
            'Invalid storage listing prefix.',
          );
        }

        await _openNative();

        final raw = await _call(
          'storage.listKeys',
          {'prefix': prefix},
        );

        if (raw is! List ||
            raw.any((key) => key is! String)) {
          throw const PlannerStorageFailure(
            'Invalid native key listing.',
          );
        }

        final keys = <String>[];

        for (final key in raw.cast<String>()) {
          if (!key.startsWith(prefix)) {
            throw const PlannerStorageFailure(
              'Native key listing escaped its prefix.',
            );
          }

          keys.add(_publicKey(key));
        }

        if (keys.toSet().length != keys.length) {
          throw const PlannerStorageFailure(
            'Duplicate native storage key.',
          );
        }

        keys.sort();

        return List<String>.unmodifiable(keys);
      });

  @override
  Future<bool> compareAndSwap({
    required String key,
    required int? expectedRevision,
    required String? value,
  }) =>
      _serial(() async {
        _publicKey(key);

        if (expectedRevision != null &&
            (expectedRevision < 1 ||
                expectedRevision >= plannerMaxSafeInteger)) {
          throw const FormatException(
            'Invalid expected storage revision.',
          );
        }

        if (value != null) {
          _checkSize(value, plannerMaxSnapshotBytes);
        }

        await _openNative();

        final raw = await _call(
          'storage.cas',
          {
            'key': key,
            'expectedRevision': expectedRevision,
            'value': value,
          },
        );

        if (raw is! bool) {
          throw const PlannerStorageFailure(
            'Invalid native CAS response.',
          );
        }

        return raw;
      });

  @override
  Future<String?> readSecret(String key) =>
      _serial(() async {
        _secretKey(key);

        await _openNative();

        if (!_secureSecrets) {
          throw const PlannerStorageFailure(
            'Secure credential vault is unavailable.',
          );
        }

        final raw = await _call(
          'storage.readSecret',
          {'key': key},
        );

        if (raw == null) return null;

        if (raw is! String) {
          throw const PlannerStorageFailure(
            'Invalid native credential response.',
          );
        }

        _checkSize(raw, 32768);

        return raw;
      });

  @override
  Future<void> writeSecret(
    String key,
    String? value,
  ) =>
      _serial(() async {
        _secretKey(key);

        if (value != null) {
          _checkSize(value, 32768);
        }

        await _openNative();

        if (!_secureSecrets) {
          throw const PlannerStorageFailure(
            'Secure credential vault is unavailable.',
          );
        }

        final raw = await _call(
          'storage.writeSecret',
          {
            'key': key,
            'value': value,
          },
        );

        if (raw != true) {
          throw const PlannerStorageFailure(
            'Secure credential write was not acknowledged.',
          );
        }
      });

  @override
  Future<void> close() => _serial(() async {
        if (!_opened) return;

        final raw = await _call('storage.close');

        if (raw != true) {
          throw const PlannerStorageFailure(
            'Native storage close was not acknowledged.',
          );
        }

        _opened = false;
        _secureSecrets = false;
      });
}