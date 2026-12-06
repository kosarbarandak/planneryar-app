import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

class PlannerWindowsSqliteFailure implements Exception {
  final int code;

  const PlannerWindowsSqliteFailure(this.code);

  @override
  String toString() => 'PlannerWindowsSqliteFailure($code)';
}

class _SqliteBindings {
  final DynamicLibrary library;

  _SqliteBindings(this.library);

  late final malloc = library.lookupFunction<
      Pointer<Void> Function(Int),
      Pointer<Void> Function(int)>('sqlite3_malloc');

  late final free = library.lookupFunction<
      Void Function(Pointer<Void>),
      void Function(Pointer<Void>)>('sqlite3_free');

  late final open = library.lookupFunction<
      Int Function(
        Pointer<Uint8>,
        Pointer<Pointer<Void>>,
        Int,
        Pointer<Uint8>,
      ),
      int Function(
        Pointer<Uint8>,
        Pointer<Pointer<Void>>,
        int,
        Pointer<Uint8>,
      )>('sqlite3_open_v2');

  late final close = library.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_close_v2');

  late final extendedCodes = library.lookupFunction<
      Int Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_extended_result_codes');

  late final busyTimeout = library.lookupFunction<
      Int Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_busy_timeout');

  late final prepare = library.lookupFunction<
      Int Function(
        Pointer<Void>,
        Pointer<Uint8>,
        Int,
        Pointer<Pointer<Void>>,
        Pointer<Pointer<Uint8>>,
      ),
      int Function(
        Pointer<Void>,
        Pointer<Uint8>,
        int,
        Pointer<Pointer<Void>>,
        Pointer<Pointer<Uint8>>,
      )>('sqlite3_prepare_v2');

  late final step = library.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_step');

  late final finalize = library.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_finalize');

  late final parameterCount = library.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_bind_parameter_count');

  late final bindNull = library.lookupFunction<
      Int Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_bind_null');

  late final bindInt = library.lookupFunction<
      Int Function(Pointer<Void>, Int, Int64),
      int Function(Pointer<Void>, int, int)>('sqlite3_bind_int64');

  late final bindText = library.lookupFunction<
      Int Function(
        Pointer<Void>,
        Int,
        Pointer<Uint8>,
        Int,
        Pointer<Void>,
      ),
      int Function(
        Pointer<Void>,
        int,
        Pointer<Uint8>,
        int,
        Pointer<Void>,
      )>('sqlite3_bind_text');

  late final bindBlob = library.lookupFunction<
      Int Function(
        Pointer<Void>,
        Int,
        Pointer<Uint8>,
        Int,
        Pointer<Void>,
      ),
      int Function(
        Pointer<Void>,
        int,
        Pointer<Uint8>,
        int,
        Pointer<Void>,
      )>('sqlite3_bind_blob');

  late final columnCount = library.lookupFunction<
      Int Function(Pointer<Void>),
      int Function(Pointer<Void>)>('sqlite3_column_count');

  late final columnType = library.lookupFunction<
      Int Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_column_type');

  late final columnInt = library.lookupFunction<
      Int64 Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_column_int64');

  late final columnText = library.lookupFunction<
      Pointer<Uint8> Function(Pointer<Void>, Int),
      Pointer<Uint8> Function(Pointer<Void>, int)>('sqlite3_column_text');

  late final columnBlob = library.lookupFunction<
      Pointer<Uint8> Function(Pointer<Void>, Int),
      Pointer<Uint8> Function(Pointer<Void>, int)>('sqlite3_column_blob');

  late final columnBytes = library.lookupFunction<
      Int Function(Pointer<Void>, Int),
      int Function(Pointer<Void>, int)>('sqlite3_column_bytes');
}

// Native Windows only.
// Use through the Windows storage adapter, not directly in main.dart.
//
// Each execute/query accepts one SQL statement without a semicolon.
class PlannerWindowsSqlite {
  static _SqliteBindings? _shared;

  static const int maxCellBytes = 64 * 1024 * 1024;

  final _SqliteBindings _api;
  Pointer<Void> _handle = nullptr;

  PlannerWindowsSqlite._(this._api);

  factory PlannerWindowsSqlite.open(String path) {
    if (!Platform.isWindows) {
      throw UnsupportedError(
        'Windows SQLite requires Windows.',
      );
    }

    if (path.isEmpty ||
        path.contains('\u0000') ||
        !File(path).isAbsolute) {
      throw const FormatException(
        'An absolute database path is required.',
      );
    }

    final root = Platform.environment['SystemRoot'] ??
        Platform.environment['WINDIR'];

    if (root == null ||
        root.isEmpty ||
        !Directory(root).isAbsolute) {
      throw UnsupportedError(
        'The Windows system directory is unavailable.',
      );
    }

    final api = _shared ??= _SqliteBindings(
      DynamicLibrary.open(
        '$root\\System32\\winsqlite3.dll',
      ),
    );

    final database = PlannerWindowsSqlite._(api);
    database._open(path);

    return database;
  }

  void _check(int code) {
    if (code != 0) {
      throw PlannerWindowsSqliteFailure(code);
    }
  }

  Pointer<Uint8> _allocate(List<int> bytes) {
    if (bytes.length > maxCellBytes) {
      throw const FormatException(
        'SQLite value is too large.',
      );
    }

    final pointer = _api
        .malloc(bytes.length + 1)
        .cast<Uint8>();

    if (pointer.address == 0) {
      throw const PlannerWindowsSqliteFailure(7);
    }

    final target = pointer.asTypedList(
      bytes.length + 1,
    );

    target.setRange(0, bytes.length, bytes);
    target[bytes.length] = 0;

    return pointer;
  }

  void _open(String path) {
    final encoded = _allocate(
      utf8.encode(path),
    );

    final output = _api
        .malloc(sizeOf<Pointer<Void>>())
        .cast<Pointer<Void>>();

    if (output.address == 0) {
      _api.free(encoded.cast<Void>());
      throw const PlannerWindowsSqliteFailure(7);
    }

    output.value = nullptr;

    try {
      // READWRITE | CREATE | FULLMUTEX.
      final code = _api.open(
        encoded,
        output,
        0x00000002 | 0x00000004 | 0x00010000,
        nullptr,
      );

      _handle = output.value;

      _check(code);
      _check(_api.extendedCodes(_handle, 1));
      _check(_api.busyTimeout(_handle, 5000));
    } catch (_) {
      if (_handle.address != 0) {
        _api.close(_handle);
        _handle = nullptr;
      }

      rethrow;
    } finally {
      _api.free(output.cast<Void>());
      _api.free(encoded.cast<Void>());
    }
  }

  void _bind(
    Pointer<Void> statement,
    int index,
    Object? value,
  ) {
    if (value == null) {
      _check(
        _api.bindNull(statement, index),
      );
      return;
    }

    if (value is int) {
      if (value < -9007199254740991 ||
          value > 9007199254740991) {
        throw const FormatException(
          'Unsafe SQLite integer.',
        );
      }

      _check(
        _api.bindInt(statement, index, value),
      );
      return;
    }

    final List<int> bytes;
    final bool text;

    if (value is String) {
      bytes = utf8.encode(value);
      text = true;
    } else if (value is Uint8List) {
      bytes = value;
      text = false;
    } else {
      throw const FormatException(
        'Unsupported SQLite parameter type.',
      );
    }

    final pointer = _allocate(bytes);

    try {
      // SQLITE_TRANSIENT copies bytes before returning.
      final transient = Pointer<Void>.fromAddress(-1);

      _check(
        text
            ? _api.bindText(
                statement,
                index,
                pointer,
                bytes.length,
                transient,
              )
            : _api.bindBlob(
                statement,
                index,
                pointer,
                bytes.length,
                transient,
              ),
      );
    } finally {
      _api.free(pointer.cast<Void>());
    }
  }

  T _statement<T>(
    String sql,
    List<Object?> parameters,
    T Function(Pointer<Void>) operation,
  ) {
    if (_handle.address == 0) {
      throw StateError('SQLite is closed.');
    }

    if (sql.trim().isEmpty ||
        sql.contains(';') ||
        sql.contains('\u0000') ||
        utf8.encode(sql).length > 1024 * 1024) {
      throw const FormatException(
        'One SQL statement without a semicolon is required.',
      );
    }

    final bytes = utf8.encode(sql);
    final encoded = _allocate(bytes);

    final output = _api
        .malloc(sizeOf<Pointer<Void>>())
        .cast<Pointer<Void>>();

    if (output.address == 0) {
      _api.free(encoded.cast<Void>());
      throw const PlannerWindowsSqliteFailure(7);
    }

    output.value = nullptr;

    try {
      _check(
        _api.prepare(
          _handle,
          encoded,
          bytes.length,
          output,
          nullptr,
        ),
      );

      final statement = output.value;

      if (statement.address == 0 ||
          _api.parameterCount(statement) !=
              parameters.length) {
        throw const FormatException(
          'Invalid SQLite statement parameters.',
        );
      }

      for (var i = 0; i < parameters.length; i++) {
        _bind(
          statement,
          i + 1,
          parameters[i],
        );
      }

      return operation(statement);
    } finally {
      if (output.value.address != 0) {
        _api.finalize(output.value);
      }

      _api.free(output.cast<Void>());
      _api.free(encoded.cast<Void>());
    }
  }

  void execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    _statement<void>(
      sql,
      parameters,
      (statement) {
        final code = _api.step(statement);

        if (code != 101) {
          throw PlannerWindowsSqliteFailure(code);
        }
      },
    );
  }

  Object? _column(
    Pointer<Void> statement,
    int index,
  ) {
    final type = _api.columnType(
      statement,
      index,
    );

    if (type == 5) return null;

    if (type == 1) {
      return _api.columnInt(statement, index);
    }

    if (type != 3 && type != 4) {
      throw const FormatException(
        'Unexpected SQLite column type.',
      );
    }

    final pointer = type == 3
        ? _api.columnText(statement, index)
        : _api.columnBlob(statement, index);

    final length = _api.columnBytes(
      statement,
      index,
    );

    if (length < 0 || length > maxCellBytes) {
      throw const FormatException(
        'Invalid SQLite cell length.',
      );
    }

    if (pointer.address == 0 &&
        (type == 3 || length != 0)) {
      throw const PlannerWindowsSqliteFailure(7);
    }

    final bytes = length == 0
        ? Uint8List(0)
        : Uint8List.fromList(
            pointer.asTypedList(length),
          );

    return type == 3
        ? utf8.decode(
            bytes,
            allowMalformed: false,
          )
        : bytes;
  }

  List<List<Object?>> query(
    String sql, [
    List<Object?> parameters = const [],
    int maxRows = 10000,
  ]) {
    if (maxRows < 1) {
      throw ArgumentError.value(
        maxRows,
        'maxRows',
      );
    }

    return _statement<List<List<Object?>>>(
      sql,
      parameters,
      (statement) {
        final rows = <List<Object?>>[];

        while (true) {
          final code = _api.step(statement);

          if (code == 101) return rows;

          if (code != 100) {
            throw PlannerWindowsSqliteFailure(code);
          }

          if (rows.length >= maxRows) {
            throw StateError(
              'SQLite query row limit exceeded.',
            );
          }

          final count = _api.columnCount(statement);

          rows.add(
            List<Object?>.generate(
              count,
              (i) => _column(statement, i),
            ),
          );
        }
      },
    );
  }

  void close() {
    if (_handle.address == 0) return;

    _check(_api.close(_handle));
    _handle = nullptr;
  }
}