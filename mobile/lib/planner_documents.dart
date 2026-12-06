import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';

enum PlannerArea {
  today,
  goals,
  month,
  progress,
  weekly,
  review,
  finance,
  period,
  challenge,
  settings,
  timer,
}

int _increment(int value) {
  if (value < 0 || value >= plannerMaxSafeInteger) {
    throw const PlannerStorageFailure(
      'Document revision limit reached.',
    );
  }
  return value + 1;
}

class PlannerDocument {
  final PlannerArea area;
  final String id;
  final int localRevision;
  final int serverRevision;
  final DateTime updatedAtUtc;
  final bool deleted;
  final Map<String, Object?> data;

  PlannerDocument._(this.area, PlannerRecord record)
      : id = record.key.id,
        localRevision = record.localRevision,
        serverRevision = record.serverRevision,
        updatedAtUtc = record.updatedAtUtc,
        deleted = record.deleted,
        data = record.deleted
            ? const <String, Object?>{}
            : _payload(record);

  static Map<String, Object?> _payload(
    PlannerRecord record,
  ) {
    final envelope = record.data;
    final value = envelope['value'];

    if (envelope.length != 2 ||
        envelope['schema'] is! int ||
        envelope['schema'] != 1 ||
        value is! Map<String, Object?>) {
      throw const PlannerStorageFailure(
        'Unsupported document format. '
        'Do not overwrite stored data.',
      );
    }

    return value;
  }

  @override
  String toString() => 'PlannerDocument(redacted)';
}

// Account-bound document persistence; no widget/global in-memory fallback.
// Each document uses a stable record key and an explicit format version.
// Callers must retain the returned localRevision for their next write.
class PlannerDocuments {
  final PlannerRepository repository;

  PlannerDocuments({required this.repository});

  PlannerRecordKey _key(
    PlannerArea area,
    String id,
  ) =>
      PlannerRecordKey(
        'planner.${area.name}.v1',
        id,
      );

  Future<PlannerDocument?> read(
    PlannerArea area,
    String id,
  ) async {
    final key = _key(area, id);
    final snapshot = await repository.read();

    for (final record in snapshot.records) {
      if (record.key == key) {
        return PlannerDocument._(area, record);
      }
    }

    return null;
  }

  Future<List<PlannerDocument>> list(
    PlannerArea area, {
    bool includeDeleted = false,
  }) async {
    final collection = _key(area, 'probe').collection;
    final snapshot = await repository.read();
    final result = <PlannerDocument>[];

    for (final record in snapshot.records) {
      if (record.key.collection == collection &&
          (includeDeleted || !record.deleted)) {
        result.add(
          PlannerDocument._(area, record),
        );
      }
    }

    result.sort(
      (a, b) => a.id.compareTo(b.id),
    );

    return List<PlannerDocument>.unmodifiable(
      result,
    );
  }

  // expectedLocalRevision=0 means this key has never existed.
  // A deleted key still has a revision: read it before restoring it.
  Future<PlannerDocument> save({
    required PlannerArea area,
    required String id,
    required int expectedLocalRevision,
    required Map<String, Object?> data,
  }) {
    return _write(
      area: area,
      id: id,
      expectedLocalRevision: expectedLocalRevision,
      deleted: false,
      data: data,
    );
  }

  Future<PlannerDocument> remove({
    required PlannerArea area,
    required String id,
    required int expectedLocalRevision,
  }) {
    return _write(
      area: area,
      id: id,
      expectedLocalRevision: expectedLocalRevision,
      deleted: true,
      data: const {},
    );
  }

  Future<PlannerDocument> _write({
    required PlannerArea area,
    required String id,
    required int expectedLocalRevision,
    required bool deleted,
    required Map<String, Object?> data,
  }) async {
    final key = _key(area, id);

    if (expectedLocalRevision < 0 ||
        expectedLocalRevision > plannerMaxSafeInteger) {
      throw const FormatException(
        'Invalid expected document revision.',
      );
    }

    // Freeze and validate caller data BEFORE waiting for the repository queue.
    final frozen = PlannerSyncWrite(
      collection: key.collection,
      id: key.id,
      expectedServerRevision: 0,
      deleted: deleted,
      data: deleted
          ? const {}
          : {
              'schema': 1,
              'value': data,
            },
    ).data;

    final snapshot = await repository.update(
      (previous) {
        final records = {
          for (final record in previous.records)
            record.key: record,
        };

        final old = records[key];

        if ((old?.localRevision ?? 0) !=
            expectedLocalRevision) {
          throw const PlannerConcurrentWrite();
        }

        if (old == null && deleted) {
          throw const PlannerStorageFailure(
            'Cannot remove a missing document.',
          );
        }

        // Validate existing schema even when proposing replacement.
        if (old != null && !old.deleted) {
          PlannerDocument._(area, old);
        }

        if (old != null &&
            old.deleted == deleted &&
            plannerCanonicalJson(old.data) ==
                plannerCanonicalJson(frozen)) {
          return previous;
        }

        final revision = _increment(
          old?.localRevision ?? 0,
        );

        final now = DateTime.now().toUtc();

        final record = PlannerRecord(
          key: key,
          serverRevision: old?.serverRevision ?? 0,
          localRevision: revision,
          updatedAtUtc: now,
          deleted: deleted,
          data: frozen,
        );

        final write = PlannerWrite(
          key: key,
          expectedServerRevision: record.serverRevision,
          localRevision: revision,
          deleted: deleted,
          data: frozen,
        );

        final blocked = previous.conflicts.any(
              (item) => item.key == key,
            ) ||
            previous.outbox.any(
              (item) =>
                  item.blocked &&
                  item.writes.any(
                    (pending) => pending.key == key,
                  ),
            );

        final mutation = PlannerMutation(
          id: plannerNewId(),
          deviceId: repository.deviceId,
          createdAtUtc: now,
          writes: [write],
          blocked: blocked,
        );

        // Validate the exact wire projection before saving locally.
        PlannerSyncMutation(
          id: mutation.id,
          writes: [
            PlannerSyncWrite(
              collection: key.collection,
              id: key.id,
              expectedServerRevision: record.serverRevision,
              deleted: deleted,
              data: frozen,
            ),
          ],
        );

        records[key] = record;

        return PlannerSnapshot(
          accountId: previous.accountId,
          version: _increment(previous.version),
          cursor: previous.cursor,
          records: records.values.toList(),
          outbox: [
            ...previous.outbox,
            mutation,
          ],
          conflicts: previous.conflicts,
        );
      },
    );

    return PlannerDocument._(
      area,
      snapshot.records.singleWhere(
        (record) => record.key == key,
      ),
    );
  }
}