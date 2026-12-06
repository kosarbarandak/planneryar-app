import 'dart:collection';

import 'planner_models.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';

int _nextVersion(int value) {
  if (value < 0 || value >= plannerMaxSafeInteger) {
    throw const PlannerStorageFailure(
      'The replica revision limit has been reached.',
    );
  }

  return value + 1;
}

PlannerMutation _copyMutation(
  PlannerMutation original, {
  List<PlannerWrite>? writes,
  bool? attempted,
  bool? blocked,
}) {
  return PlannerMutation(
    id: original.id,
    deviceId: original.deviceId,
    createdAtUtc: original.createdAtUtc,
    writes: writes ?? original.writes,
    attempted: attempted ?? original.attempted,
    blocked: blocked ?? original.blocked,
  );
}

List<PlannerMutation> _propagate(
  List<PlannerMutation> outbox,
  List<PlannerConflict> conflicts,
) {
  final watchers = <PlannerRecordKey, List<int>>{};
  final blocked = <int>{};
  final visited = <PlannerRecordKey>{};
  final queue = Queue<PlannerRecordKey>();

  void enqueue(PlannerRecordKey key) {
    if (visited.add(key)) {
      queue.add(key);
    }
  }

  for (final conflict in conflicts) {
    enqueue(conflict.key);
  }

  for (var i = 0; i < outbox.length; i++) {
    final mutation = outbox[i];

    for (final write in mutation.writes) {
      watchers
          .putIfAbsent(write.key, () => <int>[])
          .add(i);

      if (mutation.blocked) {
        enqueue(write.key);
      }
    }

    if (mutation.blocked) {
      blocked.add(i);
    }
  }

  while (queue.isNotEmpty) {
    final key = queue.removeFirst();

    for (final index in watchers[key] ?? const <int>[]) {
      if (!blocked.add(index)) {
        continue;
      }

      for (final write in outbox[index].writes) {
        enqueue(write.key);
      }
    }
  }

  return List<PlannerMutation>.generate(
    outbox.length,
    (index) {
      final mutation = outbox[index];

      return blocked.contains(index) && !mutation.blocked
          ? _copyMutation(mutation, blocked: true)
          : mutation;
    },
  );
}

PlannerSnapshot _next(
  PlannerSnapshot previous, {
  List<PlannerRecord>? records,
  List<PlannerMutation>? outbox,
  List<PlannerConflict>? conflicts,
  String? cursor,
}) {
  final nextConflicts = conflicts ?? previous.conflicts;

  return PlannerSnapshot(
    accountId: previous.accountId,
    version: _nextVersion(previous.version),
    cursor: cursor ?? previous.cursor,
    records: records ?? previous.records,
    outbox: _propagate(
      outbox ?? previous.outbox,
      nextConflicts,
    ),
    conflicts: nextConflicts,
  );
}

bool _sameContent(
  PlannerRecord record,
  bool deleted,
  Map<String, Object?> data,
) {
  return record.deleted == deleted &&
      plannerCanonicalJson(record.data) ==
          plannerCanonicalJson(data);
}

// Pure snapshot transformations.
//
// Persist a returned marked-attempted snapshot BEFORE sending its request.
//
// These functions do not send requests, save snapshots,
// or choose conflict winners.
class PlannerReplica {
  static int cursorOf(PlannerSnapshot snapshot) {
    if (snapshot.cursor.isEmpty) {
      return 0;
    }

    final value = int.tryParse(snapshot.cursor);

    if (value == null ||
        value < 0 ||
        value > plannerMaxSafeInteger ||
        value.toString() != snapshot.cursor) {
      throw const PlannerStorageFailure(
        'Invalid stored sync cursor. Do not reset it.',
      );
    }

    return value;
  }

  static PlannerSyncMutation toWire(
    PlannerMutation mutation,
  ) {
    return PlannerSyncMutation(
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

  static PlannerSnapshot propagateBlocks(
    PlannerSnapshot snapshot,
  ) {
    final outbox = _propagate(
      snapshot.outbox,
      snapshot.conflicts,
    );

    for (var i = 0; i < outbox.length; i++) {
      if (outbox[i].blocked !=
          snapshot.outbox[i].blocked) {
        return _next(
          snapshot,
          outbox: outbox,
        );
      }
    }

    return snapshot;
  }

  static PlannerSnapshot markAttempted(
    PlannerSnapshot snapshot,
    String id,
  ) {
    final ready = _propagate(
      snapshot.outbox,
      snapshot.conflicts,
    );

    final index = ready.indexWhere(
      (mutation) => mutation.id == id,
    );

    if (index < 0) {
      throw const PlannerConcurrentWrite();
    }

    final mutation = ready[index];

    if (mutation.blocked) {
      throw const PlannerStorageFailure(
        'This atomic mutation has an unresolved conflict.',
      );
    }

    toWire(mutation);

    if (mutation.attempted) {
      for (var i = 0; i < ready.length; i++) {
        if (ready[i].blocked !=
            snapshot.outbox[i].blocked) {
          return _next(
            snapshot,
            outbox: ready,
          );
        }
      }

      return snapshot;
    }

    ready[index] = _copyMutation(
      mutation,
      attempted: true,
    );

    return _next(
      snapshot,
      outbox: ready,
    );
  }

  // A 409 contains revision metadata, not full remote payloads.
  //
  // Obtain nonzero conflict payloads with a subsequent authenticated pull.
  // Null remote is used only for server-confirmed absence.
  static PlannerSnapshot reject(
    PlannerSnapshot snapshot,
    String id,
    List<PlannerSyncConflict> rejected,
  ) {
    final index = snapshot.outbox.indexWhere(
      (mutation) => mutation.id == id,
    );

    if (index < 0) {
      throw const PlannerConcurrentWrite();
    }

    final mutation = snapshot.outbox[index];

    if (!mutation.attempted || rejected.isEmpty) {
      throw const PlannerStorageFailure(
        'Invalid rejected mutation state.',
      );
    }

    final expected = {
      for (final write in mutation.writes)
        write.key: write,
    };

    final records = {
      for (final record in snapshot.records)
        record.key: record,
    };

    final conflicts = {
      for (final conflict in snapshot.conflicts)
        conflict.key: conflict,
    };

    final seen = <PlannerRecordKey>{};

    for (final item in rejected) {
      final key = PlannerRecordKey(
        item.collection,
        item.id,
      );

      final write = expected[key];

      if (write == null ||
          !seen.add(key) ||
          item.serverRevision < 0 ||
          item.serverRevision > plannerMaxSafeInteger ||
          item.serverRevision ==
              write.expectedServerRevision) {
        throw const PlannerStorageFailure(
          'Invalid server conflict metadata.',
        );
      }

      if (item.serverRevision == 0) {
        if (item.deleted != null ||
            (records[key]?.serverRevision ?? 0) > 0) {
          throw const PlannerStorageFailure(
            'Server record history changed. '
            'Do not reset local data.',
          );
        }

        conflicts[key] = PlannerConflict(
          key: key,
          remote: null,
        );
      } else if (item.deleted == null) {
        throw const PlannerStorageFailure(
          'Missing remote conflict state.',
        );
      }
    }

    final outbox = List<PlannerMutation>.of(
      snapshot.outbox,
    );

    outbox[index] = _copyMutation(
      mutation,
      blocked: true,
    );

    return _next(
      snapshot,
      outbox: outbox,
      conflicts: conflicts.values.toList(),
    );
  }

  static PlannerSnapshot acknowledge(
    PlannerSnapshot snapshot,
    String id,
    List<PlannerSyncReceipt> receipts, {
    DateTime? observedAtUtc,
  }) {
    final index = snapshot.outbox.indexWhere(
      (mutation) => mutation.id == id,
    );

    if (index < 0) {
      throw const PlannerConcurrentWrite();
    }

    final mutation = snapshot.outbox[index];

    if (!mutation.attempted ||
        receipts.length != mutation.writes.length) {
      throw const PlannerStorageFailure(
        'Invalid sync acknowledgement.',
      );
    }

    final expected = {
      for (final write in mutation.writes)
        write.key: write,
    };

    final accepted = <PlannerRecordKey, int>{};

    for (final receipt in receipts) {
      final key = PlannerRecordKey(
        receipt.collection,
        receipt.id,
      );

      final write = expected[key];

      if (write == null ||
          accepted.containsKey(key) ||
          receipt.serverRevision <=
              write.expectedServerRevision ||
          receipt.serverRevision >
              plannerMaxSafeInteger) {
        throw const PlannerStorageFailure(
          'Invalid acknowledged server revision.',
        );
      }

      accepted[key] = receipt.serverRevision;
    }

    final records = {
      for (final record in snapshot.records)
        record.key: record,
    };

    final conflicts = {
      for (final conflict in snapshot.conflicts)
        conflict.key: conflict,
    };

    final remaining = List<PlannerMutation>.of(
      snapshot.outbox,
    )..removeAt(index);

    final pendingKeys = {
      for (final item in remaining)
        ...item.writes.map((write) => write.key),
    };

    final observed = (
      observedAtUtc ?? DateTime.now()
    ).toUtc();

    for (final write in mutation.writes) {
      final old = records[write.key];
      final revision = accepted[write.key]!;

      if (old == null ||
          old.localRevision < write.localRevision) {
        throw const PlannerStorageFailure(
          'Acknowledgement references missing local history.',
        );
      }

      // Preserve edits made while this request was in flight.
      if (old.localRevision == write.localRevision &&
          !_sameContent(
            old,
            write.deleted,
            write.data,
          )) {
        throw const PlannerStorageFailure(
          'Local write identity/content mismatch.',
        );
      }

      if (old.localRevision > write.localRevision &&
          old.serverRevision <= revision &&
          !pendingKeys.contains(write.key) &&
          !_sameContent(
            old,
            write.deleted,
            write.data,
          )) {
        conflicts[write.key] = PlannerConflict(
          key: write.key,
          remote: PlannerRecord(
            key: write.key,
            serverRevision: revision,
            localRevision: 0,
            updatedAtUtc: observed,
            deleted: write.deleted,
            data: write.data,
          ),
        );
      }

      if (revision > old.serverRevision) {
        records[write.key] = PlannerRecord(
          key: old.key,
          serverRevision: revision,
          localRevision: old.localRevision,
          updatedAtUtc: old.updatedAtUtc,
          deleted: old.deleted,
          data: old.data,
        );
      }
    }

    final outbox = remaining.map((item) {
      // Never rewrite an attempted request.
      if (item.attempted) {
        return item;
      }

      var changed = false;

      final writes = item.writes.map((write) {
        final revision = accepted[write.key];

        if (revision == null ||
            revision <= write.expectedServerRevision) {
          return write;
        }

        changed = true;

        return PlannerWrite(
          key: write.key,
          expectedServerRevision: revision,
          localRevision: write.localRevision,
          deleted: write.deleted,
          data: write.data,
        );
      }).toList();

      return changed
          ? _copyMutation(item, writes: writes)
          : item;
    }).toList();

    return _next(
      snapshot,
      records: records.values.toList(),
      outbox: outbox,
      conflicts: conflicts.values.toList(),
    );
  }

  static PlannerSnapshot mergePage(
    PlannerSnapshot snapshot,
    PlannerSyncPage page, {
    required int requestedCursor,
    bool rescan = false,
    DateTime? observedAtUtc,
  }) {
    final savedCursor = cursorOf(snapshot);

    if (requestedCursor < 0 ||
        requestedCursor > plannerMaxSafeInteger ||
        (!rescan && requestedCursor != savedCursor)) {
      throw const PlannerConcurrentWrite();
    }

    if (page.head < savedCursor ||
        page.cursor < requestedCursor ||
        page.cursor > page.head ||
        page.head > plannerMaxSafeInteger ||
        (page.hasMore && page.cursor >= page.head)) {
      throw const PlannerStorageFailure(
        'Server cursor/history mismatch. '
        'Do not reset local data.',
      );
    }

    if (snapshot.records.any(
      (record) => record.serverRevision > page.head,
    )) {
      // A newer acknowledgement may have arrived after this pull began.
      throw const PlannerConcurrentWrite();
    }

    final records = {
      for (final record in snapshot.records)
        record.key: record,
    };

    final conflicts = {
      for (final conflict in snapshot.conflicts)
        conflict.key: conflict,
    };

    final dirty = {
      ...conflicts.keys,
      for (final item in snapshot.outbox)
        ...item.writes.map((write) => write.key),
    };

    final blockedKeys = {
      for (final item in snapshot.outbox.where(
        (item) => item.blocked,
      ))
        ...item.writes.map((write) => write.key),
    };

    final now = (
      observedAtUtc ?? DateTime.now()
    ).toUtc();

    var previousRevision = requestedCursor;
    final seen = <PlannerRecordKey>{};

    for (final item in page.records) {
      final key = PlannerRecordKey(
        item.collection,
        item.id,
      );

      if (!seen.add(key) ||
          item.serverRevision <= previousRevision ||
          item.serverRevision > page.cursor) {
        throw const PlannerStorageFailure(
          'Invalid remote record ordering.',
        );
      }

      previousRevision = item.serverRevision;
      final old = records[key];

      if (old != null &&
          item.serverRevision < old.serverRevision) {
        continue;
      }

      if (old != null && dirty.contains(key)) {
        if (item.serverRevision > old.serverRevision ||
            blockedKeys.contains(key) ||
            conflicts.containsKey(key)) {
          final previousRemote = conflicts[key]?.remote;

          if (previousRemote == null ||
              item.serverRevision >=
                  previousRemote.serverRevision) {
            conflicts[key] = PlannerConflict(
              key: key,
              remote: PlannerRecord(
                key: key,
                serverRevision: item.serverRevision,
                localRevision: 0,
                updatedAtUtc: now,
                deleted: item.deleted,
                data: item.data,
              ),
            );
          }
        }

        continue;
      }

      final same = old != null &&
          _sameContent(
            old,
            item.deleted,
            item.data,
          );

      if (old != null &&
          item.serverRevision == old.serverRevision) {
        if (!same) {
          // Equal revision with different content is not a winner.
          conflicts[key] = PlannerConflict(
            key: key,
            remote: PlannerRecord(
              key: key,
              serverRevision: item.serverRevision,
              localRevision: 0,
              updatedAtUtc: now,
              deleted: item.deleted,
              data: item.data,
            ),
          );
        }

        continue;
      }

      records[key] = PlannerRecord(
        key: key,
        serverRevision: item.serverRevision,
        localRevision: old == null
            ? 1
            : (
                same
                    ? old.localRevision
                    : _nextVersion(old.localRevision)
              ),
        updatedAtUtc: same
            ? old!.updatedAtUtc
            : now,
        deleted: item.deleted,
        data: item.data,
      );
    }

    if (previousRevision != page.cursor ||
        (page.hasMore && page.records.isEmpty) ||
        (!page.hasMore && page.cursor != page.head)) {
      throw const PlannerStorageFailure(
        'Invalid sync page boundary.',
      );
    }

    final nextCursor =
        rescan && savedCursor > page.cursor
            ? savedCursor
            : page.cursor;

    return _next(
      snapshot,
      records: records.values.toList(),
      conflicts: conflicts.values.toList(),
      cursor: '$nextCursor',
    );
  }
}