import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'planner_models.dart' show plannerMaxSafeInteger;
import 'planner_storage.dart';
import 'planner_windows_sqlite.dart';
import 'planner_windows_vault.dart';

String _publicKey(String key) {
  if (key == 'planner.v1/meta/active') return key;

  if (RegExp(
        r'^planner\.v1/(profile|snapshot)/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
      ).stringMatch(key) !=
      key) {
    throw const FormatException('Invalid public storage key.');
  }

  return key;
}

String _secretKey(String key) {
  if (RegExp(
        r'^planner\.v1/credential/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
      ).stringMatch(key) !=
      key) {
    throw const FormatException('Invalid credential key.');
  }

  return key;
}

String _prefix(String prefix) {
  if (prefix != 'planner.v1/profile/' &&
      prefix != 'planner.v1/snapshot/') {
    throw const FormatException('Invalid storage listing prefix.');
  }

  return prefix;
}

void _valueSize(String value) {
  if (utf8.encode(value).length > plannerMaxSnapshotBytes) {
    throw const FormatException('Storage value is too large.');
  }
}

int _storedRevision(Object? value) {
  if (value is! int ||
      value < 1 ||
      value > plannerMaxSafeInteger) {
    throw const FormatException('Invalid stored revision.');
  }

  return value;
}

void _expectedRevision(int? value) {
  if (value != null &&
      (value < 1 || value >= plannerMaxSafeInteger)) {
    throw const FormatException('Invalid expected revision.');
  }
}

class PlannerWindowsStorageEngine implements PlannerStorageEngine {
  final Duration operationTimeout;

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;

  Isolate? _worker;
  SendPort? _commands;
  ReceivePort? _replies;
  ReceivePort? _errors;
  ReceivePort? _exits;
  Completer<void>? _ready;

  final Map<int, Completer<Object?>> _pending = {};

  int _nextId = 1;
  bool _secure = false;
  bool _broken = false;
  bool _closing = false;
  bool _closed = false;

  PlannerWindowsStorageEngine({
    this.operationTimeout = const Duration(seconds: 30),
  }) {
    if (operationTimeout <= Duration.zero) {
      throw ArgumentError.value(
        operationTimeout,
        'operationTimeout',
      );
    }
  }

  @override
  bool get supportsSecureSecrets => _secure;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then<T>((_) => operation());

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    if (_closing || _closed) {
      return Future<T>.error(
        const PlannerStorageFailure(
          'Windows storage is closing or closed.',
        ),
      );
    }

    return _serial(operation);
  }

  PlannerStorageFailure _failure(String code) {
    final message = switch (code) {
      'storage_busy' =>
        'Windows storage is busy. Reload before retrying.',
      'storage_full' =>
        'The Windows storage disk is full. Existing data was not reset.',
      'storage_corrupt' =>
        'Windows storage is invalid. Do not delete or reset it.',
      'storage_schema' =>
        'Unsupported Windows storage schema. Do not reset it.',
      'credential_invalidated' =>
        'Windows could not decrypt this credential. '
            'Sign in again; local data remains.',
      'credential_unavailable' =>
        'The Windows credential vault is unavailable. '
            'No plain-text fallback was used.',
      'invalid_argument' =>
        'Invalid Windows storage argument.',
      _ =>
        'Windows storage failed. Reload before retrying; '
            'existing data was not reset.',
    };

    return PlannerStorageFailure(message);
  }

  void _workerFailed() {
    _broken = true;
    _secure = false;

    const error = PlannerStorageFailure(
      'The Windows storage worker stopped. '
      'Restart the application; do not reset its data.',
    );

    final ready = _ready;

    if (ready != null && !ready.isCompleted) {
      ready.completeError(error);
    }

    final waiting = List<Completer<Object?>>.of(
      _pending.values,
    );

    _pending.clear();

    for (final item in waiting) {
      if (!item.isCompleted) {
        item.completeError(error);
      }
    }
  }

  void _onReply(dynamic message) {
    try {
      if (message is! Map) {
        _workerFailed();
        return;
      }

      if (message['kind'] == 'ready') {
        final port = message['port'];
        final secure = message['secure'];

        if (port is! SendPort ||
            secure is! bool ||
            _commands != null) {
          _workerFailed();
          return;
        }

        _commands = port;
        _secure = secure;

        final ready = _ready;

        if (ready != null && !ready.isCompleted) {
          ready.complete();
        }

        return;
      }

      if (message['kind'] == 'startup_error') {
        final code = message['code'];
        _broken = true;

        final ready = _ready;

        if (ready != null && !ready.isCompleted) {
          ready.completeError(
            _failure(
              code is String ? code : 'storage_failure',
            ),
          );
        }

        return;
      }

      final id = message['id'];

      if (id is! int || message['ok'] is! bool) {
        _workerFailed();
        return;
      }

      final result = _pending.remove(id);

      // A late reply after a timeout.
      if (result == null) return;

      if (message['ok'] == true) {
        result.complete(message['value']);
      } else {
        final code = message['code'];

        result.completeError(
          _failure(
            code is String ? code : 'storage_failure',
          ),
        );
      }
    } catch (_) {
      _workerFailed();
    }
  }

  Future<void> _ensureOpen() async {
    if (_closed || _broken) {
      throw const PlannerStorageFailure(
        'Windows storage is unavailable. Restart the application.',
      );
    }

    if (_commands != null) return;

    if (!Platform.isWindows) {
      throw const PlannerStorageFailure(
        'This storage engine requires Windows.',
      );
    }

    if (_ready == null) {
      final root = Platform.environment['LOCALAPPDATA'];

      if (root == null ||
          root.isEmpty ||
          root.contains('\u0000') ||
          !RegExp(r'^[A-Za-z]:[\\/]').hasMatch(root) ||
          !Directory(root).isAbsolute) {
        throw const PlannerStorageFailure(
          'The Windows user data directory is unavailable.',
        );
      }

      final directory = Directory(
        '$root\\Planneryar\\PlannerFlutter\\storage_v1',
      );

      try {
        await directory.create(recursive: true);
      } catch (_) {
        throw const PlannerStorageFailure(
          'Cannot access the Windows user data directory.',
        );
      }

      _ready = Completer<void>();

      // Listen before the worker can report a startup error.
      final readyFuture = _ready!.future;

      final observed = readyFuture.then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {},
      );

      _replies = ReceivePort();
      _errors = ReceivePort();
      _exits = ReceivePort();

      _replies!.listen(_onReply);

      _errors!.listen(
        (dynamic _) => _workerFailed(),
      );

      _exits!.listen((dynamic _) {
        if (!_closed) {
          _workerFailed();
        }
      });

      try {
        _worker = await Isolate.spawn<List<Object?>>(
          _plannerWindowsWorker,
          [
            _replies!.sendPort,
            '${directory.path}\\planner_local_v1.db',
          ],
          onError: _errors!.sendPort,
          onExit: _exits!.sendPort,
          errorsAreFatal: true,
          debugName: 'Planner Windows storage',
        );
      } catch (_) {
        _workerFailed();
      }

      unawaited(observed);
    }

    try {
      await _ready!.future.timeout(operationTimeout);
    } on TimeoutException {
      throw const PlannerStorageFailure(
        'Opening Windows storage timed out. '
        'Do not reset existing data.',
      );
    }
  }

  Future<Object?> _rpc(
    String method,
    Map<String, Object?> arguments,
  ) async {
    if (_broken || _commands == null) {
      throw const PlannerStorageFailure(
        'The Windows storage worker is unavailable.',
      );
    }

    final id = _nextId++;
    final result = Completer<Object?>();

    _pending[id] = result;

    try {
      _commands!.send({
        'id': id,
        'method': method,
        'args': arguments,
      });

      return await result.future.timeout(operationTimeout);
    } on TimeoutException {
      throw const PlannerStorageFailure(
        'Windows storage timed out. A write may have committed; '
        'reload before retrying.',
      );
    } finally {
      _pending.remove(id);
    }
  }

  @override
  Future<void> open() => _enqueue(_ensureOpen);

  @override
  Future<PlannerStoredValue?> read(String key) {
    return _enqueue(() async {
      _publicKey(key);
      await _ensureOpen();

      final value = await _rpc('read', {'key': key});

      if (value == null) return null;

      if (value is! Map || value['value'] is! String) {
        throw const PlannerStorageFailure(
          'Invalid Windows storage response.',
        );
      }

      return PlannerStoredValue(
        revision: _storedRevision(value['revision']),
        value: value['value'] as String,
      );
    });
  }

  @override
  Future<List<String>> listKeys(String prefix) {
    return _enqueue(() async {
      _prefix(prefix);
      await _ensureOpen();

      final value = await _rpc(
        'listKeys',
        {'prefix': prefix},
      );

      if (value is! List ||
          value.any((key) => key is! String)) {
        throw const PlannerStorageFailure(
          'Invalid Windows key listing.',
        );
      }

      final keys = value.cast<String>();

      for (final key in keys) {
        _publicKey(key);

        if (!key.startsWith(prefix)) {
          throw const PlannerStorageFailure(
            'Invalid Windows key prefix.',
          );
        }
      }

      if (keys.toSet().length != keys.length) {
        throw const PlannerStorageFailure(
          'Duplicate Windows storage key.',
        );
      }

      return List<String>.unmodifiable(keys);
    });
  }

  @override
  Future<bool> compareAndSwap({
    required String key,
    required int? expectedRevision,
    required String? value,
  }) {
    return _enqueue(() async {
      _publicKey(key);
      _expectedRevision(expectedRevision);

      if (value != null) {
        _valueSize(value);
      }

      await _ensureOpen();

      final result = await _rpc('cas', {
        'key': key,
        'expectedRevision': expectedRevision,
        'value': value,
      });

      if (result is! bool) {
        throw const PlannerStorageFailure(
          'Invalid Windows CAS response.',
        );
      }

      return result;
    });
  }

  @override
  Future<String?> readSecret(String key) {
    return _enqueue(() async {
      _secretKey(key);
      await _ensureOpen();

      final value = await _rpc(
        'readSecret',
        {'key': key},
      );

      if (value != null && value is! String) {
        throw const PlannerStorageFailure(
          'Invalid Windows credential response.',
        );
      }

      return value as String?;
    });
  }

  @override
  Future<void> writeSecret(String key, String? value) {
    return _enqueue(() async {
      _secretKey(key);

      if (value != null &&
          utf8.encode(value).length >
              PlannerWindowsVault.maxPlaintextBytes) {
        throw const FormatException(
          'Credential is too large.',
        );
      }

      await _ensureOpen();

      final result = await _rpc('writeSecret', {
        'key': key,
        'value': value,
      });

      if (result != true) {
        throw const PlannerStorageFailure(
          'Invalid Windows credential write response.',
        );
      }
    });
  }

  void _disposePorts() {
    _replies?.close();
    _errors?.close();
    _exits?.close();

    _replies = null;
    _errors = null;
    _exits = null;
    _commands = null;
    _secure = false;
  }

  @override
  Future<void> close() {
    final existing = _closeFuture;

    if (existing != null) {
      return existing;
    }

    _closing = true;

    final result = _serial(() async {
      if (_closed) return;

      if (_broken) {
        _disposePorts();

        throw const PlannerStorageFailure(
          'Windows storage stopped unexpectedly. '
          'Restart the application to release its resources.',
        );
      }

      if (_ready != null) {
        try {
          await _ready!.future.timeout(operationTimeout);
        } on TimeoutException {
          throw const PlannerStorageFailure(
            'Windows storage is still opening. '
            'Restart the application if it does not finish.',
          );
        }

        if (await _rpc('close', {}) != true) {
          throw const PlannerStorageFailure(
            'Windows storage did not confirm closure.',
          );
        }
      }

      _closed = true;

      // Kill only after database closure was acknowledged.
      if (!_broken) {
        _worker?.kill(priority: Isolate.immediate);
      }

      _worker = null;
      _disposePorts();
    });

    _closeFuture = result;
    return result;
  }
}

class _WindowsWorkerFailure implements Exception {
  final String code;

  const _WindowsWorkerFailure(this.code);
}

String _workerError(Object error) {
  if (error is _WindowsWorkerFailure) {
    return error.code;
  }

  if (error is PlannerWindowsSqliteFailure) {
    return switch (error.code & 255) {
      5 || 6 => 'storage_busy',
      13 => 'storage_full',
      11 || 26 => 'storage_corrupt',
      17 => 'storage_schema',
      _ => 'storage_failure',
    };
  }

  if (error is PlannerWindowsVaultFailure) {
    return error.kind ==
            PlannerWindowsVaultFailureKind.invalidated
        ? 'credential_invalidated'
        : 'credential_unavailable';
  }

  if (error is FormatException) {
    return 'storage_corrupt';
  }

  return 'storage_failure';
}

T _atomic<T>(
  PlannerWindowsSqlite db,
  T Function() action,
) {
  db.execute('BEGIN IMMEDIATE');

  try {
    final result = action();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    try {
      db.execute('ROLLBACK');
    } catch (_) {}

    rethrow;
  }
}

void _prepareWindowsDatabase(
  PlannerWindowsSqlite db,
) {
  final version = db
      .query('PRAGMA user_version')
      .single
      .single;

  if (version != 0 && version != 1) {
    throw const _WindowsWorkerFailure(
      'storage_schema',
    );
  }

  if (version == 0 &&
      db.query(
        "SELECT name FROM sqlite_master "
        "WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%'",
      ).isNotEmpty) {
    throw const _WindowsWorkerFailure(
      'storage_schema',
    );
  }

  final mode = db
      .query('PRAGMA journal_mode=WAL')
      .single
      .single;

  if (mode is! String ||
      mode.toLowerCase() != 'wal') {
    throw const _WindowsWorkerFailure(
      'storage_failure',
    );
  }

  db.execute('PRAGMA synchronous=FULL');
  db.execute('PRAGMA foreign_keys=ON');

  _atomic<void>(db, () {
    final current = db
        .query('PRAGMA user_version')
        .single
        .single;

    if (current == 0) {
      if (db.query(
        "SELECT name FROM sqlite_master "
        "WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%'",
      ).isNotEmpty) {
        throw const _WindowsWorkerFailure(
          'storage_schema',
        );
      }

      db.execute(
        "CREATE TABLE planner_kv ("
        "key TEXT COLLATE BINARY PRIMARY KEY NOT NULL,"
        "revision INTEGER NOT NULL "
        "CHECK(typeof(revision)='integer' "
        "AND revision>=1 "
        "AND revision<=9007199254740991),"
        "value TEXT NOT NULL)",
      );

      db.execute(
        'CREATE TABLE planner_secrets ('
        'key TEXT COLLATE BINARY PRIMARY KEY NOT NULL,'
        'ciphertext BLOB NOT NULL)',
      );

      db.execute('PRAGMA user_version=1');
    } else if (current != 1) {
      throw const _WindowsWorkerFailure(
        'storage_schema',
      );
    }

    db.query(
      'SELECT key,revision,value '
      'FROM planner_kv LIMIT 0',
    );

    db.query(
      'SELECT key,ciphertext '
      'FROM planner_secrets LIMIT 0',
    );
  });

  final check = db.query(
    'PRAGMA quick_check(1)',
  );

  if (check.length != 1 ||
      check.single.single != 'ok') {
    throw const _WindowsWorkerFailure(
      'storage_corrupt',
    );
  }
}

Object? _runWindowsCommand(
  PlannerWindowsSqlite db,
  PlannerWindowsVault? vault,
  String method,
  Map args,
) {
  switch (method) {
    case 'read':
      {
        final key = _publicKey(
          args['key'] as String,
        );

        final rows = db.query(
          'SELECT revision,value '
          'FROM planner_kv WHERE key=?',
          [key],
        );

        if (rows.isEmpty) return null;

        final row = rows.single;
        final revision = _storedRevision(row[0]);
        final value = row[1];

        if (value is! String) {
          throw const _WindowsWorkerFailure(
            'storage_corrupt',
          );
        }

        _valueSize(value);

        return {
          'revision': revision,
          'value': value,
        };
      }

    case 'listKeys':
      {
        final prefix = _prefix(
          args['prefix'] as String,
        );

        final rows = db.query(
          'SELECT key FROM planner_kv '
          'WHERE key>=? AND key<? '
          'ORDER BY key',
          [prefix, '$prefix\uffff'],
        );

        return rows.map((row) {
          final key = _publicKey(
            row.single as String,
          );

          if (!key.startsWith(prefix)) {
            throw const _WindowsWorkerFailure(
              'storage_corrupt',
            );
          }

          return key;
        }).toList();
      }

    case 'cas':
      {
        final key = _publicKey(
          args['key'] as String,
        );

        final expected = args['expectedRevision'] as int?;
        final value = args['value'] as String?;

        _expectedRevision(expected);

        if (value != null) {
          _valueSize(value);
        }

        return _atomic<bool>(db, () {
          final rows = db.query(
            'SELECT revision '
            'FROM planner_kv WHERE key=?',
            [key],
          );

          final old = rows.isEmpty
              ? null
              : _storedRevision(
                  rows.single.single,
                );

          if (old != expected) return false;

          if (value == null) {
            db.execute(
              'DELETE FROM planner_kv WHERE key=?',
              [key],
            );
          } else if (old == null) {
            db.execute(
              'INSERT INTO planner_kv VALUES(?,1,?)',
              [key, value],
            );
          } else {
            db.execute(
              'UPDATE planner_kv '
              'SET revision=?,value=? '
              'WHERE key=?',
              [old + 1, value, key],
            );
          }

          return true;
        });
      }

    case 'readSecret':
      {
        final key = _secretKey(
          args['key'] as String,
        );

        final rows = db.query(
          'SELECT ciphertext '
          'FROM planner_secrets WHERE key=?',
          [key],
        );

        if (rows.isEmpty) return null;

        if (vault == null) {
          throw const _WindowsWorkerFailure(
            'credential_unavailable',
          );
        }

        final encrypted = rows.single.single;

        if (encrypted is! Uint8List ||
            encrypted.isEmpty ||
            encrypted.length >
                PlannerWindowsVault.maxProtectedBytes) {
          throw const _WindowsWorkerFailure(
            'credential_invalidated',
          );
        }

        final plain = vault.unprotect(
          key: key,
          protectedBytes: encrypted,
        );

        try {
          try {
            return utf8.decode(
              plain,
              allowMalformed: false,
            );
          } on FormatException {
            throw const _WindowsWorkerFailure(
              'credential_invalidated',
            );
          }
        } finally {
          plain.fillRange(
            0,
            plain.length,
            0,
          );
        }
      }

    case 'writeSecret':
      {
        final key = _secretKey(
          args['key'] as String,
        );

        final value = args['value'] as String?;

        if (value == null) {
          db.execute(
            'DELETE FROM planner_secrets WHERE key=?',
            [key],
          );

          return true;
        }

        if (vault == null) {
          throw const _WindowsWorkerFailure(
            'credential_unavailable',
          );
        }

        final plain = Uint8List.fromList(
          utf8.encode(value),
        );

        try {
          if (plain.length >
              PlannerWindowsVault.maxPlaintextBytes) {
            throw const _WindowsWorkerFailure(
              'invalid_argument',
            );
          }

          final encrypted = vault.protect(
            key: key,
            plaintext: plain,
          );

          _atomic<void>(db, () {
            db.execute(
              'DELETE FROM planner_secrets WHERE key=?',
              [key],
            );

            db.execute(
              'INSERT INTO planner_secrets VALUES(?,?)',
              [key, encrypted],
            );
          });

          return true;
        } finally {
          plain.fillRange(
            0,
            plain.length,
            0,
          );
        }
      }

    default:
      throw const _WindowsWorkerFailure(
        'invalid_argument',
      );
  }
}

void _plannerWindowsWorker(
  List<Object?> startup,
) {
  final reply = startup[0] as SendPort;
  final path = startup[1] as String;

  PlannerWindowsSqlite? database;
  PlannerWindowsVault? vault;

  final commands = ReceivePort();

  try {
    final opened = PlannerWindowsSqlite.open(path);
    database = opened;

    _prepareWindowsDatabase(opened);

    try {
      final candidate = PlannerWindowsVault();

      if (candidate.probe()) {
        vault = candidate;
      }
    } catch (_) {
      vault = null;
    }

    reply.send({
      'kind': 'ready',
      'port': commands.sendPort,
      'secure': vault != null,
    });
  } catch (error) {
    try {
      database?.close();
    } catch (_) {}

    reply.send({
      'kind': 'startup_error',
      'code': _workerError(error),
    });

    commands.close();
    return;
  }

  commands.listen((dynamic message) {
    if (message is! Map ||
        message['id'] is! int) {
      return;
    }

    final id = message['id'] as int;

    try {
      final method = message['method'];
      final args = message['args'];

      if (method is! String || args is! Map) {
        throw const _WindowsWorkerFailure(
          'invalid_argument',
        );
      }

      final current = database;

      if (current == null) {
        throw const _WindowsWorkerFailure(
          'storage_failure',
        );
      }

      final Object? result;

      if (method == 'close') {
        current.close();

        database = null;
        vault = null;
        result = true;

        // Keep the port alive until the parent observes this ACK.
      } else {
        result = _runWindowsCommand(
          current,
          vault,
          method,
          args,
        );
      }

      reply.send({
        'id': id,
        'ok': true,
        'value': result,
      });
    } catch (error) {
      reply.send({
        'id': id,
        'ok': false,
        'code': _workerError(error),
      });
    }
  });
}