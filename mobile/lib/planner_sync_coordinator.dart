import 'planner_account_coordinator.dart';
import 'planner_models.dart';
import 'planner_replica.dart';
import 'planner_repository.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';

class PlannerSyncRun {
  final int acknowledged;
  final int downloaded;
  final int pending;
  final int blocked;
  final int conflicts;
  final bool pushLimitReached;

  const PlannerSyncRun({
    required this.acknowledged,
    required this.downloaded,
    required this.pending,
    required this.blocked,
    required this.conflicts,
    required this.pushLimitReached,
  });
}

// One coordinator per account repository. No timer or automatic retry.
// A failed/ambiguous request remains attempted with the SAME mutation ID.
// Call synchronize again explicitly after checking connectivity/login.
class PlannerSyncCoordinator {
  final PlannerRepository repository;
  final PlannerAccountCoordinator accounts;
  final PlannerSyncApi api;

  Future<PlannerSyncRun>? _running;
  bool _closing = false;
  Future<void>? _closeFuture;

  PlannerSyncCoordinator({
    required this.repository,
    required this.accounts,
    required this.api,
  }) {
    final server = api.client.baseUri.replace(
      path: api.client.baseUri.path.replaceFirst(RegExp(r'/+$'), ''),
    );

    if (server != accounts.server ||
        !identical(repository.storage, accounts.storage)) {
      throw const PlannerStorageFailure(
        'Sync account/server/storage binding mismatch.',
      );
    }
  }

  // Parallel UI requests share one run rather than duplicate network writes.
  Future<PlannerSyncRun> synchronize({
    int maxPushes = 100,
    int maxPages = 1000,
  }) {
    if (_closing) {
      return Future<PlannerSyncRun>.error(
        const PlannerStorageFailure('The sync coordinator is closed.'),
      );
    }

    if (maxPushes < 1 ||
        maxPushes > 10000 ||
        maxPages < 1 ||
        maxPages > 10000) {
      return Future<PlannerSyncRun>.error(
        const FormatException('Invalid synchronization work limit.'),
      );
    }

    final existing = _running;
    if (existing != null) return existing;

    final result = _run(maxPushes, maxPages);
    _running = result;

    result.then<void>(
      (_) {
        _running = null;
      },
      onError: (Object _, StackTrace __) {
        _running = null;
      },
    );

    return result;
  }

  Future<String> _token() async {
    // Read online credentials only on an explicit sync operation.
    // Missing/expired credentials never delete records or expire a purchase.
    final session = await accounts.onlineSession(repository.accountId);

    if (session == null) {
      throw const PlannerSyncFailure(
        PlannerSyncFailureKind.authenticationRequired,
      );
    }

    return session.accessToken;
  }

  Future<PlannerSyncRun> _run(
    int maxPushes,
    int maxPages,
  ) async {
    var acknowledged = 0;
    var downloaded = 0;
    var mustRescan = false;

    await repository.update(PlannerReplica.propagateBlocks);

    for (var count = 0; count < maxPushes; count++) {
      final snapshot = await repository.read();
      PlannerMutation? selected;

      // Recover an ambiguous attempted request before sending new requests.
      for (final mutation in snapshot.outbox) {
        if (mutation.attempted && !mutation.blocked) {
          selected = mutation;
          break;
        }
      }

      if (selected == null) {
        for (final mutation in snapshot.outbox) {
          if (!mutation.blocked) {
            selected = mutation;
            break;
          }
        }
      }

      if (selected == null) break;

      final token = await _token();
      final id = selected.id;

      // This save must finish successfully BEFORE any HTTP push starts.
      final marked = await repository.update(
        (current) => PlannerReplica.markAttempted(current, id),
      );

      final mutation = marked.outbox.singleWhere(
        (item) => item.id == id,
      );

      final result = await api.push(
        mutation: PlannerReplica.toWire(mutation),
        accessToken: token,
      );

      if (result.hasConflicts) {
        // Reject the entire atomic batch, not just its conflicting keys.
        await repository.update(
          (current) => PlannerReplica.reject(
            current,
            id,
            result.conflicts,
          ),
        );

        mustRescan = true;
      } else {
        await repository.update(
          (current) => PlannerReplica.acknowledge(
            current,
            id,
            result.applied,
          ),
        );

        acknowledged++;
      }
    }

    final beforePull = await repository.read();

    // Reject metadata lacks payloads. A restart must also recover them.
    mustRescan = mustRescan ||
        beforePull.outbox.any((item) => item.blocked);

    var cursor = mustRescan
        ? 0
        : PlannerReplica.cursorOf(beforePull);

    var completed = false;

    for (var count = 0; count < maxPages; count++) {
      final token = await _token();
      final requested = cursor;

      final page = await api.pull(
        cursor: requested,
        accessToken: token,
      );

      // Merge into freshly loaded state, preserving concurrent local edits.
      // Records, conflicts, block flags and cursor share one durable CAS.
      await repository.update(
        (current) => PlannerReplica.mergePage(
          current,
          page,
          requestedCursor: requested,
          rescan: mustRescan,
        ),
      );

      downloaded += page.records.length;
      cursor = page.cursor;

      if (!page.hasMore) {
        completed = true;
        break;
      }
    }

    if (!completed) {
      // Already saved pages stay valid. Never rewind the durable cursor.
      // A blocked rescan restarts at zero on the next explicit invocation.
      throw const PlannerStorageFailure(
        'Sync page limit reached. '
        'Increase maxPages and synchronize again.',
      );
    }

    final finalSnapshot = await repository.read();

    final blocked = finalSnapshot.outbox
        .where((item) => item.blocked)
        .length;

    return PlannerSyncRun(
      acknowledged: acknowledged,
      downloaded: downloaded,
      pending: finalSnapshot.outbox.length,
      blocked: blocked,
      conflicts: finalSnapshot.conflicts.length,
      pushLimitReached: finalSnapshot.outbox.any(
        (item) => !item.blocked,
      ),
    );
  }

  // Wait for an in-flight request; do not close shared storage/HTTP clients.
  Future<void> close() {
    final existing = _closeFuture;
    if (existing != null) return existing;

    _closing = true;
    final running = _running;

    final result = running == null
        ? Future<void>.value()
        : running.then<void>(
            (_) {},
            onError: (Object _, StackTrace __) {},
          );

    _closeFuture = result;
    return result;
  }
}