part of 'planner_ui.dart';

String _moneyAscii(String value) {
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i').replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  return value.trim();
}

// All money-model integers are rials. UI input/output remains toman.
int? _moneyParse(String value, {bool signed = false, bool zero = false}) {
  final text = _moneyAscii(value).replaceAll('٫', '.');
  final match = RegExp(r'^(-?)([0-9]+|[0-9]{1,3}(?:[,٬][0-9]{3})+)(?:\.([0-9]))?$').firstMatch(text);
  if (match == null) return null;
  final whole = BigInt.parse(match[2]!.replaceAll(',', '').replaceAll('٬', ''));
  var amount = whole * BigInt.from(10) + BigInt.from(int.parse(match[3] ?? '0'));
  if (match[1] == '-') amount = -amount;
  if (amount.abs() > BigInt.from(1000000000000000) ||
      !signed && amount.isNegative || !zero && amount == BigInt.zero) return null;
  return amount.toInt();
}

int? _countParse56(String value, {bool zero = false}) {
  final text = _moneyAscii(value);
  if (!RegExp(r'^[0-9]+$').hasMatch(text)) return null;
  final result = int.tryParse(text);
  return result == null || result > 1000000 || (zero ? result < 0 : result < 1) ? null : result;
}

String _moneyInput56(int rials) => PlannerFinanceMoney.formatRials(BigInt.from(rials));

String _moneyText(int rials) {
  final value = BigInt.from(rials).abs();
  final whole = (value ~/ BigInt.from(10)).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}٬');
  final fraction = value % BigInt.from(10);
  return _fa('${rials < 0 ? '-' : ''}$whole${fraction == BigInt.zero ? '' : '٫$fraction'}');
}

String _moneyDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

const _moneyKinds = {'expense': 'هزینه', 'income': 'درآمد', 'transfer': 'انتقال بین حساب های خودم'};
const _moneyAccountKinds = {'bank': 'بانکی', 'cash': 'نقدی', 'wallet': 'کیف پول', 'saving': 'پس انداز'};

class _MoneyAccount {
  final int id;
  String name;
  String kind;
  final int opening;
  final DateTime opened;
  bool archived = false;
  String last4 = '';
  _MoneyAccount(this.id, this.name, this.kind, this.opening, this.opened);
}

class _MoneyCategory {
  final int id;
  String name;
  final String kind;
  bool archived = false;
  String sticker;
  _MoneyCategory(this.id, this.name, this.kind, {this.sticker = 'money'});
}

class _MoneyEntry {
  final int id;
  final String kind;
  final int amount;
  final int account;
  final int? target;
  final int? category;
  final DateTime date;
  final bool planned;
  final String note;
  final String source;
  final bool credit;
  bool deleted = false;
  final List<String> history;

  _MoneyEntry(this.id, this.kind, this.amount, this.account, this.date, {
    this.target,
    this.category,
    this.planned = false,
    this.note = '',
    this.source = 'manual',
    this.credit = false,
    List<String>? history,
  }) : history = history ?? [];

  bool get uncategorized => kind == 'pending' ||
    (kind != 'transfer' && kind != 'asset_buy' && kind != 'asset_sell' && category == null);
}

class _MoneyBudget {
  final int id;
  final int category;
  final int limit;
  final DateTime start;
  final DateTime end;
  bool archived = false;
  _MoneyBudget(this.id, this.category, this.limit, this.start, this.end);
}

class _MoneyGoal {
  final int id;
  final String name;
  final int target;
  final Map<int, int> allocations = {};
  bool archived = false;
  bool achieved = false;
  int? preferredAccount;
  _MoneyGoal(this.id, this.name, this.target);
  int get saved => allocations.values.fold<int>(0, (sum, value) => sum + value);
}

class _MoneyField {
  final String key;
  final String label;
  final String value;
  final String type;
  final bool required;
  final bool signed;
  final bool zero;
  final int max;
  final Map<String, String> Function(Map<String, String>)? options;
  final Map<String, String> Function()? stickers;
  final bool Function(Map<String, String>)? visible;
  final Future<String?> Function(Map<String, String>)? create;

  const _MoneyField(this.key, this.label, {
    this.value = '',
    this.type = 'text',
    this.required = true,
    this.signed = false,
    this.zero = false,
    this.max = 60,
    this.options,
    this.visible,
    this.create,
    this.stickers,
  });
}

Future<DateTime?> _moneyPickDate(BuildContext context, DateTime initial, String title) =>
  showDialog<DateTime>(context: context, builder: (_) => _GoalDeadlineDialog(
    initial: initial,
    title: title,
    firstYear: _goalJalali(DateTime.now()).$1 - 20,
    lastYear: _goalJalali(DateTime.now()).$1 + 2,
  ));

class _MoneyForm extends StatefulWidget {
  final String title;
  final List<_MoneyField> fields;
  final String? notice;
  final String? Function(Map<String, String>)? validate;
  final _MoneyFormDraft56? draft;
  final ValueChanged<_MoneyFormDraft56>? onDraft;

  const _MoneyForm({
    required this.title,
    required this.fields,
    this.notice,
    this.validate,
    this.draft,
    this.onDraft,
  });

  @override
  State<_MoneyForm> createState() => _MoneyFormState();
}

class _MoneyFormState extends State<_MoneyForm> {
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  String? _error;

  Map<String, String> get _values => {
    for (final e in _controllers.entries) e.key: e.value.text.trim(),
  };

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      _controllers[f.key] = TextEditingController(text: widget.draft?.values[f.key] ?? f.value);
      _controllers[f.key]!.addListener(_draftChanged56);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _batch56 = false;
  bool _submitted56 = false;

  void _draftChanged56() {
    if (_batch56 || _submitted56) return;
    widget.onDraft?.call(_MoneyFormDraft56(
      {for (final e in _controllers.entries) e.key: e.value.text},
      dates: {for (final f in widget.fields) if (f.type == 'date') f.key},
      stickers: {for (final f in widget.fields) if (f.type == 'sticker') f.key},
    ));
  }

  void _set(String key, String value) {
    _batch56 = true;
    try {
      setState(() {
        _controllers[key]!.text = value;
        _error = null;
        if (key == 'kind') {
          _controllers['category']?.clear();
          _controllers['target']?.clear();
        }
      });
    } finally {
      _batch56 = false;
    }
    _draftChanged56();
  }

  Future<void> _pick(_MoneyField field) async {
    if (field.type == 'sticker') {
      final result = await _moneyChooseSticker(context, _values[field.key] ?? 'money');
      if (mounted && result != null) _set(field.key, result);
      return;
    }
    if (field.type == 'date') {
      final value = await _moneyPickDate(
        context,
        DateTime.tryParse(_values[field.key] ?? '') ?? DateTime.now(),
        field.label,
      );
      if (mounted && value != null) _set(field.key, _moneyDate(value));
      return;
    }
    final choices = field.options?.call(_values) ?? <String, String>{};
    final result = await showDialog<String>(context: context, builder: (dialogContext) => SimpleDialog(
      title: _dialogTitle(dialogContext, field.label),
      children: [
        if (!field.required)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, ''),
            child: const Text('بدون انتخاب'),
          ),
        for (final entry in choices.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, entry.key),
            child: Row(children: [
              if (field.stickers?.call()[entry.key] case final String sticker) ...[
                _Sticker(sticker, size: 28),
                const SizedBox(width: 9),
              ],
              Expanded(child: Text(entry.value)),
              if (_values[field.key] == entry.key) Icon(Icons.check, color: _purple, size: 18),
            ]),
          ),
        if (field.create != null)
          SimpleDialogOption(
            onPressed: () async {
              final id = await field.create!(_values);
              if (dialogContext.mounted && id != null) Navigator.pop(dialogContext, id);
            },
            child: const Text('+ دسته جدید'),
          ),
        if (choices.isEmpty && field.create == null)
          const Padding(padding: EdgeInsets.all(16), child: Text('مورد فعالی وجود ندارد.')),
      ],
    ));
    if (mounted && result != null) _set(field.key, result);
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final values = _values;
    for (final field in widget.fields) {
      if (field.visible != null && !field.visible!(values)) continue;
      if (field.required && (values[field.key] ?? '').isEmpty) {
        setState(() => _error = '${field.label} را مشخص کن.');
        return;
      }
      if (field.type == 'select' &&
          (values[field.key] ?? '').isNotEmpty &&
          !(field.options?.call(values) ?? <String, String>{}).containsKey(values[field.key])) {
        setState(() => _error = '${field.label} را دوباره از موارد فعال انتخاب کن.');
        return;
      }
    }
    final error = widget.validate?.call(values);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _submitted56 = true;
    Navigator.pop(context, values);
  }

  @override
  Widget build(BuildContext context) {
    final values = _values;
    return AlertDialog(
      title: _dialogTitle(context, widget.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(widget.notice!, style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
                  ),
                for (final field in widget.fields)
                  if (field.visible == null || field.visible!(values))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: field.type == 'sticker'
                        ? Row(children: [
                            _Sticker(values[field.key] ?? 'money', size: 35),
                            const SizedBox(width: 10),
                            Expanded(child: _popupField(field.label, 'انتخاب استیکر', () => _pick(field))),
                          ])
                        : field.type == 'select' || field.type == 'date'
                          ? _popupField(
                              field.label,
                              field.type == 'date'
                                ? _goalDateLabel(DateTime.parse(values[field.key]!))
                                : (field.options?.call(values)[values[field.key]] ??
                                    (field.required ? 'انتخاب کن' : 'بدون انتخاب')),
                              () => _pick(field),
                            )
                          : TextFormField(
                              controller: _controllers[field.key],
                              maxLength: field.type == 'money' ? 24 : field.max,
                              minLines: field.type == 'note' ? 2 : 1,
                              maxLines: field.type == 'note' ? 4 : 1,
                              textDirection: field.type == 'money' || field.type == 'decimal45'
                                ? TextDirection.ltr : TextDirection.rtl,
                              keyboardType: field.type == 'decimal45' || field.type == 'money'
                                ? TextInputType.numberWithOptions(decimal: true, signed: field.signed)
                                : field.type == 'count'
                                  ? const TextInputType.numberWithOptions(signed: false)
                                  : TextInputType.text,
                              decoration: InputDecoration(labelText: field.label, counterText: ''),
                              validator: (raw) {
                                final value = (raw ?? '').trim();
                                if (field.required && value.isEmpty) return 'این قسمت را بنویس.';
                                if (field.type == 'count' && value.isNotEmpty &&
                                    _countParse56(value, zero: field.zero) == null) return 'عدد صحیح بنویس.';
                                if (field.type == 'money' && value.isNotEmpty &&
                                    _moneyParse(value, signed: field.signed, zero: field.zero) == null) {
                                  return 'مبلغ تومان با جداکننده درست و حداکثر یک رقم اعشار بنویس.';
                                }
                                return null;
                              },
                            ),
                    ),
                if (_error != null)
                  Text(_error!, style: TextStyle(
                    color: Theme.of(context).colorScheme.error, fontSize: 12, height: 1.8)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: _submit, child: const Text('تایید')),
      ],
    );
  }
}

Future<String?> _moneyChooseSticker(BuildContext context, String selected) =>
  showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
    title: _dialogTitle(dialogContext, 'استیکر دسته'),
    content: SizedBox(width: 360, height: 320, child: LayoutBuilder(builder: (_, constraints) {
      final columns = constraints.maxWidth >= 270 ? 5 : 3;
      final width = (constraints.maxWidth - (columns - 1) * 7) / columns;
      return GridView.count(
        crossAxisCount: columns,
        crossAxisSpacing: 7,
        mainAxisSpacing: 7,
        children: [
          for (final entry in _categoryStickerNames.entries)
            _StickerOption(
              sticker: entry.key,
              label: entry.value,
              selected: selected == entry.key,
              width: width,
              imageSize: (width - 10).clamp(20.0, 36.0).toDouble(),
              showLabel: false,
              compact: true,
              onTap: () => Navigator.pop(dialogContext, entry.key),
            ),
        ],
      );
    })),
    actions: [
      TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
    ],
  ));

class _Debt43 {
  final int id;
  String person;
  final bool owe;
  final int amount;
  final DateTime date;
  final int? cashAccount;
  final int? shared;
  final bool standaloneInstallment;
  final int openingPaid;
  DateTime? due;
  String note;
  bool canceled = false;
  final installments = <(DateTime, int)>[];
  final payments = <_DebtPayment43>[];
  final history = <String>[];

  _Debt43(this.id, this.person, this.owe, this.amount, this.date, {
    this.cashAccount,
    this.shared,
    this.due,
    this.note = '',
    this.standaloneInstallment = false,
    this.openingPaid = 0,
  });

  int get paid => openingPaid + payments.where((p) => !p.deleted).fold<int>(0, (s, p) => s + p.amount);
  int get remaining => canceled ? 0 : amount - paid;

  List<(DateTime, int)> get outstanding {
    var credit = paid;
    return [
      for (final item in installments)
        (() {
          final used = credit.clamp(0, item.$2).toInt();
          credit -= used;
          return (item.$1, item.$2 - used);
        })(),
    ];
  }
}

class _DebtPayment43 {
  final int amount;
  final int account;
  final DateTime date;
  bool deleted = false;
  _DebtPayment43(this.amount, this.account, this.date);
}

class _Shared43 {
  final int id;
  final String title;
  final bool mine;
  final int total;
  final int own;
  final DateTime date;
  final int? category;
  final int? entry;
  final String payer;
  final List<(String, int)> people;
  bool canceled = false;
  _Shared43(this.id, this.title, this.mine, this.total, this.own, this.date,
    this.category, this.entry, this.payer, this.people);
}

DateTime _installmentMonth43(DateTime first, int offset) {
  final j = _goalJalali(first);
  final months = j.$2 - 1 + offset;
  final y = j.$1 + months ~/ 12;
  final m = months % 12 + 1;
  return _progressDate(_goalGregorian(y, m, j.$3.clamp(1, _goalMonthLength(y, m)).toInt()));
}

List<int> _installmentAmounts56(int totalRials, int count) {
  if (count < 1 || count > 120 || totalRials < count || totalRials > 1000000000000000) {
    throw const FormatException('Invalid installment allocation.');
  }
  final unit = totalRials % 10 == 0 && totalRials ~/ 10 >= count ? 10 : 1;
  final units = totalRials ~/ unit;
  return [
    for (var i = 0; i < count; i++)
      (units ~/ count + (i < units % count ? 1 : 0)) * unit,
  ];
}

class _SharedPeople43 extends StatefulWidget {
  final int total;
  final int own;
  final _SharedPeopleDraft56? draft;
  final ValueChanged<_SharedPeopleDraft56>? onDraft;
  const _SharedPeople43({required this.total, required this.own, this.draft, this.onDraft});

  @override
  State<_SharedPeople43> createState() => _SharedPeople43State();
}

class _SharedPeople43State extends State<_SharedPeople43> {
  final names = <TextEditingController>[];
  final amounts = <TextEditingController>[];
  String? error;
  final retired = <TextEditingController>[];

  @override
  void initState() {
    super.initState();
    final rows = widget.draft?.rows ??
      <(String, String)>[('', _moneyInput56(widget.total - widget.own))];
    for (final row in rows) {
      _append56(row.$1, row.$2);
    }
  }

  bool _submitted56 = false;

  void _append56(String name, String amount) {
    names.add(TextEditingController(text: name)..addListener(_draftChanged56));
    amounts.add(TextEditingController(text: amount)..addListener(_draftChanged56));
  }

  void _draftChanged56() {
    if (!_submitted56) {
      widget.onDraft?.call(_SharedPeopleDraft56([
        for (var i = 0; i < names.length; i++) (names[i].text, amounts[i].text),
      ]));
    }
  }

  @override
  void dispose() {
    for (final c in [...names, ...amounts, ...retired]) {
      c.dispose();
    }
    super.dispose();
  }

  void submit() {
    final people = <(String, int)>[];
    final seen = <String>{};
    for (var i = 0; i < names.length; i++) {
      final name = names[i].text.trim();
      final value = _moneyParse(amounts[i].text);
      if (name.isEmpty || value == null || !seen.add(name.toLowerCase())) {
        setState(() => error = 'نام غیرتکراری و مبلغ صحیح هر نفر را بنویس.');
        return;
      }
      people.add((name, value));
    }
    if (people.fold<int>(widget.own, (s, p) => s + p.$2) != widget.total) {
      setState(() => error = 'جمع سهم تو و دیگران باید دقیقا برابر کل هزینه باشد.');
      return;
    }
    _submitted56 = true;
    Navigator.pop(context, people);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: _dialogTitle(context, 'سهم هر نفر'),
    content: SizedBox(width: 390, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('کل: ${_moneyText(widget.total)} · سهم من: ${_moneyText(widget.own)} تومان',
          style: const TextStyle(fontSize: 12, height: 1.8)),
        for (var i = 0; i < names.length; i++)
          Padding(padding: const EdgeInsets.only(top: 14), child: Column(children: [
            TextField(controller: names[i], maxLength: 60,
              decoration: InputDecoration(labelText: 'نام نفر ${_fa(i + 1)}', counterText: '')),
            const SizedBox(height: 9),
            TextField(
              controller: amounts[i],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              maxLength: 24,
              decoration: const InputDecoration(labelText: 'سهم به تومان', counterText: ''),
            ),
          ])),
        Wrap(children: [
          if (names.length < 11)
            TextButton(onPressed: () {
              setState(() => _append56('', ''));
              _draftChanged56();
            }, child: const Text('+ نفر دیگر')),
          if (names.length > 1)
            TextButton(onPressed: () {
              setState(() {
                retired.add(names.removeLast());
                retired.add(amounts.removeLast());
              });
              _draftChanged56();
            }, child: const Text('حذف نفر آخر')),
        ]),
        if (error != null)
          Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11)),
      ],
    ))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: submit, child: const Text('ثبت دنگ')),
    ],
  );
}

int? _assetUnits45(String raw) {
  final s = _moneyAscii(raw).replaceAll('٫', '.');
  if (!RegExp(r'^\d{1,6}(?:\.\d{1,6})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final value = int.parse(parts[0]) * 1000000 +
    int.parse((parts.length == 1 ? '' : parts[1]).padRight(6, '0'));
  return value > 0 && value <= 100000000000 ? value : null;
}

String _assetQuantity45(int units) {
  final tail = (units % 1000000).toString().padLeft(6, '0').replaceFirst(RegExp(r'0+$'), '');
  return _fa('${units ~/ 1000000}${tail.isEmpty ? '' : '.$tail'}');
}

class _AssetSale45 {
  final int units, proceeds, basis, entry;
  final DateTime date;
  bool canceled = false;
  _AssetSale45(this.units, this.proceeds, this.basis, this.entry, this.date);
}

class _AssetLot45 {
  final int id, units, cost, karat;
  final String title, kind, funding, note;
  final DateTime date;
  final int? account, goal, entry;
  final _MoneyEntry? originalExpense;
  final sales = <_AssetSale45>[];
  bool canceled = false;

  _AssetLot45(this.id, this.title, this.kind, this.units, this.cost, this.karat, this.date, {
    required this.funding,
    this.account,
    this.goal,
    this.entry,
    this.originalExpense,
    this.note = '',
  });

  int get sold => sales.where((s) => !s.canceled).fold<int>(0, (n, s) => n + s.units);
  int get left => canceled ? 0 : units - sold;
  int get remainingCost => canceled
    ? 0 : cost - sales.where((s) => !s.canceled).fold<int>(0, (n, s) => n + s.basis);
  int get realized => sales.where((s) => !s.canceled)
    .fold<int>(0, (n, s) => n + s.proceeds - s.basis);
}

// Persist integer RIALS, display tomans. No floating money and no SMS copies
// belong in the ledger: SMS records keep their original independent IDs.
Map<String, Object?> _financeMap56(Object? value, Set<String> keys) {
  final data = _uiMap(value);
  if (data.length != keys.length || !data.keys.every(keys.contains)) {
    throw const FormatException('Unsupported finance fields.');
  }
  return data;
}

String _financeChoice56(Object? value, Set<String> options) {
  final text = _uiString(value, max: 100);
  if (!options.contains(text)) throw const FormatException('Invalid finance choice.');
  return text;
}

DateTime _financeDate56(Object? value) => _progressDate(_uiDate(value));

int _financeMoney56(Object? value, {bool signed = false, bool zero = true}) =>
  _uiInt(value, min: signed ? -1000000000000000 : zero ? 0 : 1, max: 1000000000000000);

int? _financeRef56(Object? value) => value == null ? null : _uiInt(value, min: 1);

List<String> _financeHistory56(Object? value) => [
  for (final item in _uiList(value)) _uiString(item, max: 8192, empty: true),
];

String _financeSticker56(Object? value) {
  final text = _uiString(value, max: 100);
  if (!plannerMainStickerData.containsKey(text)) {
    throw const FormatException('Unknown finance sticker.');
  }
  return text;
}

class _MoneyFormDraft56 {
  final Map<String, String> values;
  final Set<String> dates, stickers;

  _MoneyFormDraft56(Map<String, String> values, {
    Set<String> dates = const {},
    Set<String> stickers = const {},
  }) : values = Map<String, String>.unmodifiable(values),
       dates = Set<String>.unmodifiable(dates),
       stickers = Set<String>.unmodifiable(stickers);

  Map<String, Object?> toJson() => {
    'values': values, 'dates': dates.toList(), 'stickers': stickers.toList(),
  };

  factory _MoneyFormDraft56.read(Object? value) {
    final data = _financeMap56(value, {'values', 'dates', 'stickers'});
    final values = <String, String>{};
    for (final entry in _uiMap(data['values']).entries) {
      _uiString(entry.key, max: 100);
      values[entry.key] = _uiString(entry.value, max: 8192, empty: true);
    }

    Set<String> fields(Object? value) {
      final result = <String>{};
      for (final item in _uiList(value)) {
        final key = _uiString(item, max: 100);
        if (!values.containsKey(key) || !result.add(key)) {
          throw const FormatException('Invalid draft field.');
        }
      }
      return result;
    }

    final dates = fields(data['dates']);
    final stickers = fields(data['stickers']);
    for (final key in dates) {
      _uiDate(values[key]);
    }
    for (final key in stickers) {
      _financeSticker56(values[key]);
    }
    return _MoneyFormDraft56(values, dates: dates, stickers: stickers);
  }
}

class _SharedPeopleDraft56 {
  final List<(String, String)> rows;
  _SharedPeopleDraft56(Iterable<(String, String)> rows)
    : rows = List<(String, String)>.unmodifiable(rows);

  List<Object?> toJson() => [
    for (final row in rows) {'name': row.$1, 'amount': row.$2},
  ];

  factory _SharedPeopleDraft56.read(Object? value) {
    final rows = <(String, String)>[];
    for (final item in _uiList(value)) {
      final data = _financeMap56(item, {'name', 'amount'});
      rows.add((
        _uiString(data['name'], max: 8192, empty: true),
        _uiString(data['amount'], max: 8192, empty: true),
      ));
    }
    if (rows.isEmpty || rows.length > 11) {
      throw const FormatException('Invalid shared draft size.');
    }
    return _SharedPeopleDraft56(rows);
  }
}

Map<String, Object?> _financeEntryJson56(_MoneyEntry e) => {
  'id': e.id,
  'kind': e.kind,
  'amount': e.amount,
  'account': e.account,
  'target': e.target,
  'category': e.category,
  'date': _moneyDate(e.date),
  'planned': e.planned,
  'note': e.note,
  'source': e.source,
  'credit': e.credit,
  'deleted': e.deleted,
  'history': e.history,
};

_MoneyEntry _financeEntryRead56(Object? value) {
  final d = _financeMap56(value, {
    'id', 'kind', 'amount', 'account', 'target', 'category', 'date',
    'planned', 'note', 'source', 'credit', 'deleted', 'history',
  });
  return _MoneyEntry(
    _uiInt(d['id'], min: 1),
    _financeChoice56(d['kind'], {'expense', 'income', 'transfer', 'pending', 'asset_buy', 'asset_sell'}),
    _financeMoney56(d['amount'], zero: false),
    _uiInt(d['account'], min: 1),
    _financeDate56(d['date']),
    target: _financeRef56(d['target']),
    category: _financeRef56(d['category']),
    planned: _uiBool(d['planned']),
    note: _uiString(d['note'], max: 8192, empty: true),
    source: _financeChoice56(d['source'], {'manual', 'asset45'}),
    credit: _uiBool(d['credit']),
    history: _financeHistory56(d['history']),
  )..deleted = _uiBool(d['deleted']);
}

class _FinanceData56 {
  final int nextId;
  final List<_MoneyAccount> accounts;
  final List<_MoneyCategory> categories;
  final List<_MoneyEntry> entries;
  final List<_MoneyBudget> budgets;
  final List<_MoneyGoal> goals;
  final List<_Debt43> debts;
  final List<_Shared43> shared;
  final List<_AssetLot45> assets;
  final Map<String, _MoneyFormDraft56> forms;
  final Map<String, _SharedPeopleDraft56> peopleDrafts;

  _FinanceData56({
    required this.nextId,
    required this.accounts,
    required this.categories,
    required this.entries,
    required this.budgets,
    required this.goals,
    required this.debts,
    required this.shared,
    required this.assets,
    required this.forms,
    required this.peopleDrafts,
  });

  Map<String, Object?> toJson() => {
    'nextId': nextId,
    'accounts': [
      for (final a in accounts) {
        'id': a.id, 'name': a.name, 'kind': a.kind, 'opening': a.opening,
        'opened': _moneyDate(a.opened), 'last4': a.last4, 'archived': a.archived,
      },
    ],
    'categories': [
      for (final c in categories) {
        'id': c.id, 'name': c.name, 'kind': c.kind,
        'sticker': c.sticker, 'archived': c.archived,
      },
    ],
    'entries': entries.map(_financeEntryJson56).toList(),
    'budgets': [
      for (final b in budgets) {
        'id': b.id, 'category': b.category, 'limit': b.limit,
        'start': _moneyDate(b.start), 'end': _moneyDate(b.end), 'archived': b.archived,
      },
    ],
    'goals': [
      for (final g in goals) {
        'id': g.id, 'name': g.name, 'target': g.target,
        'allocations': {for (final e in g.allocations.entries) '${e.key}': e.value},
        'archived': g.archived, 'achieved': g.achieved, 'preferredAccount': g.preferredAccount,
      },
    ],
    'debts': [
      for (final d in debts) {
        'id': d.id, 'person': d.person, 'owe': d.owe, 'amount': d.amount,
        'date': _moneyDate(d.date), 'cashAccount': d.cashAccount, 'shared': d.shared,
        'standaloneInstallment': d.standaloneInstallment, 'openingPaid': d.openingPaid,
        'due': d.due == null ? null : _moneyDate(d.due!), 'note': d.note, 'canceled': d.canceled,
        'installments': [
          for (final p in d.installments) {'date': _moneyDate(p.$1), 'amount': p.$2},
        ],
        'payments': [
          for (final p in d.payments) {
            'amount': p.amount, 'account': p.account,
            'date': _moneyDate(p.date), 'deleted': p.deleted,
          },
        ],
        'history': d.history,
      },
    ],
    'shared': [
      for (final g in shared) {
        'id': g.id, 'title': g.title, 'mine': g.mine, 'total': g.total, 'own': g.own,
        'date': _moneyDate(g.date), 'category': g.category, 'entry': g.entry, 'payer': g.payer,
        'people': [for (final p in g.people) {'name': p.$1, 'amount': p.$2}],
        'canceled': g.canceled,
      },
    ],
    'assets': [
      for (final a in assets) {
        'id': a.id, 'title': a.title, 'kind': a.kind, 'units': a.units,
        'cost': a.cost, 'karat': a.karat, 'date': _moneyDate(a.date), 'funding': a.funding,
        'account': a.account, 'goal': a.goal, 'entry': a.entry, 'note': a.note, 'canceled': a.canceled,
        'originalExpense': a.originalExpense == null ? null : _financeEntryJson56(a.originalExpense!),
        'sales': [
          for (final s in a.sales) {
            'units': s.units, 'proceeds': s.proceeds, 'basis': s.basis,
            'entry': s.entry, 'date': _moneyDate(s.date), 'canceled': s.canceled,
          },
        ],
      },
    ],
    'settings': {
      'schema': 1,
      'unit': 'rial',
      'forms': {for (final e in forms.entries) e.key: e.value.toJson()},
      'peopleDrafts': {for (final e in peopleDrafts.entries) e.key: e.value.toJson()},
    },
  };

  factory _FinanceData56.read(Object? value) {
    final data = _financeMap56(value, {
      'nextId', 'accounts', 'categories', 'entries', 'budgets',
      'goals', 'debts', 'shared', 'assets', 'settings',
    });
    final ids = <int>{};
    var maximum = 0;

    int id(Object? value) {
      final n = _uiInt(value, min: 1);
      if (!ids.add(n)) throw const FormatException('Duplicate finance ID.');
      if (n > maximum) maximum = n;
      return n;
    }

    final accounts = <_MoneyAccount>[];
    for (final item in _uiList(data['accounts'])) {
      final d = _financeMap56(item, {'id', 'name', 'kind', 'opening', 'opened', 'last4', 'archived'});
      final last4 = _uiString(d['last4'], max: 4, empty: true);
      if (last4.isNotEmpty && !RegExp(r'^[0-9]{4}$').hasMatch(last4)) {
        throw const FormatException('Invalid card suffix.');
      }
      final account = _MoneyAccount(
        id(d['id']),
        _uiString(d['name'], max: 8192),
        _financeChoice56(d['kind'], _moneyAccountKinds.keys.toSet()),
        _financeMoney56(d['opening'], signed: true),
        _financeDate56(d['opened']),
      );
      account.last4 = last4;
      account.archived = _uiBool(d['archived']);
      accounts.add(account);
    }

    final categories = <_MoneyCategory>[];
    for (final item in _uiList(data['categories'])) {
      final d = _financeMap56(item, {'id', 'name', 'kind', 'sticker', 'archived'});
      categories.add(_MoneyCategory(
        id(d['id']),
        _uiString(d['name'], max: 8192),
        _financeChoice56(d['kind'], {'expense', 'income'}),
        sticker: _financeSticker56(d['sticker']),
      )..archived = _uiBool(d['archived']));
    }

    final entries = <_MoneyEntry>[];
    for (final item in _uiList(data['entries'])) {
      final entry = _financeEntryRead56(item);
      id(entry.id);
      entries.add(entry);
    }

    final budgets = <_MoneyBudget>[];
    for (final item in _uiList(data['budgets'])) {
      final d = _financeMap56(item, {'id', 'category', 'limit', 'start', 'end', 'archived'});
      final b = _MoneyBudget(
        id(d['id']),
        _uiInt(d['category'], min: 1),
        _financeMoney56(d['limit'], zero: false),
        _financeDate56(d['start']),
        _financeDate56(d['end']),
      )..archived = _uiBool(d['archived']);
      if (b.end.isBefore(b.start)) throw const FormatException('Invalid budget dates.');
      budgets.add(b);
    }

    final goals = <_MoneyGoal>[];
    for (final item in _uiList(data['goals'])) {
      final d = _financeMap56(item, {
        'id', 'name', 'target', 'allocations', 'archived', 'achieved', 'preferredAccount',
      });
      final g = _MoneyGoal(
        id(d['id']),
        _uiString(d['name'], max: 8192),
        _financeMoney56(d['target'], zero: false),
      )
        ..archived = _uiBool(d['archived'])
        ..achieved = _uiBool(d['achieved'])
        ..preferredAccount = _financeRef56(d['preferredAccount']);

      for (final e in _uiMap(d['allocations']).entries) {
        final key = int.tryParse(e.key);
        if (key == null || '$key' != e.key || key < 1) {
          throw const FormatException('Invalid savings account.');
        }
        g.allocations[key] = _financeMoney56(e.value);
      }
      goals.add(g);
    }

    final debts = <_Debt43>[];
    for (final item in _uiList(data['debts'])) {
      final d = _financeMap56(item, {
        'id', 'person', 'owe', 'amount', 'date', 'cashAccount', 'shared',
        'standaloneInstallment', 'openingPaid', 'due', 'note', 'canceled',
        'installments', 'payments', 'history',
      });
      final debt = _Debt43(
        id(d['id']),
        _uiString(d['person'], max: 8192),
        _uiBool(d['owe']),
        _financeMoney56(d['amount'], zero: false),
        _financeDate56(d['date']),
        cashAccount: _financeRef56(d['cashAccount']),
        shared: _financeRef56(d['shared']),
        due: d['due'] == null ? null : _financeDate56(d['due']),
        note: _uiString(d['note'], max: 8192, empty: true),
        standaloneInstallment: _uiBool(d['standaloneInstallment']),
        openingPaid: _financeMoney56(d['openingPaid']),
      )
        ..canceled = _uiBool(d['canceled'])
        ..history.addAll(_financeHistory56(d['history']));

      for (final item in _uiList(d['installments'])) {
        final p = _financeMap56(item, {'date', 'amount'});
        debt.installments.add((
          _financeDate56(p['date']),
          _financeMoney56(p['amount'], zero: false),
        ));
      }
      for (final item in _uiList(d['payments'])) {
        final p = _financeMap56(item, {'amount', 'account', 'date', 'deleted'});
        debt.payments.add(_DebtPayment43(
          _financeMoney56(p['amount'], zero: false),
          _uiInt(p['account'], min: 1),
          _financeDate56(p['date']),
        )..deleted = _uiBool(p['deleted']));
      }
      debts.add(debt);
    }

    final shared = <_Shared43>[];
    for (final item in _uiList(data['shared'])) {
      final d = _financeMap56(item, {
        'id', 'title', 'mine', 'total', 'own', 'date', 'category', 'entry', 'payer', 'people', 'canceled',
      });
      final people = <(String, int)>[];
      for (final item in _uiList(d['people'])) {
        final p = _financeMap56(item, {'name', 'amount'});
        people.add((_uiString(p['name'], max: 8192), _financeMoney56(p['amount'])));
      }
      shared.add(_Shared43(
        id(d['id']),
        _uiString(d['title'], max: 8192),
        _uiBool(d['mine']),
        _financeMoney56(d['total'], zero: false),
        _financeMoney56(d['own']),
        _financeDate56(d['date']),
        _financeRef56(d['category']),
        _financeRef56(d['entry']),
        _uiString(d['payer'], max: 8192),
        people,
      )..canceled = _uiBool(d['canceled']));
    }

    final assets = <_AssetLot45>[];
    for (final item in _uiList(data['assets'])) {
      final d = _financeMap56(item, {
        'id', 'title', 'kind', 'units', 'cost', 'karat', 'date', 'funding',
        'account', 'goal', 'entry', 'note', 'canceled', 'originalExpense', 'sales',
      });
      final lot = _AssetLot45(
        id(d['id']),
        _uiString(d['title'], max: 8192),
        _financeChoice56(d['kind'], {'gold', 'dollar'}),
        _uiInt(d['units'], min: 1, max: 100000000000),
        _financeMoney56(d['cost'], zero: false),
        _uiInt(d['karat'], min: 18, max: 24),
        _financeDate56(d['date']),
        funding: _financeChoice56(d['funding'], {'free', 'goal', 'existing', 'opening'}),
        account: _financeRef56(d['account']),
        goal: _financeRef56(d['goal']),
        entry: _financeRef56(d['entry']),
        originalExpense: d['originalExpense'] == null ? null : _financeEntryRead56(d['originalExpense']),
        note: _uiString(d['note'], max: 8192, empty: true),
      )..canceled = _uiBool(d['canceled']);

      if (!{18, 21, 22, 24}.contains(lot.karat) || lot.kind == 'dollar' && lot.karat != 18) {
        throw const FormatException('Invalid asset purity.');
      }

      for (final item in _uiList(d['sales'])) {
        final p = _financeMap56(item, {'units', 'proceeds', 'basis', 'entry', 'date', 'canceled'});
        lot.sales.add(_AssetSale45(
          _uiInt(p['units'], min: 1, max: lot.units),
          _financeMoney56(p['proceeds'], zero: false),
          _financeMoney56(p['basis']),
          _uiInt(p['entry'], min: 1),
          _financeDate56(p['date']),
        )..canceled = _uiBool(p['canceled']));
      }
      assets.add(lot);
    }

    final settings = _financeMap56(data['settings'], {'schema', 'unit', 'forms', 'peopleDrafts'});
    _uiSchema(settings);
    if (settings['unit'] != 'rial') throw const FormatException('Unsupported finance currency unit.');

    final forms = <String, _MoneyFormDraft56>{};
    for (final e in _uiMap(settings['forms']).entries) {
      _uiString(e.key, max: 8192);
      forms[e.key] = _MoneyFormDraft56.read(e.value);
    }

    final peopleDrafts = <String, _SharedPeopleDraft56>{};
    for (final e in _uiMap(settings['peopleDrafts']).entries) {
      _uiString(e.key, max: 8192);
      peopleDrafts[e.key] = _SharedPeopleDraft56.read(e.value);
    }

    final nextId = _uiInt(data['nextId'], min: 1);
    if (nextId <= maximum) throw const FormatException('Invalid next finance ID.');

    final result = _FinanceData56(
      nextId: nextId,
      accounts: accounts,
      categories: categories,
      entries: entries,
      budgets: budgets,
      goals: goals,
      debts: debts,
      shared: shared,
      assets: assets,
      forms: forms,
      peopleDrafts: peopleDrafts,
    );
    _financeLinks56(result);
    return result;
  }
}

void _financeLinks56(_FinanceData56 data) {
  Never bad() => throw const FormatException('Inconsistent finance references.');
  final accounts = {for (final a in data.accounts) a.id: a};
  final categories = {for (final c in data.categories) c.id: c};
  final entries = {for (final e in data.entries) e.id: e};
  final goals = {for (final g in data.goals) g.id: g};
  final shared = {for (final g in data.shared) g.id: g};

  BigInt sum(Iterable<int> values) => values.fold(BigInt.zero, (n, v) => n + BigInt.from(v));

  void entry(_MoneyEntry e) {
    final a = accounts[e.account];
    if (a == null || e.date.isBefore(a.opened)) bad();
    if (e.kind == 'transfer') {
      if (e.target == null || e.target == e.account || !accounts.containsKey(e.target) ||
          e.date.isBefore(accounts[e.target]!.opened) || e.category != null) bad();
    } else if (e.target != null) {
      bad();
    }
    if (e.category != null &&
        (!categories.containsKey(e.category) || categories[e.category]!.kind != e.kind)) bad();
    if ((e.kind == 'asset_buy' || e.kind == 'asset_sell') && e.category != null) bad();
  }

  for (final e in data.entries) {
    entry(e);
  }
  for (final b in data.budgets) {
    if (categories[b.category]?.kind != 'expense') bad();
  }
  for (final g in data.goals) {
    if (g.preferredAccount != null && !accounts.containsKey(g.preferredAccount) ||
        g.allocations.keys.any((id) => !accounts.containsKey(id)) ||
        sum(g.allocations.values) > BigInt.from(1000000000000000)) bad();
  }
  for (final d in data.debts) {
    if (d.cashAccount != null &&
          (!accounts.containsKey(d.cashAccount) || d.date.isBefore(accounts[d.cashAccount]!.opened)) ||
        d.shared != null && !shared.containsKey(d.shared) ||
        d.due != null && d.due!.isBefore(d.date)) bad();

    for (final p in d.payments) {
      if (!accounts.containsKey(p.account) || p.date.isBefore(d.date) ||
          p.date.isBefore(accounts[p.account]!.opened)) bad();
    }

    final paid = BigInt.from(d.openingPaid) +
      sum(d.payments.where((p) => !p.deleted).map((p) => p.amount));
    if (paid > BigInt.from(d.amount)) bad();

    if (d.installments.isNotEmpty) {
      if (d.installments.length > 120 ||
          sum(d.installments.map((p) => p.$2)) != BigInt.from(d.amount)) bad();
      for (var i = 1; i < d.installments.length; i++) {
        if (d.installments[i].$1.isBefore(d.installments[i - 1].$1)) bad();
      }
    }

    if (d.standaloneInstallment &&
          (!d.owe || d.installments.isEmpty || d.cashAccount != null || d.shared != null) ||
        !d.standaloneInstallment && d.openingPaid != 0) bad();
  }
  for (final g in data.shared) {
    if (g.own > g.total || g.people.isEmpty || g.people.length > 11 ||
        g.category != null && categories[g.category]?.kind != 'expense' ||
        sum(g.people.map((p) => p.$2)) != BigInt.from(g.total - g.own)) bad();

    if (g.mine) {
      final e = entries[g.entry];
      if (e == null || !g.canceled && (e.kind != 'expense' || e.amount != g.total || e.deleted)) bad();
    } else if (g.entry != null || g.own == 0) {
      bad();
    }

    final related = data.debts.where((d) => d.shared == g.id).toList();
    if (related.any((d) => d.owe == g.mine) ||
        sum(related.map((d) => d.amount)) != BigInt.from(g.mine ? g.total - g.own : g.own)) bad();
  }

  final linked = <int>{};
  for (final a in data.assets) {
    if (a.account != null && !accounts.containsKey(a.account) ||
        a.goal != null && !goals.containsKey(a.goal)) bad();

    if (a.funding == 'opening') {
      if (a.account != null || a.goal != null || a.entry != null || a.originalExpense != null) bad();
    } else {
      if (a.account == null || a.entry == null || !entries.containsKey(a.entry) ||
          a.funding == 'goal' && a.goal == null || a.funding != 'goal' && a.goal != null) bad();
      if (!a.canceled) {
        final e = entries[a.entry]!;
        if (!linked.add(e.id) || e.kind != 'asset_buy' || e.amount != a.cost ||
            e.account != a.account || e.deleted || e.planned) bad();
      }
    }

    if (a.funding == 'existing') {
      final original = a.originalExpense;
      if (original == null || original.id != a.entry || original.kind != 'expense' ||
          original.amount != a.cost || original.account != a.account ||
          original.deleted || original.planned) bad();
      entry(original);
    } else if (a.originalExpense != null) {
      bad();
    }

    final active = a.sales.where((s) => !s.canceled);
    if (sum(active.map((s) => s.units)) > BigInt.from(a.units) ||
        sum(active.map((s) => s.basis)) > BigInt.from(a.cost) ||
        a.canceled && active.isNotEmpty) bad();

    final saleIds = <int>{};
    for (final s in a.sales) {
      final e = entries[s.entry];
      if (e == null || !saleIds.add(s.entry) || s.date.isBefore(a.date) ||
          !s.canceled && (e.kind != 'asset_sell' || e.amount != s.proceeds ||
            e.deleted || e.planned || !linked.add(e.id))) bad();
    }
  }
  for (final e in data.entries) {
    if (!e.deleted && (e.kind == 'asset_buy' || e.kind == 'asset_sell') &&
        !linked.contains(e.id)) bad();
  }
}

extension _FinanceViews56 on _FinancePageState {
  Widget _box(String title, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(19),
      border: Border.all(color: _border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 12),
      child,
    ]),
  );

  Widget _hint(String text) => Text(text, style: TextStyle(color: _muted, fontSize: 11, height: 1.9));

  Widget _metric(String title, int value, Color color, double width) => SizedBox(
    width: width,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: _input, borderRadius: BorderRadius.circular(13)),
      child: Column(children: [
        Text(title, textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 10, height: 1.7)),
        const SizedBox(height: 7),
        FittedBox(fit: BoxFit.scaleDown, child: Text(_moneyText(value),
          style: TextStyle(color: _readableAccent(color), fontSize: 17, fontWeight: FontWeight.w700))),
        const SizedBox(height: 3),
        _hint('تومان'),
      ]),
    ),
  );

  Widget _fold43(String id, String title, String subtitle, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: _surface, border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(17)),
    child: ExpansionTile(
      key: ValueKey('finance-$id-$_planOpen43'),
      initiallyExpanded: _planOpen43 == id,
      onExpansionChanged: (open) {
        if (open) _planOpen43 = id;
      },
      tilePadding: const EdgeInsets.symmetric(horizontal: 13),
      childrenPadding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: _hint(subtitle),
      children: children,
    ),
  );

  Widget _commitments43() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _fold43('debts', 'بدهی و طلب',
      'بدهی من: ${_moneyText(_debtTotal43(true, withInstallments: false))} · طلب من: ${_moneyText(_debtTotal43(false, withInstallments: false))} تومان', [
      OutlinedButton.icon(onPressed: _newDebt43, icon: const Icon(Icons.add, size: 18),
        label: const Text('بدهی یا طلب جدید')),
      if (_debts43.isEmpty) _hint('اگر به کسی بدهکاری یا از کسی پول می خواهی، اینجا یادداشت کن.'),
      for (final d in _debts43.reversed.where((d) => !d.standaloneInstallment))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(d.person, style: const TextStyle(fontSize: 12)),
          subtitle: _hint(d.canceled ? 'لغو شده' :
            '${d.owe ? 'بدهی' : 'طلب'}: ${_moneyText(d.remaining)} تومان${d.remaining == 0 ? ' · تسویه شده' : ''}'),
          trailing: const Icon(Icons.chevron_left, size: 18),
          onTap: () => _debtDetails43(d),
        ),
    ]),
    _fold43('installments', 'قسط ها',
      'مانده قسط ها: ${_moneyText(_installmentRemaining44())} تومان', [
      OutlinedButton.icon(onPressed: _newInstallment44, icon: const Icon(Icons.add, size: 18),
        label: const Text('قسط جدید')),
      _hint('تعداد، مبلغ و موعد قسط ها را بنویس؛ هر بار پرداخت کردی همان قسط بندی را باز کن.'),
      for (final d in _debts43.reversed.where((d) => d.installments.isNotEmpty))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            d.canceled ? Icons.archive_outlined :
              d.remaining == 0 ? Icons.check_circle_outline : Icons.calendar_month_outlined,
            color: d.remaining == 0 && !d.canceled ? const Color(0xFF61D9B0) : _muted,
            size: 22,
          ),
          title: Text(d.person, style: const TextStyle(fontSize: 12)),
          subtitle: _hint(d.canceled ? 'لغو شده' :
            '${_fa(d.installments.length)} قسط · ${_fa(_paidInstallmentCount44(d))} پرداخت شده\n${_nextDue43(d)}'),
          onTap: () => _debtDetails43(d),
        ),
    ]),
    _fold43('shared', 'دنگ', 'چه کسی پرداخت کرده و سهم هر نفر چقدر است؟', [
      OutlinedButton.icon(onPressed: _newShared43, icon: const Icon(Icons.add, size: 18),
        label: const Text('دنگ جدید')),
      for (final g in _shared43.reversed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(g.title, style: const TextStyle(fontSize: 12)),
          subtitle: _hint(g.canceled ? 'لغو شده' :
            'سهم من: ${_moneyText(g.own)} تومان · پرداخت: ${g.payer}'),
          onTap: () => _sharedDetails43(g),
        ),
      _hint('در گزارش خرج ها فقط سهم خودت حساب می شود؛ پرداخت یا دریافت سهم دیگران دوباره خرج یا درآمد نیست.'),
    ]),
  ]);

  Widget _overview() {
    final balances = _balances(_allEntries57);
    final active = _accounts.where((a) => !a.archived).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_accounts.isEmpty)
        _box('از یک حساب شروع کن', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _hint('نام حساب و موجودی فعلی اش را بنویس؛ بعد درآمد و خرج هایت را ثبت کن. حساب واقعی بانک متصل نمی شود.'),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: () => _createAccount(), icon: const Icon(Icons.add, size: 18),
            label: const Text('ساخت اولین حساب')),
        ]))
      else
        _box('پول موجود در حساب ها', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${_moneyText(balances.values.fold<int>(0, (s, n) => s + n))} تومان',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: _accentText)),
          const SizedBox(height: 10),
          for (final a in active)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(_accountName(a.id), style: const TextStyle(fontSize: 12)),
                _hint('پس انداز ${_moneyText(_reserved(a.id))} · آزاد ${_moneyText(balances[a.id]! - _reserved(a.id))} تومان'),
              ])),
              Text('${_moneyText(balances[a.id]!)} تومان', style: const TextStyle(fontSize: 12)),
            ])),
          if (_accounts.any((a) => a.archived))
            _hint('مجموع بالا شامل حساب های بایگانی هم هست؛ آنها در مدیریت حساب ها دیده می شوند.'),
          _hint('از تراکنش های ثبت شده محاسبه می شود؛ موجودی آنلاین بانک نیست.'),
        ])),
      _box('درآمد و خرج این بازه', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _hint('${_date43(_from)} تا ${_date43(_to)}'),
        const SizedBox(height: 9),
        LayoutBuilder(builder: (_, c) => Wrap(spacing: 8, runSpacing: 8, children: [
          _metric('درآمد', _sum('income'), const Color(0xFF61D9B0), ((c.maxWidth - 8) / 2).floorToDouble()),
          _metric('خرج من', _sum('expense'), const Color(0xFFFF8E9D), ((c.maxWidth - 8) / 2).floorToDouble()),
        ])),
      ])),
      _box('پرداخت ها و دریافت های من', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _hint('باید بدهم: ${_moneyText(_debtTotal43(true))} تومان'),
        _hint('باید بگیرم: ${_moneyText(_debtTotal43(false))} تومان'),
        TextButton(onPressed: () => changeFinance57(() {
          _section = 2;
          _planOpen43 = 'debts';
        }), child: const Text('دیدن بدهی، طلب و قسط ها', style: TextStyle(fontSize: 11))),
      ])),
    ]);
  }

  Widget _transactions() {
    final needle = _search.text.trim();
    final list = _rangeEntries.where((e) =>
      (_showDeleted || !e.deleted) &&
      (!_inboxOnly || !e.deleted && e.uncategorized) &&
      (needle.isEmpty ||
        '${e.note} ${_categoryName(e.category)} ${_accountName(e.account)} ${_moneyText(e.amount)}'.contains(needle))
    ).toList();

    final otherShared = _shared43.where((g) =>
      !g.canceled && !g.mine && _between43(g.date) &&
      (!_inboxOnly || g.category == null) &&
      (needle.isEmpty || '${g.title} ${g.payer} ${_categoryName(g.category)}'.contains(needle))
    ).toList();

    return _box('تراکنش ها', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _search, onChanged: (_) => changeFinance57(() {}),
        decoration: const InputDecoration(hintText: 'جستجوی مبلغ، دسته یا توضیح')),
      const SizedBox(height: 8),
      Wrap(spacing: 7, children: [
        FilterChip(label: const Text('بدون دسته', style: TextStyle(fontSize: 10)),
          selected: _inboxOnly, onSelected: (v) => changeFinance57(() => _inboxOnly = v)),
        FilterChip(label: const Text('نمایش حذف شده', style: TextStyle(fontSize: 10)),
          selected: _showDeleted, onSelected: (v) => changeFinance57(() => _showDeleted = v)),
      ]),
      if (list.isEmpty && otherShared.isEmpty)
        _hint(_inboxOnly ? 'تراکنش بدون دسته ای در این بازه نیست.' : 'در این بازه تراکنشی ثبت نشده است.'),
      for (final group in otherShared)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: _Sticker(_categorySticker(group.category), size: 27),
          title: Text(group.title, style: const TextStyle(fontSize: 12)),
          subtitle: _hint('دنگ · سهم من ${_moneyText(group.own)} تومان · پرداخت: ${group.payer} · ${_date43(group.date)}'),
          trailing: const Icon(Icons.chevron_left, size: 18),
          onTap: () => _sharedDetails43(group),
        ),
      for (final e in list)
        Container(
          margin: const EdgeInsets.only(top: 11),
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(color: _input, borderRadius: BorderRadius.circular(13),
            border: Border.all(color: _hairline)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (e.kind != 'transfer') ...[
                _Sticker(_categorySticker(e.category), size: 27),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(
                e.source == 'sms' ? (e.credit ? 'واریز بانکی' : 'برداشت بانکی') :
                e.kind == 'pending' ? (e.credit ? 'واریز بانکی؛ تعیین نوع نشده' : 'برداشت بانکی؛ تعیین نوع نشده') :
                e.kind == 'asset_buy' ? 'تبدیل پول به دارایی' :
                e.kind == 'asset_sell' ? 'فروش دارایی؛ برگشت به حساب' : _moneyKinds[e.kind]!,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              )),
            ]),
            const SizedBox(height: 6),
            Text('${_moneyText(e.amount)} تومان', style: TextStyle(fontSize: 16,
              color: e.kind == 'income' ? _readableAccent(const Color(0xFF61D9B0)) : _text)),
            _hint('${_goalDateLabel(e.date)} · ${_accountName(e.account)}${e.target == null ? '' : ' ← ${_accountName(e.target)}'}'),
            _hint('${e.deleted ? 'حذف شده' : e.planned ? 'برنامه ریزی شده' : 'انجام شده'} · ${e.kind == 'asset_buy' || e.kind == 'asset_sell' ? 'دارایی، نه خرج یا درآمد عادی' : e.kind == 'transfer' ? 'انتقال، نه هزینه' : _categoryName(e.category)}'),
            if (_sharedFor43(e.id) != null)
              _hint('دنگ · سهم من: ${_moneyText(_personal43(e))} تومان'),
            if (e.note.isNotEmpty) _hint(e.note),
            Wrap(spacing: 3, children: [
              if (!e.deleted)
                TextButton(onPressed: () => _entry(edit: e), child: Text(
                  e.kind == 'asset_buy' || e.kind == 'asset_sell' ? 'جزئیات دارایی' :
                  e.uncategorized ? 'تعیین دسته و توضیح' : 'ویرایش',
                  style: const TextStyle(fontSize: 10))),
              if (e.kind != 'asset_buy' && e.kind != 'asset_sell')
                TextButton(onPressed: () => _deleteRestore(e),
                  child: Text(e.deleted ? 'بازگردانی' : 'حذف', style: const TextStyle(fontSize: 10))),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: _dialogTitle(c, 'تاریخچه تراکنش'),
                    content: SizedBox(width: 350, child: SingleChildScrollView(
                      child: Text(e.history.join('\n\n'), style: const TextStyle(fontSize: 11, height: 1.8)),
                    )),
                  ),
                ),
                child: const Text('تاریخچه', style: TextStyle(fontSize: 10)),
              ),
            ]),
          ]),
        ),
    ]));
  }

  Widget _planning() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _commitments43(),
    _fold43('savings', 'پس انداز', 'هدفت را بساز؛ هر بار برای همان موضوع پول کنار بگذار', [
      FilledButton.icon(onPressed: _saveForGoal44, icon: const Icon(Icons.savings_outlined, size: 18),
        label: const Text('ثبت پس انداز برای یک هدف')),
      TextButton.icon(onPressed: _newGoal, icon: const Icon(Icons.add, size: 17),
        label: const Text('هدف پس انداز جدید')),
      if (_goals.every((g) => g.archived))
        _hint('مثلا سفر، گوشی یا خرید دلخواه؛ نام هدف و مبلغ لازم را خودت می نویسی.'),
      for (final g in _goals.where((g) => !g.archived))
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: _input, borderRadius: BorderRadius.circular(13),
            border: Border.all(color: g.achieved ? const Color(0xFF61D9B0) : _hairline)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Sticker(g.achieved ? 'extra_trophy' : 'target', size: 28),
              const SizedBox(width: 7),
              Expanded(child: Text(g.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            ]),
            if (g.preferredAccount != null)
              _hint('حساب / کارت هدف: ${_accountName(g.preferredAccount)}'),
            for (final allocation in g.allocations.entries.where((e) => e.value > 0))
              _hint('${_accountName(allocation.key)}: ${_moneyText(allocation.value)} تومان کنار گذاشته'),
            _hint(g.achieved ?
              'هدف ${_moneyText(g.target)} تومان تکمیل شده؛ اکنون ${_moneyText(g.saved)} تومان کنار گذاشته مانده.' :
              '${_moneyText(g.saved)} از ${_moneyText(g.target)} تومان'),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: g.achieved ? 1.0 : (g.saved / g.target).clamp(0.0, 1.0).toDouble(),
              minHeight: 5,
              color: g.achieved ? const Color(0xFF61D9B0) : _purple,
              backgroundColor: _surface,
            ),
            const SizedBox(height: 7),
            _hint(g.achieved ? 'پس انداز برای «${g.name}» کامل شد!' :
              '${_moneyText(g.target - g.saved)} تومان تا تکمیل'),
            Wrap(children: [
              TextButton(onPressed: g.achieved ? null : () => _allocate(g),
                child: const Text('برای این هدف پس انداز کن', style: TextStyle(fontSize: 10))),
              TextButton(onPressed: g.saved == 0 ? null : () => _allocate(g, release: true),
                child: const Text('برداشت برای استفاده', style: TextStyle(fontSize: 10))),
              if (widget.assetsEnabled && g.saved > 0)
                TextButton(onPressed: () => _newAsset45(goal: g),
                  child: const Text('خرید دارایی با این پس انداز', style: TextStyle(fontSize: 10))),
              PopupMenuButton<String>(
                tooltip: 'ویرایش یا بایگانی هدف',
                icon: const Icon(Icons.more_horiz, size: 19),
                onSelected: (action) {
                  if (action == 'edit') {
                    _editGoal43(g);
                    return;
                  }
                  if (action == 'reopen') {
                    if (g.saved >= g.target) {
                      _notice('این هدف هنوز پر است؛ برای مبلغ جدید، هدف را ویرایش کن.');
                      return;
                    }
                    changeFinance57(() => g.achieved = false);
                    return;
                  }
                  if (g.saved != 0) {
                    _notice('اول پول کنار گذاشته شده این هدف را آزاد کن.');
                    return;
                  }
                  changeFinance57(() => g.archived = true);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('ویرایش هدف')),
                  PopupMenuItem(value: 'archive', child: Text('بایگانی هدف')),
                  PopupMenuItem(value: 'reopen', child: Text('فعال کردن دوباره هدف')),
                ],
              ),
            ]),
          ]),
        ),
      _hint('پس انداز کردن برای هدف، پول را در بانک جابه جا نمی کند و دوباره از موجودی کم نمی کند.'),
    ]),
    _fold43('budgets', 'سقف خرج (اختیاری)', 'اگر دوست داشتی برای خرج یک دسته سقف بگذار', [
      OutlinedButton.icon(onPressed: _budget, icon: const Icon(Icons.add, size: 18),
        label: const Text('سقف خرج جدید')),
      for (final b in _budgets.where((b) => !b.archived))
        Builder(builder: (_) {
          final spent = _expenseFor43(b.category, b.start, b.end);
          return Padding(padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                _Sticker(_categorySticker(b.category), size: 26),
                const SizedBox(width: 7),
                Expanded(child: Text(_categoryName(b.category), style: const TextStyle(fontSize: 12))),
              ]),
              _hint('${_date43(b.start)} تا ${_date43(b.end)}'),
              _hint('${_moneyText(spent)} از ${_moneyText(b.limit)} تومان'),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: (spent / b.limit).clamp(0.0, 1.0).toDouble(),
                minHeight: 5,
                color: spent > b.limit ? const Color(0xFFFF8E9D) : _purple,
                backgroundColor: _input,
              ),
              Wrap(children: [
                TextButton(onPressed: () => _editBudget43(b),
                  child: const Text('ویرایش', style: TextStyle(fontSize: 10))),
                TextButton(onPressed: () => changeFinance57(() => b.archived = true),
                  child: const Text('بایگانی', style: TextStyle(fontSize: 10))),
              ]),
            ]),
          );
        }),
    ]),
    if (_goals.any((g) => g.archived) || _budgets.any((b) => b.archived))
      _fold43('archived', 'بایگانی هدف و سقف خرج', 'بازگردانی موارد قبلی', [
        for (final g in _goals.where((g) => g.archived))
          ListTile(
            title: Text(g.name, style: const TextStyle(fontSize: 12)),
            trailing: TextButton(onPressed: () => changeFinance57(() => g.archived = false),
              child: const Text('بازگردانی')),
          ),
        for (final b in _budgets.where((b) => b.archived))
          ListTile(
            title: Text(_categoryName(b.category), style: const TextStyle(fontSize: 12)),
            trailing: TextButton(onPressed: () => changeFinance57(() => b.archived = false),
              child: const Text('بازگردانی')),
          ),
      ]),
  ]);

  Widget _reports() {
    final sums = <int, int>{};
    for (final e in _rangeEntries.where((e) => !e.deleted && !e.planned && e.kind == 'expense')) {
      sums[e.category ?? 0] = (sums[e.category ?? 0] ?? 0) + _personal43(e);
    }
    for (final g in _shared43.where((g) => !g.canceled && !g.mine && _between43(g.date))) {
      sums[g.category ?? 0] = (sums[g.category ?? 0] ?? 0) + g.own;
    }
    final total = sums.values.fold<int>(0, (s, n) => s + n);
    final sorted = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return _box('پولم کجا خرج شده؟', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hint('جمع خرج من: ${_moneyText(total)} تومان'),
      const SizedBox(height: 12),
      if (total == 0) _hint('هنوز خرجی در این بازه ثبت نشده است.'),
      for (final e in sorted.where((e) => e.value > 0))
        Padding(padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Sticker(_categorySticker(e.key), size: 27),
              const SizedBox(width: 8),
              Expanded(child: Text(_categoryName(e.key), style: const TextStyle(fontSize: 12))),
            ]),
            _hint('${_moneyText(e.value)} تومان · ${_progressNumber(e.value / total * 100)}٪'),
            const SizedBox(height: 5),
            LinearProgressIndicator(value: e.value / total, minHeight: 6,
              color: _purple, backgroundColor: _input),
          ]),
        ),
      _hint('فقط سهم خودت از دنگ شمرده می شود. انتقال بین حساب ها، تسویه بدهی و طلب و کنار گذاشتن پس انداز، خرج یا درآمد دوباره نیستند.'),
    ]));
  }

  Widget _range43() => _box('بازه نمایش', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _hint('${_date43(_from)} تا ${_date43(_to)}'),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('تغییر بازه (اختیاری)', style: TextStyle(fontSize: 11)),
      children: [
        TextButton(onPressed: () => changeFinance57(() {
          final now = _today43;
          final j = _goalJalali(now);
          _from = _progressDate(_goalGregorian(j.$1, j.$2, 1));
          _to = now;
        }), child: const Text('این ماه')),
        _popupField('از تاریخ', _date43(_from), () async {
          final d = await _moneyPickDate(context, _from, 'از تاریخ');
          if (!mounted || d == null) return;
          final date = _progressDate(d);
          if (date.isAfter(_to)) {
            _notice('شروع بعد از پایان است.');
            return;
          }
          changeFinance57(() => _from = date);
        }),
        const SizedBox(height: 12),
        _popupField('تا تاریخ', _date43(_to), () async {
          final d = await _moneyPickDate(context, _to, 'تا تاریخ');
          if (!mounted || d == null) return;
          final date = _progressDate(d);
          if (date.isBefore(_from) || date.isAfter(_today43)) {
            _notice('پایان باید از شروع تا امروز باشد.');
            return;
          }
          changeFinance57(() => _to = date);
        }),
        const SizedBox(height: 10),
      ],
    ),
  ]));
}
