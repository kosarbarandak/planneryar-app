import 'planner_documents.dart';
import 'planner_models.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';

String? _financeReference(Object? value) {
  if (value == null) return null;

  if (value is! String ||
      RegExp(r'^[1-9][0-9]{0,15}$')
              .stringMatch(value) !=
          value) {
    throw const PlannerStorageFailure(
      'Invalid finance reference.',
    );
  }

  final number = int.tryParse(value);

  if (number == null ||
      number > plannerMaxSafeInteger) {
    throw const PlannerStorageFailure(
      'Unsafe finance reference.',
    );
  }

  return value;
}

// BigInt is for calculations/display only.
// NEVER persist a BigInt as a JSON value.
class PlannerFinanceMoney {
  static BigInt rialsForTomans(int tomans) {
    if (tomans.abs() > plannerMaxSafeInteger) {
      throw const FormatException(
        'Unsafe toman amount.',
      );
    }

    return BigInt.from(tomans) * BigInt.from(10);
  }

  static String formatRials(BigInt rials) {
    final absolute = rials.abs();
    final ten = BigInt.from(10);
    final whole = absolute ~/ ten;
    final fraction = absolute % ten;
    final sign = rials.isNegative ? '-' : '';

    return fraction == BigInt.zero
        ? '$sign$whole'
        : '$sign$whole.$fraction';
  }
}

class PlannerFinanceSms {
  final PlannerDocument document;
  final PlannerFinanceAdapter _owner;
  final Map<String, Object?> origin;
  final int amountRials;
  final bool credit;
  final DateTime receivedAtUtc;
  final String sender;
  final String? cardLastFour;
  final String? categoryId;
  final String? accountId;
  final String note;
  final bool hidden;

  PlannerFinanceSms._({
    required this.document,
    required PlannerFinanceAdapter owner,
    required this.origin,
    required this.amountRials,
    required this.credit,
    required this.receivedAtUtc,
    required this.sender,
    required this.cardLastFour,
    required this.categoryId,
    required this.accountId,
    required this.note,
    required this.hidden,
  }) : _owner = owner;

  bool get uncategorized => categoryId == null;

  // Null means fractional tomans.
  // Do not truncate or round into an integer-only UI.
  int? get exactTomans {
    return amountRials % 10 == 0
        ? amountRials ~/ 10
        : null;
  }

  String get tomanText {
    return PlannerFinanceMoney.formatRials(
      BigInt.from(amountRials),
    );
  }

  @override
  String toString() => 'PlannerFinanceSms(redacted)';
}

class PlannerFinanceBundle {
  final PlannerDocument? ledger;
  final List<PlannerFinanceSms> messages;

  PlannerFinanceBundle._(
    this.ledger,
    List<PlannerFinanceSms> messages,
  ) : messages =
          List<PlannerFinanceSms>.unmodifiable(messages);

  @override
  String toString() {
    return 'PlannerFinanceBundle(redacted)';
  }
}

// One finance ledger document preserves linked manual transactions,
// debts/installments/shared expenses/savings/assets in ONE local
// CAS/outbox mutation.
//
// Never save an asset purchase and its cash movement separately.
//
// SMS origins remain independent stable documents.
// Classification changes only their outer editable fields.
class PlannerFinanceAdapter {
  final PlannerDocuments documents;

  static const String ledgerId = 'ledger';

  static const List<String> _collections = [
    'accounts',
    'categories',
    'entries',
    'budgets',
    'goals',
    'debts',
    'shared',
    'assets',
  ];

  PlannerFinanceAdapter({
    required this.documents,
  });

  Map<String, Object?> _validatedState(
    Map<String, Object?> state,
  ) {
    // Strict finite-number/JSON freeze rules match the real sync wire.
    final frozen = PlannerSyncWrite(
      collection: 'planner.finance.v1',
      id: ledgerId,
      expectedServerRevision: 0,
      deleted: false,
      data: state,
    ).data;

    if (frozen.length != _collections.length + 2 ||
        frozen['settings'] is! Map<String, Object?>) {
      throw const PlannerStorageFailure(
        'Unsupported finance state format.',
      );
    }

    var maximumId = 0;

    for (final name in _collections) {
      final items = frozen[name];

      if (items is! List) {
        throw const PlannerStorageFailure(
          'Missing finance collection.',
        );
      }

      final ids = <int>{};

      for (final item in items) {
        if (item is! Map<String, Object?>) {
          throw const PlannerStorageFailure(
            'Invalid finance item.',
          );
        }

        final id = item['id'];

        if (id is! int ||
            id < 1 ||
            id > plannerMaxSafeInteger ||
            !ids.add(id)) {
          throw const PlannerStorageFailure(
            'Invalid/duplicate finance item ID.',
          );
        }

        if (id > maximumId) {
          maximumId = id;
        }
      }
    }

    final nextId = frozen['nextId'];

    if (nextId is! int ||
        nextId <= maximumId ||
        nextId > plannerMaxSafeInteger) {
      throw const PlannerStorageFailure(
        'Invalid finance identifier counter.',
      );
    }

    return frozen;
  }

  Map<String, Object?> stateOf(
    PlannerDocument ledger,
  ) {
    final data = ledger.data;

    if (ledger.area != PlannerArea.finance ||
        ledger.id != ledgerId ||
        ledger.deleted ||
        data['kind'] != 'finance_state' ||
        data['ledgerVersion'] is! int ||
        data['ledgerVersion'] != 1 ||
        data['state'] is! Map<String, Object?>) {
      throw const PlannerStorageFailure(
        'Unsupported finance ledger. '
        'Do not replace it with empty data.',
      );
    }

    return _validatedState(
      data['state'] as Map<String, Object?>,
    );
  }

  PlannerFinanceSms _sms(
    PlannerDocument document,
  ) {
    final data = document.data;
    final origin = data['sms'];

    if (data['kind'] != 'sms_transaction' ||
        origin is! Map<String, Object?> ||
        origin['schema'] is! int ||
        origin['schema'] != 1 ||
        origin['source'] != 'android_sms' ||
        origin['categoryId'] != null) {
      throw const PlannerStorageFailure(
        'Unsupported finance SMS format.',
      );
    }

    final source = origin['sourceId'];
    final amount = origin['amountRials'];
    final direction = origin['direction'];
    final sender = origin['sender'];
    final timestamp = origin['receivedAtUtc'];
    final lastFour = origin['cardLastFour'];
    final note = data['note'];
    final hidden = data['hidden'] ?? false;

    if (source is! String ||
        RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-'
              r'[0-9a-f]{4}-[0-9a-f]{12}$',
            ).stringMatch(source) !=
            source ||
        document.id != 'sms.$source' ||
        amount is! int ||
        amount < 1 ||
        amount > plannerMaxSafeInteger ||
        (direction != 'credit' && direction != 'debit') ||
        sender is! String ||
        sender.trim().isEmpty ||
        sender.length > 200 ||
        sender.contains('\u0000') ||
        timestamp is! String ||
        note is! String ||
        note.length > 2000 ||
        note.contains('\u0000') ||
        hidden is! bool ||
        (lastFour != null &&
            (lastFour is! String ||
                RegExp(r'^[0-9]{4}$')
                        .stringMatch(lastFour) !=
                    lastFour))) {
      throw const PlannerStorageFailure(
        'Invalid finance SMS data.',
      );
    }

    final date = DateTime.tryParse(timestamp);

    if (date == null ||
        !date.isUtc ||
        date.millisecondsSinceEpoch <= 0 ||
        date.toIso8601String() != timestamp) {
      throw const PlannerStorageFailure(
        'Invalid finance SMS timestamp.',
      );
    }

    return PlannerFinanceSms._(
      document: document,
      owner: this,
      origin: origin,
      amountRials: amount,
      credit: direction == 'credit',
      receivedAtUtc: date,
      sender: sender,
      cardLastFour: lastFour as String?,
      categoryId: _financeReference(
        data['categoryId'],
      ),
      accountId: _financeReference(
        data['accountId'],
      ),
      note: note,
      hidden: hidden,
    );
  }

  // One snapshot read, not separate ledger/SMS reads.
  Future<PlannerFinanceBundle> read() async {
    final all = await documents.list(
      PlannerArea.finance,
      includeDeleted: true,
    );

    PlannerDocument? ledger;
    final messages = <PlannerFinanceSms>[];

    for (final document in all) {
      if (document.id == ledgerId) {
        stateOf(document);
        ledger = document;
      } else if (!document.deleted) {
        if (document.data['kind'] != 'sms_transaction') {
          throw const PlannerStorageFailure(
            'Unknown finance document. '
            'Do not discard or overwrite it.',
          );
        }

        messages.add(_sms(document));
      }
    }

    messages.sort((a, b) {
      final date = b.receivedAtUtc.compareTo(
        a.receivedAtUtc,
      );

      return date != 0
          ? date
          : a.document.id.compareTo(
              b.document.id,
            );
    });

    return PlannerFinanceBundle._(
      ledger,
      messages,
    );
  }

  Future<PlannerDocument> saveLedger({
    required int expectedLocalRevision,
    required Map<String, Object?> state,
  }) {
    final validated = _validatedState(state);

    return documents.save(
      area: PlannerArea.finance,
      id: ledgerId,
      expectedLocalRevision: expectedLocalRevision,
      data: {
        'kind': 'finance_state',
        'ledgerVersion': 1,
        'state': validated,
      },
    );
  }

  // Explicit fields, including null to clear a reference.
  // Hiding is reversible and retains origin/history.
  Future<PlannerFinanceSms> classifySms({
    required PlannerFinanceSms message,
    required String? categoryId,
    required String? accountId,
    required String note,
    required bool hidden,
  }) async {
    final original = message.document;

    if (!identical(message._owner, this) ||
        original.area != PlannerArea.finance ||
        original.id !=
            'sms.${message.origin['sourceId']}' ||
        original.deleted) {
      throw const PlannerStorageFailure(
        'Invalid SMS classification target.',
      );
    }

    _financeReference(categoryId);
    _financeReference(accountId);

    if (note.length > 2000 ||
        note.contains('\u0000')) {
      throw const FormatException(
        'Invalid finance SMS note.',
      );
    }

    final saved = await documents.save(
      area: PlannerArea.finance,
      id: original.id,
      expectedLocalRevision: original.localRevision,
      data: {
        ...original.data,
        'categoryId': categoryId,
        'accountId': accountId,
        'note': note,
        'hidden': hidden,
      },
    );

    return _sms(saved);
  }
}