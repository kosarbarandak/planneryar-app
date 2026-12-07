import 'dart:collection';
import 'dart:convert';

import 'planner_api_client.dart';
import 'planner_http.dart';

import 'planner_models.dart'
    show
        plannerMaxSafeInteger,
        plannerMaxRecordBytes,
        plannerMaxBatchBytes,
        plannerMaxBatchWrites;

enum PlannerSyncFailureKind {
  authenticationRequired,
  accountUnavailable,
  rateLimited,
  serverUnavailable,
  storageFull,
  mutationIdReused,
  cursorAhead,
  invalidResponse,
}

class PlannerSyncFailure implements Exception {
  final PlannerSyncFailureKind kind;

  const PlannerSyncFailure(this.kind);

  @override
  String toString() => 'PlannerSyncFailure(${kind.name})';
}

String _key(String value) {
  if (RegExp(
        r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
      ).stringMatch(value) !=
      value) {
    throw const FormatException(
      'Invalid sync identifier.',
    );
  }

  return value;
}

Object? _freeze(Object? value, [int depth = 0]) {
  if (depth > 50) {
    throw const FormatException(
      'Sync JSON is too deep.',
    );
  }

  if (value == null || value is String || value is bool) {
    return value;
  }

  if (value is num) {
    if (!value.isFinite ||
        value.abs() > plannerMaxSafeInteger) {
      throw const FormatException(
        'Unsafe sync number.',
      );
    }

    return value == value.truncate()
        ? value.toInt()
        : value;
  }

  if (value is List) {
    return List<Object?>.unmodifiable(
      value.map(
        (item) => _freeze(item, depth + 1),
      ),
    );
  }

  if (value is Map) {
    final result = SplayTreeMap<String, Object?>();

    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw const FormatException(
          'Invalid JSON key.',
        );
      }

      result[entry.key as String] = _freeze(
        entry.value,
        depth + 1,
      );
    }

    return Map<String, Object?>.unmodifiable(result);
  }

  throw const FormatException(
    'Invalid sync JSON value.',
  );
}

int _revision(Object? value, {int minimum = 0}) {
  if (value is! int ||
      value < minimum ||
      value > plannerMaxSafeInteger) {
    throw const FormatException(
      'Invalid sync revision.',
    );
  }

  return value;
}

Map<String, Object?> _map(Object? value) {
  if (value is! Map ||
      value.keys.any((key) => key is! String)) {
    throw const FormatException(
      'Invalid sync object.',
    );
  }

  return Map<String, Object?>.from(value);
}

String _readKey(Object? value) {
  if (value is! String) {
    throw const FormatException(
      'Invalid sync key.',
    );
  }

  return _key(value);
}

String _identity(String collection, String id) {
  return '$collection/$id';
}

class PlannerSyncWrite {
  final String collection;
  final String id;
  final int expectedServerRevision;
  final bool deleted;
  final Map<String, Object?> data;

  PlannerSyncWrite({
    required String collection,
    required String id,
    required int expectedServerRevision,
    required this.deleted,
    required Map<String, Object?> data,
  }) : collection = _key(collection),
       id = _key(id),
       expectedServerRevision = _revision(
         expectedServerRevision,
       ),
       data = _freeze(data) as Map<String, Object?> {
    if (deleted && this.data.isNotEmpty) {
      throw const FormatException(
        'A sync tombstone must be empty.',
      );
    }

    if (utf8.encode(jsonEncode(this.data)).length >
        plannerMaxRecordBytes) {
      throw const FormatException(
        'Sync record is too large.',
      );
    }
  }

  Map<String, Object?> toJson() {
    return Map<String, Object?>.unmodifiable({
      'collection': collection,
      'id': id,
      'expected_revision': expectedServerRevision,
      'deleted': deleted,
      'data': data,
    });
  }
}

class PlannerSyncMutation {
  final String id;
  final List<PlannerSyncWrite> writes;

  late final Map<String, Object?> _payload;
  late final String canonicalRequest;

  PlannerSyncMutation({
    required String id,
    required List<PlannerSyncWrite> writes,
  }) : id = _key(id),
       writes = List<PlannerSyncWrite>.unmodifiable(writes) {
    if (this.writes.isEmpty ||
        this.writes.length > plannerMaxBatchWrites) {
      throw const FormatException(
        'Invalid sync write count.',
      );
    }

    final seen = <String>{};

    for (final write in this.writes) {
      if (!seen.add(
        _identity(write.collection, write.id),
      )) {
        throw const FormatException(
          'Duplicate sync record.',
        );
      }
    }

    _payload = _freeze({
      'schema': 1,
      'mutation_id': this.id,
      'writes': this.writes
          .map((write) => write.toJson())
          .toList(),
    }) as Map<String, Object?>;

    canonicalRequest = jsonEncode(_payload);

    if (utf8.encode(canonicalRequest).length >
        plannerMaxBatchBytes) {
      throw const FormatException(
        'Sync batch is too large.',
      );
    }
  }

  factory PlannerSyncMutation.fromCanonicalRequest(
    String saved,
  ) {
    if (utf8.encode(saved).length > plannerMaxBatchBytes) {
      throw const FormatException(
        'Saved sync batch is too large.',
      );
    }

    final root = _map(jsonDecode(saved));

    if (root.length != 3 ||
        root['schema'] is! int ||
        root['schema'] != 1 ||
        !root.containsKey('mutation_id') ||
        !root.containsKey('writes')) {
      throw const FormatException(
        'Invalid saved sync batch.',
      );
    }

    final raw = root['writes'];

    if (raw is! List) {
      throw const FormatException(
        'Invalid saved sync writes.',
      );
    }

    final writes = <PlannerSyncWrite>[];

    for (final item in raw) {
      final row = _map(item);
      final deleted = row['deleted'];

      if (row.length != 5 ||
          !row.containsKey('data') ||
          deleted is! bool) {
        throw const FormatException(
          'Invalid saved sync write.',
        );
      }

      writes.add(
        PlannerSyncWrite(
          collection: _readKey(row['collection']),
          id: _readKey(row['id']),
          expectedServerRevision: _revision(
            row['expected_revision'],
          ),
          deleted: deleted,
          data: _map(row['data']),
        ),
      );
    }

    final mutation = PlannerSyncMutation(
      id: _readKey(root['mutation_id']),
      writes: writes,
    );

    if (mutation.canonicalRequest != saved) {
      throw const FormatException(
        'Saved sync request is not canonical; '
        'do not rewrite it.',
      );
    }

    return mutation;
  }

  Map<String, Object?> toJson() => _payload;

  @override
  String toString() => 'PlannerSyncMutation(redacted)';
}

class PlannerSyncReceipt {
  final String collection;
  final String id;
  final int serverRevision;

  const PlannerSyncReceipt._(
    this.collection,
    this.id,
    this.serverRevision,
  );
}

class PlannerSyncConflict {
  final String collection;
  final String id;
  final int serverRevision;
  final bool? deleted;

  const PlannerSyncConflict._(
    this.collection,
    this.id,
    this.serverRevision,
    this.deleted,
  );
}

class PlannerSyncPushResult {
  final List<PlannerSyncReceipt> applied;
  final List<PlannerSyncConflict> conflicts;

  bool get hasConflicts => conflicts.isNotEmpty;

  PlannerSyncPushResult._(
    List<PlannerSyncReceipt> applied,
    List<PlannerSyncConflict> conflicts,
  ) : applied = List<PlannerSyncReceipt>.unmodifiable(
        applied,
      ),
      conflicts = List<PlannerSyncConflict>.unmodifiable(
        conflicts,
      );
}

class PlannerSyncRemoteRecord {
  final String collection;
  final String id;
  final int serverRevision;
  final bool deleted;
  final Map<String, Object?> data;

  const PlannerSyncRemoteRecord._(
    this.collection,
    this.id,
    this.serverRevision,
    this.deleted,
    this.data,
  );
}

class PlannerSyncPage {
  final int cursor;
  final int head;
  final bool hasMore;
  final List<PlannerSyncRemoteRecord> records;

  PlannerSyncPage._(
    this.cursor,
    this.head,
    this.hasMore,
    List<PlannerSyncRemoteRecord> records,
  ) : records = List<PlannerSyncRemoteRecord>.unmodifiable(
        records,
      );
}

class PlannerSyncApi {
  final PlannerApiClient client;
  final List<String> path;

  PlannerSyncApi({
    required this.client,
    List<String> path = const [
      'mobile',
      'v1',
      'sync',
    ],
  }) : path = List<String>.unmodifiable(path) {
    if (path.isEmpty) {
      throw const FormatException(
        'Sync endpoint is required.',
      );
    }
  }

  Never _invalid() {
    throw const PlannerSyncFailure(
      PlannerSyncFailureKind.invalidResponse,
    );
  }

  void _checkStatus(
    int status, {
    bool conflictAllowed = false,
  }) {
    if (status == 200 ||
        (status == 409 && conflictAllowed)) {
      return;
    }

    final kind = switch (status) {
      401 => PlannerSyncFailureKind.authenticationRequired,
      403 || 423 => PlannerSyncFailureKind.accountUnavailable,
      429 => PlannerSyncFailureKind.rateLimited,
      507 => PlannerSyncFailureKind.storageFull,
      >= 500 => PlannerSyncFailureKind.serverUnavailable,
      _ => PlannerSyncFailureKind.invalidResponse,
    };

    throw PlannerSyncFailure(kind);
  }

  Map<String, Object?> _root(
    PlannerHttpResponse response,
  ) {
    if (response.body.length > plannerMaxBatchBytes) {
      _invalid();
    }

    final root = _map(response.decodeJson());

    if (root['schema'] is! int || root['schema'] != 1) {
      _invalid();
    }

    return root;
  }

  Future<PlannerSyncPushResult> push({
    required PlannerSyncMutation mutation,
    required String accessToken,
  }) async {
    final response = await client.requestJson(
      method: 'POST',
      path: [...path, 'push'],
      data: mutation.toJson(),
      accessToken: accessToken,
    );

    _checkStatus(
      response.statusCode,
      conflictAllowed: true,
    );

    try {
      final root = _root(response);

      if (root['error'] == 'mutation_id_reused' &&
          response.statusCode == 409) {
        throw const PlannerSyncFailure(
          PlannerSyncFailureKind.mutationIdReused,
        );
      }

      if (root['mutation_id'] != mutation.id) {
        _invalid();
      }

      final expected = {
        for (final write in mutation.writes)
          _identity(write.collection, write.id):
              write.expectedServerRevision,
      };

      final seen = <String>{};

      if (response.statusCode == 200) {
        if (root.containsKey('conflicts')) {
          _invalid();
        }

        final raw = root['applied'];

        if (raw is! List ||
            raw.length != mutation.writes.length) {
          _invalid();
        }

        final applied = <PlannerSyncReceipt>[];
        var previous = 0;

        for (final item in raw) {
          final row = _map(item);
          final collection = _readKey(row['collection']);
          final id = _readKey(row['id']);
          final key = _identity(collection, id);

          final revision = _revision(
            row['server_revision'],
            minimum: 1,
          );

          final old = expected[key];

          if (old == null ||
              !seen.add(key) ||
              revision <= old ||
              revision <= previous) {
            _invalid();
          }

          applied.add(
            PlannerSyncReceipt._(
              collection,
              id,
              revision,
            ),
          );

          previous = revision;
        }

        return PlannerSyncPushResult._(applied, []);
      }

      if (root.containsKey('applied')) {
        _invalid();
      }

      final raw = root['conflicts'];

      if (raw is! List ||
          raw.isEmpty ||
          raw.length > mutation.writes.length) {
        _invalid();
      }

      final conflicts = <PlannerSyncConflict>[];

      for (final item in raw) {
        final row = _map(item);
        final collection = _readKey(row['collection']);
        final id = _readKey(row['id']);
        final key = _identity(collection, id);
        final revision = _revision(row['server_revision']);
        final deleted = row['deleted'];

        if (!row.containsKey('deleted') ||
            !expected.containsKey(key) ||
            !seen.add(key) ||
            revision == expected[key] ||
            (revision == 0
                ? deleted != null
                : deleted is! bool)) {
          _invalid();
        }

        conflicts.add(
          PlannerSyncConflict._(
            collection,
            id,
            revision,
            deleted as bool?,
          ),
        );
      }

      return PlannerSyncPushResult._([], conflicts);
    } on FormatException {
      _invalid();
    } on PlannerHttpFailure {
      _invalid();
    }
  }

  Future<PlannerSyncPage> pull({
    required int cursor,
    required String accessToken,
    int limit = 100,
  }) async {
    _revision(cursor);

    if (limit < 1 || limit > 100) {
      throw const FormatException(
        'Invalid sync page size.',
      );
    }

    final response = await client.request(
      method: 'GET',
      path: [...path, 'pull'],
      query: {
        'cursor': '$cursor',
        'limit': '$limit',
      },
      accessToken: accessToken,
    );

    _checkStatus(
      response.statusCode,
      conflictAllowed: true,
    );

    try {
      final root = _root(response);

      if (response.statusCode == 409) {
        if (root['error'] == 'cursor_ahead') {
          throw const PlannerSyncFailure(
            PlannerSyncFailureKind.cursorAhead,
          );
        }

        _invalid();
      }

      final next = _revision(root['cursor']);
      final head = _revision(root['head']);
      final more = root['has_more'];
      final raw = root['records'];

      if (next < cursor ||
          next > head ||
          more is! bool ||
          raw is! List ||
          raw.length > limit) {
        _invalid();
      }

      final records = <PlannerSyncRemoteRecord>[];
      final seen = <String>{};
      var previous = cursor;

      for (final item in raw) {
        final row = _map(item);
        final collection = _readKey(row['collection']);
        final id = _readKey(row['id']);

        final revision = _revision(
          row['server_revision'],
          minimum: 1,
        );

        final deleted = row['deleted'];

        final data = _freeze(
          _map(row['data']),
        ) as Map<String, Object?>;

        if (deleted is! bool ||
            (deleted && data.isNotEmpty) ||
            revision <= previous ||
            revision > next ||
            !seen.add(_identity(collection, id)) ||
            utf8.encode(jsonEncode(data)).length >
                plannerMaxRecordBytes) {
          _invalid();
        }

        records.add(
          PlannerSyncRemoteRecord._(
            collection,
            id,
            revision,
            deleted,
            data,
          ),
        );

        previous = revision;
      }

      if (next != previous ||
          (more && (records.isEmpty || next >= head)) ||
          (!more && next != head)) {
        _invalid();
      }

      return PlannerSyncPage._(
        next,
        head,
        more,
        records,
      );
    } on FormatException {
      _invalid();
    } on PlannerHttpFailure {
      _invalid();
    }
  }
}