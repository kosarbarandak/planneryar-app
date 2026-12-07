part of 'planner_ui.dart';

// File 60 of 65. The settings page: the accepted page of this project, with
// one difference that matters — what the user chooses here is stored for the
// account and comes back after a restart, instead of living in this run only.
//
// What this file owns:
//  * One document, PlannerArea.settings id 'ui'. The id is not 'sms' and not
//    'reminders': those two are validated and resumed by the controller and
//    must not be touched from here.
//  * In that document: the light/dark choice, the chosen timer face out of the
//    six accepted faces, the reduced-motion choice, and the fifteen on/off
//    switches of the accepted page (features and the today sections).
//  * The six timer faces themselves, exactly as the accepted version drew
//    them: same names, same geometry, same colours taken from the same palette
//    getters, so each face is readable in light mode and in dark mode.
//
// What this file does not own, and must not duplicate:
//  * The period preferences. They live in the period document and are written
//    by _periodSavePreferences58 of file 58. This page changes the same shared
//    object and then calls that function; it never keeps a second copy.
//  * The task categories. They live in the today document (file 50) and this
//    page only shows them and calls the parent's add/edit/delete callbacks.
//  * The running timer, its minutes and its subject. They live in the today
//    document as well; choosing a face never stops, resets or rewrites a run.
//  * The theme itself. There are exactly two themes, light and dark, with the
//    accepted values; the dark choice is applied through the accepted
//    _darkMode notifier, which the app root already listens to.
//
// The wiring file 61 needs is written down at the end of this file, as a
// contract and not as code: this file does not reach into the today page and
// does not read the root notifier by name. What crosses the line is plain
// arguments (the fifteen switches, the face number, the two flags, the
// preferences object and its change callback) and three functions of this
// file: _settingsEncode60, _settingsDecode60 and the page itself. Nothing here
// writes to storage on its own; the today page owns the session and the write.

// ---- the accepted period preferences name ----
//
// The accepted settings page and the accepted today page both name the period
// preferences _PeriodPreferences42. File 58 owns the values and calls them
// _PeriodPreferences58. One type, two names: no copy, no conversion, and the
// period document stays the only owner of the numbers.

typedef _PeriodPreferences42 = _PeriodPreferences58;

// ---- the six accepted faces ----
//
// The names are the accepted names, in the accepted order. The number stored
// for an account is 1 to 6 and points into this list.

const _timerLookNames42 = <String>[
  'ساعت ایستگاهی',
  'ساعت ورقه ای',
  'دیسک زمان',
  'کرنومتر ورزشی',
  'نشانگر مداری',
  'ساعت رومیزی دیجیتال',
];

// ---- the fifteen accepted switches ----
//
// The keys and the accepted starting values. Every one of them is stored for
// the account, so a switch that was turned off stays off after a restart and
// on the other device. Turning a switch off only hides its access or its
// controls; the notes, records and preferences behind it are never deleted by
// this page.

const _settingsVisibleDefaults60 = <String, bool>{
  'برنامه امروز': true,
  'عادت های روزانه': true,
  'تایمر': true,
  'حال امروز': true,
  'خواب': true,
  'خواب ظهر': true,
  'آب': true,
  'یادداشت امروز': true,
  'امتیاز و سطح': true,
  'قول هفتگی': true,
  'پریود ترکر': true,
  'اهداف': true,
  'مدیریت مالی': true,
  'ساعت دقیق خواب': true,
  'دارایی ها': false,
};

// One whole read of the settings document. Values are copied in and out; the
// object held by a page is never the object written to storage.

class _UiSettings60 {
  bool dark;
  int timerLook;
  bool reducedMotion;
  final Map<String, bool> visible;

  _UiSettings60({
    this.dark = true,
    this.timerLook = 1,
    this.reducedMotion = false,
    Map<String, bool>? visible,
  }) : visible = {
          for (final entry in _settingsVisibleDefaults60.entries)
            entry.key: visible?[entry.key] ?? entry.value,
        };

  _UiSettings60 copy() => _UiSettings60(
        dark: dark,
        timerLook: timerLook,
        reducedMotion: reducedMotion,
        visible: Map<String, bool>.of(visible),
      );

  // The accepted page reads a missing switch as on. Here every switch is
  // written out, so the stored document says what the user chose instead of
  // leaving it to a default that could change later.
  bool isOn(String key) => visible[key] ?? _settingsVisibleDefaults60[key] ?? true;
}

// ---- the stored shape ----
//
// schema 1
// {
//   'schema': 1,
//   'dark': bool,             the light/dark choice
//   'timerLook': 1..6,        one of the six accepted faces
//   'reducedMotion': bool,    the accepted reduced-motion choice
//   'visible': { key: bool }  the fifteen accepted switches, all written
// }
//
// Nothing else is stored here. The period preferences, the categories and the
// timer run belong to their own documents and are not duplicated.

Map<String, Object?> _settingsEncode60(_UiSettings60 settings) => {
      'schema': 1,
      'dark': settings.dark,
      'timerLook': settings.timerLook,
      'reducedMotion': settings.reducedMotion,
      'visible': {
        for (final entry in _settingsVisibleDefaults60.keys)
          entry: settings.isOn(entry),
      },
    };

// A document written by an older version, or a document with one unknown key,
// is refused as a whole rather than half-applied. The page then says so and
// keeps the values it already shows; it never writes a guessed map.
_UiSettings60 _settingsDecode60(Map<String, Object?>? data) {
  if (data == null) return _UiSettings60();
  _uiSchema(data);
  final look = _uiInt(data['timerLook'], min: 1, max: _timerLookNames42.length);
  final storedSpace = _uiMap(data['visible']);
  final visible = <String, bool>{};
  for (final entry in storedSpace.entries) {
    if (!_settingsVisibleDefaults60.containsKey(entry.key)) {
      throw const FormatException('Unknown stored switch.');
    }
    visible[entry.key] = _uiBool(entry.value);
  }
  return _UiSettings60(
    dark: _uiBool(data['dark']),
    timerLook: look,
    reducedMotion: _uiBool(data['reducedMotion']),
    visible: visible,
  );
}

// ---- the six accepted faces, drawn ----
//
// These are the accepted faces, unchanged in geometry and in colour source.
// Every colour comes from the palette getters (_text, _muted, _border, _input,
// _surface, _background, _purple), so a face follows the light choice and the
// dark choice on its own; there is no second palette to keep in step.
//
// The preview and the running timer use the same widget: a face chosen in the
// settings page is the face the today page draws, at the same numbers.

class _TimerFace42 extends StatelessWidget {
  final int look;
  final int seconds;
  final double progress;
  final bool mini;

  const _TimerFace42({
    super.key,
    required this.look,
    required this.seconds,
    required this.progress,
    this.mini = false,
  });

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final clock = '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    final size = mini ? 86.0 : 160.0;

    Widget digits({double? fontSize}) => Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              clock,
              style: TextStyle(
                fontSize: fontSize ?? (mini ? 19 : 36),
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
                color: _text,
              ),
            ),
          ),
        );

    Widget ring(int style, {bool clockBelow = false}) => SizedBox(
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size,
                height: size,
                child: CustomPaint(
                  painter: _TimerDialPainter42(
                    style: style,
                    seconds: seconds,
                    progress: progress,
                    accent: _purple,
                    foreground: _text,
                    muted: _border,
                  ),
                ),
              ),
              if (!clockBelow)
                Padding(
                  padding: EdgeInsets.all(mini ? 13 : 23),
                  child: digits(fontSize: mini ? 15 : 29),
                ),
              if (clockBelow)
                Positioned(
                  bottom: mini ? 10 : 18,
                  child: SizedBox(
                    width: size * .6,
                    child: digits(fontSize: mini ? 12 : 22),
                  ),
                ),
            ],
          ),
        );

    if (look == 1) return ring(1, clockBelow: true);
    if (look == 3) return ring(3);
    if (look == 5) return ring(5);
    if (look == 2) {
      final parts = clock.split(':');
      return SizedBox(
        height: size,
        child: Center(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < parts.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Text(
                        ':',
                        style: TextStyle(fontSize: mini ? 19 : 35, color: _muted),
                      ),
                    ),
                  Flexible(
                    child: Container(
                      width: mini ? 39 : 78,
                      height: mini ? 46 : 86,
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: mini ? 22 : 42,
                            child: Container(height: 1, color: _border),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(3),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                parts[i],
                                style: TextStyle(
                                  fontSize: mini ? 25 : 48,
                                  fontWeight: FontWeight.w700,
                                  color: _text,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    if (look == 4) {
      return SizedBox(
        height: size,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: mini ? 16 : 28,
                height: mini ? 6 : 9,
                decoration: BoxDecoration(
                  color: _purple,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Container(
                width: mini ? 78 : 146,
                height: mini ? 58 : 108,
                decoration: BoxDecoration(
                  color: _input,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _purple, width: 2),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: digits(fontSize: mini ? 18 : 32),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: size,
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: mini ? 7 : 16,
            vertical: mini ? 13 : 24,
          ),
          decoration: BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border, width: 2),
          ),
          child: digits(fontSize: mini ? 21 : 43),
        ),
      ),
    );
  }
}

class _TimerDialPainter42 extends CustomPainter {
  final int style;
  final int seconds;
  final double progress;
  final Color accent;
  final Color foreground;
  final Color muted;

  _TimerDialPainter42({
    required this.style,
    required this.seconds,
    required this.progress,
    required this.accent,
    required this.foreground,
    required this.muted,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * .45;
    final stroke = Paint()
      ..color = muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = style == 3 ? 9 : 2;
    canvas.drawCircle(center, radius, stroke);
    if (style == 1) {
      for (var i = 0; i < 60; i++) {
        final angle = i * math.pi / 30 - math.pi / 2;
        final inner = radius - (i % 5 == 0 ? 8 : 3);
        final tickPaint = Paint()
          ..color = (i % 5 == 0 ? foreground : muted)
          ..strokeWidth = 1;
        canvas.drawLine(
          center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius),
          tickPaint,
        );
      }
      void hand(double angle, double length, Color color, double width) =>
          canvas.drawLine(
            center,
            center + Offset(math.cos(angle) * length, math.sin(angle) * length),
            Paint()
              ..color = color
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round,
          );
      hand((seconds % 3600) / 3600 * 2 * math.pi - math.pi / 2, radius * .55,
          foreground, 3);
      hand((seconds % 60) / 60 * 2 * math.pi - math.pi / 2, radius * .8, accent,
          2);
      canvas.drawCircle(center, 3, Paint()..color = accent);
    } else if (style == 3) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        progress.clamp(0.0, 1.0).toDouble() * 2 * math.pi,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawOval(
        Rect.fromCenter(center: center, width: radius * 2, height: radius * 1.35),
        Paint()
          ..color = accent.withAlpha(100)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      for (var i = 0; i < 3; i++) {
        final angle = (progress + i / 3) * 2 * math.pi - math.pi / 2;
        canvas.drawCircle(
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius),
          i == 0 ? 5 : 3,
          Paint()..color = accent.withAlpha(i == 0 ? 255 : 120),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TimerDialPainter42 oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.seconds != seconds ||
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.foreground != foreground ||
      oldDelegate.muted != muted;
}

// ---- the page ----

class _SettingsPage60 extends StatefulWidget {
  final VoidCallback onBack;
  final Map<String, bool> visible;
  final void Function(String, bool) onToggle;
  final int tab;
  final ValueChanged<int> onTab;
  final int timerLook;
  final bool reducedMotion;
  final ValueChanged<int> onTimerLook;
  final ValueChanged<bool> onReducedMotion;
  final bool darkMode;
  final ValueChanged<bool> onDarkMode;

  final _PeriodPreferences42 period;
  final void Function(VoidCallback) onPeriodChange;
  final List<_Category> categories;
  final Future<String?> Function() onAddCategory;
  final Future<void> Function(_Category) onEditCategory;
  final Future<void> Function(_Category) onDeleteCategory;

  const _SettingsPage60({
    super.key,
    required this.onBack,
    required this.visible,
    required this.onToggle,
    required this.tab,
    required this.onTab,
    required this.timerLook,
    required this.reducedMotion,
    required this.onTimerLook,
    required this.onReducedMotion,
    required this.darkMode,
    required this.onDarkMode,
    required this.period,
    required this.onPeriodChange,
    required this.categories,
    required this.onAddCategory,
    required this.onEditCategory,
    required this.onDeleteCategory,
  });

  @override
  State<_SettingsPage60> createState() => _SettingsPage60State();
}

class _SettingsPage60State extends State<_SettingsPage60> {
  final _scroll = ScrollController();
  bool _busy = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _scroll.dispose();
    super.dispose();
  }

  // The accepted page was scrolled to the top from the parent through a global
  // key. The key is not needed any more: a change of tab scrolls this page to
  // the top by itself, on the frame after the new body is built.
  @override
  void didUpdateWidget(covariant _SettingsPage60 oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _top());
    }
  }

  void _top() {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  }

  void _goTab(int tab) {
    widget.onTab(tab);
    _top();
  }

  bool _enabled(String key) => widget.visible[key] ?? true;

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
  }

  Widget _hint(String text) =>
      Text(text, style: TextStyle(color: _muted, fontSize: 11, height: 1.9));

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

  Widget _switch(String key, String label, String help) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: const TextStyle(fontSize: 12)),
        subtitle: _hint(help),
        value: _enabled(key),
        onChanged: _busy ? null : (value) => widget.onToggle(key, value),
      );

  Widget _feature(String key, String label, String help, {int? detailTab}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _switch(key, label, help),
          if (detailTab != null && _enabled(key))
            Padding(
              padding: const EdgeInsets.only(right: 3, bottom: 9),
              child: InkWell(
                onTap: () => _goTab(detailTab),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'برای تنظیمات بیشتر، به تب ${detailTab == 1 ? 'تایمر' : 'پریود'} برو',
                    style: TextStyle(
                      fontSize: 10,
                      color: _muted,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );

  // -------------------------------------------------------------------------
  // عمومی
  // -------------------------------------------------------------------------

  Widget _general() => Column(
        children: [
          _box(
            'ظاهر برنامه',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('حالت تیره', style: TextStyle(fontSize: 12)),
                  subtitle: _hint('تم روشن و تیره در همه صفحه ها اعمال می شود.'),
                  secondary: Icon(
                    widget.darkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  ),
                  value: widget.darkMode,
                  onChanged: _busy ? null : widget.onDarkMode,
                ),
                const SizedBox(height: 6),
                _hint(
                  'تم رنگی برنامه همان تم پذیرفته شده است؛ دو حالت روشن و تیره دارد و همین '
                  'انتخاب برای حساب تو ذخیره می شود. رنگ های شش ظاهر تایمر از همین تم گرفته '
                  'می شوند و در هر دو حالت خوانا می مانند؛ تم رنگی آماده دیگری اضافه نشده است.',
                ),
              ],
            ),
          ),
          _box(
            'ویژگی های پلنر من',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hint(
                  'هر ویژگی را که می خواهی روشن کن. خاموش کردن، دسترسی یا کنترل های آن را '
                  'پنهان می کند؛ داده و ترجیحاتش پاک نمی شوند. انتخاب ها برای همین حساب '
                  'ذخیره می شوند و با ورود همان حساب روی دستگاه دیگر هم دیده می شوند.',
                ),
                _feature('تایمر', 'تایمر', 'شمارش معکوس و کرنومتر با ثبت دقیقه ها', detailTab: 1),
                _feature('برنامه امروز', 'برنامه هفتگی و یادآوری', 'برنامه تکرارشونده هفته و یادآوری تاریخ دار'),
                _feature('اهداف', 'اهداف', 'هدف های بزرگ با زیرهدف و مهلت'),
                _feature('قول هفتگی', 'قرارداد با خودم', 'قول هفتگی و مرور آن آخر هفته'),
                _feature('امتیاز و سطح', 'سطح و امتیاز', 'نمایش امتیاز و سطح در پیشرفت'),
                _feature('ساعت دقیق خواب', 'ساعت دقیق خواب', 'نمایش از ساعت تا ساعت برای خواب شب و ظهر'),
                _feature('مدیریت مالی', 'مدیریت مالی', 'حساب ها، تراکنش ها، بودجه و گزارش؛ با خاموش کردن سوابق پاک نمی شوند'),
                if (_enabled('مدیریت مالی'))
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _switch('دارایی ها', 'دارایی ها؛ طلا و دلار', 'تب خرید، فروش و ارزش گذاری طلا و دلار؛ دریافت قیمت به اینترنت نیاز دارد. خاموش کردن سوابق را پاک نمی کند.'),
                  ),
                _feature('پریود ترکر', 'پریود ترکر', 'ثبت دوره، علائم، زمان احتمالی و گزارش پزشک', detailTab: 2),
              ],
            ),
          ),
          _box(
            'نمایش بخش های امروز',
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('بخش های دلخواه صفحه امروز', style: TextStyle(fontSize: 12)),
              children: [
                for (final key in const [
                  'عادت های روزانه',
                  'حال امروز',
                  'خواب',
                  'خواب ظهر',
                  'آب',
                  'یادداشت امروز',
                ])
                  _switch(key, key, 'خاموش کردن فقط نمایش این بخش را پنهان می کند.'),
              ],
            ),
          ),
          _box(
            'دسته های کارها',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hint('حذف یک دسته، کارهای آن را بی دسته می کند؛ خود کارها پاک نمی شوند. این دسته ها با دسته های مالی جدا هستند.'),
                const SizedBox(height: 9),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => widget.onAddCategory(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('دسته جدید'),
                ),
                for (final category in widget.categories)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _Sticker(category.sticker, size: 29),
                    title: Text(
                      category.name,
                      style: TextStyle(fontSize: 12, color: _readableAccent(category.color)),
                    ),
                    subtitle: _hint('ویرایش نام، رنگ و استیکر'),
                    onTap: _busy ? null : () => widget.onEditCategory(category),
                    trailing: IconButton(
                      tooltip: 'حذف دسته',
                      icon: const Icon(Icons.delete_outline, size: 19),
                      onPressed: _busy ? null : () => widget.onDeleteCategory(category),
                    ),
                  ),
                if (widget.categories.isEmpty)
                  _hint('هنوز دسته ای نیست؛ می توانی دسته جدید بسازی.'),
              ],
            ),
          ),
        ],
      );

  // -------------------------------------------------------------------------
  // تایمر
  // -------------------------------------------------------------------------

  Widget _timer() => _box(
        'تنظیمات تایمر',
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hint('هر شش ظاهر برای شمارش معکوس و کرنومتر کار می کنند. تغییر ظاهر، زمان در حال اجرا یا دقیقه های ثبت شده را تغییر نمی دهد.'),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 500 ? 3 : 2;
                final width = ((constraints.maxWidth - (columns - 1) * 8) / columns).floorToDouble();
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _timerLookNames42.length; i++)
                      SizedBox(
                        width: width,
                        child: Material(
                          color: widget.timerLook == i + 1 ? _purple.withAlpha(30) : _input,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: widget.timerLook == i + 1 ? _purple : _border,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _busy ? null : () => widget.onTimerLook(i + 1),
                            child: Padding(
                              padding: const EdgeInsets.all(7),
                              child: Column(
                                children: [
                                  _TimerFace42(look: i + 1, seconds: 1500, progress: .4, mini: true),
                                  const SizedBox(height: 6),
                                  Text(
                                    _timerLookNames42[i],
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 10, height: 1.7),
                                  ),
                                  const SizedBox(height: 4),
                                  Icon(
                                    widget.timerLook == i + 1
                                        ? Icons.check_circle
                                        : Icons.circle_outlined,
                                    size: 17,
                                    color: widget.timerLook == i + 1 ? _purple : _muted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 13),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('کاهش حرکت', style: TextStyle(fontSize: 12)),
              subtitle: _hint('انتقال تزئینی بین ظاهرها بدون انیمیشن می شود؛ زمان و پیشرفت نمایش داده می شوند.'),
              value: widget.reducedMotion,
              onChanged: _busy ? null : widget.onReducedMotion,
            ),
            _hint(
              'ظاهر انتخاب شده برای همین حساب ذخیره می شود و از اجرای بعد هم همان می ماند. '
              'شش ظاهر همین فهرست، همان شش ظاهر تایمر پذیرفته شده اند؛ ظاهر دیگری ساخته نشده است.',
            ),
          ],
        ),
      );

  // -------------------------------------------------------------------------
  // پریود
  // -------------------------------------------------------------------------

  // Every change here is written to the period document by the function of
  // file 58, so the numbers the period tab reads and the numbers this tab shows
  // are the same numbers, for this account, after a restart.
  Future<void> _savePeriod(VoidCallback change, String success) async {
    if (_busy || _disposed || !mounted) return;
    final _UiSession session;
    try {
      session = _PlannerScope.of(context);
    } on StateError {
      return;
    }
    final before = widget.period.copy();
    setState(() => _busy = true);
    change();
    widget.onPeriodChange(() {});
    try {
      final error = await _periodSavePreferences58(session, widget.period);
      if (!mounted) return;
      if (error != null) {
        widget.period
          ..support = before.support
          ..reminder = before.reminder
          ..minute = before.minute
          ..before = before.before;
        widget.onPeriodChange(() {});
        _notice(error);
        return;
      }
      _notice(success);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _periodTime() async {
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: widget.period.minute ~/ 60, minute: widget.period.minute % 60),
    );
    if (!mounted || value == null) return;
    final minute = value.hour * 60 + value.minute;
    if (minute == widget.period.minute) return;
    await _savePeriod(
      () => widget.period.minute = minute,
      'ساعت اعلان پریود ذخیره شد.',
    );
  }

  Future<void> _periodBefore() async {
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: _dialogTitle(dialogContext, 'روزهای یادآوری'),
        children: [
          for (var i = 1; i <= 7; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, i),
              child: Text('${_fa(i)} روز قبل'),
            ),
        ],
      ),
    );
    if (!mounted || value == null || value == widget.period.before) return;
    await _savePeriod(
      () => widget.period.before = value,
      'روزهای یادآوری پریود ذخیره شد.',
    );
  }

  Widget _period() => _box(
        'تنظیمات پریود',
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hint('با خاموش کردن پریود، این تب پنهان می شود؛ علائم، یادداشت ها و ترجیحات این تب در همان حساب می مانند و پاک نمی شوند.'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('اعلان روزانه', style: TextStyle(fontSize: 12)),
              subtitle: _hint('ترجیح حداکثر یک اعلان مرتبط در روز'),
              value: widget.period.reminder,
              onChanged: _busy ? null : (value) => _savePeriod(
                    () => widget.period.reminder = value,
                    value ? 'اعلان روزانه پریود ذخیره شد.' : 'اعلان روزانه پریود خاموش و ذخیره شد.',
                  ),
            ),
            if (widget.period.reminder) ...[
              const SizedBox(height: 9),
              _popupField(
                'ساعت دریافت اعلان به وقت دستگاه',
                '${_fa((widget.period.minute ~/ 60).toString().padLeft(2, '0'))}:'
                    '${_fa((widget.period.minute % 60).toString().padLeft(2, '0'))}',
                _busy ? null : _periodTime,
              ),
              const SizedBox(height: 13),
              _popupField(
                'یادآوری قبل از زمان احتمالی',
                '${_fa(widget.period.before)} روز قبل',
                _busy ? null : _periodBefore,
              ),
              const SizedBox(height: 9),
              _hint('یادآوری نزدیک دوره جای همان اعلان روزانه را می گیرد؛ اعلان اضافه نیست.'),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('متن دلگرمی داخل تب پریود', style: TextStyle(fontSize: 12)),
              subtitle: _hint('مستقل از اعلان سیستم عامل'),
              value: widget.period.support,
              onChanged: _busy ? null : (value) => _savePeriod(
                    () => widget.period.support = value,
                    value ? 'متن دلگرمی روشن و ذخیره شد.' : 'متن دلگرمی خاموش و ذخیره شد.',
                  ),
            ),
            _hint('خواندن پیام های داخل تب فعال است؛ ارسال اعلان ویندوز و اندروید هنوز متصل نیست. روشن کردن این ترجیح، مجوز یا اعلان واقعی ایجاد نمی کند.'),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final timerOn = _enabled('تایمر');
    final periodOn = _enabled('پریود ترکر');
    final tab = (widget.tab == 1 && !timerOn) || (widget.tab == 2 && !periodOn)
        ? 0
        : widget.tab;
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
                  Icon(Icons.settings_outlined, color: _purple, size: 28),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('تنظیمات', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                  ),
                  _PlannerBackButton(onBack: widget.onBack),
                ],
              ),
              const SizedBox(height: 8),
              _hint('پلنر را متناسب با نیاز خودت تنظیم کن.'),
              const SizedBox(height: 13),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  ChoiceChip(label: const Text('عمومی'), selected: tab == 0, onSelected: (_) => _goTab(0)),
                  if (timerOn)
                    ChoiceChip(label: const Text('تایمر'), selected: tab == 1, onSelected: (_) => _goTab(1)),
                  if (periodOn)
                    ChoiceChip(label: const Text('پریود'), selected: tab == 2, onSelected: (_) => _goTab(2)),
                ],
              ),
              const SizedBox(height: 14),
              if (_busy)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('در حال ثبت...', style: TextStyle(color: _muted, fontSize: 11, height: 1.9)),
                ),
              if (tab == 0) _general() else if (tab == 1) _timer() else _period(),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('اطلاعات این دستگاه برای همین حساب ذخیره می شود.',
                    style: TextStyle(color: _accentText, fontSize: 11, height: 1.7)),
              ),
              _hint(
                'تغییرها خودکار برای همین حساب ذخیره می شوند و با ورود همان حساب روی ویندوز '
                'هم دیده می شوند؛ دکمه ذخیره لازم نیست. اگر ثبت انجام نشد، پیام پایین صفحه را '
                'بررسی کن. زبان و تقویم جدید اضافه نشده اند.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- the bridge to the today page ----
//
// The settings document is read and written by the today page, because that is
// the page that owns the account session and already binds
// PlannerArea.settings id 'ui' for this file. Nothing in this file writes to
// storage on its own, and nothing here reads a field of that page: the two
// values that cross the line are plain arguments, so this file does not depend
// on where the today page keeps its fields.
//
// What file 61 has to do, exactly:
//
//  1. bind the document, next to the two bindings of the today page:
//
//       _UiBinding(session: session, area: PlannerArea.settings, id: 'ui',
//         onChange: storageRedraw)
//
//  2. export it, as the third value of exportStoredValues():
//
//       _settingsEncode60(_UiSettings60(
//         dark: _darkMode.value,
//         timerLook: _timerLook42,
//         reducedMotion: _timerReducedMotion42,
//         visible: _visible,
//       ))
//
//  3. restore it, from values[2]:
//
//       final data = values[2];
//       if (data != null) {
//         final stored = _settingsDecode60(data);
//         _visible..clear()..addAll(stored.visible);
//         _timerLook42 = stored.timerLook;
//         _timerReducedMotion42 = stored.reducedMotion;
//         if (_darkMode.value != stored.dark) _darkMode.value = stored.dark;
//       }
//
//     A document this file cannot read throws FormatException, which is the
//     ordinary load failure of the page: it says so and offers a reload. It is
//     never half-applied and never overwritten with guessed values.
//
//  4. hand the page its arguments, all of them inside the page's setState, so
//     every choice is captured and written for the account:
//
//       _SettingsPage60(
//         // The accepted key let the parent scroll the page to the top. The page
//         // now does that itself when the tab changes, so the key is optional.
//         key: _settingsKey42,
//         onBack: () => _showPlannerPage(_settingsReturnPage42),
//         visible: _visible,
//         onToggle: (key, value) => setState(() => _visible[key] = value),
//         tab: _settingsTab42,
//         onTab: (tab) => setState(() => _settingsTab42 = tab),
//         timerLook: _timerLook42,
//         onTimerLook: (look) => setState(() => _timerLook42 = look),
//         reducedMotion: _timerReducedMotion42,
//         onReducedMotion: (value) => setState(() => _timerReducedMotion42 = value),
//         darkMode: _darkMode.value,
//         onDarkMode: (value) => setState(() => _darkMode.value = value),
//         period: _periodPreferences42,
//         onPeriodChange: (change) => setState(change),
//         categories: _categories,
//         onAddCategory: _createCategory,
//         onEditCategory: _editCategory,
//         onDeleteCategory: _deleteCategory42,
//       )
//
//  5. keep the accepted guard that closes a tab whose feature was just turned
//     off, and the accepted opening of this page from the period tab:
//
//       if (key == 'تایمر' && !value && _settingsTab42 == 1 ||
//           key == 'پریود ترکر' && !value && _settingsTab42 == 2) {
//         _settingsTab42 = 0;
//       }
//
//       _openSettings({int tab = 0})  // tab: 2 from the period tab
//
// The page keeps the accepted order of the three chips and the accepted
// behaviour of the six faces: choosing a face changes the drawing only. The
// timer run, its minutes and its subject stay in the today document and are
// not written from here.
