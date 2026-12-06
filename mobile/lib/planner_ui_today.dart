part of 'planner_ui.dart';

// angize.py lines 49-68: the five end-of-day sentences and jomle_payan().
// Python rotates them with _shomare_rooz = Jalali year*1000 + month*40 + day.
// _goalJalali and the same date rule already live in the master file, so this
// part adds no second calendar and no new text.
const _payanRoozHa61 = <String>[
  'خسته نباشی. امروز را تمام کردی.',
  'همه کارها انجام شد. حقته که استراحت کنی.',
  'روز کامل. فردا هم همین‌طور.',
  'کارت درست بود. حالا وقت استراحت است.',
  'امروز از خودت جلو زدی.',
];

String _payanRooz61(DateTime day) {
  final j = _goalJalali(day);
  final number = j.$1 * 1000 + j.$2 * 40 + j.$3;
  return _payanRoozHa61[number % _payanRoozHa61.length];
}

Map<String, Object?> _taskJson50(_Task task) => {
  'id': task.id, 'title': task.title, 'details': task.details,
  'category': task.category, 'important': task.important, 'done': task.done,
};

_Task _taskRead50(Object? value) {
  final data = _uiMap(value);
  return _Task(_uiInt(data['id'], min: 1), _uiString(data['title'], max: 2048),
    details: _uiString(data['details'], max: 8192, empty: true),
    category: data['category'] == null ? null : _uiString(data['category'], max: 2048),
    important: _uiBool(data['important']), done: _uiBool(data['done']));
}

class _Category {
  final String name;
  final Color color;
  final String sticker;
  _Category(this.name, this.color, {this.sticker = 'book'});
}

class _Task {
  final int id;
  String title;
  String details;
  String? category;
  bool important;
  bool done;
  _Task(this.id, this.title, {this.details = '', this.category,
    this.important = false, this.done = false});
}

class _Draft {
  final String title;
  final String details;
  final String? category;
  _Draft(this.title, this.details, this.category);
}

String _habitWeek50(DateTime date) => _uiDateText(
    DateTime(date.year, date.month, date.day - (date.weekday + 1) % 7));

class _Habit {
  final String id;
  final String name;
  final Map<String, List<bool>> weeks;
  String weekKey;
  _Habit(this.name, List<bool> initial, {String? id,
      Map<String, List<bool>>? weeks, String? weekKey})
      : id = id ?? plannerNewId(),
        weekKey = weekKey ?? _habitWeek50(DateTime.now()),
        weeks = weeks ?? {weekKey ?? _habitWeek50(DateTime.now()): initial};
  List<bool> get week => weeks.putIfAbsent(weekKey, () => List.filled(7, false));
}

class TodayPreview extends StatefulWidget {
  TodayPreview({super.key});
  @override
  State<TodayPreview> createState() => _TodayPreviewState();
}

class _TodayPreviewState extends State<TodayPreview>
    with _StoredPage<TodayPreview>, WidgetsBindingObserver {
  DateTime _dayDate50 = _uiDate(_uiDateText(DateTime.now()));
  String _timerDay50 = _uiDateText(DateTime.now());
  final Map<String, _Day50> _days50 = {};
  Timer? _dayClock50;
  bool _restoringDay50 = false;
  bool _finishingTimer50 = false;
  bool _finishingDay50 = false;

  @override
  void storageChanged() {
    if (!_restoringDay50) super.storageChanged();
  }

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(session: session, area: PlannerArea.today, onChange: storageRedraw),
    _UiBinding(session: session, area: PlannerArea.weekly, onChange: storageRedraw),
    _UiBinding(session: session, area: PlannerArea.settings, id: 'ui', onChange: storageRedraw),
  ];

  @override
  List<Map<String, Object?>> exportStoredValues() => [
    _exportToday50(), _exportWeekly54(), _exportSettings60(),
  ];

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    _restoreToday50(values[0]);
    _restoreWeekly54(values[1]);
    _restoreSettings60(values[2]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _rollDay50();
    });
  }

  _Day50 _captureDay50() => _Day50(_dayDate50,
    tasks: _tasks.map((task) => _taskRead50(_taskJson50(task))).toList(),
    tomorrow: _tomorrow.map((task) => _taskRead50(_taskJson50(task))).toList(),
    mood: _mood, water: _water, quality: _quality, closed: _closed,
    dayType: _dayType, savedMinutes: _savedMinutes,
    inputs: {for (final entry in _inputControllers.entries)
      entry.key: _uiString(entry.value.text, max: 8192, empty: true)},
    habits: {for (final habit in _habits)
      if (habit.week[_todayIndex]) habit.id: habit.name});

  void _applyDay50(_Day50 day) {
    _dayDate50 = day.date;
    _tasks..clear()..addAll(day.tasks.map((task) => _taskRead50(_taskJson50(task))));
    _tomorrow..clear()..addAll(day.tomorrow.map((task) => _taskRead50(_taskJson50(task))));
    _mood = day.mood; _water = day.water; _quality = day.quality;
    _closed = day.closed; _dayType = day.dayType; _savedMinutes = day.savedMinutes;
    for (final key in {..._inputControllers.keys, ...day.inputs.keys}) {
      _controller(key).text = day.inputs[key] ?? '';
    }
    for (final habit in _habits) { habit.weekKey = _habitWeek50(day.date); }
  }

  Map<String, Object?> _exportToday50() {
    _days50[_uiDateText(_dayDate50)] = _captureDay50();
    // Editing a past weekday updates only that habit; deleted habits retain history.
    for (var index = 0; index < _todayIndex; index++) {
      final date = DateTime(_dayDate50.year, _dayDate50.month,
        _dayDate50.day - _todayIndex + index);
      final key = _uiDateText(date);
      if (!_days50.containsKey(key) && !_habits.any((habit) => habit.week[index])) continue;
      final day = _days50.putIfAbsent(key, () => _Day50(date));
      for (final habit in _habits) {
        if (habit.week[index]) { day.habits[habit.id] = habit.name; }
        else { day.habits.remove(habit.id); }
      }
    }
    return {'schema': 1, 'day': _uiDateText(_dayDate50), 'nextId': _nextId,
      'days': {for (final entry in _days50.entries) entry.key: entry.value.toJson()},
      'categories': [for (final category in _categories) {
        'name': _uiString(category.name, max: 2048),
        'color': category.color.value, 'sticker': category.sticker}],
      'habits': [for (final habit in _habits) {
        'id': habit.id, 'name': _uiString(habit.name, max: 2048), 'weeks': habit.weeks}],
      'timer': {'day': _timerDay50, 'stopwatch': _stopwatch, 'minutes': _minutes,
        'elapsedBefore': _elapsedBefore, 'startedAtUtc': _startedAt?.toUtc().toIso8601String(),
        'running': _running, 'subject': _uiString(_timerSubject, max: 4096)}};
  }

  void _restoreToday50(Map<String, Object?>? data) {
    _ticker?.cancel(); _ticker = null;
    if (data == null) {
      _dayDate50 = _uiDate(_uiDateText(DateTime.now()));
      _timerDay50 = _uiDateText(_dayDate50);
      _days50.clear(); _habits.clear(); _nextId = 1;
      _running = false; _startedAt = null; _elapsedBefore = 0;
      _applyDay50(_Day50(_dayDate50));
      return;
    }
    _uiSchema(data);
    final dayDate = _uiDate(data['day']);
    final days = <String, _Day50>{};
    var maxTask = 0;
    for (final entry in _uiMap(data['days']).entries) {
      final day = _Day50.read(entry.value);
      if (_uiDateText(day.date) != entry.key) throw const FormatException('Daily key mismatch.');
      days[entry.key] = day;
      for (final task in [...day.tasks, ...day.tomorrow]) {
        if (task.id > maxTask) maxTask = task.id;
      }
    }
    final current = days[_uiDateText(dayDate)];
    final nextId = _uiInt(data['nextId'], min: 1);
    if (current == null || nextId <= maxTask) throw const FormatException('Invalid daily state.');
    final categories = <_Category>[];
    final names = <String>{};
    for (final item in _uiList(data['categories'])) {
      final value = _uiMap(item);
      final name = _uiString(value['name'], max: 2048);
      final sticker = _uiString(value['sticker'], max: 100, empty: true);
      if (!names.add(name) || sticker.isNotEmpty && !plannerMainStickerData.containsKey(sticker)) {
        throw const FormatException('Invalid stored category.');
      }
      categories.add(_Category(name, Color(_uiInt(value['color'], max: 0xffffffff)), sticker: sticker));
    }
    final habits = <_Habit>[];
    final habitIds = <String>{};
    for (final item in _uiList(data['habits'])) {
      final value = _uiMap(item);
      final id = _uiString(value['id'], max: 160);
      if (!habitIds.add(id)) throw const FormatException('Duplicate habit.');
      final weeks = <String, List<bool>>{};
      for (final entry in _uiMap(value['weeks']).entries) {
        final date = _uiDate(entry.key);
        final checks = _uiList(entry.value).map(_uiBool).toList();
        if (_habitWeek50(date) != entry.key || checks.length != 7) {
          throw const FormatException('Invalid habit week.');
        }
        weeks[entry.key] = checks;
      }
      habits.add(_Habit(_uiString(value['name'], max: 2048), List.filled(7, false),
        id: id, weeks: weeks, weekKey: _habitWeek50(dayDate)));
    }
    final timer = _uiMap(data['timer']);
    final timerDay = _uiDateText(_uiDate(timer['day']));
    final running = _uiBool(timer['running']);
    DateTime? started;
    if (timer['startedAtUtc'] != null) {
      final text = _uiString(timer['startedAtUtc'], max: 40);
      started = DateTime.tryParse(text);
      if (started == null || !started.isUtc || started.toIso8601String() != text) {
        throw const FormatException('Invalid timer timestamp.');
      }
    }
    if (running != (started != null) || !days.containsKey(timerDay)) {
      throw const FormatException('Invalid running timer.');
    }
    final stopwatch = _uiBool(timer['stopwatch']);
    final minutes = _uiInt(timer['minutes'], min: 1, max: 180);
    final elapsed = _uiInt(timer['elapsedBefore'], max: 1000000000);
    final subject = _uiString(timer['subject'], max: 4096);
    _days50..clear()..addAll(days);
    _categories..clear()..addAll(categories);
    _habits..clear()..addAll(habits);
    _nextId = nextId; _applyDay50(current);
    _timerDay50 = timerDay; _running = running; _startedAt = started;
    _stopwatch = stopwatch; _minutes = minutes; _elapsedBefore = elapsed;
    _timerSubject = subject;
    if (_running) _armTicker50();
  }

  void _armTicker50() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _loading || _loadFailure != null || _session!.controller.busy) return;
      _rollDay50();
      if (_running && !_stopwatch && _clockSeconds <= 0) {
        setState(_pauseTimer);
        _notice('زمان این نوبت تمام شد.');
      } else {
        // Clock painting alone must not write a new record every second.
        storageRedraw();
      }
    });
  }

  void _rollDay50() {
    if (!mounted || _loading || _loadFailure != null || _session!.controller.busy) return;
    final now = _uiDate(_uiDateText(DateTime.now()));
    if (!now.isAfter(_dayDate50) || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    setState(() {
      _restoringDay50 = true;
      try {
        final previous = _captureDay50();
        _days50[_uiDateText(previous.date)] = previous;
        final nextDate = DateTime(previous.date.year, previous.date.month, previous.date.day + 1);
        if (previous.tomorrow.isNotEmpty) {
          final planned = _days50.putIfAbsent(_uiDateText(nextDate), () => _Day50(nextDate));
          final ids = {...planned.tasks.map((task) => task.id), ...planned.tomorrow.map((task) => task.id)};
          for (final task in previous.tomorrow) {
            if (ids.add(task.id)) planned.tasks.add(_taskRead50(_taskJson50(task)));
          }
          var important = 0;
          for (final task in planned.tasks) {
            if (task.important && ++important > 3) task.important = false;
          }
        }
        final next = _days50.putIfAbsent(_uiDateText(now), () => _Day50(now));
        for (final entry in previous.inputs.entries) {
          if (entry.key.startsWith('draft') || entry.key == 'newHabitName') {
            next.inputs.putIfAbsent(entry.key, () => entry.value);
          }
        }
        _applyDay50(next);
      } finally { _restoringDay50 = false; }
    });
  }

  Future<void> _finishDay50() async {
    if (_finishingDay50) return;
    setState(() {
      _finishingDay50 = true;
      _closed = !_closed;
      if (_closed && _running) _pauseTimer();
    });
    try { await flushStored(); }
    catch (_) { if (mounted) _notice('ثبت کامل نشد. وضعیت ثبت پایین صفحه را بررسی کن.'); }
    finally { if (mounted) setState(() => _finishingDay50 = false); }
  }

  final _goalsKey = GlobalKey<_GoalsPageState>();
  final _weeklyEntries = <_WeeklyEntry>[];
  final _weeklyReminders = <_DatedReminder>[];
  int _weeklyNextId = 1;
  int _reminderNextId = 1;
  int _weeklyReturnPage = 0;
  int _reviewReturnPage = 0;
  final _periodPreferences42 = _PeriodPreferences42();
  int _settingsReturnPage42 = 0;
  int _settingsTab42 = 0;
  int _timerLook42 = 1;
  bool _timerReducedMotion42 = false;
  int _challengeReturnPage = 0;
  int _periodReturnPage = 0;
  int _moneyReturnPage = 0;
  int _activePage = 0;
  final _scroll = ScrollController();
  TextEditingController get _habitName => _controller('newHabitName');
  final _inputControllers = <String, TextEditingController>{};
  TextEditingController _controller(String key) => _inputControllers.putIfAbsent(key, () {
    final controller = TextEditingController();
    controller.addListener(storageChanged);
    return controller;
  });
  final _categories = <_Category>[
    _Category('شخصی', Color(0xFFB19AFF), sticker: 'plant'),
    _Category('آموزش', Color(0xFF75B5FF), sticker: 'study'),
    _Category('مطالعه', Color(0xFFB19AFF), sticker: 'book'),
    _Category('خانه', Color(0xFF61D9B0), sticker: 'home'),
  ];
  final _tasks = <_Task>[];
  final _tomorrow = <_Task>[];
  final _habits = <_Habit>[];
  final _visible = <String, bool>{
    'برنامه امروز': true, 'عادت های روزانه': true, 'تایمر': true,
    'حال امروز': true, 'خواب': true, 'خواب ظهر': true,
    'آب': true, 'یادداشت امروز': true, 'امتیاز و سطح': true,
    'قول هفتگی': true, 'پریود ترکر': true, 'اهداف': true,
    'مدیریت مالی': true, 'ساعت دقیق خواب': true, 'دارایی ها': false,
  };
  int _nextId = 1;
  int? _mood;
  int _water = 0;
  String? _quality;
  bool _closed = false;
  String _dayType = '';
  bool _stopwatch = false;
  bool _running = false;
  int _minutes = 25;
  int _elapsedBefore = 0;
  DateTime? _startedAt;
  Timer? _ticker;
  String _timerSubject = 'free';
  int _savedMinutes = 0;
  int get _todayIndex => (_dayDate50.weekday + 1) % 7;
  int get _done => _tasks.where((t) => t.done).length;
  int get _importantCount => _tasks.where((t) => t.important).length;
  bool _show(String key) => _visible[key] ?? true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _darkMode.addListener(storageChanged);
    _dayClock50 = Timer.periodic(const Duration(seconds: 30), (_) => _rollDay50());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _rollDay50();
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      unawaited(flushStored().then<void>((_) {}, onError: (Object error, StackTrace stack) {}));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _darkMode.removeListener(storageChanged);
    _dayClock50?.cancel();
    _ticker?.cancel();
    _scroll.dispose();
    for (final controller in _inputControllers.values) { controller.dispose(); }
    super.dispose();
  }

  void _notice(String text) {
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirm(String title, String message) async {
    return await showDialog<bool>(context: context, builder: (dialogContext) =>
      AlertDialog(title: Text(title), content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('تایید')),
      ]),
    ) ?? false;
  }

  Future<String?> _createCategory([String initialName = '']) async {
    final result = await showDialog<_Category>(context: context,
      builder: (_) => _CategoryDialog(initialName: initialName));
    if (!mounted || result == null) return null;
    if (_categories.any((c) => c.name == result.name)) {
      _notice('این دسته از قبل وجود دارد.');
      return result.name;
    }
    setState(() => _categories.add(result));
    return result.name;
  }

  Future<void> _editCategory(_Category category) async {
    final result = await showDialog<_Category>(context: context,
      builder: (_) => _CategoryDialog(initial: category));
    if (!mounted || result == null) return;
    if (_categories.any((c) => c != category && c.name == result.name)) {
      _notice('دسته دیگری با این نام وجود دارد.');
      return;
    }
    final index = _categories.indexOf(category);
    if (index < 0) return;
    setState(() {
      _categories[index] = result;
      for (final task in [..._tasks, ..._tomorrow]) {
        if (task.category == category.name) task.category = result.name;
      }
    });
  }

  Future<void> _manageCategories() async {
    await showDialog<void>(context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: _dialogTitle(dialogContext, 'مدیریت دسته ها'),
          content: SizedBox(width: 380,
            height: MediaQuery.sizeOf(dialogContext).height * .5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('حذف دسته، خود کارها را حذف نمی کند.',
                style: TextStyle(color: _muted, fontSize: 12)),
              SizedBox(height: 12),
              Expanded(child: ListView(children: [
                for (final category in List<_Category>.of(_categories))
                  ListTile(contentPadding: EdgeInsets.zero,
                    leading: _Sticker(category.sticker, size: 34),
                    title: Text(category.name,
                      style: TextStyle(color: _readableAccent(category.color))),
                    subtitle: Text('ویرایش نام، رنگ و استیکر', style: TextStyle(fontSize: 11)),
                    onTap: () async {
                      await _editCategory(category);
                      if (dialogContext.mounted) refresh(() {});
                    },
                    trailing: IconButton(tooltip: 'حذف دسته',
                      icon: Icon(Icons.delete_outline), onPressed: () async {
                        final yes = await _confirm('حذف دسته',
                          'دسته «${category.name}» حذف شود؟');
                        if (!mounted || !dialogContext.mounted || !yes) return;
                        setState(() {
                          _categories.removeWhere((c) => c.name == category.name);
                          for (final task in [..._tasks, ..._tomorrow]) {
                            if (task.category == category.name) task.category = null;
                          }
                        });
                        refresh(() {});
                      })),
              ])),
            ])),
          actions: [TextButton.icon(onPressed: () async {
            await _createCategory();
            if (dialogContext.mounted) refresh(() {});
          }, icon: Icon(Icons.add), label: Text('دسته جدید'))],
        ),
      ));
    if (mounted) setState(() {});
  }

  bool _addTask(_Draft draft, bool important) {
    if (_closed) return false;
    if (important && _importantCount >= 3) {
      _notice('سه جای کار مهم پر شده است.');
      return false;
    }
    setState(() => _tasks.add(_Task(_nextId++, draft.title,
      details: draft.details, category: draft.category, important: important)));
    return true;
  }

  Future<void> _taskAction(_Task task, String action) async {
    if (_closed) return;
    if (action == 'edit') {
      final draft = await showModalBottomSheet<_Draft>(
        context: context, isScrollControlled: true, showDragHandle: true,
        builder: (_) => _TaskEditSheet(task: task, categories: _categories,
          onCreateCategory: _createCategory, onManageCategories: _manageCategories),
      );
      if (!mounted || draft == null) return;
      setState(() {
        task.title = draft.title;
        task.details = draft.details;
        task.category = draft.category;
      });
    } else if (action == 'tomorrow') {
      setState(() {
        _tasks.remove(task);
        task.done = false;
        _tomorrow.add(task);
      });
      _notice('در فهرست فردا قرار گرفت.');
    } else if (action == 'delete') {
      if (await _confirm('حذف کار', '«${task.title}» حذف شود؟') && mounted) {
        setState(() => _tasks.remove(task));
      }
    }
  }

  void _showTomorrow() {
    showModalBottomSheet<void>(context: context, showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(builder: (_, refresh) =>
        SafeArea(child: Padding(padding: EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('کارهای منتقل شده به فردا', style: TextStyle(fontSize: 18)),
            SizedBox(height: 12),
            if (_tomorrow.isEmpty) Padding(padding: EdgeInsets.all(16),
              child: Text('هنوز کاری منتقل نشده است.', style: TextStyle(color: _muted))),
            Flexible(child: ListView(shrinkWrap: true, children: [
              for (final task in List<_Task>.of(_tomorrow)) ListTile(
                title: Text(task.title),
                trailing: TextButton(child: Text('برگردان'), onPressed: () {
                  if (task.important && _importantCount >= 3) {
                    _notice('ابتدا یک جای خالی در سه کار مهم ایجاد کن.');
                    return;
                  }
                  setState(() { _tomorrow.remove(task); _tasks.add(task); });
                  refresh(() {});
                }),
              ),
            ])),
          ]),
        )),
      ));
  }

  Widget _panel(String title, {Widget? trailing, required Widget child}) {
    return Container(margin: EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.all(18),
      decoration: BoxDecoration(color: _surface,
        border: Border.all(color: _hairline),
        borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(title, style: TextStyle(
          fontSize: 17, fontWeight: FontWeight.w700))),
          if (trailing != null) trailing]),
        SizedBox(height: 16), child,
      ]),
    );
  }

  Widget _badge(String text, [Color? color]) {
    final accent = color ?? _muted;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: accent.withAlpha(22),
        borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: _readableAccent(accent), fontSize: 11)),
    );
  }

  Widget _taskRow(_Task task) {
    final found = _categories.where((c) => c.name == task.category);
    final category = found.isEmpty ? null : found.first;
    return Padding(padding: EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 40, height: 46, child: Checkbox(
          value: task.done,
          activeColor: category?.color ?? _purple,
          checkColor: _onAccent(category?.color ?? _purple),
          fillColor: WidgetStateProperty.resolveWith<Color?>((states) =>
            states.contains(WidgetState.selected) ? (category?.color ?? _purple) :
              (category?.color ?? _purple).withAlpha(18)),
          side: BorderSide(color: category?.color ?? _purple, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          onChanged: _closed ? null : (value) => setState(() => task.done = value ?? false),
        )),
        Expanded(child: Padding(padding: EdgeInsets.only(top: 10, bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Sticker(_taskSticker(task.title, category?.sticker), size: 28),
              SizedBox(width: 8),
              Expanded(child: Text(task.title, style: TextStyle(fontSize: 15,
                color: task.done ? _muted : _text,
                decoration: task.done ? TextDecoration.lineThrough : null,
                height: 1.6))),
            ]),
            if (category != null) Padding(padding: EdgeInsets.only(top: 5),
              child: _badge(category.name, category.color)),
            if (task.details.isNotEmpty) Padding(padding: EdgeInsets.only(top: 5),
              child: Text(task.details, style: TextStyle(
                color: _muted, fontSize: 12, height: 1.7))),
          ]))),
        PopupMenuButton<String>(enabled: !_closed, tooltip: 'گزینه های کار',
          icon: Icon(Icons.more_horiz, color: _muted, size: 21),
          onSelected: (action) => _taskAction(task, action),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text('ویرایش')),
            PopupMenuItem(value: 'tomorrow', child: Text('انتقال به فردا')),
            PopupMenuItem(value: 'delete', child: Text('حذف')),
          ]),
      ]));
  }

  Widget _tasksPanel() {
    final important = _tasks.where((t) => t.important).toList();
    final ordinary = _tasks.where((t) => !t.important).toList();
    return _panel('کارهای امروز', trailing: _badge('${_fa(_done)} از ${_fa(_tasks.length)}', _purple),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
          value: _tasks.isEmpty ? 0 : _done / _tasks.length, minHeight: 5,
          backgroundColor: _input, color: _purple)),
        SizedBox(height: 10),
        Row(children: [
          _Sticker(_done == 0 ? 'neutral' : (_done == _tasks.length ? 'party' : 'happy'), size: 30),
          SizedBox(width: 7),
          Expanded(child: Text(_done == 0 ? 'با یک قدم کوچک شروع کن' :
            (_done == _tasks.length ? 'کارهای امروز انجام شد' : 'قدم به قدم جلو می روی'),
            style: TextStyle(color: _muted, fontSize: 11))),
        ]),
        if (_tomorrow.isNotEmpty) Align(alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: _showTomorrow, icon: const Icon(Icons.forward_to_inbox_outlined, size: 16),
            label: Text('کارهای فردا (${_fa(_tomorrow.length)})', style: const TextStyle(fontSize: 11)))),
        SizedBox(height: 18),
        Row(children: [Expanded(child: Text('سه کار مهم امروز', style: TextStyle(
          color: _accentText, fontWeight: FontWeight.w600))),
          _badge('${_fa(important.length)} از ۳', _purple)]),
        SizedBox(height: 7),
        for (final task in important) _taskRow(task),
        if (important.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('امروز روی چه سه کاری تمرکز می کنی؟', style: TextStyle(color: _muted))),
        SizedBox(height: 8),
        if (important.length < 3) _StoredTaskComposer50(owner: this,
          draftPrefix: 'important', key: ValueKey('importantComposer'), categories: _categories,
          hint: 'یک کار مهم بنویس...', onAdd: (draft) => _addTask(draft, true),
          onCreateCategory: _createCategory, onManageCategories: _manageCategories,
        ) else Padding(padding: EdgeInsets.all(10), child: Text(
          'هر سه جا پر شد؛ همین سه تا کافی است.',
          style: TextStyle(color: _purple.withAlpha(230), fontSize: 12))),
        Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1)),
        Row(children: [Expanded(child: Text('بقیه کارها',
          style: TextStyle(fontWeight: FontWeight.w600))),
          _badge(_fa(ordinary.length))]),
        SizedBox(height: 7),
        for (final task in ordinary) _taskRow(task),
        if (ordinary.isEmpty) Padding(padding: EdgeInsets.all(12),
          child: Text('فعلا کار دیگری نداری.', style: TextStyle(color: _muted))),
        SizedBox(height: 8),
        _StoredTaskComposer50(owner: this, draftPrefix: 'ordinary', key: ValueKey('ordinaryComposer'),
          categories: _categories, hint: 'یک کار دیگر بنویس...',
          onAdd: (draft) => _addTask(draft, false),
          onCreateCategory: _createCategory, onManageCategories: _manageCategories),
      ]));
  }

  int get _bestWeeklyStreak {
    var best = 0;
    for (final habit in _habits) {
      var chain = 0;
      for (var i = 0; i <= _todayIndex; i++) {
        chain = habit.week[i] ? chain + 1 : 0;
        if (chain > best) best = chain;
      }
    }
    return best;
  }

  Widget _habitsPanel() {
    final labels = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
    final todayDone = _habits.where((h) => h.week[_todayIndex]).length;
    return _panel('عادت های روزانه', trailing: _badge(
      'امروز: ${_fa(todayDone)}', Color(0xFF61D9B0)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [_Sticker('fire', size: 27),
          SizedBox(width: 7),
          Expanded(child: Text('بیشترین زنجیره این هفته: ${_fa(_bestWeeklyStreak)}',
            style: TextStyle(color: _muted, fontSize: 11))),
        ]),
        SizedBox(height: 12),
        for (final habit in _habits) Padding(padding: EdgeInsets.only(bottom: 18),
          child: Column(children: [
            Row(children: [_Sticker(_taskSticker(habit.name, null), size: 28),
              SizedBox(width: 8), Expanded(child: Text(habit.name)),
              IconButton(tooltip: 'حذف عادت', visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: _muted),
                onPressed: () async {
                  if (await _confirm('حذف عادت', '«${habit.name}» حذف شود؟') && mounted) {
                    setState(() => _habits.remove(habit));
                  }
                }),
            ]),
            SizedBox(height: 5),
            Row(children: List.generate(7, (i) => Expanded(child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: Column(children: [
                Text(labels[i], style: TextStyle(fontSize: 11,
                  color: _readableAccent(_weekdayColors[i]),
                  fontWeight: i == _todayIndex ? FontWeight.bold : FontWeight.normal)),
                SizedBox(height: 5),
                AspectRatio(aspectRatio: 1, child: Material(
                  color: habit.week[i] ? _weekdayColors[i] : _weekdayColors[i].withAlpha(i <= _todayIndex ? 18 : 8),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(borderRadius: BorderRadius.circular(8),
                    onTap: i > _todayIndex ? null : () => setState(() => habit.week[i] = !habit.week[i]),
                    child: DecoratedBox(decoration: BoxDecoration(
                      border: Border.all(color: _weekdayColors[i].withAlpha(i <= _todayIndex ? 170 : 65),
                        width: i == _todayIndex ? 1.6 : 1),
                      borderRadius: BorderRadius.circular(8)),
                      child: Icon(habit.week[i] ? Icons.check : Icons.remove,
                        size: 17, color: habit.week[i] ? _onAccent(_weekdayColors[i]) : (i > _todayIndex ? _weekdayColors[i].withAlpha(110) : _readableAccent(_weekdayColors[i])))),
                  ),
                )),
              ]),
            )))),
          ])),
        Row(children: [Expanded(child: TextField(controller: _habitName,
          maxLength: 60, decoration: InputDecoration(counterText: '',
            hintText: 'اسم یک عادت بنویس...'), onSubmitted: (_) => _addHabit())),
          SizedBox(width: 4),
          IconButton.filled(tooltip: 'افزودن عادت',
            onPressed: _addHabit, icon: Icon(Icons.add))]),
      ]));
  }

  void _addHabit() {
    final name = _habitName.text.trim();
    if (name.isEmpty) { _notice('نام عادت را بنویس.'); return; }
    setState(() => _habits.add(_Habit(name, List.filled(7, false))));
    _habitName.clear();
  }

  int get _elapsed => _elapsedBefore + (_startedAt == null ? 0 :
    DateTime.now().difference(_startedAt!).inSeconds.clamp(0, 1000000000).toInt());
  int get _clockSeconds => _stopwatch ? _elapsed : (_minutes * 60 - _elapsed).clamp(0, _minutes * 60).toInt();

  void _pauseTimer() {
    _elapsedBefore = _elapsed;
    _startedAt = null;
    _ticker?.cancel();
    _ticker = null;
    _running = false;
  }

  void _toggleTimer() {
    if (_finishingTimer50) return;
    if (_running) { setState(_pauseTimer); return; }
    if (!_stopwatch && _clockSeconds == 0) _elapsedBefore = 0;
    setState(() {
      if (_elapsedBefore == 0) _timerDay50 = _uiDateText(_dayDate50);
      _running = true; _startedAt = DateTime.now();
    });
    _armTicker50();
  }

  Future<void> _finishTimer() async {
    if (_finishingTimer50) return;
    final elapsed = _elapsed.clamp(0, _stopwatch ? 1000000000 : _minutes * 60).toInt();
    final completeMinutes = elapsed ~/ 60;
    setState(() {
      _finishingTimer50 = true;
      _pauseTimer();
      if (completeMinutes > 0) {
        if (_timerDay50 == _uiDateText(_dayDate50)) {
          _savedMinutes += completeMinutes;
        } else {
          final old = _days50[_timerDay50];
          if (old == null) throw const FormatException('Missing timer day.');
          old.savedMinutes += completeMinutes;
        }
        _elapsedBefore = 0;
      }
    });
    try {
      await flushStored();
      if (mounted) _notice(completeMinutes == 0
        ? 'نوبت مکث شد؛ هنوز یک دقیقه کامل نشده است.'
        : '${_fa(completeMinutes)} دقیقه برای تاریخ شروع این نوبت ثبت شد.');
    } catch (_) {
      if (mounted) _notice('ثبت کامل نشد. وضعیت ثبت پایین صفحه را بررسی کن.');
    } finally {
      if (mounted) setState(() => _finishingTimer50 = false);
    }
  }

  Future<void> _resetTimer() async {
    if (_finishingTimer50) return;
    if (_elapsed > 0 || _running) {
      final yes = await _confirm('شروع دوباره', 'زمان این نوبت بدون ثبت پاک شود؟');
      if (!mounted || !yes) return;
    }
    setState(() { _pauseTimer(); _elapsedBefore = 0; });
  }

  Future<void> _setTimerMode(bool stopwatch) async {
    if (_finishingTimer50) return;
    if (_running || _stopwatch == stopwatch) return;
    if (_elapsed > 0) {
      final yes = await _confirm('تغییر حالت تایمر',
        'زمان ثبت نشده این نوبت پاک شود و حالت تایمر تغییر کند؟');
      if (!mounted || !yes) return;
    }
    setState(() { _stopwatch = stopwatch; _elapsedBefore = 0; });
  }

  Widget _timerPanel() {
    final seconds = _clockSeconds;
    final subjects = <String, String>{'free': 'تمرکز آزاد',
      for (final c in _categories) 'category:${c.name}': c.name,
      if (_timerSubject.startsWith('custom:')) _timerSubject: _timerSubject.substring(7),
      for (final task in _tasks) 'task:${task.id}': task.title,
      for (var i = 0; i < _habits.length; i++) 'habit:$i': _habits[i].name};
    final selected = subjects.containsKey(_timerSubject) ? _timerSubject : 'free';
    return _panel('تایمر', trailing: _badge('امروز: ${_fa(_savedMinutes)} دقیقه'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(color: _input, borderRadius: BorderRadius.circular(17), border: Border.all(color: _border)),
          child: Column(children: [
            Text(_stopwatch ? 'کرنومتر' : 'شمارش معکوس', style: TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 8),
            Semantics(label: '${_fa(seconds ~/ 60)} دقیقه و ${_fa(seconds % 60)} ثانیه',
              child: ExcludeSemantics(child: AnimatedSwitcher(duration: Duration(milliseconds: _timerReducedMotion42 ? 0 : 180),
                child: _TimerFace42(key: ValueKey(_timerLook42), look: _timerLook42, seconds: seconds,
                  progress: _stopwatch ? (_elapsed % 3600) / 3600 : (_elapsed / (_minutes * 60)).clamp(0.0, 1.0).toDouble())))),
            const SizedBox(height: 5), Text(_running ? 'در حال اجرا' : (_elapsed > 0 ? 'در مکث' : 'آماده شروع'),
              style: TextStyle(color: _running ? _readableAccent(const Color(0xFF61D9B0)) : _muted, fontSize: 11)),
          ])),
        SizedBox(height: 14),
        LayoutBuilder(builder: (_, constraints) {
          final width = ((constraints.maxWidth - 16) / 3).clamp(78.0, 130.0).toDouble();
          return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 9,
            children: [
              _timerAction('شروع', Icons.play_arrow_rounded, _purple,
                _running ? null : _toggleTimer, width),
              _timerAction('مکث', Icons.pause_rounded, Color(0xFFF6B65E),
                _running ? () => setState(_pauseTimer) : null, width),
              _timerAction('پایان', Icons.stop_rounded, Color(0xFF47BA96),
                (_running || _elapsed > 0) ? _finishTimer : null, width),
            ]);
        }),
        Align(alignment: Alignment.center, child: TextButton.icon(
          onPressed: _resetTimer,
          icon: Icon(Icons.restart_alt, size: 17),
          label: Text('شروع دوباره', style: TextStyle(fontSize: 11)))),
        Divider(height: 20),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text('معکوس'), selected: !_stopwatch,
            onSelected: _running ? null : (_) => _setTimerMode(false)),
          ChoiceChip(label: Text('کرنومتر'), selected: _stopwatch,
            onSelected: _running ? null : (_) => _setTimerMode(true)),
        ]),
        SizedBox(height: 14),
        _popupField('موضوع تمرکز', subjects[selected]!, _running ? null : () async {
          final value = await showDialog<String>(context: context,
            builder: (_) => _TimerSubjectDialog(subjects: subjects, selected: selected));
          if (mounted && value != null) setState(() => _timerSubject = value);
        }),
        if (!_stopwatch) Padding(padding: EdgeInsets.only(top: 14),
          child: _popupField('مدت تمرکز', '${_fa(_minutes)} دقیقه', _running ? null : () async {
            final value = await showDialog<int>(context: context,
              builder: (dialogContext) => SimpleDialog(
                title: _dialogTitle(dialogContext, 'مدت تمرکز'),
                children: [for (final m in [15, 25, 30, 45, 60, 90, 120, 180])
                  SimpleDialogOption(onPressed: () => Navigator.pop(dialogContext, m),
                    child: Row(children: [Expanded(child: Text('${_fa(m)} دقیقه')),
                      if (m == _minutes) Icon(Icons.check, color: _purple)])),
                ]));
            if (!mounted || value == null || value == _minutes) return;
            if (_elapsed > 0) {
              final yes = await _confirm('تغییر مدت تمرکز', 'زمان ثبت نشده این نوبت پاک شود؟');
              if (!mounted || !yes) return;
            }
            setState(() { _minutes = value; _elapsedBefore = 0; });
          })),
        SizedBox(height: 13),
        Text('دکمه پایان، دقیقه های کامل را در اطلاعات محلی حساب ثبت می کند.',
          style: TextStyle(fontSize: 11, height: 1.8, color: _muted)),
      ]));
  }

  Widget _timerAction(String label, IconData icon, Color color,
      VoidCallback? onPressed, double width) {
    return SizedBox(width: width, child: FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(backgroundColor: color,
        foregroundColor: _onAccent(color), minimumSize: Size(0, 46),
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
      icon: Icon(icon, size: 18),
      label: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    ));
  }

  Widget _numberField(String label, {String hint = '', String suffix = '', int lines = 1}) {
    return TextField(key: ValueKey(label), controller: _controller(label), maxLines: lines, maxLength: 120,
      keyboardType: lines > 1 ? TextInputType.multiline :
        TextInputType.numberWithOptions(decimal: true),
      textDirection: lines > 1 ? TextDirection.rtl : TextDirection.ltr,
      decoration: InputDecoration(labelText: label, counterText: '',
        hintText: hint.isEmpty ? null : hint,
        suffixText: suffix.isEmpty ? null : suffix));
  }

  Widget _sleepBlock(String title, {bool nap = false}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [_Sticker(nap ? 'sleepy' : 'moon', size: 24), SizedBox(width: 7),
        Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w600)))]),
      SizedBox(height: 12),
      _numberField(nap ? 'مدت خواب ظهر (اختیاری)' : 'مدت خواب شب', suffix: 'ساعت'),
      if (!nap) Padding(padding: EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(builder: (_, constraints) {
          final width = ((constraints.maxWidth - 12) / 3).clamp(30.0, 58.0).toDouble();
          return Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6,
            children: ['راحت', 'منقطع', 'بی خوابی'].map((q) =>
              _StickerOption(sticker: _sleepQualityStickers[q]!, label: q,
                selected: _quality == q, width: width, imageSize: 26, compact: true,
                onTap: () => setState(() => _quality = _quality == q ? null : q))).toList());
        })),
      SizedBox(height: 10),
      if (_show('ساعت دقیق خواب')) Row(children: [
        Expanded(child: _timeField('${nap ? 'ظهر' : 'شب'}: از ساعت')),
        SizedBox(width: 10),
        Expanded(child: _timeField('${nap ? 'ظهر' : 'شب'}: تا ساعت')),
      ]),
      SizedBox(height: 20),
    ]);
  }

  Widget _timeField(String label) => TextField(key: ValueKey(label), controller: _controller(label),
    textDirection: TextDirection.ltr, textAlign: TextAlign.center,
    keyboardType: TextInputType.datetime, maxLength: 120,
    decoration: InputDecoration(labelText: label, helperText: '(اختیاری)', counterText: ''));

  Widget _moodPanel() {
    // emrooz.html line 486: hal_matn(hal) next to the title. hal.matn(0)
    // returns «ثبت نشده»; otherwise it is the exact HAL_MATN label.
    final selectedMood =
        (_mood != null && _mood! >= 1 && _mood! <= _moodLabels.length)
            ? _moodLabels[_mood! - 1]
            : 'ثبت نشده';
    return _panel('حال امروز',
      trailing: _badge(selectedMood),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('حال امروزت چطور است؟', style: TextStyle(color: _muted, fontSize: 12)),
        SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 210 ? 5 : 4;
          final width = ((constraints.maxWidth - (columns - 1) * 4) / columns).floorToDouble();
          return Wrap(spacing: 4, runSpacing: 6,
            children: List.generate(10, (i) => _StickerOption(
              key: ValueKey('mood-${i + 1}'),
              sticker: 'h${i + 1}', label: _moodLabels[i],
              width: width, imageSize: (width - 8).clamp(18.0, 30.0).toDouble(),
              compact: true, selected: _mood == i + 1,
              onTap: () => setState(() => _mood = _mood == i + 1 ? null : i + 1),
            )),
          );
        }),
      ]));
  }

  Widget _notesPanel() => _panel('یادداشت امروز', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('امروز می خواهم چه آدمی باشم؟', style: TextStyle(color: _muted, fontSize: 13)),
      SizedBox(height: 9),
      TextField(controller: _controller('dailyIdentity'), maxLines: 3, maxLength: 300,
        decoration: InputDecoration(hintText: 'یک جمله کوتاه...', counterText: '')),
      SizedBox(height: 18),
      Text('چه چیزی ذهنم را درگیر کرده؟', style: TextStyle(color: _muted, fontSize: 13)),
      SizedBox(height: 9),
      TextField(controller: _controller('dailyMind'), maxLines: 3, maxLength: 300,
        decoration: InputDecoration(hintText: 'بنویس تا سبک شوی...', counterText: '')),
      SizedBox(height: 9),
      Text('یادداشت ها خودکار در اطلاعات محلی حساب ثبت می شوند.', style: TextStyle(color: _muted, fontSize: 11)),
    ]));

  Widget _dayTypeOption(String title, String value) {
    final selected = _dayType == value;
    return Padding(padding: EdgeInsets.only(top: 8),
      child: Material(color: selected ? _purple.withAlpha(28) : _input,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _dayType = selected ? '' : value),
          child: Container(width: double.infinity,
            constraints: BoxConstraints(minHeight: 46),
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? _purple : _border)),
            child: Row(children: [
              Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? _purple : _muted, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text(title, softWrap: true, textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12, height: 1.6,
                  color: selected ? _text : _muted))),
            ])),
        )));
  }

  Widget _finishDay() => Container(
    padding: EdgeInsets.all(14), margin: EdgeInsets.only(bottom: 20),
    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(onPressed: _finishDay50, style: FilledButton.styleFrom(
        backgroundColor: _closed ? Color(0xFF237B65) : _purple,
        foregroundColor: Colors.white,
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        minimumSize: Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Sticker(_closed ? 'moon' : 'check', size: 26),
          SizedBox(width: 8),
          Flexible(child: Text(_closed ? 'باز کردن امروز' : 'امروز تمام',
            softWrap: true, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.5))),
        ])),
      SizedBox(height: 12),
      Text(_closed ? 'ویرایش امروز بسته است. با دکمه بالا دوباره بازش کن.' :
        'اگر خواستی، نوع امروزت را مشخص کن.',
        softWrap: true, textAlign: TextAlign.center,
        style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
      if (_closed) Padding(padding: const EdgeInsets.only(top: 10),
        child: Text(_payanRooz61(DateTime.now()),
          softWrap: true, textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 12, height: 1.8))),
      if (!_closed) ...[
        _dayTypeOption('امروز روز من نبود', 'bad'),
        _dayTypeOption('امروز استراحت است', 'rest'),
      ],
      if (_dayType.isNotEmpty) Padding(padding: EdgeInsets.only(top: 10),
        child: Text('نوع روز در سابقه امروز نگه داشته می شود.',
          softWrap: true, textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 11, height: 1.8))),
    ]));

  void changeToday50(VoidCallback action) => setState(action);

  @override
  Widget build(BuildContext context) => storedBody(() => _plannerBody61(context));
}

class _StoredTaskComposer50 extends StatefulWidget {
  final _TodayPreviewState owner;
  final String draftPrefix;
  final List<_Category> categories;
  final String hint;
  final bool Function(_Draft) onAdd;
  final Future<String?> Function(String) onCreateCategory;
  final Future<void> Function() onManageCategories;
  _StoredTaskComposer50({super.key, required this.owner, required this.draftPrefix, required this.categories, required this.hint,
    required this.onAdd, required this.onCreateCategory, required this.onManageCategories});
  @override
  State<_StoredTaskComposer50> createState() => _StoredTaskComposer50State();
}

class _StoredTaskComposer50State extends State<_StoredTaskComposer50> {
  TextEditingController _field(String suffix) => widget.owner._controller('draft${widget.draftPrefix}$suffix');
  TextEditingController get _title => _field('Title');
  TextEditingController get _details => _field('Details');
  String? get _category => _field('Category').text.isEmpty ? null : _field('Category').text;
  set _category(String? value) => _field('Category').text = value ?? '';
  bool get _expanded => _field('Expanded').text == '1';
  set _expanded(bool value) => _field('Expanded').text = value ? '1' : '';
  String? _error;

  void _submit() {
    final name = _title.text.trim();
    if (name.isEmpty) { setState(() => _error = 'عنوان کار را بنویس.'); return; }
    final category = widget.categories.any((c) => c.name == _category) ? _category : null;
    widget.owner._restoringDay50 = true;
    try {
      if (widget.onAdd(_Draft(name, _details.text.trim(), category))) {
        _title.clear(); _details.clear();
        setState(() { _error = null; _expanded = false; });
      }
    } finally {
      widget.owner._restoringDay50 = false;
      widget.owner.storageChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.categories.any((c) => c.name == _category) ? _category! : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _title, maxLength: 120, textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(), decoration: InputDecoration(hintText: widget.hint,
          errorText: _error, counterText: ''),
        onChanged: (_) { if (_error != null) setState(() => _error = null); }),
      SizedBox(height: 9),
      _categoryField(widget.categories, selected, () async {
        final value = await _chooseCategory(context, widget.categories, _category,
          onCreate: widget.onCreateCategory, onManage: widget.onManageCategories);
        if (mounted && value != null) {
          setState(() => _category = value.isEmpty ? null : value);
        } else if (mounted) {
          setState(() {});
        }
      }),
      if (_expanded) Padding(padding: EdgeInsets.only(top: 9),
        child: TextField(controller: _details, maxLines: 3, maxLength: 500,
          decoration: InputDecoration(labelText: 'جزئیات (اختیاری)',
            hintText: 'توضیح، لینک یا نکته...'))),
      SizedBox(height: 5),
      Row(children: [TextButton.icon(onPressed: () => setState(() => _expanded = !_expanded),
        icon: Icon(_expanded ? Icons.expand_less : Icons.add, size: 16),
        label: Text('جزئیات', style: TextStyle(fontSize: 12))),
        Spacer(), FilledButton(onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: _purple), child: Text('افزودن'))]),
    ]);
  }
}
