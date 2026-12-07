import 'dart:convert';
import 'dart:math' as math;

// Shared contracts for local persistence and revision-based synchronization.
// No network, storage, permission, bank operation or purchase check runs here.
const int plannerSchemaVersion = 1;
const int plannerMaxSafeInteger = 9007199254740991;
const int plannerMaxRecordBytes = 4 * 1024 * 1024;
const int plannerMaxBatchBytes = 8 * 1024 * 1024;
const int plannerMaxBatchWrites = 100;

String plannerNewId() {
  final random = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _text(Object? value, String name, {int max = 512, bool empty = false}) {
  if (value is! String ||
      (!empty && value.isEmpty) ||
      value.length > max ||
      value.contains('\u0000')) {
    throw FormatException('Invalid $name.');
  }
  return value;
}

int _integer(Object? value, String name, {int min = 0}) {
  if (value is! int || value < min || value > plannerMaxSafeInteger) {
    throw FormatException('Invalid $name.');
  }
  return value;
}

bool _boolean(Object? value, String name) {
  if (value is! bool) throw FormatException('Invalid $name.');
  return value;
}

Map<String, Object?> _object(Object? value, String name) {
  if (value is! Map || value.keys.any((k) => k is! String)) {
    throw FormatException('Invalid $name.');
  }
  return Map<String, Object?>.from(value);
}

List<Object?> _list(Object? value, String name) {
  if (value is! List) throw FormatException('Invalid $name.');
  return List<Object?>.from(value);
}

DateTime _utc(Object? value, String name) {
  final text = _text(value, name, max: 40);
  final result = DateTime.tryParse(text);
  if (!text.contains('T') ||
      !text.endsWith('Z') ||
      result == null ||
      !result.isUtc) {
    throw FormatException('Invalid UTC $name.');
  }
  return result;
}

Object? _jsonValue(Object? value, [int depth = 0]) {
  if (depth > 64) {
    throw const FormatException('JSON nesting is too deep.');
  }
  if (value == null || value is bool || value is String) return value;
  if (value is int) {
    if (value.abs() > plannerMaxSafeInteger) {
      throw const FormatException('Unsafe JSON integer.');
    }
    return value;
  }
  if (value is double && value.isFinite) return value;
  if (value is List) {
    return List<Object?>.unmodifiable(
      value.map((v) => _jsonValue(v, depth + 1)),
    );
  }
  if (value is Map && value.keys.every((k) => k is String)) {
    final keys = value.keys.cast<String>().toList()..sort();
    return Map<String, Object?>.unmodifiable({
      for (final key in keys) key: _jsonValue(value[key], depth + 1),
    });
  }
  throw const FormatException('Only finite JSON values can be stored.');
}

Map<String, Object?> plannerJsonObject(Map<String, Object?> value) =>
    _jsonValue(value) as Map<String, Object?>;

String plannerCanonicalJson(Object? value) => jsonEncode(_jsonValue(value));

String _username(Object? value) {
  final text = _text(value, 'username', max: 100);
  if (!RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(text)) {
    throw const FormatException('An English username is required.');
  }
  return text.toLowerCase();
}

String _identifier(Object? value, String name) {
  final text = _text(value, name, max: 160);
  if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$').hasMatch(text)) {
    throw FormatException('Invalid $name.');
  }
  return text;
}

/// A record identity is stable across devices. Deletion is a tombstone, not a
/// new identity. Namespace ownership is provided by the authenticated account,
/// never by a user ID supplied in the record payload.
class PlannerRecordKey {
  final String collection;
  final String id;

  PlannerRecordKey(String collection, String id)
      : collection = _identifier(collection, 'collection'),
        id = _identifier(id, 'record id');

  factory PlannerRecordKey.fromJson(Object? value) {
    final map = _object(value, 'record key');
    return PlannerRecordKey(
      _text(map['collection'], 'collection'),
      _text(map['id'], 'record id'),
    );
  }

  Map<String, Object?> toJson() => {
        'collection': collection,
        'id': id,
      };

  @override
  bool operator ==(Object other) =>
      other is PlannerRecordKey &&
      collection == other.collection &&
      id == other.id;

  @override
  int get hashCode => Object.hash(collection, id);

  @override
  String toString() => '$collection/$id';
}

/// Server revision zero means the record has never been accepted by the server.
/// Client time is descriptive only; it must NOT decide conflict winners.
class PlannerRecord {
  final PlannerRecordKey key;
  final int serverRevision;
  final int localRevision;
  final DateTime updatedAtUtc;
  final bool deleted;
  final Map<String, Object?> data;

  PlannerRecord({
    required this.key,
    required int serverRevision,
    required int localRevision,
    required DateTime updatedAtUtc,
    required this.deleted,
    required Map<String, Object?> data,
  })  : serverRevision = _integer(serverRevision, 'server revision'),
        localRevision = _integer(localRevision, 'local revision'),
        updatedAtUtc = updatedAtUtc.toUtc(),
        data = plannerJsonObject(data) {
    if (deleted && data.isNotEmpty) {
      throw const FormatException('Tombstone payload must be empty.');
    }
    if (utf8.encode(plannerCanonicalJson(toJson())).length >
        plannerMaxRecordBytes) {
      throw const FormatException('Record is too large.');
    }
  }

  factory PlannerRecord.fromJson(Object? value) {
    final map = _object(value, 'record');
    return PlannerRecord(
      key: PlannerRecordKey.fromJson(map['key']),
      serverRevision: _integer(map['serverRevision'], 'server revision'),
      localRevision: _integer(map['localRevision'], 'local revision'),
      updatedAtUtc: _utc(map['updatedAtUtc'], 'updatedAtUtc'),
      deleted: _boolean(map['deleted'], 'deleted'),
      data: _object(map['data'], 'record data'),
    );
  }

  Map<String, Object?> toJson() => {
        'key': key.toJson(),
        'serverRevision': serverRevision,
        'localRevision': localRevision,
        'updatedAtUtc': updatedAtUtc.toIso8601String(),
        'deleted': deleted,
        'data': data,
      };
}

/// One mutation can contain related account/goal/transaction/asset changes.
/// It must be persisted and acknowledged atomically, never partly applied.
class PlannerWrite {
  final PlannerRecordKey key;
  final int expectedServerRevision;
  final int localRevision;
  final bool deleted;
  final Map<String, Object?> data;

  PlannerWrite({
    required this.key,
    required int expectedServerRevision,
    required int localRevision,
    required this.deleted,
    required Map<String, Object?> data,
  })  : expectedServerRevision =
            _integer(expectedServerRevision, 'expected server revision'),
        localRevision = _integer(
          localRevision,
          'write local revision',
          min: 1,
        ),
        data = plannerJsonObject(data) {
    if (deleted && data.isNotEmpty) {
      throw const FormatException('Tombstone payload must be empty.');
    }
    if (utf8.encode(plannerCanonicalJson(toJson())).length >
        plannerMaxRecordBytes) {
      throw const FormatException('Write is too large.');
    }
  }

  factory PlannerWrite.fromJson(Object? value) {
    final map = _object(value, 'write');
    return PlannerWrite(
      key: PlannerRecordKey.fromJson(map['key']),
      expectedServerRevision: _integer(
        map['expectedServerRevision'],
        'expected server revision',
      ),
      localRevision: _integer(
        map['localRevision'],
        'write local revision',
        min: 1,
      ),
      deleted: _boolean(map['deleted'], 'deleted'),
      data: _object(map['data'], 'write data'),
    );
  }

  Map<String, Object?> toJson() => {
        'key': key.toJson(),
        'expectedServerRevision': expectedServerRevision,
        'localRevision': localRevision,
        'deleted': deleted,
        'data': data,
      };
}

class PlannerMutation {
  final String id;
  final String deviceId;
  final DateTime createdAtUtc;
  final List<PlannerWrite> writes;

  // Once a request was attempted, its canonical body/id must not be rewritten:
  // a timeout is not evidence that the server failed to commit the mutation.
  final bool attempted;
  final bool blocked;

  PlannerMutation({
    required String id,
    required String deviceId,
    required DateTime createdAtUtc,
    required List<PlannerWrite> writes,
    this.attempted = false,
    this.blocked = false,
  })  : id = _identifier(id, 'mutation id'),
        deviceId = _identifier(deviceId, 'device id'),
        createdAtUtc = createdAtUtc.toUtc(),
        writes = List<PlannerWrite>.unmodifiable(writes) {
    if (writes.isEmpty ||
        writes.length > plannerMaxBatchWrites ||
        writes.map((w) => w.key).toSet().length != writes.length) {
      throw const FormatException(
        'A mutation needs one to 100 distinct writes.',
      );
    }
    if (utf8.encode(canonicalRequest).length > plannerMaxBatchBytes) {
      throw const FormatException('Mutation is too large.');
    }
  }

  factory PlannerMutation.fromJson(Object? value) {
    final map = _object(value, 'mutation');
    if (_integer(map['schema'], 'mutation schema', min: 1) !=
        plannerSchemaVersion) {
      throw const FormatException('Unsupported mutation schema.');
    }
    return PlannerMutation(
      id: _text(map['id'], 'mutation id'),
      deviceId: _text(map['deviceId'], 'device id'),
      createdAtUtc: _utc(map['createdAtUtc'], 'createdAtUtc'),
      writes: _list(map['writes'], 'writes')
          .map(PlannerWrite.fromJson)
          .toList(),
      attempted: _boolean(map['attempted'], 'attempted'),
      blocked: _boolean(map['blocked'], 'blocked'),
    );
  }

  Map<String, Object?> requestJson() => {
        'schema': plannerSchemaVersion,
        'id': id,
        'deviceId': deviceId,
        'createdAtUtc': createdAtUtc.toIso8601String(),
        'writes': writes.map((w) => w.toJson()).toList(),
      };

  String get canonicalRequest => plannerCanonicalJson(requestJson());

  Map<String, Object?> toJson() => {
        ...requestJson(),
        'attempted': attempted,
        'blocked': blocked,
      };
}

/// A cached, previously verified account enables offline access to its own
/// local data. It is not a substitute for server authorization. No password,
/// access token or purchase expiry belongs in this public profile envelope.
class PlannerAccount {
  final String localId;
  final int serverUserId;
  final Uri server;
  final String username;
  final String displayName;
  final String birthday;
  final DateTime verifiedAtUtc;
  final Map<String, Object?> preferences;

  PlannerAccount({
    required String localId,
    required int serverUserId,
    required Uri server,
    required String username,
    required String displayName,
    String birthday = '',
    required DateTime verifiedAtUtc,
    Map<String, Object?> preferences = const {},
    bool allowInsecureDevelopment = false,
  })  : localId = _identifier(localId, 'local account id'),
        serverUserId = _integer(serverUserId, 'server user id', min: 1),
        server = _server(server, allowInsecureDevelopment),
        username = _username(username),
        displayName = _text(displayName, 'display name', max: 200),
        birthday = _text(birthday, 'birthday', max: 40, empty: true),
        verifiedAtUtc = verifiedAtUtc.toUtc(),
        preferences = plannerJsonObject(preferences);

  static Uri _server(Uri value, bool development) {
    if (!value.hasAuthority ||
        value.host.isEmpty ||
        value.userInfo.isNotEmpty ||
        value.hasQuery ||
        value.hasFragment ||
        (value.scheme != 'https' &&
            !(development && value.scheme == 'http'))) {
      throw const FormatException(
        'An HTTPS server address without embedded credentials is required.',
      );
    }
    return value.replace(
      path: value.path.replaceFirst(RegExp(r'/+$'), ''),
    );
  }

  factory PlannerAccount.fromJson(
    Object? value, {
    bool allowInsecureDevelopment = false,
  }) {
    final map = _object(value, 'account');
    return PlannerAccount(
      localId: _text(map['localId'], 'local account id'),
      serverUserId: _integer(
        map['serverUserId'],
        'server user id',
        min: 1,
      ),
      server: Uri.parse(
        _text(map['server'], 'server address', max: 2048),
      ),
      username: _text(map['username'], 'username', max: 100),
      displayName: _text(map['displayName'], 'display name', max: 200),
      birthday: _text(map['birthday'], 'birthday', max: 40, empty: true),
      verifiedAtUtc: _utc(map['verifiedAtUtc'], 'verifiedAtUtc'),
      preferences: _object(map['preferences'], 'account preferences'),
      allowInsecureDevelopment: allowInsecureDevelopment,
    );
  }

  Map<String, Object?> toJson() => {
        'localId': localId,
        'serverUserId': serverUserId,
        'server': server.toString(),
        'username': username,
        'displayName': displayName,
        'birthday': birthday,
        'verifiedAtUtc': verifiedAtUtc.toIso8601String(),
        'preferences': preferences,
      };
}

/// Store through the platform credential vault, never inside PlannerSnapshot.
/// Token expiry controls online requests only, not offline ownership/access.
class PlannerSession {
  final String accessToken;
  final DateTime expiresAtUtc;

  PlannerSession({
    required String accessToken,
    required DateTime expiresAtUtc,
  })  : accessToken = _text(accessToken, 'access token', max: 8192),
        expiresAtUtc = expiresAtUtc.toUtc();

  bool get needsOnlineLogin =>
      !DateTime.now().toUtc().isBefore(expiresAtUtc);

  factory PlannerSession.fromSecureJson(Object? value) {
    final map = _object(value, 'secure session');
    return PlannerSession(
      accessToken: _text(map['accessToken'], 'access token', max: 8192),
      expiresAtUtc: _utc(map['expiresAtUtc'], 'expiresAtUtc'),
    );
  }

  Map<String, Object?> toSecureJson() => {
        'accessToken': accessToken,
        'expiresAtUtc': expiresAtUtc.toIso8601String(),
      };

  @override
  String toString() => 'PlannerSession(<redacted>)';
}

class PlannerConflict {
  final PlannerRecordKey key;
  final PlannerRecord? remote;

  // Null remote means the server confirms the key does not exist, not a
  // network failure. Tombstones are represented by a non-null deleted record.
  PlannerConflict({required this.key, required this.remote}) {
    if (remote != null && remote!.key != key) {
      throw const FormatException('Conflict identity mismatch.');
    }
  }

  factory PlannerConflict.fromJson(Object? value) {
    final map = _object(value, 'conflict');
    return PlannerConflict(
      key: PlannerRecordKey.fromJson(map['key']),
      remote: map['remote'] == null
          ? null
          : PlannerRecord.fromJson(map['remote']),
    );
  }

  Map<String, Object?> toJson() => {
        'key': key.toJson(),
        'remote': remote?.toJson(),
      };
}

/// One local CAS envelope: update records, outbox and cursor in one transaction.
/// A write failure must leave the previous envelope intact. The storage adapter
/// must compare version before replacing it, not merely trust Dart's copy.
class PlannerSnapshot {
  final String accountId;
  final int version;
  final String cursor;
  final List<PlannerRecord> records;
  final List<PlannerMutation> outbox;
  final List<PlannerConflict> conflicts;

  PlannerSnapshot({
    required String accountId,
    required int version,
    this.cursor = '',
    List<PlannerRecord> records = const [],
    List<PlannerMutation> outbox = const [],
    List<PlannerConflict> conflicts = const [],
  })  : accountId = _identifier(accountId, 'snapshot account id'),
        version = _integer(version, 'snapshot version'),
        records = List<PlannerRecord>.unmodifiable(records),
        outbox = List<PlannerMutation>.unmodifiable(outbox),
        conflicts = List<PlannerConflict>.unmodifiable(conflicts) {
    _text(cursor, 'sync cursor', max: 2048, empty: true);
    if (records.map((r) => r.key).toSet().length != records.length) {
      throw const FormatException('Duplicate record identity.');
    }
    if (outbox.map((m) => m.id).toSet().length != outbox.length) {
      throw const FormatException('Duplicate mutation identity.');
    }
    if (conflicts.map((c) => c.key).toSet().length != conflicts.length) {
      throw const FormatException('Duplicate conflict identity.');
    }
  }

  factory PlannerSnapshot.empty(String accountId) =>
      PlannerSnapshot(accountId: accountId, version: 0);

  factory PlannerSnapshot.fromJson(Object? value) {
    final map = _object(value, 'snapshot');
    if (_integer(map['schema'], 'snapshot schema', min: 1) !=
        plannerSchemaVersion) {
      throw const FormatException(
        'Unsupported snapshot schema; do not overwrite the stored data.',
      );
    }
    return PlannerSnapshot(
      accountId: _text(map['accountId'], 'account id'),
      version: _integer(map['version'], 'snapshot version'),
      cursor: _text(map['cursor'], 'sync cursor', max: 2048, empty: true),
      records: _list(map['records'], 'records')
          .map(PlannerRecord.fromJson)
          .toList(),
      outbox: _list(map['outbox'], 'outbox')
          .map(PlannerMutation.fromJson)
          .toList(),
      conflicts: _list(map['conflicts'], 'conflicts')
          .map(PlannerConflict.fromJson)
          .toList(),
    );
  }

  Map<String, Object?> toJson() => {
        'schema': plannerSchemaVersion,
        'accountId': accountId,
        'version': version,
        'cursor': cursor,
        'records': records.map((r) => r.toJson()).toList(),
        'outbox': outbox.map((m) => m.toJson()).toList(),
        'conflicts': conflicts.map((c) => c.toJson()).toList(),
      };
}