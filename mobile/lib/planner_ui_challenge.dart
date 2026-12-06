part of 'planner_ui.dart';

// File 59 of 65. The challenge tracker: attempts of a 75-day personal
// challenge, one record per day and one attempt history, attached to the real
// stored document of the account through file 48.
//
// What this file owns and what it does not:
//  * One document, PlannerArea.challenge id 'state'. Every attempt, every day
//    record and the selected day live in it, so a second device sees the same
//    history after sync and nothing lives only in this run.
//  * The rules are the accepted personal rules of this project, not the
//    official 75 Hard rules. Water is eight glasses and neither exercise needs
//    forty-five minutes. The page says so in words.
//  * Nothing is done for the user: no automatic failure, no automatic restart,
//    no coaching, no photo, no location, no date guessed from another page.
//  * The water counter of the today page is never written from here and never
//    added up twice: this page records that the rule was done, it does not
//    measure water and it does not send a number back.
//  * Turning the feature off only hides the page. Attempts and records are not
//    deleted and come back when it is turned on again.
//
// The accepted look is unchanged: the same two tabs, the 75-day path, the six
// rule tiles, the attempt history and the safety notice.

// ---- rules: the accepted titles and descriptions, unchanged ----
//
// The id of a task is the key of the record, the title is what the user reads.
// No id, title or description is renamed, merged or reordered here.

const _challengeTasks59 = <(String, String, String)>[
  ('diet', 'برنامه غذایی', 'برنامه غذایی انتخابی خودم؛ بدون الکل و وعده تقلبی'),
  ('outdoor', 'تمرین توی فضای باز', 'تمرین امروز در فضای باز'),
  ('second', 'تمرین ورزشی', 'انجام تمرین ورزشی امروز'),
  ('water', 'آب', '۸ لیوان آب در روز'),
  ('read', 'مطالعه', '۱۰ صفحه کتاب غیرداستانی با موضوع رشد شخصی؛ نه کتاب صوتی'),
  ('photo', 'عکس پیشرفت', 'عکس امروز را خارج از برنامه گرفته ام؛ اینجا فقط انجامش ثبت می شود'),
];

// The sticker of each task. These names already exist in the accepted sticker
// data; this page never invents a sticker.
const _challengeImages59 = <String, String>{
  'diet': 'food',
  'outdoor': 'walk',
  'second': 'extra_bicycle',
  'water': 'water',
  'read': 'book',
  'photo': 'extra_camera',
};

const _challengeIds59 = <String>[
  'diet',
  'outdoor',
  'second',
  'water',
  'read',
  'photo',
];

// Every attempt is 75 days long. The last day is day seventy-five.
const _challengeDays59 = 75;

// ---- models and the document shape ----
//
// A day holds the ids of the rules that were done plus one note. An attempt
// holds its days and its status. This whole block has no widget, no file and no
// network in it, so the storage rules below can be checked on their own.

class _ChDay59 {
  final done = <String>{};
  String note = '';

  bool get recorded => done.isNotEmpty || note.trim().isNotEmpty;
  bool get complete => _challengeIds59.every(done.contains);

  _ChDay59 copy() => _ChDay59()
    ..note = note
    ..done.addAll(done);
}

class _ChAttempt59 {
  final int id;
  final DateTime start;
  final String diet;
  final days = <String, _ChDay59>{};
  String status = 'active';
  DateTime? closed;

  _ChAttempt59(this.id, this.start, this.diet);

  DateTime get end => start.add(const Duration(days: _challengeDays59 - 1));

  DateTime get limit => start.add(const Duration(days: _challengeDays59));

  int get completed => days.values.where((day) => day.complete).length;

  // The run of complete days that starts on day one and is not broken yet.
  int get consecutive {
    var count = 0;
    for (var index = 0; index < _challengeDays59; index++) {
      if (days[_challengeKey59(start.add(Duration(days: index)))]?.complete != true) break;
      count++;
    }
    return count;
  }

  _ChAttempt59 copy() {
    final result = _ChAttempt59(id, start, diet)
      ..status = status
      ..closed = closed;
    for (final entry in days.entries) {
      result.days[entry.key] = entry.value.copy();
    }
    return result;
  }
}

class _ChStored59 {
  final List<_ChAttempt59> attempts;
  final String selected;
  final int nextId;

  const _ChStored59(this.attempts, this.selected, this.nextId);
}

// A document that contradicts its own rules. Refused, never half applied.
class _ChRefusal59 implements Exception {
  final String reason;
  const _ChRefusal59(this.reason);

  @override
  String toString() => reason;
}

// ---- dates ----
//
// A day is written like every other stored page of the project: yyyy-mm-dd in
// UTC. A moment is never stored, so a day cannot be confused with a time.

String _challengeKey59(DateTime day) =>
    _uiDateText(DateTime.utc(day.year, day.month, day.day));

bool _challengeValidDay59(String key) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (match == null) return false;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
    return false;
  }
  final value = DateTime.utc(year, month, day);
  return value.month == month && value.day == day;
}

// The number of a day inside its attempt, counting from one.
int _challengeNumber59(_ChAttempt59 attempt, DateTime day) =>
    _progressDate(day).difference(attempt.start).inDays + 1;

String _challengeStatus59(String status) =>
    const {
      'active': 'در جریان',
      'restart': 'شروع دوباره',
      'stopped': 'متوقف شده',
      'complete': '۷۵ روز کامل',
    }[status] ??
    'نامشخص';

// The one-line state of a day, used by the path and by the history dialog.
String _challengeDayState59(_ChDay59? day) {
  if (day == null) return 'ثبت نشده';
  if (day.complete) return 'همه موارد ثبت شده';
  if (day.recorded) return 'ثبت ناقص';
  return 'ثبت نشده';
}

String _challengeDigest59(_ChAttempt59 attempt) {
  final count = attempt.days.values.where((day) => day.recorded).length;
  return '${_fa(attempt.completed)} روز کامل · ${_fa(count)} روز با ثبت';
}

// ---- storage ----
//
// One document for the account: PlannerArea.challenge id 'state'. It holds the
// attempts in the order they were started, the selected day and the next id.
// The document is the only source of challenge data.

Map<String, Object?> _challengeEncode59({
  required List<_ChAttempt59> attempts,
  required String selected,
  required int nextId,
}) {
  return <String, Object?>{
    'schema': 1,
    'nextId': nextId,
    'selected': selected,
    'attempts': [
      for (final attempt in attempts)
        <String, Object?>{
          'id': attempt.id,
          'start': _challengeKey59(attempt.start),
          'diet': attempt.diet,
          'status': attempt.status,
          'closed': attempt.closed == null ? null : _challengeKey59(attempt.closed!),
          'days': <String, Object?>{
            for (final key in (attempt.days.keys.toList()..sort()))
              if (attempt.days[key]!.recorded)
                key: <String, Object?>{
                  // Always the rule order, so the same record always encodes to
                  // the same text and a saved payload can be compared with it.
                  'done': <String>[
                    for (final id in _challengeIds59)
                      if (attempt.days[key]!.done.contains(id)) id,
                  ],
                  'note': attempt.days[key]!.note,
                },
          },
        },
    ],
  };
}

_ChStored59 _challengeDecode59(Map<String, Object?> data) {
  _uiSchema(data);
  final nextId = _uiInt(data['nextId'], min: 1);
  // An empty selection is a valid document: nothing has been picked yet.
  final selected = _uiString(data['selected'], max: 10, empty: true);
  if (selected.isNotEmpty && !_challengeValidDay59(selected)) {
    throw const FormatException('Invalid selected day.');
  }
  final attempts = <_ChAttempt59>[];
  final ids = <int>{};
  var activeCount = 0;
  for (final item in _uiList(data['attempts'])) {
    if (attempts.length >= 60) throw const FormatException('Too many attempts.');
    final value = _uiMap(item);
    final id = _uiInt(value['id'], min: 1);
    if (!ids.add(id)) throw const FormatException('Duplicate attempt ID.');
    final startKey = _uiString(value['start'], max: 10);
    if (!_challengeValidDay59(startKey)) throw const FormatException('Invalid attempt start.');
    final start = _progressDate(DateTime.parse(startKey));
    final diet = _uiString(value['diet'], max: 200, empty: true);
    final status = _uiString(value['status'], max: 10);
    if (!const {'active', 'restart', 'stopped', 'complete'}.contains(status)) {
      throw const FormatException('Unknown attempt status.');
    }
    final closedValue = value['closed'];
    final closedKey = closedValue == null ? null : _uiString(closedValue, max: 10);
    if (closedKey != null && !_challengeValidDay59(closedKey)) {
      throw const FormatException('Invalid closing day.');
    }
    final closed = closedKey == null ? null : _progressDate(DateTime.parse(closedKey));
    if (status == 'active' && closed != null) {
      throw const FormatException('An active attempt cannot be closed.');
    }
    if (status != 'active' && closed == null) {
      throw const FormatException('A closed attempt needs its closing day.');
    }
    // The closing day is never before the start. It is allowed to fall after
    // the seventy-fifth day, because stopping an attempt that has run past its
    // window is a real action; refusing it here would make the record
    // unreadable the next time the page opens.
    if (closed != null && closed.isBefore(start)) {
      throw const FormatException('The closing day is before the start.');
    }
    if (status == 'active') {
      activeCount++;
      if (activeCount > 1) throw const FormatException('Two active attempts.');
    }
    final attempt = _ChAttempt59(id, start, diet)
      ..status = status
      ..closed = closed;
    final days = _uiMap(value['days']);
    for (final entry in days.entries) {
      final key = entry.key;
      if (!_challengeValidDay59(key)) throw const FormatException('Invalid stored day.');
      final day = _progressDate(DateTime.parse(key));
      final number = day.difference(start).inDays + 1;
      if (number < 1 || number > _challengeDays59) {
        throw const FormatException('A stored day is outside its attempt.');
      }
      if (attempt.days.containsKey(key)) throw const FormatException('Duplicate stored day.');
      final record = _uiMap(entry.value);
      final stored = _ChDay59()..note = _uiString(record['note'], max: 500, empty: true);
      for (final done in _uiList(record['done'])) {
        final task = _uiString(done, max: 20);
        if (!_challengeIds59.contains(task)) {
          throw const FormatException('Unknown rule in a stored day.');
        }
        if (!stored.done.add(task)) throw const FormatException('Duplicate rule in one day.');
      }
      if (stored.recorded) attempt.days[key] = stored;
    }
    if (status == 'complete' && attempt.consecutive != _challengeDays59) {
      throw const FormatException('An attempt is complete without seventy-five consecutive days.');
    }
    attempts.add(attempt);
  }
  var highest = nextId;
  for (final id in ids) {
    if (id >= highest) highest = id + 1;
  }
  return _ChStored59(attempts, selected, highest);
}

// A storage failure is not a refusal: the values stay and the pending payload
// is retried by the binding.
String _challengeFailure59(Object error) {
  if (error is _ChRefusal59) return error.reason;
  if (error is PlannerConcurrentWrite) {
    return 'نسخه ذخیره شده عوض شد. اطلاعات دوباره خوانده می شود؛ اگر تغییرت را می بینی دوباره ثبت نکن.';
  }
  return 'ثبت در حافظه دستگاه انجام نشد. تغییر قبلی حفظ شده و بعدا دوباره تلاش می شود.';
}


// ---- the page ----

class _ChallengePage59 extends StatefulWidget {
  final VoidCallback onBack;
  final bool enabled;
  final VoidCallback onEnable;

  const _ChallengePage59({
    super.key,
    required this.onBack,
    required this.enabled,
    required this.onEnable,
  });

  @override
  State<_ChallengePage59> createState() => _ChallengePage59State();
}

class _ChallengePage59State extends State<_ChallengePage59> with _StoredPage<_ChallengePage59> {
  final _scroll = ScrollController();
  final _note = TextEditingController();
  final _noteFocus = FocusNode();

  // The data being edited. It is replaced only by a whole snapshot, never
  // edited in place by a failed operation.
  var _attempts = <_ChAttempt59>[];
  var _nextId = 1;
  String? _selected;
  int _tab = 0;

  bool _busy = false;
  String? _busyLabel;
  bool _disposed = false;

  DateTime get _today => _progressDate(DateTime.now());

  _ChAttempt59? get _current {
    for (final attempt in _attempts) {
      if (attempt.status == 'active') return attempt;
    }
    return null;
  }

  DateTime? get _selectedDay {
    final text = _selected;
    if (text == null) return null;
    if (!_challengeValidDay59(text)) return null;
    final day = _progressDate(DateTime.parse(text));
    return day.isAfter(_today) ? null : day;
  }

  _ChDay59? get _day {
    final attempt = _current;
    final day = _selectedDay;
    if (attempt == null || day == null) return null;
    return attempt.days[_challengeKey59(day)];
  }

  bool get _canEdit => _current != null && _selectedDay != null;

  _ChAttempt59? _attemptOf(int id) {
    for (final attempt in _attempts) {
      if (attempt.id == id) return attempt;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _scroll.dispose();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // -------------------------------------------------------------------------
  // Storage: one document through the ordinary path of file 48
  // -------------------------------------------------------------------------

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(session: session, area: PlannerArea.challenge, onChange: storageRedraw),
  ];

  @override
  List<Map<String, Object?>> exportStoredValues() => [
    _challengeEncode59(attempts: _attempts, selected: _selected ?? _challengeKey59(_today), nextId: _nextId),
  ];

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    final data = values.single;
    if (data == null) {
      _adopt59(const _ChStored59([], '', 1));
      _scheduleView59();
      return;
    }
    _adopt59(_challengeDecode59(data));
    _scheduleView59();
  }

  void _adopt59(_ChStored59 stored) {
    _attempts = [for (final attempt in stored.attempts) attempt.copy()];
    _nextId = stored.nextId;
    _selected = stored.selected.isEmpty ? null : stored.selected;
  }

  // The selected day and the note field follow the current attempt. A day the
  // page cannot show is replaced by today, never shown as a stale number.
  //
  // The note field is refreshed while the user is not typing in it. The field
  // already holds that text (and its cursor) while it is focused, so this only
  // touches the field that was left behind by another day or by another page.
  // It runs on the frame that follows a write, never inside build.
  void _keepView59() {
    final current = _current;
    if (current != null && (_selected == null || _selectedDay == null)) {
      _selected = _challengeKey59(_today);
    }
    if (_noteFocus.hasFocus) return;
    final text = _days59()[_selected]?.note ?? '';
    if (_note.text != text) {
      _note.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  // Called after a change, never during build: assigning a controller or a
  // field while the tree is being built is not allowed.
  void _scheduleView59() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(_keepView59);
    });
  }

  Map<String, _ChDay59> _days59() => _current?.days ?? <String, _ChDay59>{};

  _ChStored59 _snapshot59() => _ChStored59(
    [for (final attempt in _attempts) attempt.copy()],
    _selected ?? _challengeKey59(_today),
    _nextId,
  );

  /// Applies one change to the challenge document and reports honestly.
  ///
  /// The whole snapshot is copied first and restored if anything refuses, so a
  /// refused change leaves no half record. A storage failure keeps the applied
  /// values: the pending payload stays in the binding and the next flush
  /// retries exactly that payload, so a change is never applied twice.
  Future<bool> _commit59(String label, void Function() mutate, {String? success}) async {
    if (_disposed || !mounted) return false;
    if (_busy) return false;
    // Resolve the session before any await: no context is used across an async
    // gap, and a page that lost its scope stores nothing.
    final _UiSession session;
    try {
      session = _PlannerScope.of(context);
    } on StateError {
      return false;
    }
    _busy = true;
    _busyLabel = label;
    storageRedraw();
    final rollback = _snapshot59();
    try {
      mutate();
      await flushStored();
      final stored = await session.controller.readState(PlannerArea.challenge);
      if (stored == null ||
          plannerCanonicalJson(stored.data) !=
              plannerCanonicalJson(_challengeEncode59(
                attempts: _attempts,
                selected: _selected ?? _challengeKey59(_today),
                nextId: _nextId,
              ))) {
        throw const _ChRefusal59(
          'ذخیره تایید نشد؛ تغییر در صف ماند و دوباره تلاش می شود.',
        );
      }
      if (success != null && mounted) _notice(success);
      return true;
    } on _ChRefusal59 catch (refusal) {
      _adopt59(rollback);
      if (mounted) {
        _scheduleView59();
        _notice(refusal.reason);
      }
      return false;
    } on FormatException {
      _adopt59(rollback);
      if (mounted) {
        _scheduleView59();
        _notice('این تغییر با ساختار دفتر چالش سازگار نیست؛ ثبت نشد.');
      }
      return false;
    } catch (error) {
      // The store did not confirm. Keep the applied values and say so.
      if (mounted) _notice(_challengeFailure59(error));
      return false;
    } finally {
      _busy = false;
      _busyLabel = null;
      if (mounted) storageRedraw();
    }
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Future<bool> _confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: _dialogTitle(dialogContext, title),
          content: SingleChildScrollView(
            child: Text(text, style: const TextStyle(fontSize: 12, height: 1.9)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تایید'),
            ),
          ],
        ),
      ) ??
      false;

  // Selecting a day is a local act. Nothing about it belongs to the stored
  // record, so tapping the path never writes to the document and never waits.
  void _select(DateTime date) {
    final current = _current;
    final day = _progressDate(date);
    if (current == null || day.isAfter(_today)) return;
    final number = _challengeNumber59(current, day);
    if (number < 1 || number > _challengeDays59) {
      _notice('این روز خارج از بازه هفتاد و پنج روزه همین تلاش است.');
      return;
    }
    setState(() {
      _selected = _challengeKey59(day);
      final text = _days59()[_selected]?.note ?? '';
      _note.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  }

  // The diet question is a plain form of this file. The generic money form of
  // file 56 validates a numeric field and reads its initial value as rial, so
  // it is not used for a free text answer here; nothing about the money
  // contract is touched by this page.
  Future<String?> _askDiet() async => showDialog<String>(
    context: context,
    builder: (_) => const _ChallengeDiet59(),
  );

  Future<void> _start() async {
    final previous = _current;
    if (previous != null && previous.start == _today) {
      _notice('شروع فعلی برای امروز است؛ همان ثبت ها را اصلاح کن. شروع دوباره از روز بعد ممکن است.');
      return;
    }
    if (!await _confirm(
      previous != null ? 'شروع دوباره از روز ۱' : 'قبل از شروع چالش ۷۵ روزه',
      'این چالش ۷۵ روز پیوسته دارد. اگر واقعا یکی از قوانین روز را انجام ندادی، طبق مدل اصلی باید از روز ۱ شروع کنی؛ برنامه ثبت نشده را خودکار شکست حساب نمی کند.\n\n'
      'دو تمرین روزانه و مقدار ثابت آب برای همه مناسب نیستند. پیش از شروع درباره مناسب بودن چالش با پزشک مشورت کن؛ برای گرفتن تیک، خودت را مجبور به نوشیدن آب یا تمرین ناایمن نکن. در صورت خطر، ایمنی و توقف مهم تر از تکمیل چالش است.\n\n'
      'عکس ها در این نسخه گرفته یا نگهداری نمی شوند. ثبت ها در همین حساب ذخیره می شوند و با ورود به همان حساب روی ویندوز هم دیده می شوند.\n\n'
      'با تایید، قوانین را خوانده ای؛ این تایید به معنی تایید پزشکی نیست.'
      '${previous != null ? '\nشروع قبلی با تمام ثبت هایش در سابقه باقی می ماند.' : ''}',
    )) {
      return;
    }
    if (!mounted) return;
    final answer = await _askDiet();
    if (!mounted || answer == null) return;
    final diet = answer.trim();
    if (diet.length > 200) {
      _notice('عنوان برنامه غذایی حداکثر دویست نویسه است.');
      return;
    }
    final ok = await _commit59('شروع چالش', () {
      final previousActive = _current;
      if (previousActive != null) {
        previousActive
          ..status = 'restart'
          ..closed = _today;
      }
      final attempt = _ChAttempt59(_nextId, _today, diet);
      _nextId = _nextId + 1;
      _attempts.add(attempt);
      _selected = _challengeKey59(_today);
      _tab = 0;
    }, success: 'شروع چالش ثبت شد.');
    if (ok && mounted) _scheduleView59();
  }

  Future<void> _stop() async {
    final current = _current;
    if (current == null || current.status != 'active') return;
    if (!await _confirm(
      'توقف چالش',
      'چالش متوقف شود؟ سابقه و ثبت ها در همین حساب حفظ می شوند. توقف باعث حذف داده یا پیام سرزنش نمی شود.',
    )) {
      return;
    }
    if (!mounted) return;
    await _commit59('توقف چالش', () {
      final live = _current;
      if (live == null) return;
      live
        ..status = 'stopped'
        ..closed = _today;
    }, success: 'چالش متوقف شد.');
  }

  Future<void> _finish() async {
    final current = _current;
    if (current == null || current.status != 'active' || current.consecutive != _challengeDays59) {
      return;
    }
    if (!await _confirm(
      'پایان چالش ۷۵ روزه',
      'تایید می کنی قوانین هر ۷۵ روز را انجام داده ای؟ بعد از تایید، این تلاش به عنوان کامل شده در سابقه ثبت می شود.',
    )) {
      return;
    }
    if (!mounted) return;
    await _commit59('پایان چالش', () {
      final live = _current;
      if (live == null) return;
      live
        ..status = 'complete'
        ..closed = _today;
    }, success: 'پایان چالش ثبت شد.');
  }

  // The attempt is found again by id, so a re-read between the tap and the
  // write can never toggle the wrong attempt. The flip itself is decided when
  // it is applied, not when the tile was tapped.
  //
  // A check or a note is written through the ordinary stored path of file 48:
  // setState captures the whole document, the binding keeps the pending
  // payload and persists it, retrying it if the device is busy. A tap is
  // therefore never dropped because another write is still running, and a
  // failed write is never applied twice.
  void _toggle(String task) {
    final current = _current;
    final day = _selectedDay;
    if (current == null || day == null || !_challengeIds59.contains(task)) return;
    final id = current.id;
    final key = _challengeKey59(day);
    setState(() {
      final live = _attemptOf(id);
      if (live == null || live.status != 'active') return;
      final record = live.days.putIfAbsent(key, _ChDay59.new);
      if (!record.done.remove(task)) record.done.add(task);
      if (!record.recorded) live.days.remove(key);
    });
  }

  void _noteChanged(String value) {
    final current = _current;
    final day = _selectedDay;
    if (current == null || day == null) return;
    final id = current.id;
    final key = _challengeKey59(day);
    final text = value.length > 500 ? value.substring(0, 500) : value;
    setState(() {
      final live = _attemptOf(id);
      if (live == null || live.status != 'active') return;
      final record = live.days.putIfAbsent(key, _ChDay59.new)..note = text;
      if (!record.recorded) live.days.remove(key);
    });
  }

  // -------------------------------------------------------------------------
  // Small view helpers. They are private to this page and reuse only helpers
  // that already exist in files 48, 51, 52 and 56; nothing accepted is
  // redefined.
  // -------------------------------------------------------------------------

  Widget _hint(String text) => Text(
    text,
    style: TextStyle(color: _muted, fontSize: 11, height: 1.9),
  );

  Widget _box(String title, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  // ---- rules ----

  Widget _rules() => _box(
    'قوانین و نکته های مهم',
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('قوانین چالش ۷۵ روزه شخصی', style: TextStyle(fontSize: 12)),
      subtitle: _hint('قبل از شروع بخوان؛ این صفحه برنامه تمرینی یا درمانی نیست.'),
      children: [
        for (final task in _challengeTasks59)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Sticker(_challengeImages59[task.$1]!, size: 25),
                const SizedBox(width: 8),
                Expanded(child: _hint('${task.$2}: ${task.$3}')),
              ],
            ),
          ),
        _hint('در این نسخه شخصی، دو مورد جدا ثبت می شوند: تمرین ورزشی و تمرین توی فضای باز؛ شرط ۴۵ دقیقه ندارند.'),
        _hint('قانون اصلی: هر شش ثبت این صفحه باید در همان روز انجام شده باشند و ۷۵ روز پیوسته کامل شوند. تیک زدن دیرهنگام فقط برای اصلاح ثبت کاری است که واقعا در همان روز انجام داده ای؛ نه جبران روز از دست رفته.'),
        _hint('هدف ثابت آب و دو تمرین روزانه ممکن است برای بعضی افراد مناسب نباشد. هدف آب این نسخه ۸ لیوان است و تمرین ها شرط ۴۵ دقیقه ندارند؛ این نسخه شخصی سازی شده است، نه قوانین رسمی 75 Hard. این هدف توصیه پزشکی شخصی نیست. ایمنی مهم تر از گرفتن تیک است.'),
        _hint('هیچ عکس خصوصی، موقعیت مکانی یا داده ای به سرور ارسال نمی شود. عکس پیشرفت را اگر می گیری، در فضای خصوصی خودت نگه دار؛ اینجا فقط انجام آن را علامت می زنی.'),
        const SizedBox(height: 8),
        _hint('منبع قوانین اصلی؛ این برنامه وابسته به سازنده چالش نیست:'),
        const SelectableText(
          'https://andyfrisella.com/blogs/articles/75-hard-workout-ideas',
          style: TextStyle(fontSize: 10, height: 1.8),
        ),
      ],
    ),
  );

    // ---- overview ----

  Widget _overview() {
    final current = _current;
    if (current == null) {
      return _box(
        '۷۵ روز، قدم به قدم',
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: _Sticker('extra_trophy', size: 47)),
            const SizedBox(height: 12),
            _hint('هنوز چالشی شروع نشده است. اول قوانین و نکته های ایمنی را بخوان، بعد اگر برایت مناسب بود شروع کن.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _start,
              child: const Text('خواندن و شروع چالش'),
            ),
          ],
        ),
      );
    }
    final number = _challengeNumber59(current, _today);
    final active = current.status == 'active';
    return _box(
      _challengeStatus59(current.status),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            active
                ? (number <= _challengeDays59 ? 'روز ${_fa(number)} از ۷۵' : 'بازه ۷۵ روزه به پایان رسیده؛ ثبت ها را بررسی کن')
                : 'تلاش شماره ${_fa(current.id)}',
            style: TextStyle(color: _accentText, fontSize: 19, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 7),
          _hint('${_goalDateLabel(current.start)} تا ${_goalDateLabel(current.end)}'),
          _hint(_challengeDigest59(current)),
          _hint('${_fa(current.consecutive)} روز پیوسته از شروع'),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: current.consecutive / _challengeDays59,
            minHeight: 6,
            color: _purple,
            backgroundColor: _input,
          ),
          const SizedBox(height: 10),
          _hint(current.diet.isEmpty ? 'برنامه غذایی: ثبت نشده' : 'برنامه غذایی: ${current.diet}'),
          if (current.completed > current.consecutive || number > current.consecutive + 1)
            _hint('بین ثبت ها روز ناقص یا ثبت نشده وجود دارد. اگر فقط ثبت را جا انداخته ای، روز مربوط را اصلاح کن؛ اگر واقعا قانون را انجام نداده ای، مدل اصلی شروع دوباره می خواهد. هیچ ثبت نشده ای خودکار شکست نام نمی گیرد.'),
          if (active)
            Wrap(
              spacing: 5,
              children: [
                if (current.consecutive == _challengeDays59)
                  FilledButton(
                    onPressed: _busy ? null : _finish,
                    child: const Text('تایید پایان چالش', style: TextStyle(fontSize: 11)),
                  ),
                TextButton(
                  onPressed: _busy ? null : _start,
                  child: const Text('شروع دوباره', style: TextStyle(fontSize: 11)),
                ),
                TextButton(
                  onPressed: _busy ? null : _stop,
                  child: const Text('توقف', style: TextStyle(fontSize: 11)),
                ),
              ],
            )
          else
            TextButton(
              onPressed: _busy ? null : _start,
              child: const Text('شروع چالش جدید'),
            ),
        ],
      ),
    );
  }

  // ---- path ----

  Widget _path() {
    final current = _current;
    if (current == null) return const SizedBox.shrink();
    final selected = _selected;
    return _box(
      'مسیر ۷۵ روزه',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hint('هر شماره، یک روز از چالش است. برای ثبت یا مرور، روی همان روز بزن. روزهای آینده قابل ثبت نیستند.'),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (_, constraints) {
              final columns = constraints.maxWidth >= 470 ? 15 : constraints.maxWidth >= 250 ? 10 : 7;
              final width = ((constraints.maxWidth - (columns - 1) * 5) / columns).floorToDouble();
              return Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (var index = 0; index < _challengeDays59; index++)
                    _pathTile(current, index, width, selected),
                ],
              );
            },
          ),
          const SizedBox(height: 9),
          _hint('سبز: همه موارد ثبت شده · نارنجی: ثبت ناقص · بدون علامت: ثبت نشده، نه شکست'),
        ],
      ),
    );
  }

  Widget _pathTile(_ChAttempt59 attempt, int index, double width, String? selected) {
    final date = _progressDate(attempt.start.add(Duration(days: index)));
    final key = _challengeKey59(date);
    final day = attempt.days[key];
    final future = date.isAfter(_today);
    final isSelected = selected == key;
    final complete = day?.complete == true;
    final hasRecord = day?.recorded == true;
    final color = complete
        ? const Color(0xFF61D9B0)
        : hasRecord
            ? const Color(0xFFFFBD75)
            : _muted;
    return Tooltip(
      message: '${_goalDateLabel(date)} · ${_challengeDayState59(day)}',
      child: SizedBox(
        width: width,
        height: 39,
        child: Material(
          color: complete ? color.withAlpha(30) : _input,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: isSelected ? _purple : _border, width: isSelected ? 2 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: future ? null : () => _select(date),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _fa(index + 1),
                    style: TextStyle(fontSize: 11, color: future ? _muted.withAlpha(100) : _text),
                  ),
                  if (hasRecord)
                    Icon(complete ? Icons.check_rounded : Icons.remove, size: 10, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- daily form ----
  //
  // The accepted layout of this card is unchanged: one checkbox row per rule,
  // the sticker on the side, the title and the description. Only the source of
  // the values changed: they come from the stored document of the account.

  Widget _daily() {
    final current = _current;
    final selected = _selectedDay;
    if (current == null || selected == null) return const SizedBox.shrink();
    final number = _challengeNumber59(current, selected);
    final record = _day;
    final count = record?.done.length ?? 0;
    final editable = _canEdit && !_busy;
    final key = _challengeKey59(selected);
    return _box(
      'ثبت روز ${_fa(number)}',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_goalDateLabel(selected), style: TextStyle(fontSize: 12, color: _accentText)),
          const SizedBox(height: 5),
          _hint('${_fa(count)} از ${_fa(_challengeTasks59.length)} مورد در همین حساب ثبت شده'),
          if (!_canEdit) _hint('این تلاش بسته شده و فقط قابل مرور است.'),
          const SizedBox(height: 8),
          for (final task in _challengeTasks59)
            Container(
              key: ValueKey('challenge59-$key-${task.$1}'),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: _input,
                border: Border.all(color: record?.done.contains(task.$1) == true ? _purple : _hairline),
                borderRadius: BorderRadius.circular(13),
              ),
              child: CheckboxListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                dense: true,
                secondary: _Sticker(_challengeImages59[task.$1]!, size: 28),
                title: Text(task.$2, style: const TextStyle(fontSize: 12)),
                subtitle: Text(task.$3, style: TextStyle(fontSize: 10, height: 1.7, color: _muted)),
                value: record?.done.contains(task.$1) ?? false,
                activeColor: _purple,
                onChanged: editable ? (_) => _toggle(task.$1) : null,
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            key: ValueKey('challenge59-note-${current.id}-$key'),
            controller: _note,
            focusNode: _noteFocus,
            readOnly: !editable,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'یادداشت این روز (اختیاری)'),
            onChanged: _noteChanged,
          ),
          _hint('هر انتخاب به صورت خودکار در همین حساب ثبت می شود؛ دوباره بزنی لغو می شود. این ثبت ها به معنی اندازه گیری آب، زمان سنجی تمرین یا نگهداری عکس نیستند. با بخش امروز همگام نشده اند؛ مقدار آب را اینجا دوباره جمع نمی زنیم.'),
        ],
      ),
    );
  }


    // ---- history ----

  Future<void> _viewAttempt(int id) async {
    final attempt = _attemptOf(id);
    if (attempt == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: _dialogTitle(dialogContext, 'سابقه تلاش ${_fa(attempt.id)}'),
        content: SizedBox(
          width: 390,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hint('${_challengeStatus59(attempt.status)} · شروع ${_goalDateLabel(attempt.start)}'),
                _hint(attempt.diet.isEmpty ? 'برنامه غذایی: ثبت نشده' : 'برنامه غذایی: ${attempt.diet}'),
                if (attempt.closed != null) _hint('بسته شده در ${_goalDateLabel(attempt.closed!)}'),
                _hint(_challengeDigest59(attempt)),
                for (var index = 0; index < _challengeDays59; index++)
                  if (attempt.days[_challengeKey59(attempt.start.add(Duration(days: index)))] case final _ChDay59 record)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'روز ${_fa(index + 1)} · ${_goalDateLabel(attempt.start.add(Duration(days: index)))}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          _hint(record.done.isEmpty
                              ? 'هیچ موردی تیک نخورده'
                              : _challengeTasks59
                                  .where((task) => record.done.contains(task.$1))
                                  .map((task) => task.$2)
                                  .join('، ')),
                          if (record.note.isNotEmpty) _hint(record.note),
                        ],
                      ),
                    ),
                if (attempt.days.isEmpty) _hint('ثبت روزانه ای ندارد.'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  Widget _history() => _box(
    'تلاش های من',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_attempts.isEmpty) _hint('هنوز شروعی ثبت نشده است.'),
        for (final attempt in _attempts.reversed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _Sticker(attempt.status == 'complete' ? 'extra_trophy' : 'extra_calendar', size: 28),
            title: Text(
              'تلاش ${_fa(attempt.id)} · ${_challengeStatus59(attempt.status)}',
              style: const TextStyle(fontSize: 12),
            ),
            subtitle: _hint('${_goalDateLabel(attempt.start)} · ${_fa(attempt.completed)} روز کامل ثبت شده'),
            trailing: const Icon(Icons.chevron_left, size: 18),
            onTap: () => _viewAttempt(attempt.id),
          ),
        _hint('تلاش جدید، سابقه قبلی را پاک نمی کند. هر تلاش و ثبت هایش در همین حساب می ماند و با ورود به همان حساب روی ویندوز هم دیده می شود.'),
      ],
    ),
  );

  // ---- body ----

  @override
  Widget build(BuildContext context) {
    return storedBody(() {
      return SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 728),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Sticker('extra_trophy', size: 29),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('چالش ۷۵ روزه', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                    ),
                    _PlannerBackButton(onBack: widget.onBack),
                  ],
                ),
                const SizedBox(height: 8),
                _hint('برگرفته از 75 Hard · هدف آب: ۸ لیوان'),
                const SizedBox(height: 13),
                if (!widget.enabled)
                  _box(
                    'چالش خاموش است',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _hint('خاموش بودن این بخش فقط نمایش آن را پنهان می کند؛ تلاش ها و ثبت های روزانه در همین حساب باقی مانده اند و با روشن کردن دوباره برمی گردند.'),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: widget.onEnable,
                          child: const Text('روشن کردن چالش'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (var index = 0; index < 2; index++)
                        ChoiceChip(
                          label: Text(
                            const ['چالش من', 'سابقه تلاش ها'][index],
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _tab == index,
                          onSelected: (_) => setState(() => _tab = index),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_busy && _busyLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'در حال ثبت $_busyLabel...',
                        style: TextStyle(color: _muted, fontSize: 11, height: 1.9),
                      ),
                    ),
                  if (_tab == 0) ...[
                    _overview(),
                    _rules(),
                    _path(),
                    _daily(),
                  ] else
                    _history(),
                  _hint('تلاش ها، تیک ها و یادداشت ها در همین دستگاه و برای همین حساب ذخیره می شوند و با ورود به همان حساب روی ویندوز هم دیده می شوند. هیچ شروع، تیک یا سابقه ساختگی وارد نشده است.'),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}

// The one question of starting an attempt: the name of the chosen eating plan.
// It is free text, it is optional, and it prescribes nothing.
class _ChallengeDiet59 extends StatefulWidget {
  const _ChallengeDiet59();

  @override
  State<_ChallengeDiet59> createState() => _ChallengeDiet59State();
}

class _ChallengeDiet59State extends State<_ChallengeDiet59> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length > 200) return;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: _dialogTitle(context, 'برنامه غذایی چالش'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'چالش ۷۵ روزه رژیم مشخصی تعیین نمی کند. عنوان برنامه انتخابی خودت را بنویس؛ این برنامه رژیم یا مقدار کالری تجویز نمی کند.',
              style: TextStyle(color: _muted, fontSize: 12, height: 1.9),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLength: 200,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'برنامه غذایی انتخابی من',
                hintText: 'اختیاری؛ مثلا برنامه غذایی معمول خودم',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('شروع'),
        ),
      ],
    );
  }
}

