part of 'planner_ui.dart';

class _GoalStep {
  final String title;
  bool done;
  _GoalStep(this.title, {this.done = false});
}

class _PlannerGoal {
  final int id;
  final String title;
  final DateTime? deadline;
  final List<_GoalStep> steps;
  String sticker;
  bool archived;
  _PlannerGoal(this.id, this.title, {this.deadline, this.sticker = 'target',
    List<_GoalStep>? steps, this.archived = false}) : steps = steps ?? [];
  int get done => steps.where((step) => step.done).length;
  bool get complete => steps.isNotEmpty && done == steps.length;
  int get percent {
    if (steps.isEmpty) return 0;
    // Match Python round: a halfway percentage rounds to the even integer.
    final numerator = done * 100;
    final quotient = numerator ~/ steps.length;
    final remainder = numerator % steps.length;
    if (remainder * 2 < steps.length) return quotient;
    if (remainder * 2 > steps.length) return quotient + 1;
    return quotient.isEven ? quotient : quotient + 1;
  }
}

// Read-only view for the progress page: the ticked steps of every goal are
// counted there without asking this page to rebuild.
extension _GoalsRead51 on _GoalsPageState {
  List<_PlannerGoal> get goals61 => List<_PlannerGoal>.unmodifiable(_goals);
}

class _GoalsPage extends StatefulWidget {
  final VoidCallback? onChanged;
  const _GoalsPage({super.key, this.onChanged});
  @override
  State<_GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends State<_GoalsPage> with _StoredPage<_GoalsPage> {
  final _stepDrafts51 = <int, TextEditingController>{};
  bool _notifying51 = false;

  TextEditingController _stepController51(int id) => _stepDrafts51.putIfAbsent(id, () {
    final controller = TextEditingController();
    controller.addListener(storageChanged);
    return controller;
  });

  void _notifyGoals51() {
    if (_notifying51 || !mounted) return;
    _notifying51 = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifying51 = false;
      if (mounted) widget.onChanged?.call();
    });
  }

  @override
  void storageChanged() {
    super.storageChanged();
    if (!_loading && _loadFailure == null) _notifyGoals51();
  }

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(session: session, area: PlannerArea.goals, onChange: storageRedraw),
  ];

  @override
  List<Map<String, Object?>> exportStoredValues() => [{
    'schema': 1, 'nextId': _nextId, 'archive': _archive,
    'draft': {'title': _uiString(_title.text, max: 8192, empty: true),
      'deadline': _deadline == null ? null : _uiDateText(_deadline!), 'sticker': _goalSticker},
    'goals': [for (final goal in _goals) {
      'id': goal.id, 'title': goal.title,
      'deadline': goal.deadline == null ? null : _uiDateText(goal.deadline!),
      'sticker': goal.sticker, 'archived': goal.archived,
      'steps': [for (final step in goal.steps) {'title': step.title, 'done': step.done}],
    }],
    'stepDrafts': {for (final goal in _goals) '${goal.id}':
      _uiString(_stepDrafts51[goal.id]?.text ?? '', max: 8192, empty: true)},
  }];

  String _stickerRead51(Object? value) {
    final sticker = _uiString(value, max: 100);
    if (!plannerMainStickerData.containsKey(sticker)) {
      throw const FormatException('Unknown goal sticker.');
    }
    return sticker;
  }

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    final data = values.single;
    if (data == null) {
      _goals.clear(); _nextId = 1; _archive = false;
      _title.clear(); _deadline = null; _goalSticker = 'target';
      for (final controller in _stepDrafts51.values) { controller.clear(); }
      _notifyGoals51();
      return;
    }
    _uiSchema(data);
    final goals = <_PlannerGoal>[];
    final ids = <int>{};
    var maxId = 0;
    for (final item in _uiList(data['goals'])) {
      final value = _uiMap(item);
      final id = _uiInt(value['id'], min: 1);
      if (!ids.add(id)) throw const FormatException('Duplicate goal ID.');
      if (id > maxId) maxId = id;
      final steps = <_GoalStep>[];
      for (final item in _uiList(value['steps'])) {
        final step = _uiMap(item);
        steps.add(_GoalStep(_uiString(step['title'], max: 8192), done: _uiBool(step['done'])));
      }
      goals.add(_PlannerGoal(id, _uiString(value['title'], max: 8192),
        deadline: value['deadline'] == null ? null : _uiDate(value['deadline']),
        sticker: _stickerRead51(value['sticker']), steps: steps,
        archived: _uiBool(value['archived'])));
    }
    final nextId = _uiInt(data['nextId'], min: 1);
    if (nextId <= maxId) throw const FormatException('Invalid next goal ID.');
    final archive = _uiBool(data['archive']);
    final draft = _uiMap(data['draft']);
    final title = _uiString(draft['title'], max: 8192, empty: true);
    final deadline = draft['deadline'] == null ? null : _uiDate(draft['deadline']);
    final sticker = _stickerRead51(draft['sticker']);
    final drafts = <int, String>{};
    for (final entry in _uiMap(data['stepDrafts']).entries) {
      final id = int.tryParse(entry.key);
      if (id == null || '$id' != entry.key || !ids.contains(id)) {
        throw const FormatException('Invalid step draft owner.');
      }
      drafts[id] = _uiString(entry.value, max: 8192, empty: true);
    }
    // Apply only after the entire document has passed validation.
    _goals..clear()..addAll(goals);
    _nextId = nextId; _archive = archive; _title.text = title;
    _deadline = deadline; _goalSticker = sticker; _error = null;
    for (final entry in _stepDrafts51.entries) { entry.value.text = drafts[entry.key] ?? ''; }
    for (final entry in drafts.entries) { _stepController51(entry.key).text = entry.value; }
    _notifyGoals51();
  }

  final _title = TextEditingController();
  final _scroll = ScrollController();
  final _goals = <_PlannerGoal>[];
  DateTime? _deadline;
  String _goalSticker = 'target';
  String? _error;
  bool _archive = false;
  int _nextId = 1;
  @override
  void initState() {
    super.initState();
    _title.addListener(storageChanged);
  }
  @override
  void dispose() {
    _title.dispose(); _scroll.dispose();
    for (final controller in _stepDrafts51.values) { controller.dispose(); }
    super.dispose();
  }

  void _createGoal() {
    final title = _title.text.trim();
    if (title.isEmpty) { setState(() => _error = 'عنوان هدف را بنویس.'); return; }
    if (title.length > 8192) { setState(() => _error = 'عنوان هدف بیش از حد طولانی است.'); return; }
    setState(() {
      _goals.insert(0, _PlannerGoal(_nextId++, title, deadline: _deadline, sticker: _goalSticker));
      _archive = false;
      _deadline = null;
      _goalSticker = 'target';
      _error = null;
      _title.clear();
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _pickGoalSticker() async {
    final result = await _chooseGoalSticker(context, _goalSticker);
    if (mounted && result != null) setState(() => _goalSticker = result);
  }

  Future<void> _pickDeadline() async {
    final result = await showDialog<DateTime>(context: context,
      builder: (_) => _GoalDeadlineDialog(initial: _deadline));
    if (mounted && result != null) setState(() => _deadline = result);
  }

  Future<void> _deleteGoal(_PlannerGoal goal) async {
    final yes = await showDialog<bool>(context: context,
      builder: (dialogContext) => AlertDialog(
        title: _dialogTitle(dialogContext, 'حذف هدف'),
        content: Text('هدف «${goal.title}» و تمام زیرهدف های آن حذف شوند؟'),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text('حذف'))],
      ));
    if (!mounted || yes != true) return;
    setState(() => _goals.remove(goal));
  }

  void _archiveGoal(_PlannerGoal goal) {
    final old = goal.archived;
    setState(() => goal.archived = !old);
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
      SnackBar(content: Text(old ? 'هدف به فهرست فعال برگشت.' : 'هدف به آرشیو منتقل شد.'),
        action: SnackBarAction(label: 'برگردان', onPressed: () {
          if (mounted && _goals.contains(goal)) setState(() => goal.archived = old);
        })),
    );
  }

  Widget _box({required Widget child}) => Container(
    margin: EdgeInsets.only(bottom: 16), padding: EdgeInsets.all(16),
    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _border)), child: child);

  @override
  Widget build(BuildContext context) => storedBody(_buildGoals51);

  Widget _buildGoals51() {
    Theme.of(context);
    final visible = _goals.where((goal) => goal.archived == _archive).toList();
    final activeCount = _goals.where((goal) => !goal.archived).length;
    final archivedCount = _goals.where((goal) => goal.archived).length;
    return SingleChildScrollView(controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 728),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [_Sticker('target', size: 34), SizedBox(width: 9),
            Expanded(child: Text('اهداف', style: TextStyle(fontSize: 23,
              fontWeight: FontWeight.w700)))]),
          SizedBox(height: 8),
          Text('هدف های بزرگ را به قدم های کوچک تقسیم کن.',
            style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
          SizedBox(height: 5),
          Text('تغییرات خودکار در اطلاعات محلی حساب ثبت می شوند.',
            style: TextStyle(color: _accentText, fontSize: 11, height: 1.8)),
          SizedBox(height: 18),
          _box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('هدف جدید', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 12),
            TextField(controller: _title, maxLength: 120,
              textInputAction: TextInputAction.done, onSubmitted: (_) => _createGoal(),
              onChanged: (_) { if (_error != null) setState(() => _error = null); },
              decoration: InputDecoration(labelText: 'عنوان هدف',
                hintText: 'مثلا یادگیری زبان یا خواندن یک کتاب', errorText: _error, counterText: '')),
            SizedBox(height: 12),
            OutlinedButton.icon(onPressed: _pickGoalSticker,
              style: OutlinedButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
              icon: _Sticker(_goalSticker, size: 26),
              label: Text('انتخاب استیکر هدف', style: TextStyle(fontSize: 12))),
            SizedBox(height: 12),
            Row(children: [Expanded(child: OutlinedButton.icon(onPressed: _pickDeadline,
              style: OutlinedButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
              icon: Icon(Icons.calendar_month_outlined, size: 19),
              label: Text(_deadline == null ? 'مهلت (اختیاری)' : _goalDateLabel(_deadline!),
                textAlign: TextAlign.center, softWrap: true,
                style: TextStyle(fontSize: 12, height: 1.6)))),
              if (_deadline != null) IconButton(tooltip: 'حذف مهلت',
                onPressed: () => setState(() => _deadline = null), icon: Icon(Icons.close, size: 20)),
            ]),
            SizedBox(height: 12),
            FilledButton.icon(onPressed: _createGoal, icon: Icon(Icons.add, size: 19),
              style: FilledButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white,
                minimumSize: Size.fromHeight(46)), label: Text('ساختن هدف')),
          ])),
          Wrap(spacing: 8, runSpacing: 7, children: [
            ChoiceChip(label: Text('فعال (${_fa(activeCount)})'), selected: !_archive,
              onSelected: (_) => setState(() => _archive = false)),
            ChoiceChip(label: Text('آرشیو (${_fa(archivedCount)})'), selected: _archive,
              onSelected: (_) => setState(() => _archive = true)),
          ]),
          SizedBox(height: 16),
          if (visible.isEmpty) _box(child: Column(children: [
            _Sticker(_archive ? 'extra_bed' : 'target', size: 38), SizedBox(height: 10),
            Text(_archive ? 'هنوز هدفی آرشیو نشده است.' : 'هنوز هدفی نداری؛ از بالا یکی بساز.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, height: 1.8)),
          ])),
          for (final goal in visible) _GoalCard(key: ValueKey(goal.id), goal: goal,
            stepTitle: _stepController51(goal.id),
            onChanged: () => setState(() {}), onArchive: () => _archiveGoal(goal),
            onDelete: () => _deleteGoal(goal)),
        ]),
      )),
    );
  }
}

class _GoalCard extends StatefulWidget {
  final _PlannerGoal goal;
  final TextEditingController stepTitle;
  final VoidCallback onChanged;
  final VoidCallback onArchive;
  final VoidCallback onDelete;
  const _GoalCard({super.key, required this.goal, required this.stepTitle, required this.onChanged,
    required this.onArchive, required this.onDelete});
  @override
  State<_GoalCard> createState() => _GoalCardState();
}
class _GoalCardState extends State<_GoalCard> {
  TextEditingController get _stepTitle => widget.stepTitle;
  String? _error;
  void _addStep() {
    final title = _stepTitle.text.trim();
    if (title.isEmpty) { setState(() => _error = 'عنوان زیرهدف را بنویس.'); return; }
    if (title.length > 8192) { setState(() => _error = 'عنوان زیرهدف بیش از حد طولانی است.'); return; }
    widget.goal.steps.add(_GoalStep(title));
    _stepTitle.clear();
    setState(() => _error = null);
    widget.onChanged();
  }
  Widget _pill(String text, Color color) => Container(
    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: color.withAlpha(22), borderRadius: BorderRadius.circular(9)),
    child: Text(text, style: TextStyle(color: _readableAccent(color), fontSize: 11, height: 1.6)));

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final goal = widget.goal;
    final color = goal.complete ? Color(0xFF47BA96) : _purple;
    final today = DateTime.now();
    final left = goal.deadline == null ? null :
      DateTime.utc(goal.deadline!.year, goal.deadline!.month, goal.deadline!.day)
        .difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    return Container(margin: EdgeInsets.only(bottom: 16), padding: EdgeInsets.all(16),
      decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: goal.complete ? color.withAlpha(130) : _border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tooltip(message: 'تغییر استیکر هدف', child: Semantics(
            button: true, label: 'تغییر استیکر هدف',
            child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () async {
              final result = await _chooseGoalSticker(context, goal.sticker);
              if (!mounted || result == null) return;
              goal.sticker = result;
              widget.onChanged();
            }, child: Padding(padding: EdgeInsets.all(4),
              child: _Sticker(goal.sticker, size: 28))))),
          SizedBox(width: 8),
          Expanded(child: Text(goal.title, softWrap: true,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.7))),
        ]),
        SizedBox(height: 9),
        Wrap(spacing: 7, runSpacing: 6, children: [
          if (goal.complete) _pill('تمام شد', Color(0xFF47BA96))
          else if (left != null) _pill(left < 0 ? '${_fa(-left)} روز گذشته' :
            left == 0 ? 'امروز مهلتش است' : '${_fa(left)} روز مانده',
            left <= 7 ? Color(0xFFFF8E9D) : Color(0xFF75B5FF)),
          if (goal.deadline != null) _pill(_goalDateLabel(goal.deadline!), _muted),
          if (goal.deadline == null && !goal.complete) _pill('بدون مهلت', _muted),
        ]),
        SizedBox(height: 14),
        Semantics(label: 'پیشرفت هدف', value: '${_fa(goal.percent)}٪',
          child: ClipRRect(borderRadius: BorderRadius.circular(6),
            child: SizedBox(height: 8, child: ColoredBox(color: _input,
              child: Align(alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(heightFactor: 1,
                  widthFactor: goal.steps.isEmpty ? 0 : goal.done / goal.steps.length,
                  child: DecoratedBox(decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: const LinearGradient(
                      begin: Alignment.centerRight, end: Alignment.centerLeft,
                      colors: [Color(0xFF9672FF), Color(0xFF60A5FA),
                        Color(0xFF4DD4AC), Color(0xFFF2CC71)],
                      stops: [0, .35, .7, 1],
                    ),
                  )),
                ),
              ),
            )),
          )),
        SizedBox(height: 8),
        Row(children: [Text('${_fa(goal.percent)}٪', style: TextStyle(
            color: _readableAccent(color), fontWeight: FontWeight.w600, fontSize: 12)),
          SizedBox(width: 12), Expanded(child: Text(
            '${_fa(goal.done)} از ${_fa(goal.steps.length)} زیرهدف',
            textAlign: TextAlign.end, style: TextStyle(color: _muted, fontSize: 11))),
        ]),
        SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.end, spacing: 3, runSpacing: 3, children: [
          TextButton.icon(onPressed: widget.onArchive,
            icon: Icon(goal.archived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 17),
            label: Text(goal.archived ? 'برگرداندن' : 'آرشیو', style: TextStyle(fontSize: 11))),
          TextButton.icon(onPressed: widget.onDelete,
            icon: Icon(Icons.delete_outline, size: 17, color: _muted),
            label: Text('حذف', style: TextStyle(fontSize: 11, color: _muted))),
        ]),
        Divider(height: 15),
        if (goal.steps.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 10),
          child: Text('اولین قدم این هدف چیست؟', style: TextStyle(color: _muted, fontSize: 12))),
        for (final step in goal.steps) Padding(key: ObjectKey(step),
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 32, height: 42, child: Checkbox(value: step.done,
              activeColor: color, checkColor: _onAccent(color),
              side: BorderSide(color: color, width: 1.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              onChanged: (value) { step.done = value ?? false; widget.onChanged(); })),
            SizedBox(width: 4),
            Expanded(child: Padding(padding: EdgeInsets.symmetric(vertical: 9),
              child: Text(step.title, softWrap: true, style: TextStyle(fontSize: 13, height: 1.8,
                color: step.done ? _muted : _text,
                decoration: step.done ? TextDecoration.lineThrough : TextDecoration.none)))),
            SizedBox(width: 32, child: IconButton(tooltip: 'حذف زیرهدف',
              padding: EdgeInsets.zero, icon: Icon(Icons.close, size: 17, color: _muted),
              onPressed: () { goal.steps.remove(step); widget.onChanged(); })),
          ])),
        SizedBox(height: 9),
        TextField(controller: _stepTitle, maxLength: 120,
          textInputAction: TextInputAction.done, onSubmitted: (_) => _addStep(),
          onChanged: (_) { if (_error != null) setState(() => _error = null); },
          decoration: InputDecoration(hintText: 'یک زیرهدف بنویس...', errorText: _error, counterText: '')),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _addStep,
          icon: Icon(Icons.add, size: 18), label: Text('افزودن زیرهدف', style: TextStyle(fontSize: 12)))),
      ]));
  }
}

Future<String?> _chooseGoalSticker(BuildContext context, String initial) {
  var selected = initial;
  return showDialog<String>(context: context,
    builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) =>
      AlertDialog(title: _dialogTitle(dialogContext, 'استیکر هدف'),
        content: SizedBox(width: 350,
          height: (MediaQuery.sizeOf(dialogContext).height * .42).clamp(160.0, 340.0).toDouble(),
          child: LayoutBuilder(builder: (_, constraints) {
            final columns = constraints.maxWidth >= 270 ? 5 :
              (constraints.maxWidth >= 190 ? 4 : 3);
            final width = (constraints.maxWidth - (columns - 1) * 7) / columns;
            final stickers = <String, String>{'target': 'هدف',
              ..._categoryStickerNames};
            return GridView.count(crossAxisCount: columns, crossAxisSpacing: 7,
              mainAxisSpacing: 7, children: stickers.entries.map((entry) =>
                _StickerOption(sticker: entry.key, label: entry.value,
                  selected: selected == entry.key, width: width,
                  imageSize: (width - 10).clamp(20.0, 36.0).toDouble(),
                  showLabel: false, compact: true,
                  onTap: () => refresh(() => selected = entry.key))).toList());
          })),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected),
            child: Text('انتخاب استیکر'))],
      )));
}

const _goalMonthNames = <String>[
  'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
  'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
];

(int, int, int) _goalJalali(DateTime date) {
  const offsets = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy2 = date.month > 2 ? date.year + 1 : date.year;
  var days = 355666 + 365 * date.year + (gy2 + 3) ~/ 4 - (gy2 + 99) ~/ 100 +
    (gy2 + 399) ~/ 400 + date.day + offsets[date.month - 1];
  var year = -1595 + 33 * (days ~/ 12053);
  days %= 12053;
  year += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) { year += (days - 1) ~/ 365; days = (days - 1) % 365; }
  final month = days < 186 ? 1 + days ~/ 31 : 7 + (days - 186) ~/ 30;
  final day = 1 + (days < 186 ? days % 31 : (days - 186) % 30);
  return (year, month, day);
}

DateTime _goalGregorian(int year, int month, int day) {
  final jy = year + 1595;
  var days = -355668 + 365 * jy + (jy ~/ 33) * 8 + ((jy % 33 + 3) ~/ 4) + day +
    (month < 7 ? (month - 1) * 31 : (month - 7) * 30 + 186);
  var gy = 400 * (days ~/ 146097);
  days %= 146097;
  if (days > 36524) {
    gy += 100 * ((days - 1) ~/ 36524);
    days = (days - 1) % 36524;
    if (days >= 365) days++;
  }
  gy += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) { gy += (days - 1) ~/ 365; days = (days - 1) % 365; }
  var gd = days + 1;
  final lengths = [31, (gy % 4 == 0 && gy % 100 != 0) || gy % 400 == 0 ? 29 : 28,
    31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  var gm = 1;
  while (gm <= 12 && gd > lengths[gm - 1]) { gd -= lengths[gm - 1]; gm++; }
  return DateTime(gy, gm, gd);
}

int _goalMonthLength(int year, int month) {
  if (month <= 6) return 31;
  if (month <= 11) return 30;
  final start = _goalGregorian(year, 1, 1);
  final end = _goalGregorian(year + 1, 1, 1);
  final days = DateTime.utc(end.year, end.month, end.day)
    .difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  return days == 366 ? 30 : 29;
}

String _goalDateLabel(DateTime date) {
  final j = _goalJalali(date);
  return '${_fa(j.$3)} ${_goalMonthNames[j.$2 - 1]} ${_fa(j.$1)}';
}

class _GoalDeadlineDialog extends StatefulWidget {
  final DateTime? initial;
  final String title;
  final int? firstYear;
  final int? lastYear;
  const _GoalDeadlineDialog({this.initial, this.title = 'مهلت هدف', this.firstYear, this.lastYear});
  @override
  State<_GoalDeadlineDialog> createState() => _GoalDeadlineDialogState();
}
class _GoalDeadlineDialogState extends State<_GoalDeadlineDialog> {
  late int _year;
  late int _month;
  late int _day;
  @override
  void initState() {
    super.initState();
    final j = _goalJalali(widget.initial ?? DateTime.now());
    _year = j.$1; _month = j.$2; _day = j.$3;
  }
  Future<int?> _choose(String title, Map<int, String> options, int current) =>
    showDialog<int>(context: context, builder: (dialogContext) => SimpleDialog(
      title: _dialogTitle(dialogContext, title),
      children: [for (final e in options.entries) SimpleDialogOption(
        onPressed: () => Navigator.pop(dialogContext, e.key),
        child: Row(children: [Expanded(child: Text(e.value)),
          if (e.key == current) Icon(Icons.check, size: 20, color: _purple)]))],
    ));
  void _clampDay() {
    final max = _goalMonthLength(_year, _month);
    if (_day > max) _day = max;
  }
  @override
  Widget build(BuildContext context) {
    final currentYear = _goalJalali(DateTime.now()).$1;
    return AlertDialog(title: _dialogTitle(context, widget.title),
      content: SizedBox(width: 330, child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('تاریخ شمسی', style: TextStyle(color: _muted, fontSize: 12)),
          SizedBox(height: 15),
          _popupField('سال', _fa(_year), () async {
            final value = await _choose('سال', {
              for (var y = widget.firstYear ?? currentYear; y <= (widget.lastYear ?? currentYear + 2); y++) y: _fa(y),
            }, _year);
            if (mounted && value != null) setState(() { _year = value; _clampDay(); });
          }),
          SizedBox(height: 15),
          _popupField('ماه', _goalMonthNames[_month - 1], () async {
            final value = await _choose('ماه', {
              for (var m = 1; m <= 12; m++) m: _goalMonthNames[m - 1],
            }, _month);
            if (mounted && value != null) setState(() { _month = value; _clampDay(); });
          }),
          SizedBox(height: 15),
          _popupField('روز', _fa(_day), () async {
            final value = await _choose('روز', {
              for (var d = 1; d <= _goalMonthLength(_year, _month); d++) d: _fa(d),
            }, _day);
            if (mounted && value != null) setState(() => _day = value);
          }),
        ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, _goalGregorian(_year, _month, _day)),
          child: Text('انتخاب تاریخ'))],
    );
  }
}