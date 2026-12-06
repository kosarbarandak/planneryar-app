import 'dart:async';
import 'dart:convert';

import 'planner_models.dart';

const int plannerMaxSnapshotBytes = 64 * 1024 * 1024;

class PlannerStoredValue {
  final int revision;
  final String value;

  PlannerStoredValue({
    required this.revision,
    required this.value,
  }) {
    if (revision < 1 || revision > plannerMaxSafeInteger) {
      throw const FormatException('Invalid stored revision.');
    }
  }
}

// Each platform adapter must implement real durable storage. There is no
// silent memory fallback. compareAndSwap must be one native transaction.
abstract interface class PlannerStorageEngine {
  bool get supportsSecureSecrets;

  Future<void> open();

  Future<PlannerStoredValue?> read(String key);

  Future<List<String>> listKeys(String prefix);

  // Null expectedRevision means create-only. Insert starts at revision 1;
  // update increases the revision by one; null value deletes the storage key.
  // A mismatch returns false without changing anything.
  Future<bool> compareAndSwap({
    required String key,
    required int? expectedRevision,
    required String? value,
  });

  Future<String?> readSecret(String key);

  Future<void> writeSecret(String key, String? value);

  Future<void> close();
}

class PlannerStoredAccount {
  final PlannerAccount account;
  final int storageRevision;

  const PlannerStoredAccount(this.account, this.storageRevision);
}

enum PlannerCredentialPersistence {
  secureVault,
  memoryOnly,
}

class PlannerStorageFailure implements Exception {
  final String message;

  const PlannerStorageFailure(this.message);

  @override
  String toString() => 'PlannerStorageFailure: $message';
}

class PlannerConcurrentWrite extends PlannerStorageFailure {
  const PlannerConcurrentWrite()
      : super('Stored data changed. Reload it before trying again.');
}

class PlannerStorage {
  final PlannerStorageEngine engine;
  final bool allowInsecureDevelopment;

  final Map<String, PlannerSession> _temporarySessions = {};

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;

  bool _opened = false;
  bool _closing = false;

  PlannerStorage({
    required this.engine,
    this.allowInsecureDevelopment = false,
  });

  static const String _base = 'planner.v1/';
  static const String _profiles = '${_base}profile/';
  static const String _snapshots = '${_base}snapshot/';
  static const String _credentials = '${_base}credential/';
  static const String _active = '${_base}meta/active';

  String _id(String value) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$').hasMatch(value)) {
      throw const FormatException('Invalid local account identifier.');
    }
    return value;
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    if (_closing) {
      return Future<T>.error(
        const PlannerStorageFailure('Storage is closed.'),
      );
    }

    final result = _tail.then<T>((_) async {
      if (!_opened) {
        await engine.open();
        _opened = true;
      }
      return await operation();
    });

    // One failed operation must not poison all later operations.
    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Map<String, Object?> _decode(String text) {
    if (utf8.encode(text).length > plannerMaxSnapshotBytes) {
      throw const PlannerStorageFailure(
        'Stored data exceeds the size limit.',
      );
    }

    final Object? raw;

    try {
      raw = jsonDecode(text);
    } on FormatException {
      throw const PlannerStorageFailure(
        'Stored data is unreadable. It has not been deleted or overwritten.',
      );
    }

    if (raw is! Map || raw.keys.any((key) => key is! String)) {
      throw const PlannerStorageFailure('Invalid stored object.');
    }

    return Map<String, Object?>.from(raw);
  }

  String _encode(Object? data) {
    final text = plannerCanonicalJson(data);

    if (utf8.encode(text).length > plannerMaxSnapshotBytes) {
      throw const PlannerStorageFailure(
        'Data exceeds the storage size limit.',
      );
    }

    return text;
  }

  void _schema(Map<String, Object?> data) {
    final schema = data['schema'];

    if (schema is! int || schema != plannerSchemaVersion) {
      throw const PlannerStorageFailure(
        'Unsupported storage schema. Existing data must be preserved.',
      );
    }
  }

  Future<PlannerStoredAccount?> _readAccount(String accountId) async {
    final row = await engine.read('$_profiles${_id(accountId)}');

    if (row == null) return null;

    final map = _decode(row.value);
    _schema(map);

    final account = PlannerAccount.fromJson(
      map['account'],
      allowInsecureDevelopment: allowInsecureDevelopment,
    );

    if (account.localId != accountId) {
      throw const PlannerStorageFailure(
        'Stored account identity mismatch.',
      );
    }

    return PlannerStoredAccount(account, row.revision);
  }

  Future<void> _requireAccount(String accountId) async {
    if (await _readAccount(accountId) == null) {
      throw const PlannerStorageFailure(
        'A verified account is required.',
      );
    }
  }

  Future<void> initialize() => _serial(() async {});

  Future<PlannerStoredAccount?> readAccount(String accountId) =>
      _serial(() => _readAccount(accountId));

  Future<List<PlannerStoredAccount>> listAccounts() =>
      _serial(() async {
        final keys = await engine.listKeys(_profiles);
        final result = <PlannerStoredAccount>[];

        for (final key in keys.toSet().toList()..sort()) {
          if (!key.startsWith(_profiles)) {
            throw const PlannerStorageFailure(
              'Invalid profile listing.',
            );
          }

          final account = await _readAccount(
            key.substring(_profiles.length),
          );

          if (account != null) result.add(account);
        }

        return List<PlannerStoredAccount>.unmodifiable(result);
      });

  // Null expectedStorageRevision means create-only, not overwrite-anything.
  Future<void> saveAccount(
    PlannerAccount account, {
    int? expectedStorageRevision,
  }) =>
      _serial(() async {
        if (expectedStorageRevision != null &&
            (expectedStorageRevision < 1 ||
                expectedStorageRevision >= plannerMaxSafeInteger)) {
          throw const FormatException(
            'Invalid expected profile revision.',
          );
        }

        final existing = await _readAccount(account.localId);

        if (existing?.storageRevision != expectedStorageRevision) {
          throw const PlannerConcurrentWrite();
        }

        if (existing != null &&
            (existing.account.serverUserId != account.serverUserId ||
                existing.account.server != account.server)) {
          throw const PlannerStorageFailure(
            'Do not reuse a local identity for a different server/account.',
          );
        }

        // Validate with this storage instance's development/HTTPS policy.
        PlannerAccount.fromJson(
          account.toJson(),
          allowInsecureDevelopment: allowInsecureDevelopment,
        );

        final ok = await engine.compareAndSwap(
          key: '$_profiles${account.localId}',
          expectedRevision: expectedStorageRevision,
          value: _encode({
            'schema': plannerSchemaVersion,
            'account': account.toJson(),
          }),
        );

        if (!ok) throw const PlannerConcurrentWrite();
      });

  Future<String?> currentAccountId() => _serial(() async {
        final row = await engine.read(_active);

        if (row == null) return null;

        final map = _decode(row.value);
        _schema(map);

        final id = map['accountId'];

        if (id is! String) {
          throw const PlannerStorageFailure(
            'Invalid active account.',
          );
        }

        await _requireAccount(_id(id));

        return id;
      });

  Future<void> selectAccount(String accountId) =>
      _serial(() async {
        await _requireAccount(_id(accountId));

        final row = await engine.read(_active);

        final ok = await engine.compareAndSwap(
          key: _active,
          expectedRevision: row?.revision,
          value: _encode({
            'schema': plannerSchemaVersion,
            'accountId': accountId,
          }),
        );

        if (!ok) throw const PlannerConcurrentWrite();
      });

  Future<PlannerSnapshot> _readSnapshot(String accountId) async {
    await _requireAccount(_id(accountId));

    final row = await engine.read('$_snapshots$accountId');

    if (row == null) return PlannerSnapshot.empty(accountId);

    final snapshot = PlannerSnapshot.fromJson(
      _decode(row.value),
    );

    if (snapshot.accountId != accountId ||
        snapshot.version != row.revision) {
      throw const PlannerStorageFailure(
        'Stored snapshot identity/version mismatch.',
      );
    }

    return snapshot;
  }

  Future<PlannerSnapshot> readSnapshot(String accountId) =>
      _serial(() => _readSnapshot(accountId));

  Future<void> saveSnapshot(
    PlannerSnapshot next, {
    required int expectedVersion,
  }) =>
      _serial(() async {
        if (expectedVersion < 0 ||
            expectedVersion >= plannerMaxSafeInteger ||
            next.version != expectedVersion + 1) {
          throw const FormatException(
            'Snapshot version must increase by one.',
          );
        }

        final previous = await _readSnapshot(next.accountId);

        if (previous.version != expectedVersion) {
          throw const PlannerConcurrentWrite();
        }

        final nextRecords = {
          for (final record in next.records) record.key: record,
        };

        for (final old in previous.records) {
          final record = nextRecords[old.key];

          if (record == null) {
            throw const PlannerStorageFailure(
              'Use a tombstone to delete a record; do not remove its identity.',
            );
          }

          if (record.localRevision < old.localRevision ||
              record.serverRevision < old.serverRevision) {
            throw const PlannerStorageFailure(
              'Record revision cannot go backwards.',
            );
          }

          final contentChanged =
              record.deleted != old.deleted ||
              plannerCanonicalJson(record.data) !=
                  plannerCanonicalJson(old.data);

          if (contentChanged &&
              record.localRevision <= old.localRevision) {
            throw const PlannerStorageFailure(
              'Changed record content requires a newer local revision.',
            );
          }
        }

        final nextMutations = {
          for (final mutation in next.outbox) mutation.id: mutation,
        };

        for (final old in previous.outbox.where(
          (mutation) => mutation.attempted,
        )) {
          final mutation = nextMutations[old.id];

          if (mutation != null &&
              (!mutation.attempted ||
                  mutation.canonicalRequest != old.canonicalRequest)) {
            throw const PlannerStorageFailure(
              'An attempted mutation cannot be rewritten under the same ID.',
            );
          }
        }

        for (final mutation in next.outbox) {
          for (final write in mutation.writes) {
            final record = nextRecords[write.key];

            if (record == null ||
                write.localRevision > record.localRevision) {
              throw const PlannerStorageFailure(
                'Outbox references an unstored record.',
              );
            }
          }
        }

        final ok = await engine.compareAndSwap(
          key: '$_snapshots${next.accountId}',
          expectedRevision:
              expectedVersion == 0 ? null : expectedVersion,
          value: _encode(next.toJson()),
        );

        if (!ok) throw const PlannerConcurrentWrite();
      });

  Future<PlannerCredentialPersistence> saveSession(
    String accountId,
    PlannerSession session,
  ) =>
      _serial(() async {
        await _requireAccount(_id(accountId));

        if (RegExp(r'[\x00-\x20\x7f]').hasMatch(session.accessToken)) {
          throw const FormatException('Invalid access token.');
        }

        if (!engine.supportsSecureSecrets) {
          _temporarySessions[accountId] = session;
          return PlannerCredentialPersistence.memoryOnly;
        }

        final profile = (await _readAccount(accountId))!.account;

        await engine.writeSecret(
          '$_credentials$accountId',
          _encode({
            'schema': plannerSchemaVersion,
            'accountId': accountId,
            'server': profile.server.toString(),
            'serverUserId': profile.serverUserId,
            'session': session.toSecureJson(),
          }),
        );

        _temporarySessions.remove(accountId);

        return PlannerCredentialPersistence.secureVault;
      });

  Future<PlannerSession?> readSession(String accountId) =>
      _serial(() async {
        await _requireAccount(_id(accountId));

        if (!engine.supportsSecureSecrets) {
          return _temporarySessions[accountId];
        }

        final text = await engine.readSecret(
          '$_credentials$accountId',
        );

        if (text == null) return null;

        final map = _decode(text);
        _schema(map);

        final profile = (await _readAccount(accountId))!.account;

        if (map['accountId'] != accountId ||
            map['server'] != profile.server.toString() ||
            map['serverUserId'] != profile.serverUserId) {
          throw const PlannerStorageFailure(
            'Credential account identity mismatch.',
          );
        }

        final session = PlannerSession.fromSecureJson(map['session']);

        if (RegExp(r'[\x00-\x20\x7f]').hasMatch(session.accessToken)) {
          throw const PlannerStorageFailure(
            'Stored access token is invalid.',
          );
        }

        return session;
      });

  // Logging out removes credentials and the active-account pointer only.
  // Financial records, notes and other local data must not be erased.
  Future<void> signOut(String accountId) => _serial(() async {
        _id(accountId);
        _temporarySessions.remove(accountId);

        if (engine.supportsSecureSecrets) {
          await engine.writeSecret(
            '$_credentials$accountId',
            null,
          );
        }

        final row = await engine.read(_active);

        if (row == null) return;

        final map = _decode(row.value);
        _schema(map);

        if (map['accountId'] != accountId) return;

        final ok = await engine.compareAndSwap(
          key: _active,
          expectedRevision: row.revision,
          value: null,
        );

        if (!ok) throw const PlannerConcurrentWrite();
      });

  Future<void> close() {
    if (_closeFuture != null) return _closeFuture!;

    _closing = true;

    _closeFuture = _tail.then<void>((_) async {
      _temporarySessions.clear();

      if (_opened) await engine.close();

      _opened = false;
    });

    return _closeFuture!;
  }
}