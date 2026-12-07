part of 'planner_ui.dart';

// Read-only projection: Today.state remains the single owner of daily history.

// Do not call _exportToday50() here: opening Month/Progress must not save data.

extension _TodayMonth52 on _TodayPreviewState {

  Map<String, _MonthDay> _monthSnapshot() {

    if (_loading || _loadFailure != null) return <String, _MonthDay>{};

    final source = <String, _Day50>{..._days50};

    final current = _captureDay50();

    source[_uiDateText(_dayDate50)] = current;

    final result = <String, _MonthDay>{};

    for (final day in source.values) {

      final checks = Map<String, String>.from(day.habits);

      // Match Today's weekly editor; preserve records of deleted habits.

      final dayIndex = (day.date.weekday + 1) % 7;

      final sameWeek = _habitWeek50(day.date) == _habitWeek50(_dayDate50);

      if (sameWeek && day.date.isBefore(_dayDate50)) {

        for (final habit in _habits) {

          final week = habit.weeks[_habitWeek50(_dayDate50)];

          if (week != null && week[dayIndex]) { checks[habit.id] = habit.name; }

          else { checks.remove(habit.id); }

        }

      }

      result[_monthKey(day.date)] = _monthDay52(day, checks.values.toList());

    }

    // Checked weekdays can exist before the first daily record is created.

    final todayIndex = (_dayDate50.weekday + 1) % 7;

    for (var index = 0; index < todayIndex; index++) {

      final date = DateTime(_dayDate50.year, _dayDate50.month,

          _dayDate50.day - todayIndex + index);

      if (result.containsKey(_monthKey(date))) continue;

      final names = <String>[];

      for (final habit in _habits) {

        final week = habit.weeks[_habitWeek50(_dayDate50)];

        if (week != null && week[index]) names.add(habit.name);

      }

      if (names.isNotEmpty) result[_monthKey(date)] = _MonthDay(date, habits: names);

    }

    // Tomorrow belongs to the day after the active record, not after wall-clock

    // "now" (rollover can wait until an open dialog is closed).

    if (current.tomorrow.isNotEmpty) {

      final date = DateTime(_dayDate50.year, _dayDate50.month, _dayDate50.day + 1);

      final existing = source[_uiDateText(date)];

      final tasks = <_Task>[

        for (final task in existing?.tasks ?? <_Task>[]) _taskRead50(_taskJson50(task)),

      ];

      final ids = <int>{...tasks.map((task) => task.id),

        for (final task in existing?.tomorrow ?? <_Task>[]) task.id};

      for (final task in current.tomorrow) {

        if (ids.add(task.id)) tasks.add(_taskRead50(_taskJson50(task)));

      }

      var important = 0;

      for (final task in tasks) {

        if (task.important && ++important > 3) task.important = false;

      }

      final old = result[_monthKey(date)] ?? _MonthDay(date);

      result[_monthKey(date)] = _MonthDay(date, tasks: _monthOrder52(tasks),

        habits: old.habits, mood: old.mood, closed: old.closed, dayType: old.dayType,

        sleep: old.sleep, water: old.water, identityNote: old.identityNote,

        mindNote: old.mindNote, savedMinutes: old.savedMinutes);

    }

    return Map<String, _MonthDay>.unmodifiable(result);

  }

}

List<_Task> _monthOrder52(Iterable<_Task> tasks) => [

  for (final task in tasks.where((task) => task.important)) _taskRead50(_taskJson50(task)),

  for (final task in tasks.where((task) => !task.important)) _taskRead50(_taskJson50(task)),

];

_MonthDay _monthDay52(_Day50 day, List<String> habits) => _MonthDay(day.date,

  tasks: _monthOrder52(day.tasks), habits: List<String>.unmodifiable(habits),

  mood: day.mood, closed: day.closed, dayType: day.dayType,

  sleep: day.inputs['مدت خواب شب']?.trim() ?? '', water: day.water,

  identityNote: day.inputs['dailyIdentity']?.trim() ?? '',

  mindNote: day.inputs['dailyMind']?.trim() ?? '', savedMinutes: day.savedMinutes);

class _MonthDay {

  final DateTime date;

  final List<_Task> tasks;

  final List<String> habits;

  final int? mood;

  final bool closed;

  final String dayType;

  final String sleep;

  final int water;

  final String identityNote;

  final String mindNote;

  final int savedMinutes;

  const _MonthDay(this.date, {this.tasks = const [], this.habits = const [], this.mood,

    this.closed = false, this.dayType = '', this.sleep = '', this.water = 0,

    this.identityNote = '', this.mindNote = '', this.savedMinutes = 0});

  int get total => tasks.length;

  int get done => tasks.where((task) => task.done).length;

  bool get complete => tasks.isNotEmpty && done == tasks.length;

}

class _MonthTaskMark {

  final String sticker;

  final String label;

  final Color color;

  const _MonthTaskMark(this.sticker, this.label, this.color);

}

const _monthCompleteMark = _MonthTaskMark('month_bloom', 'گل شکفته', Color(0xFF6DD5A4));

const _monthPartialMark = _MonthTaskMark('month_sprout', 'جوانه', Color(0xFF9AD884));

const _monthPendingMark = _MonthTaskMark('month_seed', 'دانه', Color(0xFFD8BB8E));

_MonthTaskMark? _monthTaskMark(_MonthDay day) {

  if (day.tasks.isEmpty) return null;

  final now = DateTime.now();

  final today = DateTime.utc(now.year, now.month, now.day);

  final date = DateTime.utc(day.date.year, day.date.month, day.date.day);

  if (date.isAfter(today)) return null;

  if (day.complete) return _monthCompleteMark;

  if (day.done > 0) return _monthPartialMark;

  return _monthPendingMark;

}

class _MonthPage extends StatefulWidget {

  final Map<String, _MonthDay> days;

  final List<_Category> categories;

  final VoidCallback onToday;

  const _MonthPage({super.key, required this.days, required this.categories, required this.onToday});

  @override

  State<_MonthPage> createState() => _MonthPageState();

}

class _MonthPageState extends State<_MonthPage> {

  final _scroll = ScrollController();

  late int _year;

  late int _month;

  @override

  void initState() {

    super.initState();

    final j = _goalJalali(DateTime.now());

    _year = j.$1; _month = j.$2;

  }

  @override

  void dispose() { _scroll.dispose(); super.dispose(); }

  void _shift(int delta) {

    var year = _year;

    var month = _month + delta;

    if (month == 0) { month = 12; year--; }

    if (month == 13) { month = 1; year++; }

    if (year < 1 || year > 9000) return;

    setState(() { _year = year; _month = month; });

  }

  void _thisMonth() {

    final j = _goalJalali(DateTime.now());

    setState(() { _year = j.$1; _month = j.$2; });

  }

  Future<int?> _choose(String title, Map<int, String> values, int selected) =>

    showDialog<int>(context: context, builder: (dialogContext) => SimpleDialog(

      title: _dialogTitle(dialogContext, title),

      children: [for (final e in values.entries) SimpleDialogOption(

        onPressed: () => Navigator.pop(dialogContext, e.key),

        child: Row(children: [Expanded(child: Text(e.value)),

          if (selected == e.key) Icon(Icons.check, color: _purple, size: 20)]))]));

  Color _taskColor(_Task task) {

    final matches = widget.categories.where((category) => category.name == task.category);

    return matches.isEmpty ? _purple : matches.first.color;

  }

  String _taskImage(_Task task) {

    final matches = widget.categories.where((category) => category.name == task.category);

    return _taskSticker(task.title, matches.isEmpty ? null : matches.first.sticker);

  }

  Widget _box(Widget child) => Container(

    padding: EdgeInsets.all(12), margin: EdgeInsets.only(bottom: 16),

    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),

      border: Border.all(color: _border)), child: child);

  Widget _stat(String value, String label, Color color, double width) => SizedBox(

    width: width, child: Container(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 12),

      decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(14),

        border: Border.all(color: _border)),

      child: Column(children: [Text(value, textAlign: TextAlign.center,

        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _readableAccent(color))),

        SizedBox(height: 5), Text(label, textAlign: TextAlign.center,

          style: TextStyle(fontSize: 11, color: _muted, height: 1.6))])));

  Future<void> _jumpMonth() async {

    var year = _year;

    var month = _month;

    final currentYear = _goalJalali(DateTime.now()).$1;

    final years = <int>{currentYear - 2, currentYear - 1, currentYear,

      currentYear + 1, currentYear + 2, year}.toList()..sort();

    final applied = await showDialog<bool>(context: context,

      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) =>

        AlertDialog(title: _dialogTitle(dialogContext, 'انتخاب ماه و سال'),

          content: SizedBox(width: 310, child: Column(mainAxisSize: MainAxisSize.min,

            children: [

              _popupField('ماه', _goalMonthNames[month - 1], () async {

                final value = await _choose('ماه', {

                  for (var m = 1; m <= 12; m++) m: _goalMonthNames[m - 1],

                }, month);

                if (dialogContext.mounted && value != null) refresh(() => month = value);

              }),

              SizedBox(height: 16),

              _popupField('سال', _fa(year), () async {

                final value = await _choose('سال', {for (final y in years) y: _fa(y)}, year);

                if (dialogContext.mounted && value != null) refresh(() => year = value);

              }),

            ])),

          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text('انصراف')),

            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text('نمایش ماه'))],

        )));

    if (mounted && applied == true) setState(() { _year = year; _month = month; });

  }

  Widget _cell(DateTime date, double height, bool wide) {

    final data = widget.days[_monthKey(date)] ?? _MonthDay(date);

    final today = _sameMonthDate(date, DateTime.now());

    final friday = date.weekday == DateTime.friday;

    final j = _goalJalali(date);

    final mark = _monthTaskMark(data);

    final color = mark?.color ?? _purple;

    final weekday = (date.weekday + 1) % 7;

    return Semantics(button: true,

      label: '${_persianDate(date)}، ${mark?.label ?? 'بدون نشان وضعیت'}، ${_fa(data.tasks.length)} کار، ${_fa(data.habits.length)} عادت انجام شده',

      child: Material(

        color: today ? _purple.withAlpha(32) : mark != null ? color.withAlpha(14) :

          friday ? const Color(0xFFFF8E9D).withAlpha(7) : _input.withAlpha(_darkMode.value ? 160 : 255),

        borderRadius: BorderRadius.circular(9),

        child: InkWell(borderRadius: BorderRadius.circular(9), onTap: () => _openDay(date),

          child: Container(height: height,

            decoration: BoxDecoration(borderRadius: BorderRadius.circular(9),

              border: Border.all(color: today ? _purple : mark != null ? color.withAlpha(80) : Colors.transparent,

                width: today ? 1.5 : 1)),

            child: Stack(children: [

              Positioned(top: wide ? 5 : 4, left: 2, right: 2,

                child: SizedBox(height: wide ? 19 : 16,

                  child: FittedBox(fit: BoxFit.scaleDown,

                    child: Text(_fa(j.$3), style: TextStyle(fontSize: wide ? 15 : 13,

                      fontWeight: today ? FontWeight.w800 : FontWeight.w500,

                      color: today ? _accentText : friday ?

                        _readableAccent(const Color(0xFFFF8E9D)) : _text))))),

              if (mark != null) Positioned(bottom: 7, left: 1, right: 1, height: wide ? 16 : 12,

                child: LayoutBuilder(builder: (_, constraints) {

                  final both = !wide && data.mood != null;

                  final size = both ? ((constraints.maxWidth - 2) / 2).clamp(6.0, 12.0).toDouble() :

                    (wide ? 16.0 : 12.0);

                  return Row(mainAxisAlignment: MainAxisAlignment.center, children: [

                    _Sticker(mark.sticker, size: size),

                    if (both) ...[SizedBox(width: 2), _Sticker('h${data.mood}', size: size)],

                  ]);

                })),

              if (data.mood != null && (wide || mark == null)) Positioned(bottom: wide ? null : 7,

                top: wide ? 5 : null, right: wide ? 5 : null,

                left: wide ? null : 0,

                width: wide ? 18 : null, height: wide ? 18 : 10,

                child: wide ? _Sticker('h${data.mood}', size: 18) :

                  Center(child: _Sticker('h${data.mood}', size: 12))),

              if (mark == null && data.mood == null && (data.closed || data.dayType.isNotEmpty))

                Positioned(bottom: 7, left: 0, right: 0,

                  child: Icon(data.dayType == 'rest' ? Icons.beach_access_outlined :

                    data.dayType == 'bad' ? Icons.favorite_border : Icons.lock_outline,

                    size: 11, color: _muted)),

              if (wide && data.tasks.isNotEmpty) Positioned(top: 29, left: 5, right: 5,

                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

                  for (final task in data.tasks.take(3)) Text(task.title, maxLines: 1,

                    overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9, height: 1.5,

                      color: task.done ? _muted : task.important ? _accentText : _text,

                      decoration: task.done ? TextDecoration.lineThrough : TextDecoration.none)),

                  if (data.tasks.length > 3) Text('+${_fa(data.tasks.length - 3)} مورد',

                    style: TextStyle(fontSize: 8, height: 1.4, color: _muted)),

                ])),

              if (data.tasks.isNotEmpty) Positioned(left: 4, right: 4, bottom: 3,

                child: ClipRRect(borderRadius: BorderRadius.circular(3),

                  child: LinearProgressIndicator(minHeight: 2.5,

                    value: data.done / data.tasks.length, color: color,

                    backgroundColor: _border.withAlpha(100)))),

              if (data.habits.isNotEmpty) Positioned(right: 3, bottom: 8,

                child: Container(width: 3.5, height: 3.5,

                  decoration: BoxDecoration(color: _weekdayColors[weekday], shape: BoxShape.circle))),

            ])),

        )));

  }

  Future<void> _openDay(DateTime date) async {

    final data = widget.days[_monthKey(date)] ?? _MonthDay(date);

    final today = _sameMonthDate(date, DateTime.now());

    final mark = _monthTaskMark(data);

    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(

      title: _dialogTitle(dialogContext, _goalDateLabel(date)),

      content: SizedBox(width: 390, child: SingleChildScrollView(

        child: Column(mainAxisSize: MainAxisSize.min,

          crossAxisAlignment: CrossAxisAlignment.stretch, children: [

          Text(_persianDate(date), style: TextStyle(color: _muted, fontSize: 12, height: 1.7)),

          if (mark != null) Padding(padding: EdgeInsets.only(top: 12),

            child: Row(children: [_Sticker(mark.sticker, size: 26), SizedBox(width: 8),

              Expanded(child: Text('${mark.label}؛ ${_fa(data.done)} از ${_fa(data.tasks.length)} کار',

                style: TextStyle(color: _readableAccent(mark.color), fontSize: 12, height: 1.8)))])),

          if (data.mood != null) Padding(padding: EdgeInsets.only(top: 12), child: Row(children: [

            _Sticker('h${data.mood}', size: 30), SizedBox(width: 8),

            Expanded(child: Text(_moodLabels[data.mood! - 1], style: TextStyle(fontSize: 12))),

          ])),

          if (data.dayType.isNotEmpty) Padding(padding: EdgeInsets.only(top: 10),

            child: Text(data.dayType == 'rest' ? 'روز استراحت' : 'امروز روز من نبود',

              style: TextStyle(color: _accentText, fontSize: 12))),

          if (data.closed) Padding(padding: EdgeInsets.only(top: 10),

            child: Text('ویرایش این روز بسته شده است.', style: TextStyle(color: _muted, fontSize: 12))),

          SizedBox(height: 15),

          Text('کارها', style: TextStyle(fontWeight: FontWeight.w600)),

          SizedBox(height: 6),

          if (data.tasks.isEmpty) Text('کاری برای این روز ثبت نشده است.',

            style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),

          for (final task in data.tasks) Padding(padding: EdgeInsets.symmetric(vertical: 7),

            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [

              Icon(task.done ? Icons.check_circle : Icons.circle_outlined,

                color: _taskColor(task), size: 19), SizedBox(width: 7),

              _Sticker(_taskImage(task), size: 22), SizedBox(width: 7),

              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

                Text(task.title, style: TextStyle(fontSize: 12, height: 1.8,

                  color: task.done ? _muted : _text,

                  decoration: task.done ? TextDecoration.lineThrough : TextDecoration.none)),

                if (task.important) Text('کار مهم', style: TextStyle(color: _accentText, fontSize: 10)),

                if (task.details.isNotEmpty) Text(task.details,

                  style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),

              ])),

            ])),

          if (data.habits.isNotEmpty) ...[

            const Divider(height: 24), Text('عادت های انجام شده', style: TextStyle(fontWeight: FontWeight.w600)),

            for (final habit in data.habits) Padding(padding: EdgeInsets.only(top: 7),

              child: Row(children: [Icon(Icons.check, size: 17,

                color: _weekdayColors[(date.weekday + 1) % 7]), SizedBox(width: 6),

                Expanded(child: Text(habit, style: TextStyle(fontSize: 12, height: 1.7)))])),

          ],

          if (data.sleep.isNotEmpty || data.water > 0) ...[

            const Divider(height: 24),

            if (data.sleep.isNotEmpty) Text('خواب شب: ${data.sleep} ساعت', style: TextStyle(fontSize: 12, height: 1.8)),

            if (data.water > 0) Text('آب: ${_fa(data.water)} لیوان', style: TextStyle(fontSize: 12, height: 1.8)),

          ],

          if (data.identityNote.isNotEmpty || data.mindNote.isNotEmpty) ...[

            const Divider(height: 24), Text('یادداشت روز', style: TextStyle(fontWeight: FontWeight.w600)),

            if (data.identityNote.isNotEmpty) Text(data.identityNote, style: TextStyle(fontSize: 12, height: 1.8)),

            if (data.mindNote.isNotEmpty) Padding(padding: EdgeInsets.only(top: 8),

              child: Text(data.mindNote, style: TextStyle(fontSize: 12, height: 1.8))),

          ],

          SizedBox(height: 14),

          Text('اطلاعات از سابقه محلی همین حساب خوانده می شود.',

            style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),

        ]))),

      actions: [if (today) FilledButton(onPressed: () {

        Navigator.pop(dialogContext); widget.onToday();

      }, child: Text('رفتن به امروز')),

        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('بستن'))],

    ));

  }

  @override

  Widget build(BuildContext context) {

    Theme.of(context);

    final records = widget.days.values.where((day) {

      final j = _goalJalali(day.date); return j.$1 == _year && j.$2 == _month;

    }).toList();

    final active = records.where((day) => day.tasks.isNotEmpty).length;

    final complete = records.where((day) => day.complete).length;

    final allTasks = records.fold<int>(0, (sum, day) => sum + day.tasks.length);

    final doneTasks = records.fold<int>(0, (sum, day) => sum + day.done);

    final moods = records.where((day) => day.mood != null).map((day) => day.mood!).toList();

    final meanMood = moods.isEmpty ? '—' :

      _fa((moods.fold<int>(0, (sum, mood) => sum + mood) / moods.length).toStringAsFixed(1)).replaceAll('.', '٫');

    final start = _goalGregorian(_year, _month, 1);

    final offset = (start.weekday + 1) % 7;

    final length = _goalMonthLength(_year, _month);

    final rows = (offset + length + 6) ~/ 7;

    return SingleChildScrollView(controller: _scroll,

      padding: EdgeInsets.fromLTRB(12, 18, 12, 20),

      child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 728),

        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

          Row(children: [_Sticker('month_bloom', size: 28), SizedBox(width: 8),

            Expanded(child: Text('باغ روزهای تو', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)))]),

          SizedBox(height: 7),

          Text('هر قدم کوچک، یک جوانه تازه.', style: TextStyle(color: _muted, fontSize: 12)),

          SizedBox(height: 16),

          _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

            Row(children: [

              IconButton(tooltip: 'ماه قبل', onPressed: () => _shift(-1),

                padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 28, minHeight: 40),

                icon: const Icon(Icons.chevron_right, size: 22)),

              Expanded(child: InkWell(onTap: _jumpMonth, borderRadius: BorderRadius.circular(10),

                child: Padding(padding: const EdgeInsets.symmetric(vertical: 6),

                  child: Column(children: [

                    Text(_goalMonthNames[_month - 1], textAlign: TextAlign.center,

                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _text)),

                    SizedBox(height: 2),

                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [

                      Text(_fa(_year), style: TextStyle(fontSize: 12, color: _muted)),

                      SizedBox(width: 3), Icon(Icons.expand_more, size: 15, color: _muted),

                    ]),

                  ])))),

              IconButton(tooltip: 'ماه بعد', onPressed: () => _shift(1),

                padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 28, minHeight: 40),

                icon: const Icon(Icons.chevron_left, size: 22)),

            ]),

            SizedBox(height: 12),

            Container(padding: EdgeInsets.symmetric(horizontal: 3, vertical: 9),

              decoration: BoxDecoration(color: _input, borderRadius: BorderRadius.circular(12)),

              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [

                for (final mark in const [_monthCompleteMark, _monthPartialMark, _monthPendingMark])

                  Expanded(child: Column(children: [

                    _Sticker(mark.sticker, size: 24), SizedBox(height: 4),

                    SizedBox(height: 28, child: Center(child: Text(mark.label,

                      textAlign: TextAlign.center, maxLines: 2,

                      style: TextStyle(fontSize: 9, height: 1.4, color: _readableAccent(mark.color))))),

                  ])),

              ])),

            SizedBox(height: 14),

            LayoutBuilder(builder: (_, constraints) {

              final cellWidth = (constraints.maxWidth - 24) / 7;

              final wide = cellWidth >= 72;

              final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, double.infinity).toDouble();

              final height = (wide ? 108.0 : (cellWidth * 1.35).clamp(40.0, 68.0).toDouble()) * scale;

              const short = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

              const full = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];

              return Column(children: [

                Row(children: List.generate(7, (i) => Expanded(child: Padding(

                  padding: const EdgeInsets.only(bottom: 9),

                  child: Text(wide ? full[i] : short[i], textAlign: TextAlign.center,

                    style: TextStyle(fontSize: wide ? 10 : 11,

                      color: i == 6 ? _readableAccent(const Color(0xFFFF8E9D)) : _muted)))))),

                for (var row = 0; row < rows; row++) Padding(

                  padding: const EdgeInsets.only(bottom: 4),

                  child: Row(children: List.generate(7, (column) {

                    final day = row * 7 + column - offset + 1;

                    return Expanded(child: Padding(padding: EdgeInsetsDirectional.only(end: column == 6 ? 0 : 4),

                      child: day < 1 || day > length ? SizedBox(height: height) :

                        _cell(_goalGregorian(_year, _month, day), height, wide)));

                  }))),

              ]);

            }),

            SizedBox(height: 10),

            Row(children: [Expanded(child: Text('جزئیات با لمس روز',

              style: TextStyle(color: _muted, fontSize: 10))),

              TextButton(onPressed: _thisMonth,

                style: TextButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 7)),

                child: Text('این ماه', style: TextStyle(fontSize: 11))),

            ]),

          ])),

          Text('خلاصه این ماه', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),

          SizedBox(height: 10),

          LayoutBuilder(builder: (_, constraints) {

            final columns = constraints.maxWidth >= 480 ? 4 : 2;

            final width = ((constraints.maxWidth - (columns - 1) * 8) / columns).floorToDouble();

            return Wrap(spacing: 8, runSpacing: 8, children: [

              _stat(_fa(active), 'روز فعال', const Color(0xFF75B5FF), width),

              _stat(_fa(complete), 'روز کامل', const Color(0xFF61D9B0), width),

              _stat('${_fa(doneTasks)} از ${_fa(allTasks)}', 'کار انجام شده', const Color(0xFFB19AFF), width),

              _stat(meanMood, 'میانگین حال از ۱۰', const Color(0xFFFFBD75), width),

            ]);

          }),

          SizedBox(height: 13),

          Text('گل: همه کارها انجام شده  •  جوانه: بخشی از کارها\nدانه: هنوز کاری تیک نخورده\nروز بدون کار و روز آینده بی نشان است؛ نقطه رنگی نشانه عادت است.',

            textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),

          SizedBox(height: 8),

          Text('این تقویم از اطلاعات ذخیره شده همین حساب و تغییرات فعلی ساخته می شود.',

            textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),

        ]),

      )),

    );

  }

}
