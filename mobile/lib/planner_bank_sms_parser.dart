import 'planner_models.dart' show plannerMaxSafeInteger;

enum PlannerSmsDirection { debit, credit }

class PlannerBankSms {
  final String sourceId;
  final String sender;
  final DateTime receivedAtUtc;
  final PlannerSmsDirection direction;
  final int amountRials;
  final String? cardLastFour;

  const PlannerBankSms._({
    required this.sourceId,
    required this.sender,
    required this.receivedAtUtc,
    required this.direction,
    required this.amountRials,
    required this.cardLastFour,
  });

  Map<String, Object?> toJson() {
    return Map<String, Object?>.unmodifiable({
      'schema': 1,
      'source': 'android_sms',
      'sourceId': sourceId,
      'sender': sender,
      'receivedAtUtc': receivedAtUtc.toIso8601String(),
      'direction': direction.name,
      'amountRials': amountRials,
      'cardLastFour': cardLastFour,
      'categoryId': null,
    });
  }

  @override
  String toString() => 'PlannerBankSms(redacted)';
}

String _normalizeSms(String value) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();

  for (final rune in value.runes) {
    final character = String.fromCharCode(rune);
    final first = persian.indexOf(character);
    final second = arabic.indexOf(character);

    if (first >= 0) {
      buffer.write(first);
    } else if (second >= 0) {
      buffer.write(second);
    } else if (rune == 0x200c || rune == 0x00a0) {
      buffer.write(' ');
    } else if (rune == 0x200e ||
        rune == 0x200f ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2066 && rune <= 0x2069)) {
      continue;
    } else {
      buffer.write(character);
    }
  }

  return buffer
      .toString()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک');
}

// Conservative parser: unsupported/ambiguous messages return null.
//
// Caller supplies an explicit sender allowlist; text alone never authorizes
// import. SMS sender identifiers are NOT cryptographic proof of bank origin.
//
// OTP messages and full raw bodies are never included in the returned data.
class PlannerBankSmsParser {
  final Set<String> _allowedSenders;

  PlannerBankSmsParser({
    required Iterable<String> allowedSenders,
  }) : _allowedSenders = Set<String>.unmodifiable(
          allowedSenders
              .map(_senderKey)
              .where((value) => value.isNotEmpty),
        );

  static String _senderKey(String value) {
    return _normalizeSms(value).trim().toLowerCase();
  }

  static final RegExp _otp = RegExp(
    r'رمز|گذرواژه|کد\s*(?:تایید|تأیید|ورود|فعال\s*سازی)|'
    r'\botp\b|\bverification\b|\bpassword\b|\blogin\s+code\b',
    caseSensitive: false,
  );

  static final RegExp _notCompleted = RegExp(
    r'ناموفق|نا\s+موفق|عدم|لغو|برگشت|سررسید|بدهی|مهلت|لطفا|لطفاً|'
    r'پرداخت\s+کنید|واریز\s+کنید|خواهد\s+شد|در\s+انتظار',
  );

  static final RegExp _debit = RegExp(
    r'برداشت|خرید|پرداخت',
  );

  static final RegExp _credit = RegExp(
    r'واریز|واریزی',
  );

  static final RegExp _amount = RegExp(
    r'(?:مبلغ|برداشت|واریزی|واریز|خرید|پرداخت)\s*[:：=\-]?\s*'
    r'([0-9][0-9,٬، ]*)\s*(ریال|تومان)(?![آ-ی])',
  );

  static final RegExp _card = RegExp(
    r'کارت\s*[:：]?\s*([0-9*Xx\- ]{4,30})',
  );

  PlannerBankSms? parse({
    required String sourceId,
    required String sender,
    required String body,
    required DateTime receivedAtUtc,
  }) {
    if (sourceId.isEmpty ||
        sourceId.length > 160 ||
        sourceId.contains('\u0000') ||
        sender.length > 200 ||
        body.isEmpty ||
        body.length > 16000 ||
        !receivedAtUtc.isUtc ||
        !_allowedSenders.contains(_senderKey(sender))) {
      return null;
    }

    final normalized = _normalizeSms(body);

    if (_otp.hasMatch(normalized) ||
        _notCompleted.hasMatch(normalized)) {
      return null;
    }

    if (!RegExp(
      r'برداشت|واریز|مانده|موجودی|انجام\s+شد|موفق',
    ).hasMatch(normalized)) {
      return null;
    }

    final debit = _debit.hasMatch(normalized);
    final credit = _credit.hasMatch(normalized);

    // A message mentioning both directions needs a bank-specific parser.
    if (debit == credit) return null;

    final amounts = <int>{};

    for (final match in _amount.allMatches(normalized)) {
      final digits = match
          .group(1)!
          .replaceAll(RegExp(r'[,٬، ]'), '');

      if (digits.length > 16) return null;

      final raw = int.tryParse(digits);
      final multiplier = match.group(2) == 'تومان' ? 10 : 1;

      if (raw == null ||
          raw <= 0 ||
          raw > plannerMaxSafeInteger ~/ multiplier) {
        return null;
      }

      amounts.add(raw * multiplier);
    }

    if (amounts.length != 1) return null;

    String? cardLastFour;
    final cards = <String>{};

    for (final match in _card.allMatches(normalized)) {
      final card = match
          .group(1)!
          .replaceAll(RegExp(r'[\- ]'), '');

      // Only use a clearly labelled card whose final four digits are shown.
      final suffix = RegExp(
        r'[0-9]{4}$',
      ).firstMatch(card)?.group(0);

      if (suffix != null &&
          (card.length == 4 || card.length == 16)) {
        cards.add(suffix);
      }
    }

    if (cards.length == 1) {
      cardLastFour = cards.single;
    }

    return PlannerBankSms._(
      sourceId: sourceId,
      sender: sender.trim(),
      receivedAtUtc: receivedAtUtc,
      direction: debit
          ? PlannerSmsDirection.debit
          : PlannerSmsDirection.credit,
      amountRials: amounts.single,
      cardLastFour: cardLastFour,
    );
  }
}