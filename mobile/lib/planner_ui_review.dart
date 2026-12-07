part of 'planner_ui.dart';

Map<String, Object?> _reviewJson55(_WeekReview value) => {
  'week': _uiDateText(value.week), 'good': value.good, 'difficult': value.difficult,
  'next': value.next, 'promise': value.promise, 'outcome': value.outcome,
  'taskMean': value.taskMean, 'moodMean': value.moodMean, 'sleepMean': value.sleepMean,
  'done': value.done, 'total': value.total,
  'savedAtUtc': value.savedAt.toUtc().toIso8601String(),
};

double? _reviewMeanRead55(Object? value, double min, double max) {
  if (value == null) return null;
  if (value is! num || !value.isFinite || value < min || value > max) {
    throw const FormatException('Invalid stored review average.');
  }
  return value.toDouble();
}

_WeekReview _reviewRead55(Object? value) {
  final data = _uiMap(value);
  final week = _progressDate(_uiDate(data['week']));
  if (_reviewWeekStart(week) != week) throw const FormatException('Invalid review week.');
  final outcome = _uiString(data['outcome'], max: 20, empty: true);
  if (!const ['', 'kamel', 'nesbi', 'nashod'].contains(outcome)) {
    throw const FormatException('Invalid review outcome.');
  }
  final instant = _uiString(data['savedAtUtc'], max: 40);
  final savedAt = DateTime.tryParse(instant);
  if (savedAt == null || !savedAt.isUtc || savedAt.toIso8601String() != instant) {
    throw const FormatException('Invalid review timestamp.');
  }
  final total = _uiInt(data['total']);
  final done = _uiInt(data['done'], max: total);
  final taskMean = _reviewMeanRead55(data['taskMean'], 0, 100);
  if ((total == 0) != (taskMean == null)) throw const FormatException('Invalid review task summary.');
  return _WeekReview(week: week,
    good: _uiString(data['good'], max: 8192, empty: true),
    difficult: _uiString(data['difficult'], max: 8192, empty: true),
    next: _uiString(data['next'], max: 8192, empty: true),
    promise: _uiString(data['promise'], max: 8192, empty: true), outcome: outcome,
    taskMean: taskMean, moodMean: _reviewMeanRead55(data['moodMean'], 1, 10),
    sleepMean: _reviewMeanRead55(data['sleepMean'], 0, 24),
    done: done, total: total, savedAt: savedAt.toLocal());
}

extension _TodayReview55 on _TodayPreviewState {
  void _openReview() {
    if (_activePage != 5) _reviewReturnPage = _activePage;
    _showPlannerPage(5);
  }
}

DateTime _reviewWeekStart(DateTime date) {
  final day = _progressDate(date);
  return day.subtract(Duration(days: (day.weekday + 1) % 7));
}
class _WeekReview {
  final DateTime week;
  final String good;
  final String difficult;
  final String next;
  final String promise;
  final String outcome;
  final double? taskMean;
  final double? moodMean;
  final double? sleepMean;
  final int done;
  final int total;
  final DateTime savedAt;
  const _WeekReview({required this.week, required this.good, required this.difficult,
    required this.next, required this.promise, required this.outcome,
    required this.taskMean, required this.moodMean, required this.sleepMean,
    required this.done, required this.total, required this.savedAt});
}

class _ReviewPage extends StatefulWidget {
  final Map<String, _MonthDay> days;
  final List<_Habit> habits;
  final Map<String, Set<String>> habitChecks;
  final bool showPromise;
  final VoidCallback onBack;
  const _ReviewPage({super.key, required this.days, required this.habits,
    required this.habitChecks, required this.showPromise, required this.onBack});
  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}
class _ReviewPageState extends State<_ReviewPage> with _StoredPage<_ReviewPage> {
  bool _restoring55 = false;
  bool _saving55 = false;

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(session: session, area: PlannerArea.review, onChange: storageRedraw),
  ];

  @override
  List<Map<String, Object?>> exportStoredValues() => [{
    'schema': 1,
    'saved': {for (final review in _saved.values) _uiDateText(review.week): _reviewJson55(review)},
    'drafts': {for (final review in _drafts.values) _uiDateText(review.week): _reviewJson55(review)},
  }];

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    final data = values.single;
    final saved = <String, _WeekReview>{};
    final drafts = <String, _WeekReview>{};
    if (data != null) {
      _uiSchema(data);
      void readGroup(Object? value, Map<String, _WeekReview> output) {
        for (final entry in _uiMap(value).entries) {
          final review = _reviewRead55(entry.value);
          if (entry.key != _uiDateText(review.week)) {
            throw const FormatException('Invalid review week key.');
          }
          output[_monthKey(review.week)] = review;
        }
      }
      readGroup(data['saved'], saved);
      readGroup(data['drafts'], drafts);
    }
    // Do not partially apply a malformed account document.
    _saved..clear()..addAll(saved);
    _drafts..clear()..addAll(drafts);
    _week = _reviewWeekStart(DateTime.now());
    _applyReview55();
  }

  void _applyReview55() {
    final record = _drafts[_monthKey(_week)] ?? _saved[_monthKey(_week)];
    _restoring55 = true;
    try {
      _good.text = record?.good ?? '';
      _difficult.text = record?.difficult ?? '';
      _next.text = record?.next ?? '';
      _promise.text = record?.promise ?? '';
      _outcome = record?.outcome ?? '';
      _dirty = _drafts.containsKey(_monthKey(_week));
    } finally { _restoring55 = false; }
  }

  void _markDirty() {
    if (_restoring55 || _loading || _loadFailure != null || !mounted) return;
    final previous = _drafts[_monthKey(_week)] ?? _saved[_monthKey(_week)];
    if ((previous?.good ?? '') == _good.text &&
        (previous?.difficult ?? '') == _difficult.text && (previous?.next ?? '') == _next.text &&
        (previous?.promise ?? '') == _promise.text && (previous?.outcome ?? '') == _outcome) return;
    setState(() {
      _dirty = true;
      _drafts[_monthKey(_week)] = _capture(draft: true);
    });
  }

  Future<void> _save() async {
    if (_saving55 || _loading || _loadFailure != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final record = _capture();
    setState(() {
      _saving55 = true;
      _saved[_monthKey(_week)] = record;
      _drafts.remove(_monthKey(_week));
      _applyReview55();
      _dirty = false;
    });
    try {
      await flushStored();
      if (mounted) {
        ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
          SnackBar(content: Text('مرور ${_goalDateLabel(record.week)} در اطلاعات محلی حساب ثبت شد.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
          const SnackBar(content: Text('ثبت کامل نشد. وضعیت ثبت پایین صفحه را بررسی کن.')));
      }
    } finally {
      if (mounted) {
        _saving55 = false;
        storageRedraw();
      }
    }
  }

  final _scroll = ScrollController();
  final _good = TextEditingController();
  final _difficult = TextEditingController();
  final _next = TextEditingController();
  final _promise = TextEditingController();
  final _saved = <String, _WeekReview>{};
  final _drafts = <String, _WeekReview>{};
  late DateTime _week;
  String _outcome = '';
  bool _dirty = false;
  @override
  void initState() {
    super.initState();
    _week = _reviewWeekStart(DateTime.now());
    for (final controller in [_good, _difficult, _next, _promise]) { controller.addListener(_markDirty); }
  }
  @override
  void didUpdateWidget(covariant _ReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loading || _loadFailure != null) return;
    final current = _reviewWeekStart(DateTime.now());
    if (current != _week) {
      if (_dirty) _drafts.putIfAbsent(_monthKey(_week), () => _capture(draft: true));
      _week = current;
      _applyReview55();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) storageChanged();
      });
    }
  }
  @override
  void dispose() { _scroll.dispose(); _good.dispose(); _difficult.dispose(); _next.dispose(); _promise.dispose(); super.dispose(); }
  List<_MonthDay> get _weekRecords {
    final today = _progressDate(DateTime.now());
    final end = _week.add(const Duration(days: 6));
    return widget.days.values.where((day) {
      final date = _progressDate(day.date);
      return !date.isBefore(_week) && !date.isAfter(end) && !date.isAfter(today);
    }).toList();
  }
  double? get _taskMean => _progressMean(_weekRecords.where((day) => day.tasks.isNotEmpty)
    .map((day) => day.done / day.tasks.length * 100));
  double? get _moodMean => _progressMean(_weekRecords.where((day) => day.mood != null).map((day) => day.mood!));
  double? get _sleepMean => _progressMean(_weekRecords.map((day) => _progressSleep(day.sleep)).whereType<double>());
  _WeekReview _capture({bool draft = false}) => _WeekReview(week: _week,
    good: draft ? _good.text : _good.text.trim(),
    difficult: draft ? _difficult.text : _difficult.text.trim(),
    next: draft ? _next.text : _next.text.trim(),
    promise: draft ? _promise.text : _promise.text.trim(),
    outcome: draft ? _outcome : _promise.text.trim().isEmpty ? '' : _outcome,
    taskMean: _taskMean, moodMean: _moodMean, sleepMean: _sleepMean,
    done: _weekRecords.fold<int>(0, (sum, day) => sum + day.done),
    total: _weekRecords.fold<int>(0, (sum, day) => sum + day.tasks.length), savedAt: DateTime.now());
  int _bestStreak() {
    final today = _progressDate(DateTime.now());
    var best = 0;
    for (final habit in widget.habits) {
      var date = today;
      if (!(widget.habitChecks[_monthKey(date)]?.contains(habit.id) ?? false)) date = date.subtract(const Duration(days: 1));
      var count = 0;
      for (var i = 0; i <= widget.days.length; i++) {
        final record = widget.days[_monthKey(date)];
        if (record == null) break;
        if ((widget.habitChecks[_monthKey(date)]?.contains(habit.id) ?? false)) { count++; }
        else if (record.dayType.isEmpty) { break; }
        date = date.subtract(const Duration(days: 1));
      }
      if (count > best) best = count;
    }
    return best;
  }
  Widget _box(Widget child) => Container(margin: const EdgeInsets.only(bottom: 15),
    padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: _surface,
      borderRadius: BorderRadius.circular(19), border: Border.all(color: _border)), child: child);
  Widget _question(String title, String hint, String sticker, TextEditingController controller) =>
    _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [_Sticker(sticker, size: 25),
        const SizedBox(width: 8), Expanded(child: Text(title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.8)))]),
      const SizedBox(height: 12), TextField(controller: controller, minLines: 3, maxLines: 6,
        maxLength: 500,
        decoration: InputDecoration(hintText: hint, counterText: ''),
        style: const TextStyle(fontSize: 13, height: 1.8)),
    ]));
  Widget _miniMetric(String text, String label, String sticker, double width) => SizedBox(width: width,
    child: Column(children: [_Sticker(sticker, size: 23), const SizedBox(height: 5),
      Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4), Text(label, textAlign: TextAlign.center,
        style: TextStyle(color: _muted, fontSize: 10, height: 1.6))]));
  Widget _dailyDetails() {
    final today = _progressDate(DateTime.now());
    return _box(ExpansionTile(tilePadding: EdgeInsets.zero, childrenPadding: EdgeInsets.zero,
      title: const Text('جزئیات روزهای این هفته', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text('اختیاری؛ کارها، حال و خواب', style: TextStyle(color: _muted, fontSize: 10)),
      children: [for (var i = 0; i < 7; i++) Builder(builder: (_) {
        final date = _week.add(Duration(days: i));
        final day = widget.days[_monthKey(date)];
        final future = date.isAfter(today);
        final percent = day == null || day.tasks.isEmpty || future ? null : day.done / day.tasks.length * 100;
        final sleep = future || day == null ? null : _progressSleep(day.sleep);
        return Padding(padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: Text(_weeklyDayNames[i], style: const TextStyle(fontSize: 12))),
              if (!future && day?.mood != null) _Sticker('h${day!.mood}', size: 23),
            ]), const SizedBox(height: 4),
            Text(_goalDateLabel(date), style: TextStyle(color: _muted, fontSize: 10)),
            const SizedBox(height: 7),
            if (future) Text('این روز هنوز نرسیده است.', style: TextStyle(fontSize: 11, color: _muted))
            else if (day == null) Text('سابقه ای برای این روز ثبت نشده است.', style: TextStyle(fontSize: 11, color: _muted))
            else Wrap(spacing: 12, runSpacing: 5, children: [
              Text(percent == null ? 'کار: بدون داده' : 'کار: ${_progressNumber(percent, digits: 0)}٪',
                style: const TextStyle(fontSize: 11)),
              Text(day.mood == null ? 'حال: ثبت نشده' : 'حال: ${_moodLabels[day.mood! - 1]}', style: const TextStyle(fontSize: 11)),
              Text(sleep == null ? 'خواب: ثبت نشده' : 'خواب: ${_progressNumber(sleep)} ساعت', style: const TextStyle(fontSize: 11)),
            ]),
            const SizedBox(height: 8), Divider(height: 1, color: _hairline),
          ]));
      })]));
  }
  Widget _promiseBox() => _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [_Sticker('target', size: 25), const SizedBox(width: 8),
      const Expanded(child: Text('قرارداد با خودم', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)))]),
    const SizedBox(height: 6), Text('یک قول کوچک برای این هفته؛ اختیاری و بدون سرزنش.',
      style: TextStyle(color: _muted, fontSize: 11, height: 1.8)), const SizedBox(height: 10),
    TextField(controller: _promise, minLines: 1, maxLines: 3, maxLength: 200,
      decoration: const InputDecoration(hintText: 'قول این هفته من...', counterText: ''),
      style: const TextStyle(fontSize: 13, height: 1.8)),
    if (_promise.text.trim().isNotEmpty) ...[
      const SizedBox(height: 12), Text('چقدر به قولت پایبند بودی؟', style: TextStyle(color: _muted, fontSize: 11)),
      const SizedBox(height: 9),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final item in const {
        'kamel': 'کامل', 'nesbi': 'تا حدی', 'nashod': 'این هفته نشد',
      }.entries) ChoiceChip(label: Text(item.value, style: const TextStyle(fontSize: 10)),
        selected: _outcome == item.key,
        onSelected: (_) { _outcome = item.key; _markDirty(); })]),
      if (_outcome.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 9),
        child: Text(_outcome == 'kamel' ? 'به قولت وفا کردی؛ همین قدم را ببین.' : _outcome == 'nesbi' ?
          'بخشی از راه را رفتی؛ برای هفته بعد قدم را کوچک تر کن.' : 'این هفته نشد؛ فرصت یک شروع کوچک هنوز هست.',
          style: TextStyle(color: _accentText, fontSize: 11, height: 1.8))),
    ],
  ]));
  Future<void> _openSaved(_WeekReview record, {bool draft = false}) => showDialog<void>(context: context,
    builder: (dialogContext) => AlertDialog(title: _dialogTitle(dialogContext, draft ? 'پیش نویس مرور' : 'مرور ثبت شده'),
      content: SizedBox(width: 380, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('${_goalDateLabel(record.week)} تا ${_goalDateLabel(record.week.add(const Duration(days: 6)))}',
          style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
        const SizedBox(height: 12),
        for (final item in <String, String>{'چی خوب پیش رفت؟': record.good,
          'چی بد پیش رفت؟': record.difficult, 'تغییر هفته بعد': record.next,
          if (widget.showPromise && record.promise.isNotEmpty) 'قول هفته': record.promise,
          if (widget.showPromise && record.outcome.isNotEmpty) 'پایبندی به قول':
            const {'kamel': 'کامل', 'nesbi': 'تا حدی', 'nashod': 'این هفته نشد'}[record.outcome] ?? '',
        }.entries) ...[
          Text(item.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5), SelectableText(item.value.isEmpty ? 'پاسخی ثبت نشده است.' : item.value,
            style: TextStyle(fontSize: 12, height: 1.9, color: _muted)), const SizedBox(height: 14),
        ],
        Text('آمار هنگام ثبت: ${record.taskMean == null ? 'بدون داده کار' : '${_progressNumber(record.taskMean, digits: 0)}٪ میانگین کارها'}؛ ${_fa(record.done)} از ${_fa(record.total)} کار انجام شده.',
          style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),
        Text('حال: ${_progressNumber(record.moodMean)} از ۱۰؛ خواب: ${_progressNumber(record.sleepMean)} ساعت',
          style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),
        const SizedBox(height: 7), Text('زمان ثبت: ${_goalDateLabel(record.savedAt)}، ${_weeklyTime(record.savedAt.hour * 60 + record.savedAt.minute)}',
          style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),
      ]))), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))]));
  @override
  Widget build(BuildContext context) => storedBody(_buildReview55);

  Widget _buildReview55() {
    Theme.of(context);
    final average = _taskMean;
    final saved = _saved[_monthKey(_week)];
    final history = _saved.values.toList()..sort((a, b) => b.week.compareTo(a.week));
    final olderDrafts = _drafts.values.where((record) => record.week != _week).toList()
      ..sort((a, b) => b.week.compareTo(a.week));
    return SingleChildScrollView(controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 22),
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 728),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [_Sticker('extra_memo', size: 29), const SizedBox(width: 8),
            const Expanded(child: Text('مرور هفته', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
            TextButton(onPressed: widget.onBack,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 5), minimumSize: const Size(0, 36)),
              child: const Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
                Icon(Icons.arrow_back_rounded, size: 16, textDirection: TextDirection.ltr), SizedBox(width: 5),
                Text('بازگشت', textDirection: TextDirection.rtl, style: TextStyle(fontSize: 11)),
              ])),
          ]),
          const SizedBox(height: 7), Text('مکث کن، ببین چه گذشت، یک قدم برای بعد بردار.',
            style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
          Text('${_goalDateLabel(_week)} تا ${_goalDateLabel(_week.add(const Duration(days: 6)))}',
            style: TextStyle(color: _accentText, fontSize: 11, height: 1.8)), const SizedBox(height: 13),
          _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [_Sticker(average == null ? 'month_seed' : average >= 100 ? 'month_bloom' : 'month_sprout', size: 36),
              const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(average == null ? '—' : '${_progressNumber(average, digits: 0)}٪',
                  style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700)),
                Text('میانگین کارهای هفته تا امروز', style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
              ]))]), const SizedBox(height: 13),
            ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(
              minHeight: 5, value: (average ?? 0) / 100, color: _purple, backgroundColor: _input)),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (_, constraints) {
              final columns = constraints.maxWidth < 220 ? 2 : 3;
              final width = ((constraints.maxWidth - (columns - 1) * 9) / columns).floorToDouble();
              return Wrap(alignment: WrapAlignment.center, spacing: 9, runSpacing: 12, children: [
                _miniMetric(_progressNumber(_moodMean), 'میانگین حال از ۱۰', 'happy', width),
                _miniMetric(_sleepMean == null ? '—' : '${_progressNumber(_sleepMean)} ساعت', 'میانگین خواب', 'sleepGood', width),
                _miniMetric(_fa(_bestStreak()), 'زنجیره موجود', 'fire', width),
              ]);
            }), const SizedBox(height: 10),
            Text('داده های همین حساب؛ جای خالی صفر حساب نمی شود.',
              style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),
          ])),
          _dailyDetails(),
          _question('چی خوب پیش رفت؟', 'یک اتفاق یا قدم کوچک که از آن راضی بودی...', 'month_bloom', _good),
          _question('چی بد پیش رفت؟', 'بدون سرزنش خودت؛ فقط چیزی که سخت گذشت...', 'extra_memo', _difficult),
          _question('هفته بعد چه چیزی را عوض می کنم؟', 'فقط یک تغییر کوچک و شدنی...', 'month_sprout', _next),
          if (widget.showPromise) _promiseBox(),
          FilledButton.icon(onPressed: _saving55 ? null : _save, icon: const Icon(Icons.check_rounded, size: 20),
            style: FilledButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48)), label: const Text('ثبت مرور هفته')),
          const SizedBox(height: 8),
          Text(_dirty ? 'پیش نویس خودکار نگه داشته می شود؛ برای ثبت نسخه نهایی دکمه بالا را بزن.' : saved == null ? 'با دکمه بالا، نسخه نهایی مرور هفته را ثبت کن.' :
            'این مرور ثبت شده است؛ ثبت دوباره، نسخه نهایی همین هفته را به روز می کند.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, height: 1.8, color: _dirty ? _accentText : _muted)),
          const SizedBox(height: 6), Text('پیش نویس ها و مرورهای ثبت شده در اطلاعات محلی همین حساب نگه داشته می شوند.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, height: 1.8, color: _muted)),
          const SizedBox(height: 18),
          _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('سابقه مرور هفته', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 9),
            if (history.isEmpty && olderDrafts.isEmpty) Text('هنوز مروری ثبت نشده است. سابقه ساختگی نمایش داده نمی شود.',
              style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
            for (final record in history) ListTile(contentPadding: EdgeInsets.zero,
              title: Text(_sameMonthDate(record.week, _week) ? 'این هفته' : _goalDateLabel(record.week),
                style: const TextStyle(fontSize: 12)),
              subtitle: Text(record.taskMean == null ? 'بدون داده کار هنگام ثبت' : '${_progressNumber(record.taskMean, digits: 0)}٪ هنگام ثبت',
                style: TextStyle(color: _muted, fontSize: 10)),
              trailing: Icon(Icons.chevron_left, size: 19, color: _muted), onTap: () => _openSaved(record)),
            for (final record in olderDrafts) ListTile(contentPadding: EdgeInsets.zero,
              title: Text('پیش نویس ${_goalDateLabel(record.week)}', style: const TextStyle(fontSize: 12)),
              subtitle: Text('هنوز نهایی نشده؛ متن ها قابل مشاهده و کپی هستند.',
                style: TextStyle(color: _muted, fontSize: 10)),
              trailing: Icon(Icons.chevron_left, size: 19, color: _muted),
              onTap: () => _openSaved(record, draft: true)),
          ])),
        ]),
      )));
  }
}