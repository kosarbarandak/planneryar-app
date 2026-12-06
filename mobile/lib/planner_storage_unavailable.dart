import 'planner_storage.dart';

// Compile-time fallback for conditional platform imports.
// Never substitutes temporary memory for persistent records.
abstract class _PlannerUnavailableStorageEngine
    implements PlannerStorageEngine {
  bool _closed = false;

  @override
  bool get supportsSecureSecrets => false;

  Future<T> _unavailable<T>() {
    return Future<T>.error(
      PlannerStorageFailure(
        _closed
            ? 'This storage engine is closed.'
            : 'Persistent storage is not supported on this platform. '
                'No memory fallback was used.',
      ),
    );
  }

  @override
  Future<void> open() => _unavailable<void>();

  @override
  Future<PlannerStoredValue?> read(String key) {
    return _unavailable<PlannerStoredValue?>();
  }

  @override
  Future<List<String>> listKeys(String prefix) {
    return _unavailable<List<String>>();
  }

  @override
  Future<bool> compareAndSwap({
    required String key,
    required int? expectedRevision,
    required String? value,
  }) {
    return _unavailable<bool>();
  }

  @override
  Future<String?> readSecret(String key) {
    return _unavailable<String?>();
  }

  @override
  Future<void> writeSecret(
    String key,
    String? value,
  ) {
    return _unavailable<void>();
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}

// These names match the real platform adapters.
// Supported targets select the classes in their own files.
final class PlannerAndroidStorageEngine
    extends _PlannerUnavailableStorageEngine {}

final class PlannerWindowsStorageEngine
    extends _PlannerUnavailableStorageEngine {}

final class PlannerWebStorageEngine
    extends _PlannerUnavailableStorageEngine {}