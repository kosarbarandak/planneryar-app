part of 'planner_ui.dart';

// File 57 of 65. The finance ledger attached to the real custom read/write
// path of file 48, with assets, bank-SMS documents, form drafts and the
// coordination between a draft, its record and a deletion.
//
// Money contract in one sentence: every model integer is RIAL; every label and
// every amount field on this page is TOMAN with at most one decimal. An amount
// enters a field through _moneyInput56 and leaves it through _moneyParse, once.
// A count (installment count, paid count) uses _countParse56 and never
// _moneyParse, so a count is never silently multiplied by ten.
//
// Nothing here writes a bank SMS into the ledger. The ledger is one document,
// and a purchase with its cash movement is one mutation.

// How a commit attempt ended. "failed" means the store did not confirm it,
// which is not the same as "refused" (the ledger itself said no).
enum _FinanceRun57 { committed, refused, failed }

class _FinanceOutcome57 {
  final _FinanceRun57 run;
  final String? reason;
  const _FinanceOutcome57(this.run, [this.reason]);

  bool get ok => run == _FinanceRun57.committed;
  bool get failed => run == _FinanceRun57.failed;
}

// A ledger that contradicts its own arithmetic. Refused, never retried.
class _FinanceRefusal57 implements Exception {
  final String reason;
  const _FinanceRefusal57(this.reason);

  @override
  String toString() => reason;
}

// One change to the ledger: do it, prove it, or put it back.
//
// [mutate] runs against the live models, [check] returns a refusal reason or
// null, and [undo] reverses the individual field writes [mutate] made. List
// membership and order are restored by the commit path from its own rollback
// point, so [undo] never rebuilds a list.
class _FinanceOp57 {
  final String label;
  final void Function() mutate;
  final String? Function() check;
  final void Function() undo;

  // Draft keys this operation consumed. They are deleted inside the same
  // state that stores the record they belonged to.
  final Set<String> dropDraft;

  const _FinanceOp57({
    required this.label,
    required this.mutate,
    required this.check,
    required this.undo,
    this.dropDraft = const <String>{},
  });

}

String _financeFailure57(Object error) {
  if (error is PlannerConcurrentWrite) {
    return 'نسخه ذخیره شده عوض شد. اطلاعات دوباره خوانده می شود؛ اگر تغییرت را می بینی دوباره ثبت نکن.';
  }
  if (error is PlannerStorageFailure) {
    return 'ثبت در حافظه دستگاه انجام نشد. تغییر در صف ماند و بعدا دوباره تلاش می شود.';
  }
  return 'ثبت انجام نشد. تغییر در صف ماند و بعدا دوباره تلاش می شود.';
}

// ---------------------------------------------------------------------------
// Price quote: one gram of 18-karat gold and one US dollar, both in TOMAN
// ---------------------------------------------------------------------------

class _AssetQuote45 {
  final int dollar, gold;
  final double? dollarChange, goldChange;
  final DateTime sourceTime, received;
  final String date, time;

  _AssetQuote45(this.dollar, this.gold, this.dollarChange, this.goldChange, this.sourceTime, this.received, this.date, this.time);

  static _AssetQuote45 parse(String text, DateTime received) {
    final root = jsonDecode(text);
    if (root is! Map || root['rates'] is! Map) throw const FormatException('ساختار قیمت معتبر نیست.');
    int rate(String key) {
      final n = root['rates'][key];
      if (n is! num || !n.isFinite || n <= 0 || n > 10000000000 || n != n.round()) throw const FormatException('نرخ معتبر تومان دریافت نشد.');
      return n.round();
    }
    final date = '${root['date'] ?? ''}', time = '${root['time'] ?? ''}';
    final match = RegExp(r'^(1[34]\d{2})/(\d{2})/(\d{2})$').firstMatch(date);
    if (match == null) throw const FormatException('تاریخ قیمت معتبر نیست.');
    final y = int.parse(match[1]!), m = int.parse(match[2]!), d = int.parse(match[3]!);
    if (m < 1 || m > 12 || d < 1 || d > _goalMonthLength(y, m)) throw const FormatException('روز قیمت معتبر نیست.');
    var h = 0, minute = 0;
    if (time.isNotEmpty) {
      final t = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time);
      if (t == null) throw const FormatException('ساعت قیمت معتبر نیست.');
      h = int.parse(t[1]!); minute = int.parse(t[2]!);
      if (h > 23 || minute > 59) throw const FormatException('ساعت قیمت معتبر نیست.');
    }
    final g = _goalGregorian(y, m, d);
    // Quote timestamps are Tehran time, independent of the device timezone.
    final source = DateTime.utc(g.year, g.month, g.day, h, minute).subtract(const Duration(hours: 3, minutes: 30));
    if (source.isAfter(received.toUtc().add(const Duration(minutes: 10)))) throw const FormatException('تاریخ منبع جلوتر از زمان فعلی است؛ ساعت دستگاه یا منبع را بررسی کن.');
    double? change(String key) {
      final c = root['change']; final v = c is Map ? c[key] : null;
      return v is num && v.isFinite && v.abs() <= 1000 ? v.toDouble() : null;
    }
    return _AssetQuote45(rate('dollar'), rate('gold'), change('dollar'), change('gold'), source, received.toUtc(), date, time);
  }

  bool get stale => time.isEmpty || DateTime.now().toUtc().difference(sourceTime) > const Duration(minutes: 30);

  /// Value of the remaining quantity of [lot], in RIAL.
  ///
  /// The source publishes TOMAN. The multiplication by ten happens exactly
  /// here and nowhere else, so a price can never be counted in the wrong unit.
  int? value(_AssetLot45 lot) {
    final numerator = BigInt.from(lot.kind == 'gold' ? gold : dollar) * BigInt.from(lot.left) * BigInt.from(lot.kind == 'gold' ? lot.karat : 18);
    final denominator = BigInt.from(18000000);
    final value = (numerator + denominator ~/ BigInt.two) ~/ denominator;
    return value > BigInt.from(1000000000000000) ? null : value.toInt();
  }
}

// ---------------------------------------------------------------------------
// The finance page
// ---------------------------------------------------------------------------

class _FinancePage extends StatefulWidget {
  final VoidCallback onBack;
  final bool assetsEnabled, active;

  const _FinancePage({
    required this.onBack,
    required this.assetsEnabled,
    required this.active,
  });

  @override
  State<_FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<_FinancePage> with _StoredPage<_FinancePage> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _accounts = <_MoneyAccount>[];
  final _categories = <_MoneyCategory>[];
  final _entries = <_MoneyEntry>[];
  final _budgets = <_MoneyBudget>[];
  final _goals = <_MoneyGoal>[];
  final _debts43 = <_Debt43>[];
  final _shared43 = <_Shared43>[];
  final _assets45 = <_AssetLot45>[];

  // Drafts travel inside the same ledger document as the models they belong
  // to, so a saved record and the removal of its draft are one mutation and
  // can never disagree afterwards.
  final _forms57 = <String, _MoneyFormDraft56>{};
  final _people57 = <String, _SharedPeopleDraft56>{};

  // Bank SMS messages are independent documents, never rows of the ledger.
  final _sms57 = <PlannerFinanceSms>[];

  int _id = 10;
  int _section = 0;
  bool _inboxOnly = false;
  bool _showDeleted = false;
  bool _smsWanted = false;
  String _smsAccount = '';
  String _smsUnit = 'rial';
  String _smsSenders = '';
  late DateTime _from;
  late DateTime _to;

  String? _planOpen43;

  // One commit at a time. A second tap while a write is in flight is refused,
  // so the same operation is never applied twice from this page.
  bool _commitBusy57 = false;
  String? _commitLabel57;

  // Reading the SMS documents is a separate read from the ledger read.
  bool _smsBusy57 = false;

  _AssetQuote45? _quote45;
  DateTime? _lastQuoteAttempt45;
  bool _quoteBusy45 = false;
  String? _quoteError45;
  Timer? _quoteTimer45;
  bool _assetBusy45 = false;
  bool _disposed57 = false;

  @override
  void initState() {
    super.initState();
    _categories.addAll(_defaultCategories57());
    _resetRange57();
    _startQuotes45();
  }

  @override
  void dispose() {
    _disposed57 = true;
    _quoteTimer45?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // -------------------------------------------------------------------------
  // Storage: one ledger document through the custom callbacks of file 48.
  // -------------------------------------------------------------------------

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(
      session: session,
      area: PlannerArea.finance,
      id: PlannerFinanceAdapter.ledgerId,
      onChange: storageRedraw,
      customRead: () async => (await session.controller.readFinance()).ledger,
      customWrite: (data, revision) => session.controller.saveFinance(
        expectedLocalRevision: revision,
        state: data,
      ),
    ),
  ];

  // The binding reads and writes the ledger envelope. This page holds the
  // inner state, so export and import both cross the envelope exactly once.
  @override
  List<Map<String, Object?>> exportStoredValues() => [_envelope57(_encode57(const {}))];

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    final envelope = values.single;
    _loadMessages57();
    if (envelope == null) {
      // A brand new ledger starts with the five accepted starter categories
      // and nothing else: no demo account and no invented amount.
      _adopt57(
        _FinanceData56(
          nextId: 10,
          accounts: const [],
          categories: _defaultCategories57(),
          entries: const [],
          budgets: const [],
          goals: const [],
          debts: const [],
          shared: const [],
          assets: const [],
          forms: const {},
          peopleDrafts: const {},
        ),
        keepRange: false,
      );
      return;
    }
    _adopt57(_state57(envelope), keepRange: false);
  }

  /// The value the 48 binding holds: one finance ledger document.
  Map<String, Object?> _envelope57(Map<String, Object?> state) => {
    'kind': 'finance_state',
    'ledgerVersion': 1,
    'state': state,
  };

  /// The inner ledger state of a document. A document that is not our ledger
  /// is refused rather than replaced with empty data.
  _FinanceData56 _state57(Object? value) {
    if (value is! Map) {
      throw const FormatException('Unsupported finance ledger.');
    }
    final data = value;
    if (data['kind'] != 'finance_state' || data['ledgerVersion'] != 1 || data['state'] is! Map) {
      throw const FormatException('Unsupported finance ledger. Do not replace it with empty data.');
    }
    return _FinanceData56.read(data['state']);
  }

  /// Replaces every model and draft with [data], keeping the page chrome.
  void _adopt57(_FinanceData56 data, {bool keepRange = true}) {
    final from = _from;
    final to = _to;
    _accounts
      ..clear()
      ..addAll(data.accounts);
    _categories
      ..clear()
      ..addAll(data.categories);
    _entries
      ..clear()
      ..addAll(data.entries);
    _budgets
      ..clear()
      ..addAll(data.budgets);
    _goals
      ..clear()
      ..addAll(data.goals);
    _debts43
      ..clear()
      ..addAll(data.debts);
    _shared43
      ..clear()
      ..addAll(data.shared);
    _assets45
      ..clear()
      ..addAll(data.assets);
    _forms57
      ..clear()
      ..addAll(data.forms);
    _people57
      ..clear()
      ..addAll(data.peopleDrafts);
    _id = _nextFree57(data.nextId, [
      ...data.accounts.map((a) => a.id),
      ...data.categories.map((c) => c.id),
      ...data.entries.map((e) => e.id),
      ...data.budgets.map((b) => b.id),
      ...data.goals.map((g) => g.id),
      ...data.debts.map((d) => d.id),
      ...data.shared.map((g) => g.id),
      ...data.assets.map((a) => a.id),
      for (final a in data.assets) ...[
        if (a.entry != null) a.entry!,
        if (a.originalExpense != null) a.originalExpense!.id,
        ...a.sales.map((s) => s.entry),
      ],
    ]);
    _planOpen43 = null;
    _guardSection57();
    if (keepRange) {
      _from = from;
      _to = to;
    } else {
      _resetRange57();
    }
    storageRedraw();
  }

  static List<_MoneyCategory> _defaultCategories57() => [
    _MoneyCategory(1, 'حقوق', 'income', sticker: 'work'),
    _MoneyCategory(2, 'درآمد دیگر', 'income', sticker: 'money'),
    _MoneyCategory(3, 'خوراک', 'expense', sticker: 'food'),
    _MoneyCategory(4, 'خرید', 'expense', sticker: 'extra_shopping_bags'),
    _MoneyCategory(5, 'رفت و آمد', 'expense', sticker: 'extra_automobile'),
  ];

  void _resetRange57() {
    final now = DateTime.now();
    final j = _goalJalali(now);
    _from = _progressDate(_goalGregorian(j.$1, j.$2, 1));
    _to = _progressDate(now);
  }

  // A hidden feature must never keep its tab silently selected.
  void _guardSection57() {
    if (!widget.assetsEnabled && _section == 4) _section = 0;
    if (_section < 0 || _section > 4) _section = 0;
  }

  // The counter stays above every identifier the stored ledger already uses,
  // including the identifiers held inside an asset's saved original expense.
  static int _nextFree57(int nextId, Iterable<int> used) {
    var maximum = 0;
    for (final id in used) {
      if (id > maximum) maximum = id;
    }
    return nextId > maximum ? nextId : maximum + 1;
  }

  _FinanceData56 _snapshot57() => _FinanceData56(
    nextId: _id,
    accounts: _accounts,
    categories: _categories,
    entries: _entries,
    budgets: _budgets,
    goals: _goals,
    debts: _debts43,
    shared: _shared43,
    assets: _assets45,
    forms: _forms57,
    peopleDrafts: _people57,
  );

  // -------------------------------------------------------------------------
  // One commit path for every change to the ledger
  // -------------------------------------------------------------------------

  /// The hook the views of file 56 call for their own changes.
  ///
  /// It applies the change to memory at once, so a tab, a range or a search box
  /// answers immediately, and then it confirms the resulting ledger through
  /// the normal capture/flush path. A view-only change produces an identical
  /// document, so it never causes a needless save; a ledger change (archiving a
  /// goal, clearing a "complete" flag) is captured and stored by the same path
  /// every other operation uses, and a refused store is reported instead of
  /// being silently assumed to have worked.
  void changeFinance57(VoidCallback change) {
    if (_disposed57 || !mounted) return;
    setState(change);
    unawaited(_confirmChange57());
  }

  Future<void> _confirmChange57() async {
    if (_loading || _loadFailure != null) return;
    try {
      await flushStored();
    } catch (error) {
      if (mounted) _notice(_financeFailure57(error));
    }
  }

  /// Runs [build] against the live ledger, stores it, or puts it back exactly.
  ///
  /// The rollback point is the full ledger taken before anything is touched,
  /// so a refusal restores every field, every list and every draft. A declined
  /// correction therefore cannot leave half a purchase behind.
  ///
  /// A storage failure is reported as a failure, never as success. The applied
  /// model is kept and the pending payload stays in the binding, so the next
  /// flush retries exactly that payload instead of replaying the operation.
  Future<_FinanceOutcome57> editFinance57(
    _FinanceOp57 Function() build, {
    String? success,
  }) async {
    if (_disposed57 || !mounted) {
      return const _FinanceOutcome57(_FinanceRun57.refused);
    }
    if (_commitBusy57) {
      return const _FinanceOutcome57(_FinanceRun57.refused);
    }
    final _FinanceData56 rollback;
    try {
      rollback = _FinanceData56.read(_snapshot57().toJson());
    } catch (error) {
      return const _FinanceOutcome57(
        _FinanceRun57.refused,
        'وضعیت فعلی دفتر خوانده نشد؛ برای ادامه دوباره بارگذاری کن.',
      );
    }
    _commitBusy57 = true;
    final op = build();
    _commitLabel57 = op.label;
    storageRedraw();
    try {
      op.mutate();
      final problem = op.check();
      if (problem != null) {
        op.undo();
        _adopt57(rollback);
        return _FinanceOutcome57(_FinanceRun57.refused, problem);
      }
      final encoded = _encode57(op.dropDraft);
      _FinanceData56.read(encoded);
      for (final key in op.dropDraft) {
        _forms57.remove(key);
        _people57.remove(key);
      }
      await _write57(_envelope57(encoded));
      if (success != null && mounted) _notice(success);
      return const _FinanceOutcome57(_FinanceRun57.committed);
    } on FormatException {
      op.undo();
      _adopt57(rollback);
      return const _FinanceOutcome57(
        _FinanceRun57.refused,
        'این تغییر با ساختار دفتر سازگار نیست؛ ثبت نشد.',
      );
    } on _FinanceRefusal57 catch (refusal) {
      op.undo();
      _adopt57(rollback);
      if (mounted) _notice(refusal.reason);
      return _FinanceOutcome57(_FinanceRun57.refused, refusal.reason);
    } catch (error) {
      // The store did not confirm. Keep the applied model and the pending
      // payload; never claim success and never apply the operation again.
      final message = _financeFailure57(error);
      if (mounted) _notice(message);
      return _FinanceOutcome57(_FinanceRun57.failed, message);
    } finally {
      _commitLabel57 = null;
      _commitBusy57 = false;
      if (mounted) storageRedraw();
    }
  }

  /// Sends one validated document through this page's own binding, waits for
  /// the store to confirm it, and proves the stored value by re-reading it.
  ///
  /// Success is reported only after BOTH the flush resolved AND the document
  /// that is now stored parses back to exactly what was sent. The check never
  /// uses a private field of the binding: it asks the session's own reader,
  /// so a future change inside file 48 cannot quietly turn this into a lie.
  Future<void> _write57(Map<String, Object?> document) async {
    if (_loading) {
      throw const _FinanceRefusal57('دفتر هنوز خوانده نشده است؛ ثبت نشد.');
    }
    if (_loadFailure != null) {
      throw const _FinanceRefusal57('خواندن دفتر انجام نشده بود؛ اول دوباره بارگذاری کن.');
    }
    final _UiSession session;
    try {
      session = _PlannerScope.of(context);
    } on StateError {
      throw const _FinanceRefusal57('اتصال مالی این صفحه پیدا نشد؛ ثبت نشد.');
    }
    _UiBinding? binding;
    for (final candidate in _bindings) {
      if (candidate.area == PlannerArea.finance) {
        binding = candidate;
        break;
      }
    }
    if (binding == null) {
      throw const _FinanceRefusal57('اتصال ذخیره مالی آماده نیست؛ ثبت نشد.');
    }
    // Capture exactly the document that was validated a moment ago. If the
    // binding is not loaded yet, nothing is stored and nothing is claimed.
    binding.capture(document);
    await binding.flush();
    final failure = binding.failure;
    if (failure != null) throw failure;
    // Re-read and compare. The binding keeps the pending payload on failure,
    // so this either matches what we sent or the write did not land.
    final stored = await session.controller.readFinance();
    final ledger = stored.ledger;
    if (ledger == null) {
      throw const _FinanceRefusal57('ذخیره مالی تایید نشد؛ تغییر در صف ماند.');
    }
    if (plannerCanonicalJson(ledger.data) != plannerCanonicalJson(document)) {
      throw const _FinanceRefusal57('ذخیره مالی تایید نشد؛ تغییر در صف ماند.');
    }
  }

  /// Drafts of the ledger, with this operation's draft rule applied.
  ///
  /// Only a consumed draft disappears, and it disappears in the very document
  /// that stores the record it belonged to. Every other draft is carried
  /// exactly as it was.
  Map<String, Object?> _encode57(Set<String> dropDraft) {
    final forms = <String, _MoneyFormDraft56>{};
    for (final entry in _forms57.entries) {
      if (dropDraft.contains(entry.key)) continue;
      forms[entry.key] = entry.value;
    }
    final people = <String, _SharedPeopleDraft56>{};
    for (final entry in _people57.entries) {
      if (dropDraft.contains(entry.key)) continue;
      people[entry.key] = entry.value;
    }
    return _FinanceData56(
      nextId: _id,
      accounts: _accounts,
      categories: _categories,
      entries: _entries,
      budgets: _budgets,
      goals: _goals,
      debts: _debts43,
      shared: _shared43,
      assets: _assets45,
      forms: forms,
      peopleDrafts: people,
    ).toJson();
  }

  /// Stores a form draft. A draft is data rather than a finance operation, so
  /// it rides the debounced path and never blocks the dialog being typed in.
  void _saveDraft57(String key, _MoneyFormDraft56 draft) {
    if (_disposed57) return;
    setState(() {
      _forms57[key] = draft;
    });
  }

  void _savePeopleDraft57(String key, _SharedPeopleDraft56 draft) {
    if (_disposed57) return;
    setState(() {
      _people57[key] = draft;
    });
  }

  _MoneyFormDraft56? _draft57(String key) => _forms57[key];

  _SharedPeopleDraft56? _peopleDraft57(String key) => _people57[key];

  String _draftKey57(String form) => 'form.$form';

  // -------------------------------------------------------------------------
  // Small finance readers used by the views of file 56
  // -------------------------------------------------------------------------

  Future<Map<String, String>?> _form(
    String title,
    List<_MoneyField> fields, {
    String? notice,
    String? Function(Map<String, String>)? validate,
    String? draftKey,
  }) => showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _MoneyForm(
      title: title,
      fields: fields,
      notice: notice,
      validate: validate,
      draft: draftKey == null ? null : _draft57(draftKey),
      onDraft: draftKey == null ? null : (draft) => _saveDraft57(draftKey, draft),
    ),
  );

  String _accountName(int? id) {
    final a = _accounts.where((a) => a.id == id).firstOrNull;
    return a == null ? 'حساب نامشخص' : '${a.name}${a.last4.isEmpty ? '' : ' · کارت ${_fa(a.last4)}'}';
  }

  String _categorySticker(int? id) =>
    _categories.where((c) => c.id == id).map((c) => c.sticker).firstOrNull ?? 'money';

  String _categoryName(int? id) =>
    _categories.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? 'بدون دسته';

  Map<String, String> get _accountOptions =>
    {for (final a in _accounts.where((a) => !a.archived)) '${a.id}': _accountName(a.id)};

  /// Real ledger entries only. A bank SMS never becomes a row here.
  List<_MoneyEntry> get _allEntries57 => _entries;

  Map<int, int> _balances(Iterable<_MoneyEntry> entries) {
    final balances = {for (final a in _accounts) a.id: a.opening};
    final today = _progressDate(DateTime.now());
    for (final e in entries) {
      if (e.deleted || e.planned || _progressDate(e.date).isAfter(today)) continue;
      final plus = e.kind == 'income' || e.kind == 'asset_sell' || e.kind == 'pending' && e.credit;
      balances[e.account] = (balances[e.account] ?? 0) + (plus ? e.amount : -e.amount);
      if (e.kind == 'transfer' && e.target != null) balances[e.target!] = (balances[e.target!] ?? 0) + e.amount;
    }
    for (final debt in _debts43.where((d) => !d.canceled && !d.date.isAfter(today))) {
      if (debt.cashAccount != null) balances[debt.cashAccount!] = balances[debt.cashAccount!]! + (debt.owe ? debt.amount : -debt.amount);
      for (final payment in debt.payments.where((p) => !p.deleted && !p.date.isAfter(today))) {
        balances[payment.account] = balances[payment.account]! + (debt.owe ? -payment.amount : payment.amount);
      }
    }
    return balances;
  }

  int _reserved(int account) =>
    _goals.where((g) => !g.archived).fold<int>(0, (sum, g) => sum + (g.allocations[account] ?? 0));

  bool _inRange(_MoneyEntry e) => !_progressDate(e.date).isBefore(_from) && !_progressDate(e.date).isAfter(_to);

  List<_MoneyEntry> get _rangeEntries => _entries.where(_inRange).toList()
    ..sort((a, b) {
      final order = b.date.compareTo(a.date);
      return order == 0 ? b.id.compareTo(a.id) : order;
    });

  int _sum(String kind) => _rangeEntries
    .where((e) => !e.deleted && !e.planned && e.kind == kind)
    .fold<int>(0, (sum, e) => sum + (kind == 'expense' ? _personal43(e) : e.amount)) +
    (kind == 'expense'
      ? _shared43.where((g) => !g.canceled && !g.mine && _between43(g.date)).fold<int>(0, (sum, g) => sum + g.own)
      : 0);

  String _date43(DateTime date) => _goalDateLabel(date);

  DateTime get _today43 => _progressDate(DateTime.now());

  bool _between43(DateTime date) =>
    !_progressDate(date).isBefore(_from) && !_progressDate(date).isAfter(_to);

  _Shared43? _sharedFor43(int entry) =>
    _shared43.where((g) => !g.canceled && g.entry == entry).firstOrNull;

  int _personal43(_MoneyEntry entry) => _sharedFor43(entry.id)?.own ?? entry.amount;

  int _debtTotal43(bool owe, {bool withInstallments = true}) => _debts43
    .where((d) => d.owe == owe && !d.canceled && (withInstallments || !d.standaloneInstallment))
    .fold<int>(0, (s, d) => s + d.remaining);

  int _paidInstallmentCount44(_Debt43 plan) => plan.outstanding.where((p) => p.$2 == 0).length;

  int _installmentRemaining44() => _debts43
    .where((d) => !d.canceled && d.standaloneInstallment)
    .fold<int>(0, (s, d) => s + d.remaining);

  String _nextDue43(_Debt43 debt) {
    final next = debt.outstanding.where((p) => p.$2 > 0).firstOrNull;
    if (next == null) return 'قسط ها تسویه شده اند';
    return '${_date43(next.$1)} · ${_moneyText(next.$2)} تومان${next.$1.isBefore(_today43) ? ' · عقب افتاده' : ''}';
  }

  /// The single place that refuses an impossible cash position, so every
  /// operation is judged by the same rule and no operation can skip it.
  String? _cashIssue43() {
    final balances = _balances(_entries);
    for (final a in _accounts) {
      final value = balances[a.id];
      if (value == null) return 'حساب «${a.name}» در محاسبه موجودی پیدا نشد.';
      if (value.abs() > 1000000000000000) return 'مجموع حساب خارج از محدوده است.';
      if (_reserved(a.id) > 0 && value < _reserved(a.id)) {
        return 'ابتدا از پس انداز کنار گذاشته شده این حساب کم کن.';
      }
    }
    return null;
  }

  String? _accountIssue43(int? id, DateTime date) {
    final account = _accounts.where((a) => a.id == id && !a.archived).firstOrNull;
    if (account == null) return 'یک حساب فعال انتخاب کن.';
    if (date.isBefore(_progressDate(account.opened))) return 'تاریخ قبل از شروع این حساب است.';
    return null;
  }

  Future<bool> _confirm43(String title, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: _dialogTitle(c, title),
        content: Text(message, style: const TextStyle(fontSize: 12, height: 1.9)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تایید')),
        ],
      ),
    ) ?? false;

  Future<void> _selectFinance45(int section) async {
    if (section == 4 && !widget.assetsEnabled) return;
    setState(() {
      _section = section;
    });
    if (section == 4) await _refreshQuotes45();
  }

  // -------------------------------------------------------------------------
  // Accounts, categories and categories' stickers
  // -------------------------------------------------------------------------

  Future<void> _createAccount({_MoneyAccount? edit}) async {
    final canChangeOpening = edit == null ||
      !_entries.any((e) => e.account == edit.id || e.target == edit.id) &&
      !_debts43.any((d) => d.cashAccount == edit.id || d.payments.any((p) => p.account == edit.id)) &&
      _reserved(edit.id) == 0;
    final values = await _form(
      edit == null ? 'حساب جدید' : 'ویرایش حساب',
      [
        _MoneyField('name', 'نام حساب', value: edit?.name ?? ''),
        _MoneyField('kind', 'نوع حساب', value: edit?.kind ?? 'bank', type: 'select', options: (_) => _moneyAccountKinds),
        _MoneyField('last4', 'فقط چهار رقم آخر کارت (اختیاری)', value: edit?.last4 ?? '', required: false, max: 4,
          visible: (v) => v['kind'] == 'bank' || v['kind'] == 'saving'),
        if (canChangeOpening) ...[
          _MoneyField('opening', 'موجودی اولیه به تومان', value: _moneyInput56(edit?.opening ?? 0), type: 'money', signed: true, zero: true),
          _MoneyField('date', 'تاریخ این موجودی', value: _moneyDate(edit?.opened ?? _today43), type: 'date'),
        ],
      ],
      draftKey: _draftKey57(edit == null ? 'account.new' : 'account.${edit.id}'),
      notice: canChangeOpening
        ? 'یک حساب / کارت در دفتر خودت تعریف می کنی؛ به بانک وصل نمی شود. شماره کامل کارت، رمز و CVV2 را وارد نکن.'
        : 'این حساب سابقه مالی دارد؛ فقط نام و نوعش تغییر می کنند تا محاسبه های قبلی خراب نشوند.',
      validate: (v) {
        if (v['name']!.trim().isEmpty) return 'نام حساب را بنویس.';
        if (_accounts.any((a) => a.id != edit?.id && a.name == v['name'])) return 'این نام حساب قبلا استفاده شده است.';
        if ((v['kind'] == 'bank' || v['kind'] == 'saving') && v['last4']!.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(_moneyAscii(v['last4']!))) {
          return 'فقط چهار رقم آخر کارت را بنویس؛ شماره کامل، رمز و CVV2 لازم نیست.';
        }
        if (canChangeOpening) {
          if (_moneyParse(v['opening']!, signed: true, zero: true) == null) return 'موجودی اولیه را به تومان بنویس.';
          if (_progressDate(DateTime.parse(v['date']!)).isAfter(_today43)) return 'تاریخ موجودی اولیه نباید آینده باشد.';
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final editOpening = edit?.opening ?? 0;
    final opening = canChangeOpening
      ? _moneyParse(values['opening']!, signed: true, zero: true)!
      : editOpening;
    final editOpened = edit?.opened ?? _today43;
    final opened = canChangeOpening
      ? _progressDate(DateTime.parse(values['date']!))
      : editOpened;
    final last4 = values['kind'] == 'bank' || values['kind'] == 'saving' ? _moneyAscii(values['last4']!) : '';
    final outcome = await editFinance57(() {
      final id = edit?.id ?? _id;
      void mutate() {
        if (edit == null) {
          _accounts.add(_MoneyAccount(id, values['name']!, values['kind']!, opening, opened)..last4 = last4);
          _id = _id > id ? _id : id + 1;
        } else {
          final index = _accounts.indexOf(edit);
          final replacement = _MoneyAccount(edit.id, values['name']!, values['kind']!, opening, opened)
            ..last4 = last4
            ..archived = edit.archived;
          _accounts[index] = replacement;
        }
      }
      return _FinanceOp57(
        label: 'account',
        mutate: mutate,
        check: _cashIssue43,
        undo: () {
          if (edit == null) {
            _accounts.removeWhere((a) => a.id == id);
            _id = id;
          } else {
            _accounts[_accounts.indexWhere((a) => a.id == edit.id)] = edit;
          }
        },
        dropDraft: {_draftKey57(edit == null ? 'account.new' : 'account.${edit.id}')},
      );
    }, success: edit == null ? 'حساب ثبت شد.' : 'حساب ویرایش شد.');
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<String?> _createCategory(String kind) async {
    final values = await _form(
      'دسته جدید',
      [
        const _MoneyField('name', 'نام دسته'),
        const _MoneyField('sticker', 'استیکر دسته', type: 'sticker', value: 'money'),
        _MoneyField('kind', 'کاربرد', value: kind == 'income' ? 'income' : 'expense', type: 'select',
          options: (_) => const {'expense': 'هزینه', 'income': 'درآمد'}),
      ],
      draftKey: _draftKey57('category.new.$kind'),
      validate: (v) => _categories.any((c) => c.name == v['name'] && c.kind == v['kind'])
        ? 'این دسته قبلا ساخته شده است.'
        : null,
    );
    if (!mounted || values == null) return null;
    final id = _id;
    final category = _MoneyCategory(id, values['name']!, values['kind']!, sticker: values['sticker']!);
    final outcome = await editFinance57(() => _FinanceOp57(
      label: 'category',
      mutate: () {
        _categories.add(category);
        _id = id + 1;
      },
      check: _cashIssue43,
      undo: () {
        _categories.remove(category);
        _id = id;
      },
      // The parent form keeps its own draft while it waits for this category.
      dropDraft: {_draftKey57('category.new.$kind')},
    ), success: 'دسته ساخته شد.');
    return outcome.ok ? '$id' : null;
  }

  Future<void> _editMoneyCategory43(_MoneyCategory category) async {
    final values = await _form(
      'ویرایش دسته',
      [
        _MoneyField('name', 'نام دسته', value: category.name),
        _MoneyField('sticker', 'استیکر دسته', type: 'sticker', value: category.sticker),
      ],
      draftKey: _draftKey57('category.${category.id}'),
      validate: (v) => _categories.any((c) => c.id != category.id && c.kind == category.kind && c.name == v['name'])
        ? 'این نام قبلا برای یک دسته استفاده شده است.'
        : null,
    );
    if (!mounted || values == null) return;
    final before = (category.name, category.sticker);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'category',
        mutate: () {
          category.name = values['name']!;
          category.sticker = values['sticker']!;
        },
        check: () => null,
        undo: () {
          category.name = before.$1;
          category.sticker = before.$2;
        },
        dropDraft: {_draftKey57('category.${category.id}')},
      ),
      success: 'دسته ویرایش شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _manage() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: _dialogTitle(dialogContext, 'مدیریت حساب و دسته'),
          content: SizedBox(
            width: 400,
            height: MediaQuery.sizeOf(dialogContext).height * .5,
            child: ListView(children: [
              FilledButton.icon(
                onPressed: () async {
                  await _createAccount();
                  if (dialogContext.mounted) refresh(() {});
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('حساب جدید'),
              ),
              for (final a in _accounts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_accountName(a.id), style: const TextStyle(fontSize: 13)),
                  subtitle: _hint(
                    '${_moneyAccountKinds[a.kind]}${a.archived ? ' · بایگانی' : ''}\n'
                    'موجودی ${_moneyText(_balances(_entries)[a.id] ?? a.opening)} · '
                    'پس انداز ${_moneyText(_reserved(a.id))} · '
                    'آزاد ${_moneyText((_balances(_entries)[a.id] ?? a.opening) - _reserved(a.id))} تومان',
                  ),
                  onTap: () async {
                    await _createAccount(edit: a);
                    if (dialogContext.mounted) refresh(() {});
                  },
                  trailing: IconButton(
                    tooltip: a.archived ? 'فعال کردن' : 'بایگانی',
                    icon: Icon(a.archived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 19),
                    onPressed: () async {
                      if (!a.archived && _reserved(a.id) > 0) {
                        _notice('ابتدا پول تخصیص داده شده این حساب را آزاد کن.');
                        return;
                      }
                      final before = a.archived;
                      await editFinance57(
                        () => _FinanceOp57(
                          label: 'account',
                          mutate: () {
                            a.archived = !a.archived;
                            if (a.archived && _smsAccount == '${a.id}') _smsWanted = false;
                          },
                          check: _cashIssue43,
                          undo: () {
                            a.archived = before;
                          },
                        ),
                        success: a.archived ? 'حساب بایگانی شد.' : 'حساب فعال شد.',
                      );
                      if (dialogContext.mounted) refresh(() {});
                    },
                  ),
                ),
              const Divider(),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await _createCategory('expense');
                  if (dialogContext.mounted) refresh(() {});
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('دسته هزینه جدید'),
              ),
              for (final c in _categories.where((c) => c.kind == 'expense'))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _Sticker(c.sticker, size: 26),
                  title: Text(c.name, style: const TextStyle(fontSize: 13)),
                  subtitle: _hint(c.archived ? 'بایگانی' : 'در دسته هزینه'),
                  onTap: () async {
                    await _editMoneyCategory43(c);
                    if (dialogContext.mounted) refresh(() {});
                  },
                ),
              const SizedBox(height: 6),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await _createCategory('income');
                  if (dialogContext.mounted) refresh(() {});
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('دسته درآمد جدید'),
              ),
              for (final c in _categories.where((c) => c.kind == 'income'))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _Sticker(c.sticker, size: 26),
                  title: Text(c.name, style: const TextStyle(fontSize: 13)),
                  onTap: () async {
                    await _editMoneyCategory43(c);
                    if (dialogContext.mounted) refresh(() {});
                  },
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن')),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Transactions
  // -------------------------------------------------------------------------

  Future<void> _quickEntry43() async {
    if (_accountOptions.isEmpty) await _createAccount();
    if (!mounted || _accountOptions.isEmpty) return;
    await _entry();
  }

  Future<void> _entry({_MoneyEntry? edit}) async {
    if (edit != null && (edit.kind == 'asset_buy' || edit.kind == 'asset_sell')) {
      final lot = _assetForEntry45(edit.id);
      if (lot != null) await _assetDetails45(lot);
      return;
    }
    if (edit != null && _sharedFor43(edit.id) != null) {
      _notice('این خرج به دنگ وصل است؛ اول دنگش را از برنامه ها لغو کن.');
      return;
    }
    if (_accountOptions.isEmpty) {
      _notice('ابتدا یک حساب فعال بساز.');
      return;
    }
    final kind = edit?.kind == 'pending' ? (edit!.credit ? 'income' : 'expense') : edit?.kind ?? 'expense';
    final values = await _form(
      edit == null ? 'ثبت تراکنش' : 'تعیین دسته / ویرایش',
      [
        _MoneyField('kind', 'نوع تراکنش', value: kind, type: 'select', options: (_) => _moneyKinds),
        // Amount is stored in RIAL and edited in TOMAN, so the initial value
        // is converted exactly once here.
        _MoneyField('amount', 'مبلغ به تومان', value: edit == null ? '' : _moneyInput56(edit.amount), type: 'money'),
        _MoneyField('account', 'حساب من',
          value: edit == null ? _accountOptions.keys.first : '${edit.account}',
          type: 'select', options: (_) => _accountOptions,
          visible: (_) => _accountOptions.length > 1 || edit != null && !_accountOptions.containsKey('${edit.account}')),
        _MoneyField('target', 'حساب مقصد', value: edit?.target == null ? '' : '${edit!.target}',
          type: 'select', options: (_) => _accountOptions, visible: (v) => v['kind'] == 'transfer'),
        _MoneyField('category', 'دسته', value: edit?.category == null ? '' : '${edit!.category}',
          type: 'select', required: false,
          options: (v) => {for (final c in _categories.where((c) => !c.archived && c.kind == v['kind'])) '${c.id}': c.name},
          stickers: () => {for (final c in _categories) '${c.id}': c.sticker},
          create: (v) => _createCategory(v['kind']!),
          visible: (v) => v['kind'] != 'transfer'),
        _MoneyField('date', 'تاریخ شمسی', value: _moneyDate(edit?.date ?? DateTime.now()), type: 'date'),
        if (edit?.planned == true)
          _MoneyField('status', 'وضعیت', value: 'planned', type: 'select',
            options: (_) => const {'done': 'انجام شده', 'planned': 'برنامه ریزی شده'}),
        _MoneyField('note', 'توضیح (اختیاری)', value: edit?.note ?? '', type: 'note', required: false, max: 500),
      ],
      draftKey: _draftKey57(edit == null ? 'entry.new' : 'entry.${edit.id}'),
      notice: 'اگر پول بین دو حساب خودت جابه جا شده، «انتقال» را انتخاب کن؛ درآمد یا خرج نیست.',
      validate: (v) {
        final date = _progressDate(DateTime.parse(v['date']!));
        if (v['status'] != 'planned' && date.isAfter(_progressDate(DateTime.now()))) {
          return 'تاریخ تراکنش انجام شده باید امروز یا قبل باشد؛ موعد آینده را در بخش قسط ها بنویس.';
        }
        final account = int.tryParse(v['account'] ?? '');
        final target = int.tryParse(v['target'] ?? '');
        if (!_accounts.any((a) => a.id == account && !a.archived)) return 'حساب فعال انتخاب کن.';
        if (v['kind'] == 'transfer' &&
            (account == target || !_accounts.any((a) => a.id == target && !a.archived))) {
          return 'حساب مقصد فعال و متفاوت انتخاب کن.';
        }
        for (final a in _accounts.where((a) => a.id == account || v['kind'] == 'transfer' && a.id == target)) {
          if (date.isBefore(_progressDate(a.opened))) return 'تاریخ تراکنش قبل از شروع حساب «${a.name}» است.';
        }
        if ((v['category'] ?? '').isNotEmpty && v['kind'] != 'transfer' &&
            !_categories.any((c) => '${c.id}' == v['category'] && !c.archived && c.kind == v['kind'])) {
          return 'دسته متناسب و فعال انتخاب کن.';
        }
        final trial = _fromValues(v, edit);
        final balances = _balances([..._entries.where((e) => e.id != edit?.id), trial]);
        for (final a in _accounts) {
          final value = balances[a.id] ?? a.opening;
          if (value.abs() > 1000000000000000) return 'مجموع موجودی خارج از محدوده است.';
          if (_reserved(a.id) > 0 && value < _reserved(a.id)) {
            return 'ابتدا تخصیص پس انداز حساب «${a.name}» را کاهش بده.';
          }
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final entry = _fromValues(values, edit);
    entry.history.add(
      '${_goalDateLabel(DateTime.now())} · ${edit == null ? 'ثبت' : 'ویرایش'}: '
      '${_moneyKinds[entry.kind]} ${_moneyText(entry.amount)} تومان، '
      '${_accountName(entry.account)}، ${_categoryName(entry.category)}',
    );
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'entry',
        mutate: () {
          if (edit == null) {
            _entries.add(entry);
            if (entry.id >= _id) _id = entry.id + 1;
          } else {
            final index = _entries.indexOf(edit);
            if (index >= 0) _entries[index] = entry;
          }
        },
        check: _cashIssue43,
        undo: () {
          if (edit == null) {
            _entries.remove(entry);
          } else {
            final index = _entries.indexWhere((e) => e.id == entry.id);
            if (index >= 0) _entries[index] = edit;
          }
        },
        dropDraft: {_draftKey57(edit == null ? 'entry.new' : 'entry.${edit.id}')},
      ),
      success: edit == null ? 'تراکنش ثبت شد.' : 'تراکنش ویرایش شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  _MoneyEntry _fromValues(Map<String, String> v, _MoneyEntry? old) => _MoneyEntry(
    old?.id ?? _id,
    v['kind']!,
    _moneyParse(v['amount']!)!,
    int.parse(v['account']!),
    DateTime.parse(v['date']!),
    target: v['kind'] == 'transfer' ? int.parse(v['target']!) : null,
    category: v['kind'] == 'transfer' ? null : int.tryParse(v['category'] ?? ''),
    planned: v['status'] == 'planned',
    note: v['note'] ?? '',
    source: old?.source ?? 'manual',
    credit: old?.credit ?? false,
    history: List<String>.of(old?.history ?? []),
  );

  Future<void> _deleteRestore(_MoneyEntry entry) async {
    if (entry.kind == 'asset_buy' || entry.kind == 'asset_sell') {
      _notice('برای لغو خرید یا فروش، جزئیات همان دارایی را باز کن تا حساب و مقدار دارایی با هم اصلاح شوند.');
      return;
    }
    if (_sharedFor43(entry.id) != null) {
      _notice('اول دنگ این خرج را از برنامه ها لغو کن.');
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: _dialogTitle(dialogContext, entry.deleted ? 'بازگردانی تراکنش' : 'حذف تراکنش'),
        content: Text(entry.deleted
          ? 'این تراکنش دوباره در محاسبه ها قرار بگیرد؟'
          : 'تراکنش از محاسبه ها حذف شود؟ سابقه اش باقی می ماند و قابل بازگردانی است.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تایید')),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    if (_accounts.any((a) => a.archived && (a.id == entry.account || a.id == entry.target))) {
      _notice('ابتدا حساب های مرتبط را فعال کن.');
      return;
    }
    final before = entry.deleted;
    final beforeHistory = List<String>.of(entry.history);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'entry',
        mutate: () {
          entry.deleted = !entry.deleted;
          entry.history.add(entry.deleted ? 'حذف از محاسبه ها' : 'بازگردانی');
        },
        check: _cashIssue43,
        undo: () {
          entry.deleted = before;
          entry.history
            ..clear()
            ..addAll(beforeHistory);
        },
      ),
      success: entry.deleted ? 'تراکنش حذف شد.' : 'تراکنش بازگردانده شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  // -------------------------------------------------------------------------
  // Budgets and savings goals
  // -------------------------------------------------------------------------

  Future<void> _budget() async {
    final values = await _form(
      'بودجه جدید',
      [
        _MoneyField('category', 'دسته هزینه', type: 'select',
          options: (_) => {for (final c in _categories.where((c) => !c.archived && c.kind == 'expense')) '${c.id}': c.name},
          stickers: () => {for (final c in _categories) '${c.id}': c.sticker},
          create: (_) => _createCategory('expense')),
        const _MoneyField('limit', 'سقف بودجه به تومان', type: 'money'),
        _MoneyField('from', 'از تاریخ', type: 'date', value: _moneyDate(_from)),
        _MoneyField('to', 'تا تاریخ', type: 'date', value: _moneyDate(_to)),
      ],
      draftKey: _draftKey57('budget.new'),
      validate: (v) {
        if (_moneyParse(v['limit']!) == null) return 'سقف بودجه را به تومان بنویس.';
        if (DateTime.parse(v['from']!).isAfter(DateTime.parse(v['to']!))) return 'شروع بازه بعد از پایان است.';
        if (!_categories.any((c) => '${c.id}' == v['category'] && !c.archived && c.kind == 'expense')) {
          return 'یک دسته هزینه فعال انتخاب کن.';
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final id = _id;
    final budget = _MoneyBudget(
      id,
      int.parse(values['category']!),
      _moneyParse(values['limit']!)!,
      _progressDate(DateTime.parse(values['from']!)),
      _progressDate(DateTime.parse(values['to']!)),
    );
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'budget',
        mutate: () {
          _budgets.add(budget);
          _id = id + 1;
        },
        check: () => null,
        undo: () {
          _budgets.remove(budget);
          _id = id;
        },
        dropDraft: {_draftKey57('budget.new')},
      ),
      success: 'بودجه ثبت شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _newGoal() async {
    if (_accountOptions.isEmpty) await _createAccount();
    if (!mounted || _accountOptions.isEmpty) return;
    final values = await _form(
      'هدف پس انداز جدید',
      [
        const _MoneyField('name', 'برای چه چیزی پس انداز می کنی؟'),
        const _MoneyField('target', 'چقدر پول لازم داری؟ (تومان)', type: 'money'),
        _MoneyField('account', 'حساب / کارت این هدف', type: 'select',
          value: _accountOptions.keys.first, options: (_) => _accountOptions),
      ],
      draftKey: _draftKey57('goal.new'),
      notice: 'اول حساب یا کارت مشخص است، بعد برای هدف از موجودی آزاد همان حساب پول کنار می گذاری. ساخت هدف به تنهایی پولی کنار نمی گذارد.',
      validate: (v) {
        if (_moneyParse(v['target']!) == null) return 'مبلغ هدف را به تومان بنویس.';
        if (_goals.any((g) => !g.archived && g.name == v['name'])) return 'برای این موضوع یک هدف فعال داری.';
        return null;
      },
    );
    if (!mounted || values == null) return;
    final id = _id;
    final goal = _MoneyGoal(id, values['name']!, _moneyParse(values['target']!)!)
      ..preferredAccount = int.parse(values['account']!);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'goal',
        mutate: () {
          _goals.add(goal);
          _id = id + 1;
        },
        check: () => null,
        undo: () {
          _goals.remove(goal);
          _id = id;
        },
        dropDraft: {_draftKey57('goal.new')},
      ),
      success: 'هدف ساخته شد؛ برای کنار گذاشتن پول، همین هدف را باز کن.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _saveForGoal44() async {
    if (_goals.every((g) => g.archived)) await _newGoal();
    if (!mounted || _goals.every((g) => g.archived)) return;
    if (_accountOptions.isEmpty) await _createAccount();
    if (!mounted || _accountOptions.isEmpty) return;
    final available = _goals.where((g) => !g.archived && !g.achieved && g.saved < g.target).toList();
    if (available.isEmpty) {
      _notice('همه هدف ها کامل شده اند؛ برای پس انداز تازه، یک هدف جدید بساز.');
      return;
    }
    final selected = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: _dialogTitle(c, 'برای کدام هدف پس انداز می کنی؟'),
        children: [
          for (final goal in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, goal.id),
              child: Row(children: [
                _Sticker('target', size: 27),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(goal.name, style: const TextStyle(fontSize: 13)),
                  Text('${_moneyText(goal.target - goal.saved)} تومان تا تکمیل',
                    style: TextStyle(fontSize: 10, color: _muted)),
                ])),
              ]),
            ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    final goal = _goals.where((g) => g.id == selected && !g.archived).firstOrNull;
    if (goal != null) await _allocate(goal);
  }

  Future<void> _allocate(_MoneyGoal goal, {bool release = false}) async {
    if (!release && (goal.achieved || goal.saved >= goal.target)) {
      _notice('این هدف کامل شده است.');
      return;
    }
    if (_accountOptions.isEmpty) await _createAccount();
    if (!mounted || _accountOptions.isEmpty) return;
    final choices = release
      ? {for (final a in _accounts.where((a) => !a.archived && (goal.allocations[a.id] ?? 0) > 0)) '${a.id}': _accountName(a.id)}
      : _accountOptions;
    if (choices.isEmpty) {
      _notice('مبلغی برای برداشت از این هدف نیست.');
      return;
    }
    final values = await _form(
      release ? 'برداشت برای استفاده' : 'پس انداز برای ${goal.name}',
      [
        _MoneyField('account', 'از کدام حساب / کارت؟', type: 'select',
          value: choices.containsKey('${goal.preferredAccount}') ? '${goal.preferredAccount}' : choices.keys.first,
          options: (_) => choices),
        const _MoneyField('amount', 'مبلغ به تومان', type: 'money'),
      ],
      draftKey: _draftKey57('goal.${goal.id}.${release ? 'release' : 'save'}'),
      notice: release
        ? 'این مبلغ از پول کنار گذاشته شده آزاد می شود؛ هنوز از حساب بانکی کم نمی شود.'
        : 'هدف: ${goal.name}\n${_moneyText(goal.target - goal.saved)} تومان تا تکمیل. پول در همان حساب می ماند؛ فقط برای این هدف کنار گذاشته می شود.',
      validate: (v) {
        final account = int.parse(v['account']!);
        final amount = _moneyParse(v['amount']!);
        if (amount == null) return 'مبلغ را به تومان بنویس.';
        if (release && amount > (goal.allocations[account] ?? 0)) {
          return 'مبلغ بیشتر از پس انداز همین حساب برای این هدف است.';
        }
        if (!release && amount > goal.target - goal.saved) {
          return 'برای تکمیل این هدف فقط ${_moneyText(goal.target - goal.saved)} تومان مانده.';
        }
        if (!release && amount > (_balances(_entries)[account] ?? 0) - _reserved(account)) {
          return 'موجودی آزاد این حساب کافی نیست؛ مبلغ کمتر انتخاب کن.';
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final account = int.parse(values['account']!);
    final amount = _moneyParse(values['amount']!)!;
    final wasComplete = goal.achieved;
    final before = (goal.allocations[account] ?? 0, goal.preferredAccount);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'goal',
        mutate: () {
          goal.allocations[account] = (goal.allocations[account] ?? 0) + (release ? -amount : amount);
          goal.preferredAccount = account;
          if (goal.saved >= goal.target) goal.achieved = true;
        },
        check: _cashIssue43,
        undo: () {
          goal.allocations[account] = before.$1;
          goal.preferredAccount = before.$2;
          goal.achieved = wasComplete;
        },
        dropDraft: {_draftKey57('goal.${goal.id}.${release ? 'release' : 'save'}')},
      ),
      success: release ? 'مبلغ برای استفاده آزاد شد.' : 'پس انداز برای ${goal.name} ثبت شد.',
    );
    if (!outcome.ok) {
      if (outcome.reason != null && mounted) _notice(outcome.reason!);
      return;
    }
    // The announcement belongs to a stored state, never to a hopeful one.
    if (!wasComplete && goal.saved >= goal.target) await _goalComplete44(goal);
  }

  Future<void> _goalComplete44(_MoneyGoal goal) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: _dialogTitle(c, 'هدف پس انداز کامل شد'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _Sticker('extra_trophy', size: 51),
          const SizedBox(height: 13),
          Text('پس انداز برای «${goal.name}» کامل شد!',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.8)),
          const SizedBox(height: 8),
          _hint('${_moneyText(goal.saved)} تومان برای این هدف کنار گذاشته ای.'),
          const SizedBox(height: 8),
          _hint(widget.assetsEnabled
            ? 'برای خرید طلا یا دلار، از «خرید دارایی با این پس انداز» استفاده کن تا حساب، هدف و دارایی با هم تغییر کنند. برای خرج عادی، اول برداشت برای استفاده را بزن و بعد خرج را ثبت کن.'
            : 'برای خرج عادی، اول برداشت برای استفاده را بزن و بعد خرج را ثبت کن. خرید طلا و دلار با فعال کردن دارایی ها در تنظیمات، جدا از خرج عادی ثبت می شود.'),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('عالیه'))],
      ),
    );
  }

  Future<void> _editGoal43(_MoneyGoal goal) async {
    final values = await _form(
      'ویرایش هدف',
      [
        _MoneyField('name', 'نام هدف', value: goal.name),
        _MoneyField('target', 'مبلغ هدف به تومان', value: _moneyInput56(goal.target), type: 'money'),
      ],
      draftKey: _draftKey57('goal.edit.${goal.id}'),
      notice: 'مبلغ هدف را می توان بالا برد؛ اگر مبلغ از پس انداز فعلی کمتر شود پذیرفته نمی شود.',
      validate: (v) {
        final target = _moneyParse(v['target']!);
        if (target == null) return 'مبلغ هدف را به تومان بنویس.';
        if (target < goal.saved) return 'مبلغ هدف کمتر از پس انداز فعلی این هدف است.';
        if (_goals.any((g) => g.id != goal.id && !g.archived && g.name == v['name'])) {
          return 'این نام برای هدف دیگری استفاده شده است.';
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final target = _moneyParse(values['target']!)!;
    // name and target are immutable in the model of file 56, so the goal is
    // replaced as a whole. Copying the allocations keeps the reserved money
    // exactly where it was.
    final replacement = _MoneyGoal(goal.id, values['name']!, target)
      ..archived = goal.archived
      ..achieved = goal.saved >= target
      ..preferredAccount = goal.preferredAccount;
    replacement.allocations.addAll(goal.allocations);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'goal',
        mutate: () {
          final index = _goals.indexOf(goal);
          if (index >= 0) _goals[index] = replacement;
        },
        check: () => null,
        undo: () {
          final index = _goals.indexWhere((g) => g.id == goal.id);
          if (index >= 0) _goals[index] = goal;
        },
        dropDraft: {_draftKey57('goal.edit.${goal.id}')},
      ),
      success: 'هدف ویرایش شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _editBudget43(_MoneyBudget budget) async {
    final values = await _form(
      'ویرایش بودجه',
      [
        const _MoneyField('limit', 'سقف بودجه به تومان', type: 'money'),
        _MoneyField('from', 'از تاریخ', type: 'date', value: _moneyDate(budget.start)),
        _MoneyField('to', 'تا تاریخ', type: 'date', value: _moneyDate(budget.end)),
      ],
      draftKey: _draftKey57('budget.${budget.id}'),
      validate: (v) {
        if (_moneyParse(v['limit']!) == null) return 'سقف بودجه را به تومان بنویس.';
        if (DateTime.parse(v['from']!).isAfter(DateTime.parse(v['to']!))) return 'شروع بازه بعد از پایان است.';
        return null;
      },
    );
    if (!mounted || values == null) return;
    final replacement = _MoneyBudget(
      budget.id,
      budget.category,
      _moneyParse(values['limit']!)!,
      _progressDate(DateTime.parse(values['from']!)),
      _progressDate(DateTime.parse(values['to']!)),
    )..archived = budget.archived;
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'budget',
        mutate: () {
          final index = _budgets.indexOf(budget);
          if (index >= 0) _budgets[index] = replacement;
        },
        check: () => null,
        undo: () {
          final index = _budgets.indexWhere((b) => b.id == budget.id);
          if (index >= 0) _budgets[index] = budget;
        },
        dropDraft: {_draftKey57('budget.${budget.id}')},
      ),
      success: 'بودجه ویرایش شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  int _expenseFor43(int? category, DateTime start, DateTime end) => _entries
    .where((e) => !e.deleted && !e.planned && e.kind == 'expense' && e.category == category &&
      !_progressDate(e.date).isBefore(start) && !_progressDate(e.date).isAfter(end))
    .fold<int>(0, (sum, e) => sum + _personal43(e));

  // -------------------------------------------------------------------------
  // Debts, claims, standalone installments and دنگ
  // -------------------------------------------------------------------------

  Future<void> _newDebt43() async {
    final values = await _form(
      'بدهی یا طلب جدید',
      [
        _MoneyField('kind', 'نوع ثبت', type: 'select', value: 'owe',
          options: (_) => const {'owe': 'من بدهکارم', 'claim': 'من طلبکارم'}),
        const _MoneyField('person', 'نام شخص یا بانک'),
        const _MoneyField('amount', 'مبلغ کل به تومان', type: 'money'),
        _MoneyField('date', 'تاریخ شروع', type: 'date', value: _moneyDate(_today43)),
        _MoneyField('origin', 'پول همین الان جابه جا شده؟', type: 'select', value: 'old',
          options: (v) => {
            'old': 'فقط بدهی یا طلب را یادداشت کن',
            'cash': v['kind'] == 'owe' ? 'الان قرض گرفتم؛ پول وارد حسابم شد' : 'الان قرض دادم؛ پول از حسابم رفت',
          }),
        _MoneyField('account', 'حساب جابه جایی پول', type: 'select',
          value: _accountOptions.keys.firstOrNull ?? '', options: (_) => _accountOptions,
          visible: (v) => v['origin'] == 'cash'),
        _MoneyField('schedule', 'نحوه تسویه', type: 'select', value: 'none',
          options: (_) => const {'none': 'بدون موعد مشخص', 'single': 'یک سررسید'}),
        _MoneyField('due', 'سررسید / تاریخ اولین قسط', type: 'date',
          value: _moneyDate(_today43), visible: (v) => v['schedule'] != 'none'),
        const _MoneyField('note', 'توضیح (اختیاری)', type: 'note', required: false, max: 500),
      ],
      draftKey: _draftKey57('debt.new'),
      notice: 'بدهی یعنی باید پول بدهی؛ طلب یعنی باید پول بگیری. اگر جابه جایی پول را قبلا ثبت کرده ای، گزینه «فقط یادداشت» را نگه دار تا دوباره حساب نشود.',
      validate: (v) {
        final date = _progressDate(DateTime.parse(v['date']!));
        final amount = _moneyParse(v['amount']!);
        if (amount == null) return 'مبلغ را به تومان بنویس.';
        if (date.isAfter(_today43)) return 'تاریخ شروع نمی تواند آینده باشد.';
        if (v['origin'] == 'cash') {
          final error = _accountIssue43(int.tryParse(v['account'] ?? ''), date);
          if (error != null) return error;
        }
        if (v['schedule'] != 'none' && _progressDate(DateTime.parse(v['due']!)).isBefore(date)) {
          return 'موعد نباید قبل از شروع باشد.';
        }
        return null;
      },
    );
    if (!mounted || values == null) return;
    final id = _id;
    final debt = _Debt43(
      id,
      values['person']!,
      values['kind'] == 'owe',
      _moneyParse(values['amount']!)!,
      _progressDate(DateTime.parse(values['date']!)),
      cashAccount: values['origin'] == 'cash' ? int.parse(values['account']!) : null,
      note: values['note']!,
      due: values['schedule'] == 'single' ? _progressDate(DateTime.parse(values['due']!)) : null,
    );
    debt.history.add('ثبت ${_date43(_today43)} · ${_moneyText(debt.amount)} تومان');
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'debt',
        mutate: () {
          _debts43.add(debt);
          _id = id + 1;
        },
        check: _cashIssue43,
        undo: () {
          _debts43.remove(debt);
          _id = id;
        },
        dropDraft: {_draftKey57('debt.new')},
      ),
      success: 'بدهی یا طلب ثبت شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  /// A standalone installment plan: the count is a COUNT, never money.
  ///
  /// The count and the "already paid" count are both read with _countParse56,
  /// so typing 24 for 24 installments can never become 240 tomans of money.
  /// Previous payments only set the opening balance: they are not deducted
  /// from any account a second time.
  Future<void> _newInstallment44() async {
    final values = await _form(
      'قسط جدید',
      [
        const _MoneyField('title', 'قسط برای چه چیزی است؟'),
        const _MoneyField('person', 'بانک، فروشگاه یا شخص (اختیاری)', required: false),
        const _MoneyField('count', 'تعداد کل قسط ها', type: 'count', value: '1'),
        _MoneyField('mode', 'مبلغی که وارد می کنی', type: 'select', value: 'each',
          options: (_) => const {'each': 'مبلغ هر قسط', 'total': 'مجموع همه قسط ها'}),
        const _MoneyField('amount', 'مبلغ به تومان', type: 'money'),
        _MoneyField('first', 'موعد اولین قسط', type: 'date', value: _moneyDate(_today43)),
        const _MoneyField('previous', 'چند قسط از قبل پرداخت شده؟', type: 'count', zero: true, value: '0'),
        const _MoneyField('note', 'توضیح (اختیاری)', type: 'note', required: false, max: 500),
      ],
      draftKey: _draftKey57('installment.new'),
      notice: 'قسط ها ماهانه شمسی چیده می شوند. پرداخت های قبلی فقط برای محاسبه مانده اند؛ دوباره از موجودی حساب کم نمی شوند.',
      validate: (v) {
        final count = _countParse56(v['count']!);
        final previous = _countParse56(v['previous']!, zero: true);
        final amount = _moneyParse(v['amount']!);
        if (count == null) return 'تعداد قسط ها را عدد صحیح بین ۱ تا ۱۲۰ بنویس.';
        if (count > 120) return 'تعداد قسط باید بین ۱ تا ۱۲۰ باشد.';
        if (previous == null) return 'تعداد قسط پرداخت شده را عدد صحیح بنویس.';
        if (previous > count) return 'تعداد پرداخت شده بیشتر از کل قسط هاست.';
        if (amount == null) return 'مبلغ را به تومان بنویس.';
        final total = v['mode'] == 'each' ? amount * count : amount;
        if (total > 1000000000000000 || total < 10) return 'مجموع مبلغ قسط ها خارج از محدوده است.';
        if (total < count) return 'مبلغ کل باید حداقل برابر تعداد قسط ها به تومان باشد.';
        return null;
      },
    );
    if (!mounted || values == null) return;
    final count = _countParse56(values['count']!)!;
    final previous = _countParse56(values['previous']!, zero: true)!;
    final amount = _moneyParse(values['amount']!)!;
    final total = values['mode'] == 'each' ? amount * count : amount;
    final first = _progressDate(DateTime.parse(values['first']!));
    // Each installment is a whole number of rials, so the sum is exact and the
    // stored plan can never disagree with the amount the user typed.
    final parts = _installmentAmounts56(total, count);
    final schedule = <(DateTime, int)>[for (var i = 0; i < count; i++) (_installmentMonth43(first, i), parts[i])];
    final openingPaid = schedule.take(previous).fold<int>(0, (s, p) => s + p.$2);
    final yes = await _confirm43(
      'بررسی قسط بندی',
      '${values['title']}\n'
      '${_fa(count)} قسط ماهانه · مجموع ${_moneyText(total)} تومان\n'
      'مبلغ هر قسط: حدود ${_moneyText(total ~/ count)} تومان\n'
      'اولین موعد: ${_date43(first)}\n'
      'آخرین موعد: ${_date43(schedule.last.$1)}\n'
      '${_fa(previous)} قسط از قبل پرداخت شده${total % count == 0 ? '' : '\nاختلاف چند ریال بین قسط ها پخش می شود.'}\n'
      'ثبت شود؟',
    );
    if (!mounted || !yes) return;
    final id = _id;
    final plan = _Debt43(
      id,
      values['title']!,
      true,
      total,
      first.isBefore(_today43) ? first : _today43,
      standaloneInstallment: true,
      openingPaid: openingPaid,
      note: '${values['person']!.isEmpty ? '' : 'طرف قرارداد: ${values['person']}\n'}${values['note']}',
    );
    plan.installments.addAll(schedule);
    plan.history.add('ثبت قسط بندی ${_date43(_today43)} · ${_fa(previous)} قسط قبلی، بدون تغییر موجودی');
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'installment',
        mutate: () {
          _debts43.add(plan);
          _id = id + 1;
        },
        check: _cashIssue43,
        undo: () {
          _debts43.remove(plan);
          _id = id;
        },
        dropDraft: {_draftKey57('installment.new')},
      ),
      success: 'قسط بندی ثبت شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _payDebt43(_Debt43 debt, {int? suggested}) async {
    if (debt.canceled || debt.remaining == 0) return;
    if (_accountOptions.isEmpty) {
      _notice('برای پرداخت یا دریافت، اول یک حساب بساز.');
      return;
    }
    final values = await _form(
      debt.standaloneInstallment ? 'پرداخت قسط' : debt.owe ? 'پرداخت بدهی' : 'دریافت طلب',
      [
        _MoneyField('amount', 'مبلغ به تومان',
          type: 'money', value: _moneyInput56(suggested ?? debt.remaining)),
        _MoneyField('account', 'حساب پرداخت / دریافت', type: 'select',
          value: _accountOptions.keys.first, options: (_) => _accountOptions),
        _MoneyField('date', 'تاریخ انجام', type: 'date', value: _moneyDate(_today43)),
      ],
      draftKey: _draftKey57('debt.pay.${debt.id}'),
      notice: 'مانده ${debt.person}: ${_moneyText(debt.remaining)} تومان. پرداخت ناقص هم ممکن است؛ این جابه جایی، درآمد یا هزینه دوباره نیست.${debt.installments.isEmpty ? '' : ' پرداخت ابتدا از قدیمی ترین قسط باز کم می شود.'}',
      validate: (v) {
        final amount = _moneyParse(v['amount']!);
        final date = _progressDate(DateTime.parse(v['date']!));
        if (amount == null) return 'مبلغ را به تومان بنویس.';
        if (amount > debt.remaining) return 'مبلغ بیش از مانده است.';
        if (date.isAfter(_today43) || date.isBefore(debt.date)) return 'تاریخ باید از شروع پرونده تا امروز باشد.';
        return _accountIssue43(int.tryParse(v['account']!), date);
      },
    );
    if (!mounted || values == null) return;
    final payment = _DebtPayment43(
      _moneyParse(values['amount']!)!,
      int.parse(values['account']!),
      _progressDate(DateTime.parse(values['date']!)),
    );
    final beforeHistory = List<String>.of(debt.history);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'debt',
        mutate: () {
          debt.payments.add(payment);
          debt.history.add('${debt.owe ? 'پرداخت' : 'دریافت'} ${_moneyText(payment.amount)} · ${_date43(payment.date)}');
        },
        check: _cashIssue43,
        undo: () {
          debt.payments.remove(payment);
          debt.history
            ..clear()
            ..addAll(beforeHistory);
        },
        dropDraft: {_draftKey57('debt.pay.${debt.id}')},
      ),
      success: debt.owe ? 'پرداخت ثبت شد.' : 'دریافت ثبت شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _togglePayment43(_Debt43 debt, _DebtPayment43 payment) async {
    if (debt.canceled) {
      _notice('این پرونده لغو شده است.');
      return;
    }
    if (!payment.deleted &&
        !await _confirm43('لغو ثبت پرداخت', 'این پرداخت از موجودی و تسویه برداشته شود؟ سابقه آن پاک نمی شود.')) {
      return;
    }
    if (!mounted) return;
    if (_accountIssue43(payment.account, payment.date) != null) {
      _notice('ابتدا حساب مرتبط را فعال کن.');
      return;
    }
    if (payment.deleted && payment.amount > debt.remaining) {
      _notice('بازگردانی بیش از مانده می شود.');
      return;
    }
    final before = payment.deleted;
    final beforeHistory = List<String>.of(debt.history);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'debt',
        mutate: () {
          payment.deleted = !payment.deleted;
          debt.history.add('${payment.deleted ? 'لغو' : 'بازگردانی'} پرداخت ${_moneyText(payment.amount)} · ${_date43(_today43)}');
        },
        check: _cashIssue43,
        undo: () {
          payment.deleted = before;
          debt.history
            ..clear()
            ..addAll(beforeHistory);
        },
      ),
      success: payment.deleted ? 'پرداخت لغو شد.' : 'پرداخت بازگردانده شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _cancelDebt43(_Debt43 debt) async {
    if (debt.shared != null) {
      _notice('این مورد به دنگ وصل است؛ از همان هزینه لغوش کن.');
      return;
    }
    if (debt.payments.any((p) => !p.deleted)) {
      _notice('اول پرداخت های ثبت شده در همین اجرا را لغو کن.');
      return;
    }
    final yes = await _confirm43(
      debt.standaloneInstallment ? 'لغو قسط بندی' : 'لغو پرونده',
      debt.standaloneInstallment
        ? 'این قسط بندی و مانده اش از فهرست فعال برداشته شود؟ قسط های اعلام شده قبلی تغییری در موجودی حساب ایجاد نکرده اند.'
        : 'این بدهی یا طلب از محاسبه ها برداشته شود؟ جابه جایی اولیه احتمالی پول هم برگردانده می شود.',
    );
    if (!mounted || !yes) return;
    if (debt.cashAccount != null && _accountIssue43(debt.cashAccount, debt.date) != null) {
      _notice('ابتدا حساب اولیه را فعال کن.');
      return;
    }
    final before = debt.canceled;
    final beforeHistory = List<String>.of(debt.history);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'debt',
        mutate: () {
          debt.canceled = true;
          debt.history.add('لغو پرونده · ${_date43(_today43)}');
        },
        check: _cashIssue43,
        undo: () {
          debt.canceled = before;
          debt.history
            ..clear()
            ..addAll(beforeHistory);
        },
      ),
      success: debt.standaloneInstallment ? 'قسط بندی لغو شد؛ سابقه باقی است.' : 'پرونده لغو شد؛ سابقه باقی است.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _editDebt43(_Debt43 debt) async {
    final values = await _form(
      'ویرایش مشخصات',
      [
        _MoneyField('person', debt.standaloneInstallment ? 'قسط برای چه چیزی است؟' : 'نام شخص یا بانک', value: debt.person),
        _MoneyField('note', 'توضیح (اختیاری)', type: 'note', required: false, max: 500, value: debt.note),
        if (debt.installments.isEmpty) ...[
          _MoneyField('mode', 'سررسید', type: 'select',
            value: debt.due == null ? 'none' : 'date',
            options: (_) => const {'none': 'بدون موعد مشخص', 'date': 'یک سررسید'}),
          _MoneyField('due', 'تاریخ سررسید', type: 'date',
            value: _moneyDate(debt.due ?? _today43), visible: (v) => v['mode'] == 'date'),
        ],
      ],
      draftKey: _draftKey57('debt.edit.${debt.id}'),
      notice: 'نام، توضیح و سررسید قابل ویرایش اند؛ مبلغ و قسط های قبلی برای حفظ حساب ها تغییر نمی کنند.',
      validate: (v) => v['mode'] == 'date' && _progressDate(DateTime.parse(v['due']!)).isBefore(debt.date)
        ? 'سررسید قبل از شروع پرونده است.'
        : null,
    );
    if (!mounted || values == null) return;
    final before = (debt.person, debt.note, debt.due);
    final beforeHistory = List<String>.of(debt.history);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'debt',
        mutate: () {
          final previous = debt.person;
          debt.person = values['person']!;
          debt.note = values['note']!;
          if (debt.installments.isEmpty) {
            debt.due = values['mode'] == 'date' ? _progressDate(DateTime.parse(values['due']!)) : null;
          }
          debt.history.add('ویرایش مشخصات ${_date43(_today43)} · $previous ← ${debt.person}');
        },
        check: () => null,
        undo: () {
          debt.person = before.$1;
          debt.note = before.$2;
          debt.due = before.$3;
          debt.history
            ..clear()
            ..addAll(beforeHistory);
        },
        dropDraft: {_draftKey57('debt.edit.${debt.id}')},
      ),
      success: 'مشخصات ویرایش شد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  static bool _sharedNew43(Map<String, String> v) => v['payer'] == 'other' || v['source'] == 'new';

  Future<void> _newShared43() async {
    final eligible = _entries
      .where((e) => !e.deleted && !e.planned && e.kind == 'expense' && e.category != null &&
        _categories.any((c) => c.id == e.category && !c.archived) && _sharedFor43(e.id) == null)
      .toList();
    final values = await _form(
      'دنگ جدید',
      [
        const _MoneyField('title', 'بابت چه چیزی؟'),
        _MoneyField('payer', 'چه کسی پرداخت کرده؟', value: 'mine', type: 'select',
          options: (_) => const {'mine': 'من پرداخت کردم', 'other': 'یک نفر دیگر پرداخت کرد'}),
        _MoneyField('source', 'این خرج قبلا ثبت شده؟', value: 'new', type: 'select',
          options: (_) => {
            'new': 'نه؛ هزینه جدید است',
            for (final e in eligible)
              '${e.id}': '${_moneyText(e.amount)} تومان · ${_date43(e.date)} · ${e.note.isEmpty ? _categoryName(e.category) : e.note}',
          },
          visible: (v) => v['payer'] == 'mine'),
        _MoneyField('total', 'مبلغ کل به تومان', type: 'money', visible: _sharedNew43),
        const _MoneyField('own', 'سهم من به تومان', type: 'money', zero: true),
        _MoneyField('person', 'نام پرداخت کننده', visible: (v) => v['payer'] == 'other'),
        _MoneyField('account', 'از کدام حساب پرداخت کردی؟', type: 'select',
          value: _accountOptions.keys.firstOrNull ?? '', options: (_) => _accountOptions,
          visible: (v) => v['payer'] == 'mine' && v['source'] == 'new'),
        _MoneyField('category', 'دسته هزینه', type: 'select',
          options: (_) => {for (final c in _categories.where((c) => !c.archived && c.kind == 'expense')) '${c.id}': c.name},
          stickers: () => {for (final c in _categories) '${c.id}': c.sticker},
          create: (_) => _createCategory('expense'),
          visible: _sharedNew43),
        _MoneyField('date', 'تاریخ هزینه', value: _moneyDate(_today43), type: 'date', visible: _sharedNew43),
      ],
      draftKey: _draftKey57('shared.new'),
      notice: 'اگر خرج را قبلا ثبت کرده ای، همان را انتخاب کن تا دوباره از حساب کم نشود؛ خرج بدون دسته را اول در تراکنش ها دسته بندی کن. سهم دیگران وقتی تو پرداخت کرده ای، طلب تو می شود؛ وقتی دیگری پرداخت کرده، سهم تو بدهی می شود.',
      validate: (v) {
        final source = eligible.where((e) => '${e.id}' == v['source']).firstOrNull;
        final total = v['payer'] == 'mine' && v['source'] != 'new'
          ? source?.amount
          : _moneyParse(v['total'] ?? '');
        final own = _moneyParse(v['own']!, zero: true);
        if (total == null) return 'مبلغ کل را به تومان بنویس.';
        if (own == null) return 'سهم خودت را به تومان بنویس.';
        if (own > total) return 'سهم تو نباید بیشتر از کل هزینه باشد.';
        if (v['payer'] == 'mine' && own == total) return 'برای دنگ، باید سهمی برای دیگران باقی بماند.';
        if (v['payer'] == 'other' && own == 0) return 'وقتی دیگری پرداخت کرده، سهم خودت را بیشتر از صفر بنویس.';
        final date = source != null && v['payer'] == 'mine' && v['source'] != 'new'
          ? _progressDate(source.date)
          : _progressDate(DateTime.parse(v['date']!));
        if (date.isAfter(_today43)) return 'هزینه آینده قابل ثبت نیست.';
        if (v['payer'] == 'mine') {
          return _accountIssue43(
            source != null && v['source'] != 'new' ? source.account : int.tryParse(v['account'] ?? ''),
            date,
          );
        }
        return null;
      },
    );
    if (!mounted || values == null) return;

    final mine = values['payer'] == 'mine';
    final source = mine && values['source'] != 'new'
      ? _entries.where((e) => '${e.id}' == values['source']).firstOrNull
      : null;
    final total = source?.amount ?? _moneyParse(values['total']!)!;
    final own = _moneyParse(values['own']!, zero: true)!;
    final draftKey = _draftKey57('shared.new');
    final people = mine
      ? await showDialog<List<(String, int)>>(
          context: context,
          builder: (_) => _SharedPeople43(
            total: total,
            own: own,
            draft: _peopleDraft57(draftKey),
            onDraft: (draft) => _savePeopleDraft57(draftKey, draft),
          ),
        )
      : <(String, int)>[(values['person']!, total - own)];
    if (!mounted || people == null) return;

    final date = _progressDate(source?.date ?? DateTime.parse(values['date']!));
    final category = source != null ? source.category : int.tryParse(values['category'] ?? '');
    final groupId = _id;
    final createdId = source == null && mine ? _id + 1 : null;
    final nextId = createdId == null ? groupId + 1 : createdId + 1;
    final created = createdId == null
      ? null
      : _MoneyEntry(
          createdId,
          'expense',
          total,
          int.parse(values['account']!),
          date,
          category: category,
          note: values['title']!,
          history: ['ثبت دنگ · ${_date43(_today43)}'],
        );
    final group = _Shared43(groupId, values['title']!, mine, total, own, date, category, (source ?? created)?.id,
      mine ? 'من' : values['person']!, people);
    final debts = <_Debt43>[];
    if (mine) {
      var next = nextId;
      for (final person in people) {
        debts.add(_Debt43(next++, person.$1, false, person.$2, date, shared: groupId, note: 'دنگ: ${group.title}'));
      }
    } else {
      debts.add(_Debt43(nextId, values['person']!, true, own, date, shared: groupId, note: 'دنگ: ${group.title}'));
    }
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'shared',
        mutate: () {
          if (created != null) _entries.add(created);
          _shared43.add(group);
          _debts43.addAll(debts);
          var highest = groupId;
          for (final debt in debts) {
            if (debt.id > highest) highest = debt.id;
          }
          if (createdId != null && createdId > highest) highest = createdId;
          _id = highest + 1;
        },
        check: _cashIssue43,
        undo: () {
          if (created != null) _entries.remove(created);
          _shared43.remove(group);
          _debts43.removeWhere((d) => d.shared == groupId);
          _id = groupId;
        },
        // Both drafts of this form are consumed by the same mutation that
        // stores the expense, the group and the resulting claims.
        dropDraft: {draftKey},
      ),
      success: mine ? 'دنگ و طلب ها ثبت شدند.' : 'دنگ و بدهی ثبت شدند.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  Future<void> _sharedDetails43(_Shared43 group) async {
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) => AlertDialog(
          title: _dialogTitle(c, group.title),
          content: SizedBox(
            width: 390,
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _hint('پرداخت کننده: ${group.payer} · ${_date43(group.date)}'),
                _hint('کل: ${_moneyText(group.total)} تومان · سهم من: ${_moneyText(group.own)} تومان'),
                if (group.mine)
                  for (final person in group.people) _hint('${person.$1}: ${_moneyText(person.$2)} تومان'),
                for (final debt in _debts43.where((d) => d.shared == group.id))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(debt.person, style: const TextStyle(fontSize: 12)),
                    subtitle: _hint(group.canceled
                      ? 'لغو شده'
                      : 'مانده ${debt.owe ? 'بدهی' : 'طلب'}: ${_moneyText(debt.remaining)} تومان'),
                    onTap: () async {
                      await _debtDetails43(debt);
                      if (c.mounted) refresh(() {});
                    },
                  ),
                if (!group.canceled)
                  TextButton(
                    onPressed: () async {
                      if (_debts43.any((d) => d.shared == group.id && d.paid > 0)) {
                        _notice('اول تسویه های این هزینه را لغو کن.');
                        return;
                      }
                      final yes = await _confirm43(
                        'لغو دنگ',
                        group.mine
                          ? 'طلب های مرتبط لغو می شوند؛ اصل خرج در تراکنش ها می ماند. اگر اصل خرج هم اشتباه است، بعدا آن را از تراکنش ها حذف کن.'
                          : 'هزینه و بدهی مربوط به سهم تو از محاسبه برداشته شوند؟',
                      );
                      if (!mounted || !c.mounted || !yes) return;
                      final related = _debts43.where((d) => d.shared == group.id).toList();
                      final beforeCanceled = group.canceled;
                      final beforeDebts = [for (final d in related) (d, d.canceled, List<String>.of(d.history))];
                      final outcome = await editFinance57(
                        () => _FinanceOp57(
                          label: 'shared',
                          mutate: () {
                            group.canceled = true;
                            for (final d in related) {
                              d.canceled = true;
                              d.history.add('لغو دنگ');
                            }
                          },
                          check: _cashIssue43,
                          undo: () {
                            group.canceled = beforeCanceled;
                            for (final item in beforeDebts) {
                              item.$1.canceled = item.$2;
                              item.$1.history
                                ..clear()
                                ..addAll(item.$3);
                            }
                          },
                        ),
                        success: 'دنگ لغو شد؛ سابقه باقی است.',
                      );
                      if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
                      if (c.mounted) refresh(() {});
                    },
                    child: const Text('لغو دنگ', style: TextStyle(fontSize: 11)),
                  ),
                if (group.canceled) _hint('لغو شده؛ سابقه باقی است.'),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))],
        ),
      ),
    );
  }

  Future<void> _debtDetails43(_Debt43 debt) async {
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) => AlertDialog(
          title: _dialogTitle(c, debt.person),
          content: SizedBox(
            width: 400,
            height: MediaQuery.sizeOf(c).height * .55,
            child: ListView(children: [
              _hint('${debt.standaloneInstallment ? 'قسط بندی' : debt.owe ? 'بدهی من' : 'طلب من'} · کل: ${_moneyText(debt.amount)} تومان'),
              if (debt.standaloneInstallment)
                _hint('${_fa(debt.installments.length)} قسط · ${_fa(_paidInstallmentCount44(debt))} قسط کامل پرداخت شده · '
                  '${_fa(debt.installments.length - _paidInstallmentCount44(debt))} قسط باقی مانده'),
              if (debt.openingPaid > 0)
                _hint('${_moneyText(debt.openingPaid)} تومان پرداخت قبلی؛ دوباره از حساب کم نشده است.'),
              _hint(debt.canceled ? 'لغو شده' : 'مانده: ${_moneyText(debt.remaining)} تومان'),
              _hint('شروع: ${_date43(debt.date)}'),
              if (debt.due != null) _hint('سررسید: ${_date43(debt.due!)}'),
              if (debt.note.isNotEmpty) _hint(debt.note),
              if (!debt.canceled && debt.remaining > 0)
                FilledButton(
                  onPressed: () async {
                    await _payDebt43(debt);
                    if (c.mounted) refresh(() {});
                  },
                  child: Text(debt.owe ? 'پرداخت' : 'دریافت'),
                ),
              if (debt.installments.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('قسط ها', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                _hint('پرداخت ها به ترتیب از قدیمی ترین قسط باز کم می شوند.'),
                for (var i = 0; i < debt.installments.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('قسط ${_fa(i + 1)} · ${_date43(debt.installments[i].$1)}', style: const TextStyle(fontSize: 11)),
                    subtitle: _hint('${_moneyText(debt.installments[i].$2)} تومان · ${debt.canceled
                      ? 'لغو شده'
                      : debt.outstanding[i].$2 == 0
                        ? 'پرداخت شده'
                        : 'مانده ${_moneyText(debt.outstanding[i].$2)} تومان${debt.installments[i].$1.isBefore(_today43) ? ' · عقب افتاده' : ''}'}'),
                    onTap: debt.canceled || debt.outstanding[i].$2 == 0
                      ? null
                      : () async {
                          await _payDebt43(debt, suggested: debt.outstanding[i].$2);
                          if (c.mounted) refresh(() {});
                        },
                  ),
              ],
              if (debt.payments.isNotEmpty) ...[
                const Divider(),
                const Text('پرداخت ها / دریافت ها', style: TextStyle(fontSize: 12)),
                for (final payment in debt.payments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${_moneyText(payment.amount)} تومان${payment.deleted ? ' · لغو شده' : ''}',
                      style: const TextStyle(fontSize: 11)),
                    subtitle: _hint('${_date43(payment.date)} · ${_accountName(payment.account)}'),
                    trailing: TextButton(
                      onPressed: debt.canceled
                        ? null
                        : () async {
                            await _togglePayment43(debt, payment);
                            if (c.mounted) refresh(() {});
                          },
                      child: Text(payment.deleted ? 'بازگردانی' : 'لغو', style: const TextStyle(fontSize: 10)),
                    ),
                  ),
              ],
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('سابقه تغییرها', style: TextStyle(fontSize: 11)),
                children: [for (final event in debt.history) _hint(event)],
              ),
              if (!debt.canceled && debt.shared == null)
                TextButton(
                  onPressed: () async {
                    await _editDebt43(debt);
                    if (c.mounted) refresh(() {});
                  },
                  child: const Text('ویرایش مشخصات', style: TextStyle(fontSize: 11)),
                ),
              if (!debt.canceled && debt.shared == null)
                TextButton(
                  onPressed: () async {
                    await _cancelDebt43(debt);
                    if (c.mounted) refresh(() {});
                  },
                  child: Text(debt.standaloneInstallment ? 'لغو قسط بندی' : 'لغو پرونده', style: const TextStyle(fontSize: 11)),
                ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Bank SMS: independent documents, never rows of the ledger
  // -------------------------------------------------------------------------

  /// Loads the SMS documents beside the ledger.
  ///
  /// A message is never converted into a _MoneyEntry that is stored, and it is
  /// never written into `entries`: the ledger is exported from the models, so a
  /// message would have to be a model to get in, and it is not. An unknown
  /// account leaves the message uncategorized instead of inventing an account
  /// or a balance.
  Future<void> _loadMessages57() async {
    if (_smsBusy57) return;
    _smsBusy57 = true;
    try {
      final session = _PlannerScope.of(context);
      final bundle = await session.controller.readFinance();
      if (!mounted) return;
      _sms57
        ..clear()
        ..addAll(bundle.messages);
      storageRedraw();
    } catch (error) {
      // The ledger is not blanked because reading messages failed.
      if (mounted) _notice('خواندن پیامک های بانکی انجام نشد؛ دفتر مالی تغییری نکرد.');
    } finally {
      _smsBusy57 = false;
    }
  }

  /// Classifies one SMS. Category, account, note and hiding are fields of the
  /// message document, so this writes that document and nothing else.
  Future<void> _classifySms57(PlannerFinanceSms message) async {
    final categories = {
      '': 'بدون دسته',
      for (final c in _categories.where((c) => !c.archived)) '${c.id}': c.name,
    };
    final accounts = {'': 'حساب نامشخص', ..._accountOptions};
    final values = await _form(
      message.credit ? 'دسته بندی واریز بانکی' : 'دسته بندی برداشت بانکی',
      [
        _MoneyField('category', 'دسته', type: 'select', required: false,
          value: message.categoryId ?? '', options: (_) => categories,
          stickers: () => {for (final c in _categories) '${c.id}': c.sticker}),
        _MoneyField('account', 'حساب این پیامک', type: 'select', required: false,
          value: message.accountId ?? '', options: (_) => accounts),
        _MoneyField('note', 'توضیح (اختیاری)', type: 'note', required: false,
          max: 500, value: message.note),
        _MoneyField('hidden', 'نمایش در فهرست', type: 'select',
          value: message.hidden ? 'hide' : 'show',
          options: (_) => const {'show': 'نمایش داده شود', 'hide': 'پنهان شود'}),
      ],
      notice: 'مبلغ پیامک ${message.tomanText} تومان است. دسته و توضیح را خودت تعیین می کنی؛ برنامه حدس نمی زند. '
        'این تغییر فقط روی سند همین پیامک اعمال می شود و دفتر مالی را تغییر نمی دهد.'
        '${message.accountId == null ? '\nحساب این پیامک مشخص نیست؛ تا انتخاب نکنی هیچ موجودی ای ساخته نمی شود.' : ''}',
    );
    if (!mounted || values == null) return;
    final session = _PlannerScope.of(context);
    try {
      final updated = await session.controller.classifySms(
        message: message,
        categoryId: (values['category'] ?? '').isEmpty ? null : values['category'],
        accountId: (values['account'] ?? '').isEmpty ? null : values['account'],
        note: values['note'] ?? '',
        hidden: values['hidden'] == 'hide',
      );
      if (!mounted) return;
      final index = _sms57.indexWhere((m) => m.document.id == updated.document.id);
      if (index >= 0) _sms57[index] = updated;
      storageRedraw();
      _notice('دسته بندی این پیامک ثبت شد.');
    } catch (error) {
      if (mounted) _notice('ثبت دسته بندی پیامک انجام نشد؛ اطلاعات قبلی دست نخورده است.');
    }
  }

  Future<void> _smsSettings() async {
    final values = await _form(
      'پیامک بانکی و همگام سازی',
      [
        _MoneyField('enabled', 'ترجیح ورود خودکار پیامک',
          value: _smsWanted ? 'yes' : 'no', type: 'select',
          options: (_) => const {'no': 'خاموش', 'yes': 'پس از اتصال اندروید فعال شود'}),
        _MoneyField('account', 'حساب پیامک بانکی', value: _smsAccount, type: 'select',
          required: false, options: (_) => _accountOptions),
        _MoneyField('unit', 'واحد مبلغ پیامک این بانک', value: _smsUnit, type: 'select',
          options: (_) => const {'rial': 'ریال؛ تبدیل به تومان لازم است', 'toman': 'تومان'}),
        _MoneyField('senders', 'سرشماره بانک (اختیاری)', value: _smsSenders, type: 'note',
          required: false, max: 200),
      ],
      draftKey: _draftKey57('sms.settings'),
      notice: 'فقط برداشت و واریز وارد صف بدون دسته شوند؛ دسته و توضیح را خودت تعیین می کنی. '
        'رمز پویا و کد تایید هرگز وارد مالی نمی شوند. متن کامل پیامک به سرور نمی رود. '
        'ویندوز فقط اطلاعات تراکنش حساب مشترک را می بیند.',
      validate: (v) => v['enabled'] == 'yes' && !_accountOptions.containsKey(v['account'])
        ? 'برای این ترجیح، یک حساب فعال انتخاب کن.'
        : null,
    );
    if (!mounted || values == null) return;
    // These are page preferences, not ledger rows: they live with the page and
    // never touch the stored ledger or the account balances.
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'sms',
        mutate: () {
          _smsWanted = values['enabled'] == 'yes';
          _smsAccount = values['account'] ?? '';
          _smsUnit = values['unit']!;
          _smsSenders = values['senders'] ?? '';
        },
        check: () => null,
        undo: () {},
      ),
    );
    if (outcome.ok) {
      _notice('ترجیحات ثبت شدند؛ خواندن خودکار پیامک بعد از اتصال اندروید فعال می شود.');
    }
  }

  // -------------------------------------------------------------------------
  // Assets: gold and USD, with quotes that never write to the ledger
  // -------------------------------------------------------------------------

  Map<String, String> get _assetAccounts45 =>
    {for (final a in _accounts.where((a) => !a.archived)) '${a.id}': _accountName(a.id)};

  String _assetKind45(String kind) => kind == 'gold' ? 'طلا' : 'دلار';

  String _assetUnit45(_AssetLot45 a) =>
    a.kind == 'gold' ? 'گرم طلای ${_fa(a.karat)} عیار' : 'دلار آمریکا';

  _MoneyGoal? _assetGoal45(int? id) => _goals.where((g) => g.id == id).firstOrNull;

  _MoneyEntry? _assetEntry45(int? id) => _entries.where((e) => e.id == id).firstOrNull;

  _AssetLot45? _assetForEntry45(int id) => _assets45.reversed
    .where((a) => a.entry == id || a.sales.any((s) => s.entry == id)).firstOrNull;

  String _assetSigned45(int value) => '${value > 0 ? '+' : ''}${_moneyText(value)}';

  String _assetGain45(int value, int cost) =>
    '${_assetSigned45(value)} تومان${cost == 0 ? '' : ' · ${_fa((value / cost * 100).toStringAsFixed(2))}٪'}';

  Color _assetGainColor45(int n) =>
    n >= 0 ? _readableAccent(const Color(0xFF61D9B0)) : _readableAccent(const Color(0xFFFF8E9D));

  bool get _quoteCooldown45 =>
    _lastQuoteAttempt45 != null &&
    DateTime.now().toUtc().difference(_lastQuoteAttempt45!) < const Duration(minutes: 1);

  /// The timer only repaints the tab and asks for a new price. It never touches
  /// the ledger, so a price refresh cannot create a save.
  void _startQuotes45() {
    _quoteTimer45 = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !widget.active || !widget.assetsEnabled || _section != 4) {
        return;
      }
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive) {
        return;
      }
      setState(() {});
      if (_lastQuoteAttempt45 == null ||
          DateTime.now().toUtc().difference(_lastQuoteAttempt45!) >= const Duration(minutes: 5)) {
        _refreshQuotes45();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _FinancePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.assetsEnabled && _section == 4) {
      _section = 0;
    }
    if (widget.active && !oldWidget.active && widget.assetsEnabled && _section == 4) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshQuotes45();
      });
    }
  }

  /// Reads a price. This is a read: it stores the quote in memory for the tab
  /// and never calls saveFinance, so no ledger write and no sync happens
  /// because someone looked at the asset tab.
  Future<void> _refreshQuotes45() async {
    if (!mounted || !widget.assetsEnabled || !widget.active || _section != 4) return;
    if (_quoteBusy45 || _quoteCooldown45) return;
    setState(() {
      _quoteBusy45 = true;
      _lastQuoteAttempt45 = DateTime.now().toUtc();
      _quoteError45 = null;
    });
    try {
      final response = await fetchAssetPrices45();
      final quote = _AssetQuote45.parse(response, DateTime.now().toUtc());
      if (!mounted) return;
      if (_quote45 != null && quote.sourceTime.isBefore(_quote45!.sourceTime)) {
        throw const FormatException('قیمت دریافتی از قیمت قبلی قدیمی تر است؛ قیمت قبلی حفظ شد.');
      }
      setState(() {
        _quote45 = quote;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _quoteError45 = e is FormatException
          ? e.message.toString()
          : 'دریافت آنلاین انجام نشد؛ اینترنت، دسترسی منبع یا محدودیت مرورگر را بررسی کن. قیمت قبلی، اگر باشد، حفظ شده است.${kIsWeb ? ' برای پیش نمایش محلی، رابط Python را اجرا کن و نشانی localhost:10129 را باز کن.' : ''}';
      });
    } finally {
      if (mounted) {
        setState(() {
          _quoteBusy45 = false;
        });
      }
    }
  }

  Future<void> _newAsset45({_MoneyGoal? goal}) async {
    if (_assetBusy45 || !widget.assetsEnabled) return;
    _assetBusy45 = true;
    try {
      await _newAssetForm45(goal: goal);
    } finally {
      _assetBusy45 = false;
    }
  }

  /// Buys an asset, or records one that already existed, in ONE mutation.
  ///
  /// The cash movement and the lot are added by the same operation, so a
  /// refused purchase cannot leave an entry without a lot or a lot without an
  /// entry. An earlier expense that is converted to an asset is replaced in
  /// place and its money is never subtracted again.
  Future<void> _newAssetForm45({_MoneyGoal? goal}) async {
    final accounts = _assetAccounts45;
    final goals = {for (final g in _goals.where((g) => !g.archived && g.saved > 0)) '${g.id}': g.name};
    final expenses = {
      for (final e in _entries.where((e) =>
        !e.deleted && !e.planned && e.kind == 'expense' &&
        _sharedFor43(e.id) == null &&
        _accounts.any((a) => a.id == e.account && !a.archived)))
        '${e.id}': '${_moneyText(e.amount)} تومان · ${_date43(e.date)} · ${e.note.isEmpty ? _categoryName(e.category) : e.note}',
    };
    final modes = <String, String>{
      if (accounts.isNotEmpty) 'free': 'خرید از موجودی آزاد حساب / کارت',
      if (goals.isNotEmpty) 'goal': 'تبدیل پس انداز یک هدف به دارایی',
      if (expenses.isNotEmpty) 'existing': 'وصل کردن به خرید قبلا ثبت شده',
      'opening': 'دارایی قبلی؛ بدون تغییر موجودی حساب',
    };
    bool fresh(Map<String, String> v) => v['funding'] == 'free' || v['funding'] == 'goal';
    final draftKey = _draftKey57('asset.new');
    final values = await _form(
      goal == null ? 'دارایی جدید؛ طلا یا دلار' : 'خرید دارایی با پس انداز ${goal.name}',
      [
        const _MoneyField('title', 'نام خرید؛ مثلا گردنبند یا دلار سفر'),
        _MoneyField('assetKind', 'نوع دارایی', value: 'gold', type: 'select',
          options: (_) => const {'gold': 'طلا', 'dollar': 'دلار آمریکا'}),
        const _MoneyField('quantity', 'مقدار؛ وزن خالص طلا به گرم یا تعداد دلار', type: 'decimal45', max: 20),
        _MoneyField('karat', 'عیار طلا', value: '18', type: 'select',
          visible: (v) => v['assetKind'] == 'gold',
          options: (_) => const {'18': '۱۸ عیار', '21': '۲۱ عیار', '22': '۲۲ عیار', '24': '۲۴ عیار'}),
        _MoneyField('funding', 'روش ثبت خرید',
          value: goal != null && goals.containsKey('${goal.id}') ? 'goal' : modes.keys.first,
          type: 'select', options: (_) => modes),
        _MoneyField('goal', 'هدف پس انداز',
          value: goal == null ? (goals.keys.firstOrNull ?? '') : '${goal.id}',
          type: 'select', options: (_) => goals, visible: (v) => v['funding'] == 'goal'),
        _MoneyField('account', 'حساب / کارت پرداخت کننده',
          value: goal?.preferredAccount == null ? (accounts.keys.firstOrNull ?? '') : '${goal!.preferredAccount}',
          type: 'select', visible: fresh,
          options: (v) => v['funding'] == 'goal'
            ? {
                for (final a in _accounts.where((a) =>
                  !a.archived && (_assetGoal45(int.tryParse(v['goal'] ?? ''))?.allocations[a.id] ?? 0) > 0))
                  '${a.id}': '${_accountName(a.id)} · کنار گذاشته ${_moneyText(_assetGoal45(int.tryParse(v['goal'] ?? ''))!.allocations[a.id]!)} تومان',
              }
            : accounts),
        _MoneyField('existing', 'تراکنش خرید قبلی', value: expenses.keys.firstOrNull ?? '',
          type: 'select', options: (_) => expenses, visible: (v) => v['funding'] == 'existing'),
        _MoneyField('cost', 'کل مبلغ خرید با اجرت، مالیات و کارمزد (تومان)',
          type: 'money', visible: (v) => v['funding'] != 'existing'),
        _MoneyField('date', 'تاریخ خرید', type: 'date', value: _moneyDate(_today43),
          visible: (v) => v['funding'] != 'existing'),
        const _MoneyField('note', 'توضیح (اختیاری)', type: 'note', max: 500, required: false),
      ],
      draftKey: draftKey,
      notice: 'برای طلا، وزن سنگ و نگین را حساب نکن؛ عدد اعشاری مثل 2.350 مجاز است. مبلغ خرید باید کل پول پرداختی باشد. '
        'خرید جدید فقط یک بار از حساب کم می شود و خرج روزمره نیست. اگر قبلا تراکنش خرید را نوشته ای، همان تراکنش را وصل کن. '
        'دارایی قبلی هم دوباره از حساب کم نمی شود.',
      validate: (v) {
        final units = _assetUnits45(v['quantity']!);
        if (units == null) {
          return 'مقدار مثبت تا ۱۰۰ هزار واحد، با حداکثر ۶ رقم اعشار بنویس؛ مثلا 2.350. جداکننده هزارگان نگذار.';
        }
        final mode = v['funding'];
        if (mode == 'existing') {
          final e = _assetEntry45(int.tryParse(v['existing'] ?? ''));
          if (e == null || e.deleted || e.planned || e.kind != 'expense' || _sharedFor43(e.id) != null) {
            return 'یک خرید عادی فعال انتخاب کن.';
          }
          return null;
        }
        final date = _progressDate(DateTime.parse(v['date']!));
        if (date.isAfter(_today43)) return 'خرید انجام شده نمی تواند در آینده باشد.';
        if (mode == 'opening') return null;
        final account = int.tryParse(v['account'] ?? '');
        final issue = _accountIssue43(account, date);
        if (issue != null) return issue;
        final cost = _moneyParse(v['cost']!);
        if (cost == null) return 'مبلغ خرید را به تومان بنویس.';
        if (mode == 'goal') {
          final g = _assetGoal45(int.tryParse(v['goal'] ?? ''));
          if (g == null || g.archived || (g.allocations[account!] ?? 0) < cost) {
            return 'پس انداز همین هدف در همین حساب برای کل مبلغ خرید کافی نیست.';
          }
        } else if (cost > (_balances(_entries)[account!] ?? 0) - _reserved(account)) {
          return 'موجودی آزاد کافی نیست؛ اگر پول برای هدف کنار گذاشته شده، روش تبدیل پس انداز را انتخاب کن.';
        }
        return null;
      },
    );
    if (!mounted || values == null || !widget.assetsEnabled) return;

    final mode = values['funding']!;
    final existing = mode == 'existing' ? _assetEntry45(int.parse(values['existing']!)) : null;
    final units = _assetUnits45(values['quantity']!)!;
    final cost = existing?.amount ?? _moneyParse(values['cost']!)!;
    final date = existing?.date ?? _progressDate(DateTime.parse(values['date']!));
    final account = mode == 'opening' ? null : existing?.account ?? int.parse(values['account']!);
    final selectedGoal = mode == 'goal' ? _assetGoal45(int.parse(values['goal']!)) : null;
    final yes = await _confirm43(
      'بررسی خرید دارایی',
      '${values['title']} · ${_assetKind45(values['assetKind']!)}\n'
      '${_assetQuantity45(units)} ${values['assetKind'] == 'gold' ? 'گرم، عیار ${_fa(values['karat']!)}' : 'دلار'}\n'
      'کل بهای خرید: ${_moneyText(cost)} تومان\n'
      '${mode == 'opening'
        ? 'دارایی قبلی؛ موجودی حساب تغییر نمی کند.'
        : mode == 'existing'
          ? 'همان خرید قبلی به دارایی تبدیل می شود؛ پول دوباره کم نمی شود و از خرج روزمره خارج می شود.'
          : 'از ${_accountName(account)} فقط یک بار کم می شود.${selectedGoal == null ? '' : '\nاز پس انداز ${selectedGoal.name} هم ${_moneyText(cost)} تومان مصرف می شود.'}'}\n'
      'این ثبت، خرید واقعی بانکی انجام نمی دهد. ثبت شود؟',
    );
    if (!mounted || !yes) return;

    final lotId = _id;
    final entryId = mode == 'opening' ? null : existing?.id ?? _id + 1;
    final next = entryId == null ? lotId + 1 : entryId + 1;
    final lot = _AssetLot45(
      lotId,
      values['title']!,
      values['assetKind']!,
      units,
      cost,
      values['assetKind'] == 'gold' ? int.parse(values['karat']!) : 18,
      date,
      funding: mode,
      account: account,
      goal: selectedGoal?.id,
      entry: entryId,
      originalExpense: existing,
      note: values['note']!,
    );
    final created = entryId == null || existing != null
      ? null
      : _MoneyEntry(
          entryId,
          'asset_buy',
          cost,
          account!,
          date,
          note: 'خرید دارایی: ${lot.title}',
          source: 'asset45',
          history: ['خرید دارایی؛ نه خرج روزمره'],
        );
    final converted = existing == null
      ? null
      : _MoneyEntry(
          existing.id,
          'asset_buy',
          cost,
          account!,
          date,
          note: 'خرید دارایی: ${lot.title}',
          source: 'asset45',
          history: [...existing.history, 'خرید دارایی؛ نه خرج روزمره'],
        );
    final allocatedBefore = selectedGoal == null ? null : (selectedGoal.allocations[account!] ?? 0);
    final outcome = await editFinance57(
      () => _FinanceOp57(
        label: 'asset',
        mutate: () {
          if (created != null) _entries.add(created);
          if (converted != null) _entries[_entries.indexOf(existing!)] = converted;
          if (selectedGoal != null) {
            selectedGoal.allocations[account!] = (selectedGoal.allocations[account] ?? 0) - cost;
          }
          _assets45.add(lot);
          _id = next;
        },
        check: _cashIssue43,
        undo: () {
          _assets45.remove(lot);
          if (created != null) _entries.remove(created);
          if (converted != null && existing != null) {
            final index = _entries.indexWhere((e) => e.id == existing.id);
            if (index >= 0) _entries[index] = existing;
          }
          if (selectedGoal != null) selectedGoal.allocations[account!] = allocatedBefore!;
          _id = lotId;
        },
        dropDraft: {draftKey},
      ),
      success: 'دارایی ثبت شد؛ مبلغ به عنوان خرج معمولی دوباره شمرده نشد.',
    );
    if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
  }

  /// Sells part of a lot. The sale record, its cash entry and the reduced
  /// remaining cost are one mutation, so a refusal cannot leave a sale that
  /// moved money but not the quantity.
  Future<void> _sellAsset45(_AssetLot45 lot) async {
    if (_assetBusy45 || lot.canceled || lot.left == 0) return;
    _assetBusy45 = true;
    try {
      if (_assetAccounts45.isEmpty) await _createAccount();
      if (!mounted || _assetAccounts45.isEmpty) return;
      final draftKey = _draftKey57('asset.sell.${lot.id}');
      final values = await _form(
        'فروش ${lot.title}',
        [
          _MoneyField('quantity', 'مقدار فروخته شده؛ ${lot.kind == 'gold' ? 'گرم' : 'دلار'}',
            value: _moneyAscii(_assetQuantity45(lot.left)), type: 'decimal45', max: 20),
          const _MoneyField('proceeds', 'مبلغ خالص دریافتی بعد از کارمزد (تومان)', type: 'money'),
          _MoneyField('account', 'حساب / کارت دریافت کننده', type: 'select',
            value: _assetAccounts45.keys.first, options: (_) => _assetAccounts45),
          _MoneyField('date', 'تاریخ فروش', type: 'date', value: _moneyDate(_today43)),
        ],
        draftKey: draftKey,
        notice: 'فروش واقعی را با مبلغ خالصی که دریافت کردی بنویس؛ قیمت آنلاین فقط برآورد است. '
          'مبلغ به حساب اضافه می شود، اما کل فروش دوباره درآمد عادی نیست. سود یا زیان جدا حساب می شود.',
        validate: (v) {
          final units = _assetUnits45(v['quantity']!);
          if (units == null || units > lot.left) return 'مقدار مثبت و حداکثر برابر مانده دارایی بنویس.';
          if (_moneyParse(v['proceeds']!) == null) return 'مبلغ دریافتی را به تومان بنویس.';
          final date = _progressDate(DateTime.parse(v['date']!));
          if (date.isAfter(_today43) || date.isBefore(_progressDate(lot.date))) {
            return 'تاریخ فروش باید از تاریخ خرید تا امروز باشد.';
          }
          return _accountIssue43(int.parse(v['account']!), date);
        },
      );
      if (!mounted || values == null) return;
      final units = _assetUnits45(values['quantity']!)!;
      final proceeds = _moneyParse(values['proceeds']!)!;
      // Exact cumulative cost basis, computed with integers only.
      final before = (BigInt.from(lot.cost) * BigInt.from(lot.sold)) ~/ BigInt.from(lot.units);
      final after = (BigInt.from(lot.cost) * BigInt.from(lot.sold + units)) ~/ BigInt.from(lot.units);
      final basis = (after - before).toInt();
      final yes = await _confirm43(
        'بررسی فروش',
        '${_assetQuantity45(units)} ${_assetUnit45(lot)}\n'
        'دریافتی: ${_moneyText(proceeds)} تومان\n'
        '${proceeds >= basis ? 'سود' : 'زیان'} تحقق یافته: ${_assetGain45(proceeds - basis, basis)}\n'
        'ثبت شود؟',
      );
      if (!mounted || !yes) return;
      final date = _progressDate(DateTime.parse(values['date']!));
      final entryId = _id;
      final entry = _MoneyEntry(
        entryId,
        'asset_sell',
        proceeds,
        int.parse(values['account']!),
        date,
        note: 'فروش دارایی: ${lot.title}',
        source: 'asset45',
      );
      final sale = _AssetSale45(units, proceeds, basis, entryId, date);
      final outcome = await editFinance57(
        () => _FinanceOp57(
          label: 'asset',
          mutate: () {
            _entries.add(entry);
            lot.sales.add(sale);
            _id = entryId + 1;
          },
          check: _cashIssue43,
          undo: () {
            _entries.remove(entry);
            lot.sales.remove(sale);
            _id = entryId;
          },
          dropDraft: {draftKey},
        ),
        success: 'فروش و سود یا زیان واقعی ثبت شد.',
      );
      if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
    } finally {
      _assetBusy45 = false;
    }
  }

  Future<void> _cancelAssetSale45(_AssetLot45 lot, _AssetSale45 sale) async {
    if (_assetBusy45 || sale.canceled || lot.canceled) return;
    _assetBusy45 = true;
    try {
      // Reverse newest active sale first, keeping the exact cumulative basis.
      if (lot.sales.where((s) => !s.canceled).last != sale) {
        _notice('فروش ها را از آخرین فروش به عقب لغو کن تا بهای خرید دقیق بماند.');
        return;
      }
      final entry = _assetEntry45(sale.entry);
      if (entry == null) {
        _notice('تراکنش این فروش پیدا نشد؛ ثبت تغییر نکرد.');
        return;
      }
      if (_accountIssue43(entry.account, sale.date) != null) {
        _notice('ابتدا حساب دریافت کننده را فعال کن.');
        return;
      }
      final yes = await _confirm43(
        'لغو ثبت فروش',
        'فقط ثبت این فروش لغو شود؟ مبلغ فروش از حساب برداشته و مقدار دارایی برگردانده می شود. عملیات واقعی بانکی انجام نمی شود.',
      );
      if (!mounted || !yes) return;
      final beforeSale = sale.canceled;
      final beforeEntry = entry.deleted;
      final outcome = await editFinance57(
        () => _FinanceOp57(
          label: 'asset',
          mutate: () {
            sale.canceled = true;
            entry.deleted = true;
          },
          check: () {
            final issue = _cashIssue43();
            if (issue != null) return issue;
            final balance = _balances(_entries)[entry.account] ?? 0;
            if (balance < 0) return 'موجودی برای لغو دریافت این فروش کافی نیست.';
            return null;
          },
          undo: () {
            sale.canceled = beforeSale;
            entry.deleted = beforeEntry;
          },
        ),
        success: 'ثبت فروش لغو شد؛ سابقه باقی است.',
      );
      if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
    } finally {
      _assetBusy45 = false;
    }
  }

  Future<void> _cancelAsset45(_AssetLot45 lot) async {
    if (_assetBusy45 || lot.canceled) return;
    _assetBusy45 = true;
    try {
      if (lot.sales.any((s) => !s.canceled)) {
        _notice('اول فروش های این دارایی را لغو کن.');
        return;
      }
      if (lot.account != null && _accountIssue43(lot.account, lot.date) != null) {
        _notice('ابتدا حساب خرید را فعال کن.');
        return;
      }
      final goal = _assetGoal45(lot.goal);
      if (goal != null && goal.saved + lot.cost > goal.target) {
        _notice('با برگشت این خرید، پس انداز از مبلغ هدف بیشتر می شود؛ اول بخشی از پس انداز فعلی هدف را آزاد کن یا مبلغ هدف را بالا ببر.');
        return;
      }
      final yes = await _confirm43(
        'لغو ثبت دارایی',
        lot.funding == 'opening'
          ? 'این دارایی قبلی از فهرست فعال برداشته شود؟ حساب تغییری نمی کند.'
          : lot.originalExpense != null
            ? 'دارایی حذف و همان تراکنش خرید قبلی به خرج عادی برگردد؟ مبلغ دوباره به حساب اضافه نمی شود.'
            : 'ثبت خرید لغو شود و مبلغ به حساب${goal == null ? '' : ' و پس انداز ${goal.name}'} برگردد؟ این فقط اصلاح دفتر است؛ فروش واقعی نیست.',
      );
      if (!mounted || !yes) return;
      final entry = _assetEntry45(lot.entry);
      final oldAllocation = goal == null ? 0 : (goal.allocations[lot.account!] ?? 0);
      final oldArchived = goal?.archived ?? false;
      final beforeCanceled = lot.canceled;
      final beforeEntryDeleted = entry?.deleted ?? false;
      final outcome = await editFinance57(
        () => _FinanceOp57(
          label: 'asset',
          mutate: () {
            lot.canceled = true;
            if (entry != null) {
              if (lot.originalExpense != null) {
                final index = _entries.indexOf(entry);
                if (index >= 0) _entries[index] = lot.originalExpense!;
              } else {
                entry.deleted = true;
              }
            }
            if (goal != null) {
              goal.archived = false;
              goal.allocations[lot.account!] = oldAllocation + lot.cost;
            }
          },
          check: _cashIssue43,
          undo: () {
            lot.canceled = beforeCanceled;
            if (entry != null) {
              if (lot.originalExpense != null) {
                final index = _entries.indexWhere((e) => e.id == lot.originalExpense!.id);
                if (index >= 0) _entries[index] = entry;
              } else {
                entry.deleted = beforeEntryDeleted;
              }
            }
            if (goal != null) {
              goal.allocations[lot.account!] = oldAllocation;
              goal.archived = oldArchived;
            }
          },
        ),
        success: 'ثبت دارایی لغو شد؛ سابقه باقی است.',
      );
      if (!outcome.ok && outcome.reason != null && mounted) _notice(outcome.reason!);
    } finally {
      _assetBusy45 = false;
    }
  }

  Future<void> _assetDetails45(_AssetLot45 lot) async {
    if (!widget.assetsEnabled) { _notice('برای دیدن جزئیات، دارایی ها را از تنظیمات مالی فعال کن؛ سوابق حذف نشده اند.'); return; }
    await showDialog<void>(context: context, builder: (c) => StatefulBuilder(builder: (c, refresh) => AlertDialog(title: _dialogTitle(c, lot.title),
      content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _hint('${_assetKind45(lot.kind)} · ${_date43(lot.date)}${lot.canceled ? ' · لغو شده' : ''}'),
        _hint('مقدار خرید: ${_assetQuantity45(lot.units)} ${_assetUnit45(lot)}'),
        _hint('کل بهای خرید با هزینه ها: ${_moneyText(lot.cost)} تومان'),
        if (lot.account != null) _hint('حساب خرید: ${_accountName(lot.account)}'),
        if (lot.goal != null) _hint('پس انداز استفاده شده: ${_assetGoal45(lot.goal)?.name ?? 'هدف قبلی'}'),
        if (lot.funding == 'opening') _hint('دارایی قبلی؛ از موجودی حساب دوباره کم نشده است.'),
        if (lot.originalExpense != null) _hint('به همان تراکنش خرید قبلی وصل است؛ پول دوباره کم نشده است.'),
        if (lot.note.isNotEmpty) _hint(lot.note),
        if (!lot.canceled) ...[
          const Divider(), _hint('مانده: ${_assetQuantity45(lot.left)} ${_assetUnit45(lot)}'),
          _hint('بهای خرید مانده: ${_moneyText(lot.remainingCost)} تومان'),
          if (lot.left > 0 && _quote45?.value(lot) != null) ...[
            _hint('ارزش برآوردی با آخرین قیمت: ${_moneyText(_quote45!.value(lot)!)} تومان'),
            _hint('سود / زیان فروش نرفته: ${_assetGain45(_quote45!.value(lot)! - lot.remainingCost, lot.remainingCost)}'),
            _hint('قیمت منبع: ${_fa(_quote45!.date)} ${_fa(_quote45!.time)}${_quote45!.stale ? ' · قیمت تازه تایید نشده' : ''}'),
          ],
          _hint('سود / زیان فروش های ثبت شده: ${_assetSigned45(lot.realized)} تومان'),
          if (lot.left > 0) FilledButton.icon(onPressed: () async { await _sellAsset45(lot); if (c.mounted) refresh(() {}); }, icon: const Icon(Icons.swap_horiz, size: 18), label: const Text('ثبت فروش واقعی')),
        ],
        for (final sale in lot.sales.reversed) Padding(padding: const EdgeInsets.only(top: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _hint('${sale.canceled ? 'فروش لغو شده' : 'فروش'} ${_assetQuantity45(sale.units)} ${lot.kind == 'gold' ? 'گرم' : 'دلار'} · ${_date43(sale.date)}'),
          _hint('دریافتی ${_moneyText(sale.proceeds)} · سود / زیان ${_assetSigned45(sale.proceeds - sale.basis)} تومان'),
          if (!sale.canceled) TextButton(onPressed: () async { await _cancelAssetSale45(lot, sale); if (c.mounted) refresh(() {}); }, child: const Text('لغو این ثبت فروش', style: TextStyle(fontSize: 11))),
        ])),
        if (!lot.canceled) TextButton(onPressed: () async { await _cancelAsset45(lot); if (c.mounted) refresh(() {}); }, child: const Text('لغو ثبت خرید / دارایی', style: TextStyle(fontSize: 11))),
        _hint('ارزش طلا برآورد فلز خالص با عیار ثبت شده است؛ اجرت، سنگ، مالیات و اختلاف قیمت خرید و فروش در ارزش بازار برنمی گردند. قیمت قطعی فروش را فروشنده مشخص می کند. برای اصلاح مقدار یا بهای خرید، ثبت اشتباه را لغو و دوباره ثبت کن.'),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('بستن'))])));
  }
  Widget _assetsPage45() {
    final lots = _assets45.where((a) => !a.canceled && a.left > 0).toList();
    final sold = _assets45.where((a) => !a.canceled && a.left == 0).toList();
    final quotes = _quote45;
    final allValued = lots.isEmpty || quotes != null && lots.every((a) => quotes.value(a) != null);
    final value = allValued ? lots.fold<int>(0, (n, a) => n + quotes!.value(a)!) : 0;
    final basis = lots.fold<int>(0, (n, a) => n + a.remainingCost);
    final cash = _balances(_entries).values.fold<int>(0, (n, v) => n + v);
    final realized = _assets45.where((a) => !a.canceled).fold<int>(0, (n, a) => n + a.realized);
    Widget quoteTile(String name, int price, double? change) => Padding(padding: const EdgeInsets.only(top: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$name: ${_moneyText(price)} تومان', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      Text(change == null ? 'تغییر روزانه مشخص نیست' : '${change > 0 ? 'رشد' : change < 0 ? 'افت' : 'بدون تغییر'} نسبت به روز قبل: ${_fa(change.abs().toStringAsFixed(2))}٪', style: TextStyle(fontSize: 11, height: 1.9, color: change == null ? _muted : _assetGainColor45(change >= 0 ? 1 : -1))),
    ]));
    Widget lotTile(_AssetLot45 lot) {
      final current = quotes?.value(lot);
      return Container(margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: _surface, border: Border.all(color: _border), borderRadius: BorderRadius.circular(17)),
        child: ListTile(contentPadding: const EdgeInsets.all(12),
          leading: Icon(lot.kind == 'gold' ? Icons.diamond_outlined : Icons.attach_money, color: lot.kind == 'gold' ? _readableAccent(const Color(0xFFE8B84C)) : _readableAccent(const Color(0xFF61D9B0)), size: 29),
          title: Text(lot.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _hint('${_assetQuantity45(lot.left)} ${_assetUnit45(lot)}'),
            _hint('بهای خرید مانده: ${_moneyText(lot.remainingCost)} تومان'),
            _hint(current == null ? 'برای ارزش گذاری، قیمت معتبر دریافت کن.' : 'ارزش برآوردی: ${_moneyText(current)} تومان'),
            if (current != null) Text('${current >= lot.remainingCost ? 'سود' : 'زیان'} فروش نرفته: ${_assetGain45(current - lot.remainingCost, lot.remainingCost)}', style: TextStyle(fontSize: 11, height: 1.8, color: _assetGainColor45(current - lot.remainingCost))),
            if (quotes != null && quotes.stale) _hint('این برآورد با آخرین قیمت است؛ تازه بودن آن تایید نشده.'),
            if (lot.goal != null) _hint('از پس انداز ${_assetGoal45(lot.goal)?.name ?? 'هدف قبلی'}'),
          ]), trailing: const Icon(Icons.chevron_left, size: 19), onTap: () => _assetDetails45(lot)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _box('دارایی ها؛ طلا و دلار', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _hint('خرید دارایی، تبدیل پول به طلا یا دلار است؛ نه خرج روزمره. فعلا فقط این دو نوع دارایی پشتیبانی می شوند.'),
        const SizedBox(height: 10), FilledButton.icon(onPressed: () => _newAsset45(), icon: const Icon(Icons.add, size: 18), label: const Text('ثبت خرید یا دارایی قبلی')),
        if (_assetAccounts45.isEmpty) TextButton(onPressed: () => _createAccount(), child: const Text('تعریف حساب / کارت برای خرید جدید')),
      ])),
      _box('قیمت بازار', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: _hint('منبع: نرخ سنج · رایگان · واحد: تومان')),
          IconButton(tooltip: _quoteBusy45 ? 'در حال دریافت' : _quoteCooldown45 ? 'بین دو درخواست حداقل یک دقیقه فاصله است' : 'دریافت قیمت', onPressed: _quoteBusy45 || _quoteCooldown45 ? null : _refreshQuotes45,
            icon: _quoteBusy45 ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh, size: 21))]),
        if (quotes == null) _hint(_quoteBusy45 ? 'در حال دریافت قیمت طلا و دلار...' : 'هنوز قیمت معتبر دریافت نشده است؛ مقدار صفر به جای قیمت نمایش داده نمی شود.') else ...[
          quoteTile('هر دلار آمریکا', quotes.dollar, quotes.dollarChange), quoteTile('هر گرم طلای ۱۸ عیار', quotes.gold, quotes.goldChange),
          const SizedBox(height: 8), _hint('تاریخ و ساعت قیمت منبع: ${_fa(quotes.date)} · ${quotes.time.isEmpty ? 'ساعت اعلام نشده / نرخ پایانی' : _fa(quotes.time)} به وقت تهران'),
          _hint('زمان دریافت در این دستگاه: ${_date43(quotes.received.toLocal())} · ${_fa('${quotes.received.toLocal().hour.toString().padLeft(2, '0')}:${quotes.received.toLocal().minute.toString().padLeft(2, '0')}')}'),
          if (quotes.stale) _hint('قیمت تازه تایید نشده؛ ممکن است بازار بسته یا منبع متوقف باشد. این عدد را قیمت زنده فرض نکن.'),
        ],
        if (_quoteError45 != null) Padding(padding: const EdgeInsets.only(top: 9), child: Text(_quoteError45!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11, height: 1.9))),
        _hint('با باز کردن این تب و سپس هر ۵ دقیقه در همین صفحه، دریافت انجام می شود. بین درخواست ها حداقل یک دقیقه فاصله است. بدون اینترنت، آخرین قیمت فقط تا پایان همین اجرا می ماند. کارکرد هنگام نت ملی هنوز در شرایط واقعی تایید نشده است.'),
      ])),
      _box('خلاصه دارایی من', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _hint('بهای خرید دارایی باقی مانده: ${_moneyText(basis)} تومان'),
        if (allValued) ...[
          Text('ارزش برآوردی: ${_moneyText(value)} تومان', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Text('سود / زیان فروش نرفته: ${_assetGain45(value - basis, basis)}', style: TextStyle(fontSize: 12, height: 1.9, color: _assetGainColor45(value - basis))),
          _hint('نقد و دارایی با هم: ${_moneyText(cash + value)} تومان؛ بدهی و طلب از این عدد کم یا به آن اضافه نشده اند.'),
        ] else _hint('تا دریافت قیمت معتبر برای همه دارایی ها، جمع ارزش فعلی محاسبه نمی شود.'),
        _hint('سود / زیان فروش های واقعی ثبت شده: ${_assetSigned45(realized)} تومان'),
        _hint('پس انداز نقدی از قبل داخل موجودی حساب هاست و دوباره به این جمع اضافه نمی شود. رشد امروز بازار با سود از روز خرید فرق دارد. قیمت فروش واقعی طلا و دلار ممکن است کمتر از نرخ مرجع باشد.'),
      ])),
      if (lots.isEmpty) _hint('دارایی فعال نداری؛ خرید تازه یا دارایی قبلی ات را ثبت کن.'),
      for (final lot in lots.reversed) lotTile(lot),
      if (sold.isNotEmpty || _assets45.any((a) => a.canceled)) _fold43('asset-history45', 'سوابق دارایی', 'فروخته شده ها و ثبت های لغو شده', [
        for (final lot in _assets45.reversed.where((a) => a.canceled || a.left == 0)) ListTile(contentPadding: EdgeInsets.zero, title: Text(lot.title, style: const TextStyle(fontSize: 12)),
          subtitle: _hint(lot.canceled ? 'ثبت لغو شده' : 'کامل فروخته شده · سود / زیان ${_assetSigned45(lot.realized)} تومان'), onTap: () => _assetDetails45(lot)),
      ]),
    ]);
  }

  // -------------------------------------------------------------------------
  // The accepted page body
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return storedBody(() {
      final inbox = _entries.where((e) => !e.deleted && e.uncategorized).length;
      final tabs = widget.assetsEnabled ? 5 : 4;
      return SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 728),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                _Sticker('money', size: 29),
                const SizedBox(width: 8),
                const Expanded(child: Text('مالی من', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
                IconButton(tooltip: 'پیامک بانکی', onPressed: _smsSettings, icon: const Icon(Icons.sms_outlined, size: 21)),
                _PlannerBackButton(onBack: widget.onBack),
              ]),
              const SizedBox(height: 8),
              _hint('درآمد، خرج و پول هایی که باید بدهی یا بگیری'),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _commitBusy57 ? null : _quickEntry43,
                icon: const Icon(Icons.add, size: 19),
                label: Text(_accountOptions.isEmpty ? 'ساخت حساب و ثبت تراکنش' : 'ثبت درآمد یا خرج'),
                style: FilledButton.styleFrom(
                  backgroundColor: _purple,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                ),
              ),
              TextButton.icon(
                onPressed: _commitBusy57 ? null : _manage,
                icon: const Icon(Icons.tune, size: 17),
                label: const Text('حساب ها و دسته ها', style: TextStyle(fontSize: 11)),
              ),
              if (inbox > 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: _purple.withAlpha(20),
                    border: Border.all(color: _purple.withAlpha(80)),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: ListTile(
                    dense: true,
                    title: Text('${_fa(inbox)} تراکنش منتظر دسته و توضیح', style: const TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.chevron_left, size: 18),
                    onTap: () => setState(() {
                      _section = 1;
                      _inboxOnly = true;
                      _search.clear();
                      for (final e in _entries.where((e) => !e.deleted && e.uncategorized)) {
                        final d = _progressDate(e.date);
                        if (d.isBefore(_from)) _from = d;
                        if (d.isAfter(_to)) _to = d;
                      }
                    }),
                  ),
                ),
              if (_sms57.where((m) => !m.hidden).isNotEmpty)
                _smsInbox57(),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < tabs; i++)
                    ChoiceChip(
                      label: Text(const ['خلاصه', 'تراکنش ها', 'برنامه ها', 'گزارش', 'دارایی ها'][i],
                        style: const TextStyle(fontSize: 11)),
                      selected: _section == i,
                      onSelected: (_) => _selectFinance45(i),
                    ),
                ],
              ),
              const SizedBox(height: 13),
              if (_commitBusy57)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('در حال ثبت $_commitLabel57...',
                    style: TextStyle(color: _muted, fontSize: 11, height: 1.9)),
                ),
              if (_section == 1 || _section == 3) _range43(),
              if (_section == 0)
                _overview()
              else if (_section == 1)
                _transactions()
              else if (_section == 2)
                _planning()
              else if (_section == 4 && widget.assetsEnabled)
                _assetsPage45()
              else
                _reports(),
              _hint('همه این اطلاعات در همین دستگاه ذخیره می شوند و با همان حساب روی ویندوز هم دیده می شوند.'),
            ]),
          ),
        ),
      );
    });
  }

  /// Bank messages that are waiting for a category.
  ///
  /// A message is shown from its own document. It is never turned into a
  /// ledger entry, so an unknown account cannot invent a balance and a hidden
  /// message never silently becomes money.
  Widget _smsInbox57() {
    final messages = _sms57.where((m) => !m.hidden).toList();
    return _box('پیامک های بانکی', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hint('این پیامک ها از بانک آمده اند و هنوز دسته بندی نشده اند؛ هیچ کدام به تنهایی داخل دفتر مالی نوشته نشده اند.'),
      for (final message in messages.take(20))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(message.credit ? Icons.south_west : Icons.north_east,
            color: message.credit ? _readableAccent(const Color(0xFF61D9B0)) : _readableAccent(const Color(0xFFFF8E9D)),
            size: 21),
          title: Text('${message.credit ? 'واریز' : 'برداشت'} ${message.tomanText} تومان',
            style: const TextStyle(fontSize: 12)),
          subtitle: _hint('${message.sender}${message.cardLastFour == null ? '' : ' · کارت ${_fa(message.cardLastFour!)}'} · '
            '${message.categoryId == null ? 'بدون دسته' : _categoryName(int.tryParse(message.categoryId!))}'
            '${message.accountId == null ? ' · حساب نامشخص' : ' · ${_accountName(int.tryParse(message.accountId!))}'}'),
          trailing: const Icon(Icons.chevron_left, size: 18),
          onTap: () => _classifySms57(message),
        ),
      if (messages.length > 20) _hint('${_fa(messages.length - 20)} پیامک دیگر هم در صف است.'),
    ]));
  }
}
