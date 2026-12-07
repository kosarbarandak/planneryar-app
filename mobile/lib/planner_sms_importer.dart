import 'planner_bank_sms_parser.dart';
import 'planner_documents.dart';
import 'planner_models.dart';
import 'planner_storage.dart';

enum PlannerSmsImportKind {
  imported,
  alreadyPresent,
  unsupported,
}

class PlannerSmsImportResult {
  final PlannerSmsImportKind kind;
  final String? documentId;
  final bool deleted;

  const PlannerSmsImportResult._(
    this.kind, {
    this.documentId,
    this.deleted = false,
  });

  @override
  String toString() {
    return 'PlannerSmsImportResult(${kind.name})';
  }
}

// Imports through the SAME account repository/outbox as other finance data.
//
// Native source IDs must be stable UUIDs assigned once per received message,
// retained across queue retries, and never regenerated per import attempt.
//
// Do not derive this ID from an inbox row number or phone/account identifier.
class PlannerSmsImporter {
  final PlannerDocuments documents;
  final PlannerBankSmsParser parser;

  PlannerSmsImporter({
    required this.documents,
    required this.parser,
  });

  static final RegExp _source = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  Future<PlannerSmsImportResult> importMessage({
    required String sourceId,
    required String sender,
    required String body,
    required DateTime receivedAtUtc,
  }) async {
    if (_source.stringMatch(sourceId) != sourceId) {
      throw const FormatException(
        'A stable native SMS UUID is required.',
      );
    }

    final canonicalId = sourceId.toLowerCase();
    final id = 'sms.$canonicalId';

    final parsed = parser.parse(
      sourceId: canonicalId,
      sender: sender,
      body: body,
      receivedAtUtc: receivedAtUtc,
    );

    if (parsed == null) {
      return const PlannerSmsImportResult._(
        PlannerSmsImportKind.unsupported,
      );
    }

    final existing = await documents.read(
      PlannerArea.finance,
      id,
    );

    if (existing != null) {
      return _duplicate(existing, parsed);
    }

    try {
      final saved = await documents.save(
        area: PlannerArea.finance,
        id: id,
        expectedLocalRevision: 0,
        data: {
          'kind': 'sms_transaction',
          'sms': parsed.toJson(),
          'categoryId': null,
          'accountId': null,
          'note': '',
        },
      );

      return PlannerSmsImportResult._(
        PlannerSmsImportKind.imported,
        documentId: saved.id,
      );
    } on PlannerConcurrentWrite {
      // Another import may have won the local CAS. Verify, never overwrite.
      // Other failures, including uncertain durable writes, remain errors.
      final concurrent = await documents.read(
        PlannerArea.finance,
        id,
      );

      if (concurrent == null) rethrow;

      return _duplicate(concurrent, parsed);
    }
  }

  PlannerSmsImportResult _duplicate(
    PlannerDocument existing,
    PlannerBankSms parsed,
  ) {
    // A user-deleted SMS transaction must not silently reappear on replay.
    if (!existing.deleted) {
      if (existing.data['kind'] != 'sms_transaction' ||
          plannerCanonicalJson(existing.data['sms']) !=
              plannerCanonicalJson(parsed.toJson())) {
        throw const PlannerStorageFailure(
          'SMS source identity has different stored content. '
          'Do not overwrite this finance record.',
        );
      }
    }

    // Keep category/account/note edits and existing pending sync unchanged.
    return PlannerSmsImportResult._(
      PlannerSmsImportKind.alreadyPresent,
      documentId: existing.id,
      deleted: existing.deleted,
    );
  }
}