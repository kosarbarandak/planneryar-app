part of 'planner_ui.dart';

class _WeeklyDraft54 {
  final String title, start, end, location;
  final int? day;
  const _WeeklyDraft54({this.title = '', this.start = '', this.end = '', this.location = '', this.day});
  factory _WeeklyDraft54.fromEntry(_WeeklyEntry? value) => value == null ? const _WeeklyDraft54() :
    _WeeklyDraft54(title: value.title, start: _weeklyTime(value.start),
      end: value.end == null ? '' : _weeklyTime(value.end!), location: value.location, day: value.weekday);
  Map<String, Object?> toJson() => {'title': title, 'start': start, 'end': end, 'location': location, 'day': day};
  factory _WeeklyDraft54.read(Object? value) {
    final data = _uiMap(value);
    return _WeeklyDraft54(title: _uiString(data['title'], max: 8192, empty: true),
      start: _uiString(data['start'], max: 8192, empty: true),
      end: _uiString(data['end'], max: 8192, empty: true),
      location: _uiString(data['location'], max: 8192, empty: true),
      day: data['day'] == null ? null : _uiInt(data['day'], max: 6));
  }
}

class _ReminderDraft54 {
  final String title;
  final DateTime? date;
  const _ReminderDraft54({this.title = '', this.date});
  Map<String, Object?> toJson() => {'title': title, 'date': date == null ? null : _uiDateText(date!)};
  factory _ReminderDraft54.read(Object? value) {
    final data = _uiMap(value);
    return _ReminderDraft54(title: _uiString(data['title'], max: 8192, empty: true),
      date: data['date'] == null ? null : _uiDate(data['date']));
  }
}

class _WeeklyMemory54 {
  final entries = <int, _WeeklyDraft54>{};
  final reminders = <int, _ReminderDraft54>{};
}
// Weak keys: each account/epoch has a distinct Today state. No controllers,
// State references or account credentials are retained in these values.
final _weeklyMemory54 = Expando<_WeeklyMemory54>('weekly drafts');

extension _TodayWeekly54 on _TodayPreviewState {
  _WeeklyMemory54 get _drafts54 => _weeklyMemory54[this] ??= _WeeklyMemory54();

  Map<String, Object?> _exportWeekly54() => {
    'schema': 1, 'nextEntryId': _weeklyNextId, 'nextReminderId': _reminderNextId,
    'entries': [for (final entry in _weeklyEntries) {
      'id': entry.id, 'weekday': entry.weekday, 'start': entry.start,
      'end': entry.end, 'title': entry.title, 'location': entry.location,
    }],
    'reminders': [for (final reminder in _weeklyReminders) {
      'id': reminder.id, 'title': reminder.title, 'date': _uiDateText(reminder.date),
    }],
    'entryDrafts': {for (final entry in _drafts54.entries.entries) '${entry.key}': entry.value.toJson()},
    'reminderDrafts': {for (final entry in _drafts54.reminders.entries) '${entry.key}': entry.value.toJson()},
  };

  int _draftOwner54(String key, Set<int> owners) {
    final id = int.tryParse(key);
    if (id == null || '$id' != key || id < 0 || id != 0 && !owners.contains(id)) {
      throw const FormatException('Invalid weekly draft owner.');
    }
    return id;
  }

  void _restoreWeekly54(Map<String, Object?>? data) {
    if (data == null) {
      _weeklyEntries.clear(); _weeklyReminders.clear();
      _weeklyNextId = 1; _reminderNextId = 1;
      _drafts54.entries.clear(); _drafts54.reminders.clear();
      return;
    }
    _uiSchema(data);
    final entries = <_WeeklyEntry>[];
    final entryIds = <int>{};
    var maxEntry = 0;
    for (final item in _uiList(data['entries'])) {
      final value = _uiMap(item);
      final id = _uiInt(value['id'], min: 1);
      if (!entryIds.add(id)) throw const FormatException('Duplicate weekly entry.');
      if (id > maxEntry) maxEntry = id;
      final start = _uiInt(value['start'], max: 1439);
      final end = value['end'] == null ? null : _uiInt(value['end'], max: 1440);
      if (end == start) throw const FormatException('Invalid weekly time range.');
      entries.add(_WeeklyEntry(id, _uiInt(value['weekday'], max: 6), start,
        _uiString(value['title'], max: 8192), end: end,
        location: _uiString(value['location'], max: 8192, empty: true)));
    }
    final reminders = <_DatedReminder>[];
    final reminderIds = <int>{};
    var maxReminder = 0;
    for (final item in _uiList(data['reminders'])) {
      final value = _uiMap(item);
      final id = _uiInt(value['id'], min: 1);
      if (!reminderIds.add(id)) throw const FormatException('Duplicate dated reminder.');
      if (id > maxReminder) maxReminder = id;
      reminders.add(_DatedReminder(id, _uiString(value['title'], max: 8192), _uiDate(value['date'])));
    }
    final nextEntry = _uiInt(data['nextEntryId'], min: 1);
    final nextReminder = _uiInt(data['nextReminderId'], min: 1);
    if (nextEntry <= maxEntry || nextReminder <= maxReminder) {
      throw const FormatException('Invalid weekly sequence.');
    }
    final entryDrafts = <int, _WeeklyDraft54>{};
    for (final entry in _uiMap(data['entryDrafts']).entries) {
      entryDrafts[_draftOwner54(entry.key, entryIds)] = _WeeklyDraft54.read(entry.value);
    }
    final reminderDrafts = <int, _ReminderDraft54>{};
    for (final entry in _uiMap(data['reminderDrafts']).entries) {
      reminderDrafts[_draftOwner54(entry.key, reminderIds)] = _ReminderDraft54.read(entry.value);
    }
    // Validate the complete weekly document before changing visible state.
    _weeklyEntries..clear()..addAll(entries);
    _weeklyReminders..clear()..addAll(reminders);
    _weeklyNextId = nextEntry; _reminderNextId = nextReminder;
    _drafts54.entries..clear()..addAll(entryDrafts);
    _drafts54.reminders..clear()..addAll(reminderDrafts);
  }

  void _openWeeklySchedule() {
    if (_activePage == 4) { _showPlannerPage(_weeklyReturnPage); return; }
    _weeklyReturnPage = _activePage;
    _showPlannerPage(4);
  }

  Future<void> _saveWeeklyEntry(_WeeklyEntry? entry) async {
    final id = entry?.id ?? 0;
    final draft = _drafts54.entries[id] ?? _WeeklyDraft54.fromEntry(entry);
    final result = await showDialog<_WeeklyEntry>(context: context,
      builder: (_) => _WeeklyEntryDialog(initial: entry, draft: draft,
        onDraft: (value) {
          if (mounted) changeToday50(() => _drafts54.entries[id] = value);
        }));
    if (!mounted || result == null) return;
    changeToday50(() {
      if (entry == null) { _weeklyEntries.add(result.withId(_weeklyNextId++)); }
      else {
        final index = _weeklyEntries.indexWhere((item) => item.id == entry.id);
        if (index >= 0) _weeklyEntries[index] = result.withId(entry.id);
      }
      _drafts54.entries.remove(id);
    });
  }

  Future<void> _deleteWeeklyEntry(_WeeklyEntry entry) async {
    final yes = await _confirm('حذف برنامه', '«${entry.title}» از برنامه هفتگی حذف شود؟');
    if (mounted && yes) changeToday50(() {
      _weeklyEntries.removeWhere((item) => item.id == entry.id);
      _drafts54.entries.remove(entry.id);
    });
  }

  Future<void> _saveWeeklyReminder(_DatedReminder? reminder) async {
    final id = reminder?.id ?? 0;
    final draft = _drafts54.reminders[id] ?? _ReminderDraft54(
      title: reminder?.title ?? '', date: reminder?.date);
    final result = await showDialog<_DatedReminder>(context: context,
      builder: (_) => _ReminderDialog(initial: reminder, draft: draft,
        onDraft: (value) {
          if (mounted) changeToday50(() => _drafts54.reminders[id] = value);
        }));
    if (!mounted || result == null) return;
    changeToday50(() {
      if (reminder == null) { _weeklyReminders.add(result.withId(_reminderNextId++)); }
      else {
        final index = _weeklyReminders.indexWhere((item) => item.id == reminder.id);
        if (index >= 0) _weeklyReminders[index] = result.withId(reminder.id);
      }
      _drafts54.reminders.remove(id);
    });
  }

  Future<void> _deleteWeeklyReminder(_DatedReminder reminder) async {
    final yes = await _confirm('حذف یادآوری', 'یادآوری «${reminder.title}» حذف شود؟');
    if (mounted && yes) changeToday50(() {
      _weeklyReminders.removeWhere((item) => item.id == reminder.id);
      _drafts54.reminders.remove(reminder.id);
    });
  }

  Widget _weeklyTodayPanel() {
    final entries = _weeklyEntries.where((entry) => entry.weekday == _todayIndex).toList()
      ..sort((a, b) { final order = a.start.compareTo(b.start); return order == 0 ? a.id.compareTo(b.id) : order; });
    final upcoming = _weeklyReminders.where((reminder) {
      final days = _weeklyDaysLeft(reminder.date); return days >= 0 && days <= 7;
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    return _panel('برنامه امروز', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (entries.isEmpty) Text('برای امروز برنامه هفتگی تعریف نشده است.',
        style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
      for (var i = 0; i < entries.length; i++) ...[
        if (i > 0) Divider(height: 20, color: _hairline),
        Text(entries[i].title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.8)),
        const SizedBox(height: 4), Text(_weeklyTimeRange(entries[i]),
          style: TextStyle(color: _accentText, fontSize: 11, height: 1.8)),
        if (entries[i].location.isNotEmpty) Text(entries[i].location,
          style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
      ],
      if (upcoming.isNotEmpty) ...[
        Divider(height: 24, color: _hairline),
        Row(children: [_Sticker('extra_alarm_clock', size: 23), const SizedBox(width: 7),
          const Expanded(child: Text('یادآوری های نزدیک', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)))]),
        const SizedBox(height: 9),
        for (final reminder in upcoming) Padding(padding: const EdgeInsets.only(bottom: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(reminder.title, style: const TextStyle(fontSize: 12, height: 1.8)),
            Text('${_goalDateLabel(reminder.date)} · ${_weeklyDaysLeft(reminder.date) == 0 ? 'امروز' : '${_fa(_weeklyDaysLeft(reminder.date))} روز مانده'}',
              style: TextStyle(fontSize: 10, color: _muted, height: 1.8)),
          ])),
      ],
    ]));
  }

}

const _weeklyDayNames = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];
class _WeeklyEntry {
  final int id;
  final int weekday;
  final int start;
  final int? end;
  final String title;
  final String location;
  const _WeeklyEntry(this.id, this.weekday, this.start, this.title, {this.end, this.location = ''});
  bool get overnight => end != null && end! < start;
  _WeeklyEntry withId(int value) => _WeeklyEntry(value, weekday, start, title, end: end, location: location);
}
class _DatedReminder {
  final int id;
  final String title;
  final DateTime date;
  const _DatedReminder(this.id, this.title, this.date);
  _DatedReminder withId(int value) => _DatedReminder(value, title, date);
}
int? _weeklyParseTime(String text, {bool allow24 = false}) {
  var clean = text.trim();
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    clean = clean.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
  }
  for (final separator in ['：', '.', '/', '،', '٫']) { clean = clean.replaceAll(separator, ':'); }
  clean = clean.replaceAll(RegExp(r'\s+'), '');
  final match = RegExp(r'^(\d{1,2})(?::(\d{1,2}))?$').firstMatch(clean);
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2) ?? '0');
  if (minute > 59 || hour > 24 || hour == 24 && (!allow24 || minute != 0)) return null;
  return hour * 60 + minute;
}
String _weeklyTime(int minutes) => _fa('${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}');
String _weeklyTimeRange(_WeeklyEntry entry) => entry.end == null ? _weeklyTime(entry.start) :
  '${_weeklyTime(entry.start)} تا ${_weeklyTime(entry.end!)}${entry.overnight ? ' (روز بعد)' : ''}';
int _weeklyDaysLeft(DateTime date) => _progressDate(date).difference(_progressDate(DateTime.now())).inDays;

class _WeeklySchedulePage extends StatefulWidget {
  final List<_WeeklyEntry> entries;
  final List<_DatedReminder> reminders;
  final Future<void> Function(_WeeklyEntry?) onSaveEntry;
  final Future<void> Function(_WeeklyEntry) onDeleteEntry;
  final Future<void> Function(_DatedReminder?) onSaveReminder;
  final Future<void> Function(_DatedReminder) onDeleteReminder;
  final VoidCallback onBack;
  const _WeeklySchedulePage({super.key, required this.entries, required this.reminders,
    required this.onSaveEntry, required this.onDeleteEntry,
    required this.onSaveReminder, required this.onDeleteReminder, required this.onBack});
  @override
  State<_WeeklySchedulePage> createState() => _WeeklySchedulePageState();
}
class _WeeklySchedulePageState extends State<_WeeklySchedulePage> {
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  Widget _box(Widget child) => Container(margin: const EdgeInsets.only(bottom: 15),
    padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: _surface,
      borderRadius: BorderRadius.circular(19), border: Border.all(color: _border)), child: child);
  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final today = (DateTime.now().weekday + 1) % 7;
    final reminders = List<_DatedReminder>.of(widget.reminders)..sort((a, b) {
      final order = a.date.compareTo(b.date); return order == 0 ? a.id.compareTo(b.id) : order;
    });
    return SingleChildScrollView(controller: _scroll, padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 728),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [_Sticker('extra_calendar', size: 29), const SizedBox(width: 8),
            const Expanded(child: Text('برنامه هفتگی', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
            TextButton(onPressed: widget.onBack,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 5), minimumSize: const Size(0, 36)),
              child: const Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
                Icon(Icons.arrow_back_rounded, size: 16, textDirection: TextDirection.ltr), SizedBox(width: 5),
                Text('بازگشت', textDirection: TextDirection.rtl, style: TextStyle(fontSize: 11)),
              ])) ]),
          const SizedBox(height: 7), Text('برای کلاس، کار و قرارهایت جا باز کن.',
            style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
          Text('برنامه ها، یادآوری ها و متن های ناتمام در اطلاعات محلی حساب ثبت می شوند.',
            style: TextStyle(fontSize: 10, height: 1.8, color: _accentText)),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: () => widget.onSaveEntry(null),
            style: FilledButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.add, size: 19), label: const Text('برنامه جدید')),
          const SizedBox(height: 15),
          if (widget.entries.isEmpty) _box(Column(children: [_Sticker('extra_memo', size: 32),
            const SizedBox(height: 9), Text('هنوز برنامه ای نداری؛ اولین برنامه هفتگی ات را بساز.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.8, color: _muted))])),
          for (var day = 0; day < 7; day++) Builder(builder: (_) {
            final list = widget.entries.where((entry) => entry.weekday == day).toList()
              ..sort((a, b) { final order = a.start.compareTo(b.start); return order == 0 ? a.id.compareTo(b.id) : order; });
            if (list.isEmpty) return const SizedBox.shrink();
            final color = _weekdayColors[day];
            return _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Container(width: 4, height: 18, decoration: BoxDecoration(color: color,
                borderRadius: BorderRadius.circular(3))), const SizedBox(width: 8),
                Expanded(child: Text(_weeklyDayNames[day], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                if (day == today) Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(color: _purple.withAlpha(25), borderRadius: BorderRadius.circular(8)),
                  child: Text('امروز', style: TextStyle(color: _accentText, fontSize: 10))),
              ]), const SizedBox(height: 13),
              for (var i = 0; i < list.length; i++) ...[
                if (i != 0) Divider(height: 22, color: _hairline),
                Text(_weeklyTimeRange(list[i]), style: TextStyle(color: _readableAccent(color), fontSize: 12, height: 1.8)),
                const SizedBox(height: 5), Text(list[i].title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.8)),
                if (list[i].location.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.place_outlined, size: 15, color: _muted), const SizedBox(width: 4),
                    Expanded(child: Text(list[i].location, style: TextStyle(color: _muted, fontSize: 11, height: 1.8)))])),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(tooltip: 'ویرایش برنامه', visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => widget.onSaveEntry(list[i])),
                  IconButton(tooltip: 'حذف برنامه', visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline, size: 18, color: _muted), onPressed: () => widget.onDeleteEntry(list[i])),
                ]),
              ],
            ]));
          }),
          const SizedBox(height: 7),
          _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [_Sticker('extra_alarm_clock', size: 26), const SizedBox(width: 8),
              const Expanded(child: Text('یادآوری ها', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)))]),
            const SizedBox(height: 7), Text('یادآوری های تاریخ دار از هفت روز قبل در صفحه امروز دیده می شوند. این بخش اعلان سیستم نیست.',
              style: TextStyle(color: _muted, fontSize: 11, height: 1.8)), const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: () => widget.onSaveReminder(null),
              icon: const Icon(Icons.add, size: 18), label: const Text('یادآوری جدید', style: TextStyle(fontSize: 12))),
            const SizedBox(height: 10),
            if (reminders.isEmpty) Text('هنوز یادآوری ثبت نکرده ای.', style: TextStyle(color: _muted, fontSize: 12, height: 1.8)),
            for (final reminder in reminders) Padding(padding: const EdgeInsets.only(top: 11),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(reminder.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.8)),
                const SizedBox(height: 5), Text(_goalDateLabel(reminder.date), style: TextStyle(color: _muted, fontSize: 11)),
                const SizedBox(height: 5), Text(_weeklyDaysLeft(reminder.date) < 0 ? 'تاریخش گذشته' :
                  _weeklyDaysLeft(reminder.date) == 0 ? 'امروز' : '${_fa(_weeklyDaysLeft(reminder.date))} روز مانده',
                  style: TextStyle(fontSize: 11, color: _weeklyDaysLeft(reminder.date) < 0 ? _muted : _accentText)),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  IconButton(tooltip: 'ویرایش یادآوری', visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => widget.onSaveReminder(reminder)),
                  IconButton(tooltip: 'حذف یادآوری', visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline, size: 18, color: _muted), onPressed: () => widget.onDeleteReminder(reminder)),
                ]), Divider(height: 6, color: _hairline),
              ])),
          ])),
        ]),
      )));
  }
}

class _WeeklyEntryDialog extends StatefulWidget {
  final _WeeklyEntry? initial;
  final _WeeklyDraft54 draft;
  final ValueChanged<_WeeklyDraft54> onDraft;
  const _WeeklyEntryDialog({this.initial, required this.draft, required this.onDraft});
  @override
  State<_WeeklyEntryDialog> createState() => _WeeklyEntryDialogState();
}
class _WeeklyEntryDialogState extends State<_WeeklyEntryDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _start;
  late final TextEditingController _end;
  late final TextEditingController _location;
  int? _day;
  String? _dayError;
  bool _submitted54 = false;
  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    _title = TextEditingController(text: draft.title);
    _start = TextEditingController(text: draft.start);
    _end = TextEditingController(text: draft.end);
    _location = TextEditingController(text: draft.location);
    _day = draft.day;
    for (final controller in [_title, _start, _end, _location]) { controller.addListener(_draftChanged54); }
  }
  @override
  void dispose() { _title.dispose(); _start.dispose(); _end.dispose(); _location.dispose(); super.dispose(); }
  void _draftChanged54() {
    if (!_submitted54) widget.onDraft(_WeeklyDraft54(title: _title.text,
      start: _start.text, end: _end.text, location: _location.text, day: _day));
  }
  Future<void> _pickDay() async {
    final value = await showDialog<int>(context: context, builder: (dialogContext) => SimpleDialog(
      title: _dialogTitle(dialogContext, 'روز هفته'), children: [
        for (var i = 0; i < 7; i++) SimpleDialogOption(onPressed: () => Navigator.pop(dialogContext, i),
          child: Row(children: [Expanded(child: Text(_weeklyDayNames[i])),
            if (_day == i) Icon(Icons.check, color: _purple, size: 20)])),
      ]));
    if (mounted && value != null) {
      setState(() { _day = value; _dayError = null; });
      _draftChanged54();
    }
  }
  void _submit() {
    final valid = _form.currentState!.validate();
    if (_day == null) setState(() => _dayError = 'روز هفته را انتخاب کن.');
    if (!valid || _day == null) return;
    _submitted54 = true;
    Navigator.pop(context, _WeeklyEntry(widget.initial?.id ?? 0, _day!,
      _weeklyParseTime(_start.text)!, _title.text.trim(),
      end: _end.text.trim().isEmpty ? null : _weeklyParseTime(_end.text, allow24: true),
      location: _location.text.trim()));
  }
  Widget _timeField(bool end) => TextFormField(controller: end ? _end : _start, maxLength: 32,
    keyboardType: TextInputType.datetime, textDirection: TextDirection.ltr, textAlign: TextAlign.center,
    decoration: InputDecoration(labelText: end ? 'پایان (اختیاری)' : 'شروع', hintText: end ? '10:00' : '08:00', counterText: ''),
    validator: (text) {
      final value = (text ?? '').trim();
      if (end && value.isEmpty) return null;
      final minutes = _weeklyParseTime(value, allow24: end);
      if (minutes == null) return 'مثل ۰۸:۰۰ بنویس.';
      if (end && minutes == _weeklyParseTime(_start.text)) return 'شروع و پایان یکسان نباشند.';
      return null;
    });
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: _dialogTitle(context, widget.initial == null ? 'برنامه جدید' : 'ویرایش برنامه'),
    content: SizedBox(width: 380, child: SingleChildScrollView(child: Form(key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'عنوان برنامه'),
          validator: (text) => (text ?? '').trim().isEmpty ? 'عنوان را بنویس.' : null),
        const SizedBox(height: 9), _popupField('روز هفته', _day == null ? 'انتخاب روز' : _weeklyDayNames[_day!], _pickDay),
        if (_dayError != null) Padding(padding: const EdgeInsets.only(top: 6),
          child: Text(_dayError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11))),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (_, constraints) => constraints.maxWidth >= 280 ?
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: _timeField(false)),
            const SizedBox(width: 10), Expanded(child: _timeField(true))]) :
          Column(children: [_timeField(false), const SizedBox(height: 16), _timeField(true)])),
        const SizedBox(height: 8), Text('ساعت ۲۴ ساعته است. پایان زودتر از شروع، روز بعد حساب می شود.',
          style: TextStyle(color: _muted, fontSize: 10, height: 1.8)),
        const SizedBox(height: 14), TextFormField(controller: _location, maxLength: 60,
          decoration: const InputDecoration(labelText: 'مکان (اختیاری)')),
      ])))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: _submit, child: Text(widget.initial == null ? 'افزودن برنامه' : 'اعمال تغییرات'))]);
}

class _ReminderDialog extends StatefulWidget {
  final _DatedReminder? initial;
  final _ReminderDraft54 draft;
  final ValueChanged<_ReminderDraft54> onDraft;
  const _ReminderDialog({this.initial, required this.draft, required this.onDraft});
  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}
class _ReminderDialogState extends State<_ReminderDialog> {
  late final TextEditingController _title;
  DateTime? _date;
  String? _error;
  bool _submitted54 = false;
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.draft.title); _date = widget.draft.date;
    _title.addListener(_draftChanged54);
  }
  void _draftChanged54() {
    if (!_submitted54) widget.onDraft(_ReminderDraft54(title: _title.text, date: _date));
  }
  @override
  void dispose() { _title.dispose(); super.dispose(); }
  Future<void> _pickDate() async {
    final date = await showDialog<DateTime>(context: context,
      builder: (_) => _GoalDeadlineDialog(initial: _date, title: 'تاریخ یادآوری'));
    if (mounted && date != null) {
      setState(() { _date = date; _error = null; });
      _draftChanged54();
    }
  }
  void _submit() {
    if (_title.text.trim().isEmpty || _date == null) {
      setState(() => _error = _title.text.trim().isEmpty ? 'عنوان یادآوری را بنویس.' : 'تاریخ یادآوری را انتخاب کن.'); return;
    }
    _submitted54 = true;
    Navigator.pop(context, _DatedReminder(widget.initial?.id ?? 0, _title.text.trim(), _date!));
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: _dialogTitle(context, widget.initial == null ? 'یادآوری جدید' : 'ویرایش یادآوری'),
    content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'عنوان یادآوری')),
        const SizedBox(height: 12), OutlinedButton.icon(onPressed: _pickDate,
          icon: const Icon(Icons.calendar_month_outlined, size: 18),
          label: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(_date == null ? 'انتخاب تاریخ شمسی' : _goalDateLabel(_date!),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.7)))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 11, height: 1.8))),
      ]))),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
      FilledButton(onPressed: _submit, child: const Text('ثبت یادآوری'))]);
}