import 'dart:async';

import 'planner_models.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart'
    show PlannerSyncWrite, PlannerSyncMutation;

String _repositoryId(String value) {
  if (RegExp(
        r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
      ).stringMatch(value) !=
      value) {
    throw const FormatException(
      'Invalid repository identifier.',
    );
  }

  return value;
}

int _incrementRevision(int value) {
  if (value < 0 || value >= plannerMaxSafeInteger) {
    throw const PlannerStorageFailure(
      'The local revision limit has been reached.',
    );
  }

  return value + 1;
}

class PlannerLocalChange {
  final PlannerRecordKey key;
  final bool deleted;
  final Map<String, Object?> data;

  PlannerLocalChange._(
    this.key,
    this.deleted,
    Map<String, Object?> data,
  ) : data = PlannerSyncWrite(
        collection: key.collection,
        id: key.id,
        expectedServerRevision: 0,
        deleted: deleted,
        data: data,
      ).data;

  factory PlannerLocalChange.put({
    required PlannerRecordKey key,
    required Map<String, Object?> data,
  }) {
    return PlannerLocalChange._(
      key,
      false,
      data,
    );
  }

  factory PlannerLocalChange.remove(
    PlannerRecordKey key,
  ) {
    return PlannerLocalChange._(
      key,
      true,
      const {},
    );
  }
}

class PlannerLocalCommit {
  final PlannerSnapshot snapshot;
  final String? mutationId;
  final List<PlannerRecordKey> changedKeys;

  bool get changed => changedKeys.isNotEmpty;

  PlannerLocalCommit._(
    this.snapshot,
    this.mutationId,
    List<PlannerRecordKey> changedKeys,
  ) : changedKeys =
          List<PlannerRecordKey>.unmodifiable(changedKeys);

  @override
  String toString() => 'PlannerLocalCommit(redacted)';
}

// One repository belongs to one cached account.
// It never switches accounts.
//
// Records and their outbox writes are saved in the same snapshot CAS.
//
// No automatic retry, network request, physical record deletion
// or empty-data fallback occurs here.
class PlannerRepository {
  final PlannerStorage storage;
  final String accountId;
  final String deviceId;
  final DateTime Function() _now;

  final StreamController<PlannerSnapshot> _changes =
      StreamController<PlannerSnapshot>.broadcast();

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;

  bool _closing = false;

  PlannerRepository({
    required this.storage,
    required String accountId,
    required String deviceId,
    DateTime Function()? utcNow,
  }) : accountId = _repositoryId(accountId),
       deviceId = _repositoryId(deviceId),
       _now = utcNow ?? _defaultNow;

  static DateTime _defaultNow() {
    return DateTime.now().toUtc();
  }

  // Published after confirmed storage writes or an explicit refresh.
  // This stream does not invent an empty initial snapshot.
  Stream<PlannerSnapshot> get changes => _changes.stream;

  Future<T> _serial<T>(
    Future<T> Function() operation,
  ) {
    if (_closing) {
      return Future<T>.error(
        const PlannerStorageFailure(
          'The account repository is closed.',
        ),
      );
    }

    final result = _tail.then<T>(
      (_) => operation(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<PlannerSnapshot> read() {
    return _serial(
      () => storage.readSnapshot(accountId),
    );
  }

  Future<PlannerSnapshot> refresh() {
    return _serial(() async {
      final snapshot = await storage.readSnapshot(
        accountId,
      );

      _changes.add(snapshot);
      return snapshot;
    });
  }

  Future<void> _save(
    PlannerSnapshot previous,
    PlannerSnapshot next,
  ) async {
    if (next.accountId != accountId ||
        previous.accountId != accountId ||
        next.version != _incrementRevision(previous.version)) {
      throw const PlannerStorageFailure(
        'Repository identity/version mismatch.',
      );
    }

    await storage.saveSnapshot(
      next,
      expectedVersion: previous.version,
    );

    _changes.add(next);
  }

  Future<PlannerLocalCommit> commit(
    List<PlannerLocalChange> changes,
  ) {
    // Freeze the list before this operation waits in the queue.
    final requested =
        List<PlannerLocalChange>.unmodifiable(changes);

    return _serial(() async {
      if (requested.isEmpty ||
          requested.length > plannerMaxBatchWrites) {
        throw const FormatException(
          'A local transaction needs one to 100 changes.',
        );
      }

      final keys = requested
          .map((change) => change.key)
          .toSet();

      if (keys.length != requested.length) {
        throw const FormatException(
          'Duplicate key in local transaction.',
        );
      }

      final previous = await storage.readSnapshot(
        accountId,
      );

      final records = {
        for (final record in previous.records)
          record.key: record,
      };

      final writes = <PlannerWrite>[];
      final changed = <PlannerRecordKey>[];
      final now = _now().toUtc();

      for (final change in requested) {
        final old = records[change.key];

        if (old == null && change.deleted) {
          continue;
        }

        if (old != null &&
            old.deleted == change.deleted &&
            plannerCanonicalJson(old.data) ==
                plannerCanonicalJson(change.data)) {
          continue;
        }

        final localRevision = _incrementRevision(
          old?.localRevision ?? 0,
        );

        final serverRevision =
            old?.serverRevision ?? 0;

        final record = PlannerRecord(
          key: change.key,
          serverRevision: serverRevision,
          localRevision: localRevision,
          updatedAtUtc: now,
          deleted: change.deleted,
          data: change.data,
        );

        final write = PlannerWrite(
          key: change.key,
          expectedServerRevision: serverRevision,
          localRevision: localRevision,
          deleted: change.deleted,
          data: change.data,
        );

        records[change.key] = record;
        writes.add(write);
        changed.add(change.key);
      }

      if (writes.isEmpty) {
        return PlannerLocalCommit._(
          previous,
          null,
          const [],
        );
      }

      final blockedKeys = <PlannerRecordKey>{
        ...previous.conflicts.map(
          (conflict) => conflict.key,
        ),
        for (final mutation in previous.outbox.where(
          (item) => item.blocked,
        ))
          ...mutation.writes.map(
            (write) => write.key,
          ),
      };

      final mutation = PlannerMutation(
        id: plannerNewId(),
        deviceId: deviceId,
        createdAtUtc: now,
        writes: writes,
        blocked: writes.any(
          (write) => blockedKeys.contains(write.key),
        ),
      );

      // Validate the wire projection before saving.
      // No network request is sent here.
      _validateWireSize(mutation);

      final next = PlannerSnapshot(
        accountId: accountId,
        version: _incrementRevision(previous.version),
        cursor: previous.cursor,
        records: records.values.toList(),
        outbox: [
          ...previous.outbox,
          mutation,
        ],
        conflicts: previous.conflicts,
      );

      await _save(previous, next);

      return PlannerLocalCommit._(
        next,
        mutation.id,
        changed,
      );
    });
  }

  // Used for sync bookkeeping.
  //
  // The transform must be synchronous and use the freshly read snapshot.
  // Return the next version, or the same instance when nothing changed.
  // All existing storage validation and CAS guards still apply.
  Future<PlannerSnapshot> update(
    PlannerSnapshot Function(
      PlannerSnapshot previous,
    ) transform,
  ) {
    return _serial(() async {
      final previous = await storage.readSnapshot(
        accountId,
      );

      final next = transform(previous);

      if (identical(next, previous)) {
        return previous;
      }

      await _save(previous, next);
      return next;
    });
  }

  // Stops this queue only.
  // Shared storage is owned by the app, not this object.
  Future<void> close() {
    final existing = _closeFuture;

    if (existing != null) {
      return existing;
    }

    _closing = true;

    final result = _tail.then<void>((_) async {
      await _changes.close();
    });

    _closeFuture = result;
    return result;
  }
}

void _validateWireSize(
  PlannerMutation mutation,
) {
  // The local requestJson() has a different shape.
  // This validates the server projection without sending it
  // or marking the mutation attempted.
  PlannerSyncMutation(
    id: mutation.id,
    writes: mutation.writes.map((write) {
      return PlannerSyncWrite(
        collection: write.key.collection,
        id: write.key.id,
        expectedServerRevision:
            write.expectedServerRevision,
        deleted: write.deleted,
        data: write.data,
      );
    }).toList(),
  );
}