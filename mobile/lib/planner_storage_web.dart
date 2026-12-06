import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'planner_models.dart';
import 'planner_storage.dart';

@JS('globalThis')
external JSObject get _plannerBrowserGlobal;

// Browser-only adapter. Import through a conditional platform factory.
// Public records use IndexedDB transactions.
// Browser credentials must be kept in memory by PlannerStorage.
class PlannerWebStorageEngine implements PlannerStorageEngine {
  static const String _databaseName = 'planneryar_local_v1';
  static const String _storeName = 'records';
  static const int _databaseVersion = 1;

  final Duration operationTimeout;

  Future<void> _tail = Future<void>.value();
  JSObject? _database;
  int _connectionGeneration = 0;

  PlannerWebStorageEngine({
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
  bool get supportsSecureSecrets => false;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then<T>((_) => operation());

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  JSAny? _property(JSObject object, String name) {
    return object.getProperty<JSAny?>(name.toJS);
  }

  JSObject _object(JSAny? value) {
    if (value == null ||
        value.isUndefinedOrNull ||
        (!value.typeofEquals('object') &&
            !value.typeofEquals('function'))) {
      throw const PlannerStorageFailure(
        'Invalid browser storage object.',
      );
    }

    return value as JSObject;
  }

  void _handler(
    JSObject object,
    String name,
    void Function() callback,
  ) {
    object.setProperty(
      name.toJS,
      ((JSAny? _) {
        callback();
      }).toJS,
    );
  }

  void _clearHandlers(JSObject object, List<String> names) {
    for (final name in names) {
      try {
        object.setProperty(name.toJS, null);
      } catch (_) {}
    }
  }

  PlannerStorageFailure _browserFailure(JSAny? error) {
    try {
      if (!error.isUndefinedOrNull) {
        final name = _property(
          _object(error),
          'name',
        )?.dartify();

        if (name == 'QuotaExceededError') {
          return const PlannerStorageFailure(
            'Browser storage is full. Do not clear existing planner data.',
          );
        }

        if (name == 'VersionError') {
          return const PlannerStorageFailure(
            'This browser database was created by a newer version. '
            'Do not reset it.',
          );
        }
      }
    } catch (_) {}

    return const PlannerStorageFailure(
      'Browser storage failed. Existing data has not been reset.',
    );
  }

  String _publicKey(String key) {
    if (key != 'planner.v1/meta/active' &&
        !RegExp(
          r'^planner\.v1/(profile|snapshot)/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
        ).hasMatch(key)) {
      throw const FormatException(
        'Invalid browser storage key.',
      );
    }

    return key;
  }

  void _checkSize(String value) {
    if (utf8.encode(value).length > plannerMaxSnapshotBytes) {
      throw const PlannerStorageFailure(
        'Browser storage value is too large.',
      );
    }
  }

  PlannerStoredValue? _row(JSAny? raw, String expectedKey) {
    if (raw.isUndefinedOrNull) return null;

    final data = raw?.dartify();

    if (data is! Map || data['key'] != expectedKey) {
      throw const PlannerStorageFailure(
        'Stored browser identity mismatch.',
      );
    }

    final revision = data['revision'];
    final value = data['value'];

    if (revision is! num ||
        !revision.isFinite ||
        revision < 1 ||
        revision > plannerMaxSafeInteger ||
        revision != revision.truncate() ||
        value is! String) {
      throw const PlannerStorageFailure(
        'Invalid browser storage row.',
      );
    }

    _checkSize(value);

    return PlannerStoredValue(
      revision: revision.toInt(),
      value: value,
    );
  }

  void _abort(JSObject transaction) {
    try {
      transaction.callMethod<JSAny?>('abort'.toJS);
    } catch (_) {}
  }

  Future<void> _openDatabase() async {
    if (_database != null) return;

    final JSObject factory;
    final JSObject request;

    try {
      factory = _object(
        _property(_plannerBrowserGlobal, 'indexedDB'),
      );

      request = factory.callMethod<JSObject>(
        'open'.toJS,
        _databaseName.toJS,
        _databaseVersion.toJS,
      );
    } catch (_) {
      throw const PlannerStorageFailure(
        'IndexedDB is unavailable. Check browser storage permissions; '
        'no memory fallback was used.',
      );
    }

    final completion = Completer<void>();

    final timer = Timer(operationTimeout, () {
      if (!completion.isCompleted) {
        completion.completeError(
          const PlannerStorageFailure(
            'Opening browser storage timed out. '
            'Close other planner tabs and try again.',
          ),
        );
      }
    });

    void fail(PlannerStorageFailure error) {
      if (!completion.isCompleted) {
        completion.completeError(error);
      }
    }

    _handler(request, 'onupgradeneeded', () {
      try {
        if (completion.isCompleted) {
          final transaction = _property(
            request,
            'transaction',
          );

          if (!transaction.isUndefinedOrNull) {
            _abort(_object(transaction));
          }

          return;
        }

        final database = _object(
          _property(request, 'result'),
        );

        final names = _object(
          _property(database, 'objectStoreNames'),
        );

        final exists = names.callMethod<JSBoolean>(
          'contains'.toJS,
          _storeName.toJS,
        ).toDart;

        if (!exists) {
          database.callMethod<JSObject>(
            'createObjectStore'.toJS,
            _storeName.toJS,
            {'keyPath': 'key'}.jsify(),
          );
        }
      } catch (_) {
        try {
          _abort(
            _object(_property(request, 'transaction')),
          );
        } catch (_) {}

        fail(
          const PlannerStorageFailure(
            'Browser database setup failed.',
          ),
        );
      }
    });

    _handler(request, 'onblocked', () {
      fail(
        const PlannerStorageFailure(
          'Another tab is blocking browser storage. '
          'Close other planner tabs and retry.',
        ),
      );
    });

    _handler(request, 'onerror', () {
      fail(
        _browserFailure(_property(request, 'error')),
      );
    });

    _handler(request, 'onsuccess', () {
      try {
        final database = _object(
          _property(request, 'result'),
        );

        if (completion.isCompleted) {
          database.callMethod<JSAny?>('close'.toJS);

          _clearHandlers(request, [
            'onupgradeneeded',
            'onblocked',
            'onerror',
            'onsuccess',
          ]);

          return;
        }

        final names = _object(
          _property(database, 'objectStoreNames'),
        );

        final exists = names.callMethod<JSBoolean>(
          'contains'.toJS,
          _storeName.toJS,
        ).toDart;

        if (!exists) {
          database.callMethod<JSAny?>('close'.toJS);

          fail(
            const PlannerStorageFailure(
              'Required browser storage table is missing. '
              'Do not reset existing data.',
            ),
          );

          return;
        }

        final generation = ++_connectionGeneration;
        _database = database;

        _handler(database, 'onversionchange', () {
          database.callMethod<JSAny?>('close'.toJS);

          if (_connectionGeneration == generation) {
            _database = null;
          }
        });

        _handler(database, 'onclose', () {
          if (_connectionGeneration == generation) {
            _database = null;
          }
        });

        completion.complete();

        _clearHandlers(request, [
          'onupgradeneeded',
          'onblocked',
          'onerror',
          'onsuccess',
        ]);
      } catch (_) {
        fail(
          const PlannerStorageFailure(
            'Opening browser storage failed.',
          ),
        );
      }
    });

    try {
      await completion.future;
    } finally {
      timer.cancel();
    }
  }

  // Results are acknowledged only after transaction.oncomplete.
  // Dependent CAS writes are queued synchronously in the get callback,
  // while the same IndexedDB transaction is still active.
  Future<T> _transaction<T>(
    String mode,
    void Function(
      JSObject store,
      void Function(T) answer,
      void Function(PlannerStorageFailure) fail,
    ) start,
  ) async {
    await _openDatabase();

    final JSObject transaction;
    final JSObject store;

    try {
      transaction = _database!.callMethod<JSObject>(
        'transaction'.toJS,
        _storeName.toJS,
        mode.toJS,
        {'durability': 'strict'}.jsify(),
      );

      store = transaction.callMethod<JSObject>(
        'objectStore'.toJS,
        _storeName.toJS,
      );
    } catch (_) {
      throw const PlannerStorageFailure(
        'The browser could not start a storage transaction.',
      );
    }

    final completion = Completer<T>();
    PlannerStorageFailure? failure;
    var hasAnswer = false;
    late T answer;

    void fail(PlannerStorageFailure error) {
      failure = error;
      _abort(transaction);

      if (!completion.isCompleted) {
        completion.completeError(error);
      }
    }

    _handler(transaction, 'oncomplete', () {
      if (completion.isCompleted) return;

      if (failure != null) {
        completion.completeError(failure!);
      } else if (!hasAnswer) {
        completion.completeError(
          const PlannerStorageFailure(
            'Browser storage finished without a result. '
            'Reload before retrying.',
          ),
        );
      } else {
        completion.complete(answer);
      }
    });

    _handler(transaction, 'onerror', () {
      final error = _property(transaction, 'error');

      if (!error.isUndefinedOrNull) {
        failure ??= _browserFailure(error);
      }
    });

    _handler(transaction, 'onabort', () {
      if (!completion.isCompleted) {
        completion.completeError(
          failure ??
              _browserFailure(
                _property(transaction, 'error'),
              ),
        );
      }
    });

    final timer = Timer(operationTimeout, () {
      fail(
        const PlannerStorageFailure(
          'Browser storage timed out. '
          'A write may already have committed; reload before retrying.',
        ),
      );
    });

    try {
      start(
        store,
        (value) {
          answer = value;
          hasAnswer = true;
        },
        fail,
      );
    } catch (_) {
      fail(
        const PlannerStorageFailure(
          'Browser storage request failed.',
        ),
      );
    }

    try {
      return await completion.future;
    } finally {
      timer.cancel();

      _clearHandlers(transaction, [
        'oncomplete',
        'onerror',
        'onabort',
      ]);
    }
  }

  @override
  Future<void> open() => _serial(_openDatabase);

  @override
  Future<PlannerStoredValue?> read(String key) {
    return _serial(() async {
      _publicKey(key);

      return await _transaction<PlannerStoredValue?>(
        'readonly',
        (store, answer, fail) {
          final request = store.callMethod<JSObject>(
            'get'.toJS,
            key.toJS,
          );

          _handler(request, 'onsuccess', () {
            try {
              answer(
                _row(
                  _property(request, 'result'),
                  key,
                ),
              );
            } catch (_) {
              fail(
                const PlannerStorageFailure(
                  'Browser record could not be decoded. '
                  'Existing data was preserved.',
                ),
              );
            }
          });
        },
      );
    });
  }

  @override
  Future<List<String>> listKeys(String prefix) {
    return _serial(() async {
      if (prefix != 'planner.v1/profile/' &&
          prefix != 'planner.v1/snapshot/') {
        throw const FormatException(
          'Invalid browser listing prefix.',
        );
      }

      return await _transaction<List<String>>(
        'readonly',
        (store, answer, fail) {
          final constructor = _object(
            _property(
              _plannerBrowserGlobal,
              'IDBKeyRange',
            ),
          );

          final range = constructor.callMethod<JSObject>(
            'bound'.toJS,
            prefix.toJS,
            '$prefix\uffff'.toJS,
          );

          final request = store.callMethod<JSObject>(
            'getAllKeys'.toJS,
            range,
          );

          _handler(request, 'onsuccess', () {
            try {
              final raw = _property(
                request,
                'result',
              )?.dartify();

              if (raw is! List ||
                  raw.any((key) => key is! String)) {
                throw const FormatException(
                  'Invalid browser key listing.',
                );
              }

              final keys = <String>[];

              for (final key in raw.cast<String>()) {
                if (!key.startsWith(prefix)) {
                  throw const FormatException(
                    'Invalid key prefix.',
                  );
                }

                keys.add(_publicKey(key));
              }

              if (keys.toSet().length != keys.length) {
                throw const FormatException(
                  'Duplicate key.',
                );
              }

              keys.sort();
              answer(List<String>.unmodifiable(keys));
            } catch (_) {
              fail(
                const PlannerStorageFailure(
                  'Browser key listing is invalid. '
                  'Existing data was preserved.',
                ),
              );
            }
          });
        },
      );
    });
  }

  @override
  Future<bool> compareAndSwap({
    required String key,
    required int? expectedRevision,
    required String? value,
  }) {
    return _serial(() async {
      _publicKey(key);

      if (expectedRevision != null &&
          (expectedRevision < 1 ||
              expectedRevision >= plannerMaxSafeInteger)) {
        throw const FormatException(
          'Invalid expected browser revision.',
        );
      }

      if (value != null) {
        _checkSize(value);
      }

      return await _transaction<bool>(
        'readwrite',
        (store, answer, fail) {
          final request = store.callMethod<JSObject>(
            'get'.toJS,
            key.toJS,
          );

          _handler(request, 'onsuccess', () {
            try {
              final old = _row(
                _property(request, 'result'),
                key,
              );

              if (old?.revision != expectedRevision) {
                answer(false);
                return;
              }

              if (value == null) {
                store.callMethod<JSObject>(
                  'delete'.toJS,
                  key.toJS,
                );
              } else {
                store.callMethod<JSObject>(
                  'put'.toJS,
                  {
                    'key': key,
                    'revision': (old?.revision ?? 0) + 1,
                    'value': value,
                  }.jsify(),
                );
              }

              answer(true);
            } catch (_) {
              fail(
                const PlannerStorageFailure(
                  'Browser CAS failed. '
                  'Existing data must be reloaded before retrying.',
                ),
              );
            }
          });
        },
      );
    });
  }

  @override
  Future<String?> readSecret(String key) async {
    throw const PlannerStorageFailure(
      'Browser credentials are memory-only, '
      'not stored as plain text.',
    );
  }

  @override
  Future<void> writeSecret(
    String key,
    String? value,
  ) async {
    throw const PlannerStorageFailure(
      'Browser credentials are memory-only, '
      'not stored as plain text.',
    );
  }

  @override
  Future<void> close() {
    return _serial(() async {
      final database = _database;
      _database = null;
      _connectionGeneration++;

      if (database != null) {
        database.callMethod<JSAny?>('close'.toJS);
      }
    });
  }
}