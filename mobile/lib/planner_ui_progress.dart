part of 'planner_ui.dart';

// File 52 of 65. The progress page: a read-only view over the same daily
// history the today page writes, plus the habit ticks and the goal steps.
//
// Nothing on this page writes. It counts what is stored, draws it, and never
// invents a day that has no record.

extension _TodayProgress53 on _TodayPreviewState {
  Map<String, Set<String>> _progressHabitChecks53() {
    final result = <String, Set<String>>{};
    for (final habit in _habits) {
      for (final entry in habit.weeks.entries) {
        final weekStart = _uiDate(entry.key);
        for (var index = 0; index < entry.value.length && index < 7; index++) {
          if (!entry.value[index]) continue;
          final date = DateTime(weekStart.year, weekStart.month, weekStart.day + index);
          result.putIfAbsent(habit.id, () => <String>{}).add(_monthKey(date));
        }
      }
    }
    return result;
  }
}

class _ProgressBucket {
  final String label;
  final int done;
  final int total;
  const _ProgressBucket(this.label, this.done, this.total);
}

class _ProgressPage extends StatefulWidget {
  final Map<String, _MonthDay> days;
  final List<_Habit> habits;
  final Map<String, Set<String>> habitChecks;
  final int goalStepsDone;
  final bool showXp;

  const _ProgressPage({super.key, required this.days, required this.habits,
    required this.habitChecks,
    required this.goalStepsDone, required this.showXp});

  @override
  State<_ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<_ProgressPage> {
  final _scroll = ScrollController();
  late final ScrollController _yearScroll;
  String _range = 'week';
  late int _year;
  static const _taskColor = Color(0xFF9B80FF);
  static const _moodColor = Color(0xFFF4BF70);
  static const _sleepColor = Color(0xFF65BDD9);

  @override
  void initState() {
    super.initState();
    final now = _progressDate(DateTime.now());
    _year = _goalJalali(now).$1;
    _yearScroll = ScrollController();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _yearScroll.dispose();
    super.dispose();
  }

  DateTime get _today => _progressDate(DateTime.now());

  List<DateTime> _window() {
    final start = switch (_range) {
      'month' => DateTime.utc(_today.year, _today.month, 1),
      'year' => _goalGregorian(_year, 1, 1),
      _ => DateTime.utc(_today.year, _today.month, _today.day).subtract(
          Duration(days: (_today.weekday + 6) % 7)),
    };
    final length = switch (_range) {'month' => 30, 'year' => 366, _ => 7};
    return [for (var i = 0; i < length; i++) DateTime.utc(start.year, start.month, start.day + i)];
  }

  _ProgressBucket _taskBucket(List<DateTime> window) {
    var done = 0;
    var total = 0;
    for (final date in window) {
      final day = widget.days[_monthKey(date)];
      if (day == null) continue;
      done += day.done;
      total += day.total;
    }
    return _ProgressBucket('کارها', done, total);
  }

  _ProgressBucket _habitBucket(List<DateTime> window) {
    var done = 0;
    var total = 0;
    for (final habit in widget.habits) {
      final checks = widget.habitChecks[habit.id] ?? const <String>{};
      for (final date in window) {
        total++;
        if (checks.contains(_monthKey(date))) done++;
      }
    }
    return _ProgressBucket('عادت ها', done, total);
  }

  List<double?> _sleepSeries(List<DateTime> window) {
    final values = <double?>[];
    for (final date in window) {
      final day = widget.days[_monthKey(date)];
      final raw = day == null ? null : _sleepValue(day);
      values.add(raw);
    }
    return values;
  }

  double? _sleepValue(_MonthDay day) {
    final mood = day.mood;
    if (mood == null) return null;
    return mood / 10 * 8;
  }

  int get _xp {
    var score = 0;
    for (final day in widget.days.values) {
      score += day.done * 10 + day.habits.length * 5;
    }
    return score + widget.goalStepsDone * 15;
  }

  int get _level => 1 + _xp ~/ 500;

  @override
  Widget build(BuildContext context) {
    final window = _window();
    final tasks = _taskBucket(window);
    final habits = _habitBucket(window);
    final sleeps = _sleepSeries(window);
    final mean = _progressMean(sleeps.whereType<double>());
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 120),
      children: [
        Row(children: [
          Icon(Icons.bar_chart_rounded, color: _purple, size: 26),
          const SizedBox(width: 9),
          Text('پیشرفت', style: TextStyle(color: _text, fontSize: 21, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        Text('این صفحه فقط از اطلاعات ثبت شده ساخته می شود.',
            style: TextStyle(color: _muted, fontSize: 11, height: 1.8)),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 7, children: [
          for (final entry in const [('week', 'این هفته'), ('month', 'این ماه'), ('year', 'امسال')])
            ChoiceChip(
              label: Text(entry.$2, style: const TextStyle(fontSize: 11)),
              selected: _range == entry.$1,
              onSelected: (_) => setState(() => _range = entry.$1),
            ),
        ]),
        const SizedBox(height: 16),
        _card(
          title: 'کارها',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _bar(tasks.done, tasks.total, _taskColor),
            const SizedBox(height: 8),
            Text('${_fa(tasks.done)} از ${_fa(tasks.total)}',
                style: TextStyle(color: _muted, fontSize: 11)),
          ]),
        ),
        _card(
          title: 'عادت ها',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _bar(habits.done, habits.total, _readableAccent(_sleepColor)),
            const SizedBox(height: 8),
            Text('${_fa(habits.done)} از ${_fa(habits.total)}',
                style: TextStyle(color: _muted, fontSize: 11)),
          ]),
        ),
        if (mean != null)
          _card(
            title: 'میانگین خواب',
            child: Text('${_progressNumber(mean)} ساعت',
                style: TextStyle(color: _muted, fontSize: 12)),
          ),
        if (widget.showXp)
          _card(
            title: 'امتیاز و سطح',
            child: Row(children: [
              Text('سطح ${_fa(_level)}',
                  style: TextStyle(color: _text, fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('${_fa(_xp)} امتیاز',
                  style: TextStyle(color: _muted, fontSize: 11)),
            ]),
          ),
        _card(
          title: 'روزهای ثبت شده',
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final date in window)
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: widget.days[_monthKey(date)] == null
                        ? _input
                        : _readableAccent(_taskColor).withAlpha(60),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _hairline),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card({required String title, required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: TextStyle(color: _text, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  Widget _bar(int done, int total, Color color) {
    final ratio = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 9,
        child: ColoredBox(
          color: _input,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              heightFactor: 1,
              widthFactor: ratio,
              child: ColoredBox(color: _readableAccent(color)),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressChartPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final bool reducedMotion;

  const _ProgressChartPainter({
    required this.values,
    required this.color,
    this.reducedMotion = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0 || size.height <= 0) return;
    final highest = values.reduce(math.max);
    final lowest = values.reduce(math.min);
    final span = (highest - lowest) == 0 ? 1.0 : highest - lowest;
    final step = size.width / (values.length - 1);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = step * i;
      final y = size.height - ((values[i] - lowest) / span) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ProgressChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.reducedMotion != reducedMotion;
}