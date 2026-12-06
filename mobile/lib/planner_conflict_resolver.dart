import 'dart:collection';

import 'planner_account_coordinator.dart';
import 'planner_models.dart';
import 'planner_replica.dart';
import 'planner_repository.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';
import 'planner_sync_coordinator.dart';

enum PlannerConflictChoice {
  keepLocal,
  useRemote,
}

int _incrementConflictRevision(int value) {
  if (value < 0 || value >= plannerMaxSafeInteger) {
    throw const PlannerStorageFailure(
      'Conflict resolution revision limit reached.',
    );
  }

  return value + 1;
}

Set<PlannerRecordKey> _component(
  PlannerSnapshot snapshot,
  Iterable<PlannerRecordKey> seeds,
) {
  final watchers =
      <PlannerRecordKey, List<PlannerMutation>>{};

  for (final mutation in snapshot.outbox) {
    for (final write in mutation.writes) {
      watchers
          .putIfAbsent(
            write.key,
            () => <PlannerMutation>[],
          )
          .add(mutation);
    }
  }

  final keys = seeds.toSet();
  final queue = Queue<PlannerRecordKey>.of(keys);
  final visitedMutations = <String>{};

  while (queue.isNotEmpty) {
    final key = queue.removeFirst();

    for (
      final mutation
          in watchers[key] ?? const <PlannerMutation>[]
    ) {
      if (!visitedMutations.add(mutation.id)) {
        continue;
      }

      for (final write in mutation.writes) {
        if (keys.add(write.key)) {
          queue.add(write.key);
        }
      }
    }
  }

  return keys;
}

class PlannerConflictReview {
  final String accountId;
  final int snapshotVersion;
  final List<PlannerRecord> local;
  final List<PlannerConflict> remote;
  final PlannerConflictResolver _owner;

  PlannerConflictReview._({
    required this.accountId,
    required this.snapshotVersion,
    required List<PlannerRecord> local,
    required List<PlannerConflict> remote,
    required PlannerConflictResolver owner,
  }) : local = List<PlannerRecord>.unmodifiable(local),
       remote = List<PlannerConflict>.unmodifiable(remote),
       _owner = owner;

  @override
  String toString() {
    return 'PlannerConflictReview(redacted)';
  }
}

// Explicit conflict resolution, never an automatic winner.
//
// prepare() closes/drains the supplied sync coordinator, settles previously
// attempted requests using their ORIGINAL IDs, then performs an authenticated
// full rescan. Null remote means absence confirmed by that completed rescan.
//
// The UI must show ALL records in the returned dependency component before
// applying one choice to the group. No splitting atomic finance transactions.
//
// IMPORTANT: after this workflow, including failure/cancel, reopen the runtime
// workspace before syncing again: its old sync coordinator is closed.
//
// The app controller must serialize this workflow against account switching.
class PlannerConflictResolver {
  final PlannerRepository repository;
  final PlannerAccountCoordinator accounts;
  final PlannerSyncApi api;
  final PlannerSyncCoordinator sync;

  Future<void> _tail = Future<void>.value();

  PlannerConflictResolver({
    required this.repository,
    required this.accounts,
    required this.api,
    required this.sync,
  }) {
    if (!identical(sync.repository, repository) ||
        !identical(sync.accounts, accounts) ||
        !identical(sync.api, api)) {
      throw const PlannerStorageFailure(
        'Conflict resolver binding mismatch.',
      );
    }
  }

  Future<T> _serial<T>(
    Future<T> Function() operation,
  ) {
    final result = _tail.then<T>(
      (_) => operation(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<String> _token() async {
    final session = await accounts.onlineSession(
      repository.accountId,
    );

    if (session == null) {
      throw const PlannerSyncFailure(
        PlannerSyncFailureKind.authenticationRequired,
      );
    }

    return session.accessToken;
  }

  Future<PlannerConflictReview> prepare(
    PlannerRecordKey key, {
    int maxPages = 1000,
  }) {
    return _serial(() async {
      if (maxPages < 1 || maxPages > 10000) {
        throw const FormatException(
          'Invalid conflict rescan work limit.',
        );
      }

      await sync.close();

      final initial = await repository.update(
        PlannerReplica.propagateBlocks,
      );

      final hasConflict =
          initial.conflicts.any(
            (item) => item.key == key,
          ) ||
          initial.outbox.any(
            (item) =>
                item.blocked &&
                item.writes.any(
                  (write) => write.key == key,
                ),
          );

      if (!hasConflict) {
        throw const PlannerStorageFailure(
          'This record has no unresolved conflict.',
        );
      }

      var keys = _component(initial, [key]);
      final settled = <String>{};

      while (true) {
        final current = await repository.read();
        keys = _component(current, keys);

        if (keys.length > plannerMaxBatchWrites) {
          throw const PlannerStorageFailure(
            'Conflict group exceeds one atomic sync batch. '
            'Do not split it.',
          );
        }

        PlannerMutation? pending;

        for (final mutation in current.outbox) {
          if (mutation.attempted &&
              !settled.contains(mutation.id) &&
              mutation.writes.any(
                (write) => keys.contains(write.key),
              )) {
            pending = mutation;
            break;
          }
        }

        if (pending == null) {
          break;
        }

        // A blocked request may still have an ambiguous prior outcome.
        // Replay before allowing replacement/discard of its local intent.
        final result = await api.push(
          mutation: PlannerReplica.toWire(pending),
          accessToken: await _token(),
        );

        final id = pending.id;

        if (result.hasConflicts) {
          await repository.update(
            (snapshot) => PlannerReplica.reject(
              snapshot,
              id,
              result.conflicts,
            ),
          );

          settled.add(id);
        } else {
          await repository.update(
            (snapshot) => PlannerReplica.acknowledge(
              snapshot,
              id,
              result.applied,
            ),
          );
        }
      }

      final remote =
          <PlannerRecordKey, PlannerRecord>{};

      var cursor = 0;
      var completed = false;

      for (
        var pageIndex = 0;
        pageIndex < maxPages;
        pageIndex++
      ) {
        final requested = cursor;

        final page = await api.pull(
          cursor: requested,
          accessToken: await _token(),
        );

        final observed = DateTime.now().toUtc();

        for (final item in page.records) {
          final remoteKey = PlannerRecordKey(
            item.collection,
            item.id,
          );

          remote[remoteKey] = PlannerRecord(
            key: remoteKey,
            serverRevision: item.serverRevision,
            localRevision: 0,
            updatedAtUtc: observed,
            deleted: item.deleted,
            data: item.data,
          );
        }

        await repository.update(
          (snapshot) => PlannerReplica.mergePage(
            snapshot,
            page,
            requestedCursor: requested,
            rescan: true,
            observedAtUtc: observed,
          ),
        );

        cursor = page.cursor;

        if (!page.hasMore) {
          completed = true;
          break;
        }
      }

      if (!completed) {
        throw const PlannerStorageFailure(
          'Conflict rescan incomplete. '
          'Increase maxPages; do not choose a winner.',
        );
      }

      final snapshot = await repository.read();
      keys = _component(snapshot, keys);

      if (keys.length > plannerMaxBatchWrites ||
          snapshot.outbox.any(
            (item) =>
                item.attempted &&
                !settled.contains(item.id) &&
                item.writes.any(
                  (write) => keys.contains(write.key),
                ),
          )) {
        throw const PlannerConcurrentWrite();
      }

      final records = {
        for (final item in snapshot.records)
          item.key: item,
      };

      final ordered = keys.toList()
        ..sort((a, b) {
          final collection = a.collection.compareTo(
            b.collection,
          );

          return collection != 0
              ? collection
              : a.id.compareTo(b.id);
        });

      final localRecords = <PlannerRecord>[];
      final remoteRecords = <PlannerConflict>[];

      for (final affected in ordered) {
        final local = records[affected];
        final server = remote[affected];

        if (local == null ||
            (server?.serverRevision ?? 0) <
                local.serverRevision) {
          throw const PlannerStorageFailure(
            'Conflict history is incomplete. '
            'Do not reset local records.',
          );
        }

        localRecords.add(local);

        remoteRecords.add(
          PlannerConflict(
            key: affected,
            remote: server,
          ),
        );
      }

      return PlannerConflictReview._(
        accountId: snapshot.accountId,
        snapshotVersion: snapshot.version,
        local: localRecords,
        remote: remoteRecords,
        owner: this,
      );
    });
  }

  Future<PlannerSnapshot> apply({
    required PlannerConflictReview review,
    required PlannerConflictChoice choice,
  }) {
    return _serial(() async {
      if (!identical(review._owner, this) ||
          review.accountId != repository.accountId) {
        throw const PlannerStorageFailure(
          'Conflict review belongs to another workspace.',
        );
      }

      return repository.update((snapshot) {
        if (snapshot.version != review.snapshotVersion) {
          throw const PlannerConcurrentWrite();
        }

        final keys = review.local
            .map((item) => item.key)
            .toSet();

        final connected = _component(
          snapshot,
          keys,
        );

        if (keys.isEmpty ||
            connected.length != keys.length ||
            !connected.containsAll(keys)) {
          throw const PlannerConcurrentWrite();
        }

        final records = {
          for (final item in snapshot.records)
            item.key: item,
        };

        final servers = {
          for (final item in review.remote)
            item.key: item.remote,
        };

        final writes = <PlannerWrite>[];
        final now = DateTime.now().toUtc();

        for (final key in keys) {
          final old = records[key];

          if (old == null || !servers.containsKey(key)) {
            throw const PlannerConcurrentWrite();
          }

          final server = servers[key];
          final serverRevision =
              server?.serverRevision ?? 0;

          if (serverRevision < old.serverRevision) {
            throw const PlannerConcurrentWrite();
          }

          final useLocal =
              choice == PlannerConflictChoice.keepLocal;

          final deleted = useLocal
              ? old.deleted
              : (server?.deleted ?? true);

          final data = useLocal
              ? old.data
              : (
                  server?.data ??
                  const <String, Object?>{}
                );

          final record = PlannerRecord(
            key: key,
            serverRevision: serverRevision,
            localRevision: _incrementConflictRevision(
              old.localRevision,
            ),
            updatedAtUtc: now,
            deleted: deleted,
            data: data,
          );

          records[key] = record;

          if (useLocal) {
            writes.add(
              PlannerWrite(
                key: key,
                expectedServerRevision: serverRevision,
                localRevision: record.localRevision,
                deleted: deleted,
                data: data,
              ),
            );
          }
        }

        // Remove complete connected batches.
        // Never rewrite an attempted request body.
        final outbox = snapshot.outbox
            .where(
              (item) => !item.writes.any(
                (write) => keys.contains(write.key),
              ),
            )
            .toList();

        if (writes.isNotEmpty) {
          final mutation = PlannerMutation(
            id: plannerNewId(),
            deviceId: repository.deviceId,
            createdAtUtc: now,
            writes: writes,
          );

          PlannerReplica.toWire(mutation);
          outbox.add(mutation);
        }

        return PlannerSnapshot(
          accountId: snapshot.accountId,
          version: _incrementConflictRevision(
            snapshot.version,
          ),
          cursor: snapshot.cursor,
          records: records.values.toList(),
          outbox: outbox,
          conflicts: snapshot.conflicts
              .where(
                (item) => !keys.contains(item.key),
              )
              .toList(),
        );
      });
    });
  }
}