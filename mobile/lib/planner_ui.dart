// File 61 of 65. THE CONNECTOR of the accepted interface.
//
// This file joins the two versions. It owns no appearance of its own: the
// mobile look is planner_ui_mobile.dart and the Windows/desktop look is
// planner_ui_desktop.dart. Both are parts of THIS library, so main.dart,
// planner_ui_access.dart and the other fourteen part files keep the exact
// same names they already import. Nothing was renamed, so nothing shifts.
//
// What this file still owns, unchanged:
//  * the imports and all part directives (now fifteen);
//  * PlannerBrand, the two themes, the nine palette getters, the notifier;
//  * _fa, _persianDate, _salamHesab61, _jomleRooz61, _desktop61,
//    _twoColumn61 and the shared panels;
//  * the eleven-page IndexedStack, written ONCE for both versions;
//  * the single width decision that routes to the mobile or desktop shell;
//  * plannerRootLogin / plannerRootPlanner / plannerRootTheme for the app root.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'market_io45.dart' if (dart.library.js_interop) 'market_web45.dart';
import 'planner_account_coordinator.dart';
import 'planner_app_controller.dart';
import 'planner_auth_api.dart';
import 'planner_documents.dart';
import 'planner_finance_adapter.dart';
import 'planner_http.dart';
import 'planner_models.dart';
import 'planner_sticker_data.dart';
import 'planner_storage.dart';
import 'planner_sync_api.dart';

// ---- the parts, in delivery order --------------------------------------
//
// Twelve of these are already written:
//   48 planner_ui_login.dart      the real login page
//   48 planner_ui_shared.dart     the session scope, the bindings, shared dialogs
//   51 planner_ui_goals.dart      goals, sub-goals and the deadline dialog
//   54 planner_ui_weekly.dart     the weekly plan and its dated reminders
//   55 planner_ui_review.dart     the weekly review
//   56 planner_ui_finance.dart    the ledger rules and money helpers
//   57 planner_ui_assets.dart      the finance page with assets
//   58 planner_ui_period.dart     the period tracker
//   59 planner_ui_challenge.dart  the 75-day challenge
//   60 planner_ui_settings.dart   the settings page and the six faces
//
// The three pages of the today section belong to this library as well:
//   50 planner_ui_today.dart     the today page and its stored day
//   51 planner_ui_month.dart     the month page
//   52 planner_ui_progress.dart  the progress page
// They are listed with the rest, so all thirteen parts are in one place and the
// library compiles as a whole.

part 'planner_ui_login.dart';
part 'planner_ui_finance.dart';
part 'planner_ui_period.dart';
part 'planner_ui_challenge.dart';
part 'planner_ui_settings.dart';

part 'planner_ui_shared.dart';
part 'planner_ui_goals.dart';
part 'planner_ui_weekly.dart';
part 'planner_ui_review.dart';
part 'planner_ui_assets.dart';

part 'planner_ui_today.dart';
part 'planner_ui_month.dart';
part 'planner_ui_progress.dart';
part 'planner_ui_mobile.dart';
part 'planner_ui_desktop.dart';

// ---- the temporary brand -----------------------------------------------
//
// The accepted project keeps one place for the name and the icon so that they
// can be changed later without touching a page. The parts never write the name
// themselves; they read it from here.

abstract final class PlannerBrand {
  static final name = 'پلنر';
  static final icon = Icons.diamond_outlined;
}

// ---- the palette -------------------------------------------------------
//
// One notifier, nine getters, the accepted values, unchanged. The dark choice
// starts on, exactly as it did in the accepted version.
//
// The parts of this library read these getters by name (_text, _muted, _border,
// _hairline, _input, _surface, _background, _purple, _accentText). The settings
// page of file 60 stores the dark choice for the account and sets this same
// notifier, so a choice made there reaches every part without a second theme
// system and without any part being edited.

final _darkMode = ValueNotifier<bool>(true);

Color get _background => _darkMode.value ? Color(0xFF0A0C12) : Color(0xFFF6F5F2);
Color get _surface => _darkMode.value ? Color(0xFF12151F) : Colors.white;
Color get _input => _darkMode.value ? Color(0xFF191D2B) : Color(0xFFFAF9F7);
// style.css lines 47-70: light --khat #e6e3de and --khat-2 #d6d2cb are the
// two accepted borders. The only accent tint Python defines is --asli-kam
// rgba(107, 78, 255, .09) and its dark strength .14. Blending those two
// strengths over --zamine #f6f5f2 makes the light hairlines a little more
// colourful without introducing a colour that is not in the Python file.
Color get _border => _darkMode.value
    ? Color(0xFF2F3750)
    : Color.alphaBlend(const Color(0x246B4EFF), const Color(0xFFF6F5F2));
Color get _hairline => _darkMode.value
    ? Color(0xFF242A3D)
    : Color.alphaBlend(const Color(0x176B4EFF), const Color(0xFFF6F5F2));
Color get _text => _darkMode.value ? Color(0xFFE8EAF0) : Color(0xFF1C1B19);
Color get _muted => _darkMode.value ? Color(0xFF9AA3B8) : Color(0xFF6B675F);
Color get _purple => _darkMode.value ? Color(0xFF7C5CFF) : Color(0xFF6B4EFF);
Color get _accentText => _darkMode.value ? Color(0xFFB19AFF) : Color(0xFF6B4EFF);

void _toggleTheme() => _darkMode.value = !_darkMode.value;

// A category colour is a fixed value chosen by the user, so it cannot simply
// follow the notifier. In the dark theme it is used as it is; in the light
// theme it is darkened until it is readable on white. This is the accepted
// behaviour of the accepted project, unchanged.
Color _readableAccent(Color color) {
  if (_darkMode.value) return color;
  var result = color;
  var alpha = 0;
  while (result.computeLuminance() > .15 && alpha < 180) {
    alpha += 12;
    result = Color.alphaBlend(Colors.black.withAlpha(alpha), color);
  }
  return result;
}

// The ink that sits on top of a filled colour, used by check marks and by the
// filled buttons of a category colour.
Color _onAccent(Color color) => color.computeLuminance() > .35
    ? Color(0xFF151824)
    : Colors.white;

// ---- text helpers ------------------------------------------------------

String _fa(Object value) => value.toString().replaceAllMapped(
      RegExp(r'[0-9]'),
      (match) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(match.group(0)!)],
    );

// Gregorian to Jalali, calculated locally: no package, no network request, and
// no change to a stored date. The weekday order is the accepted order, which
// starts at Monday because DateTime.weekday does.
String _persianDate(DateTime date) {
  final monthOffsets = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy = date.year;
  final gm = date.month;
  final gy2 = gm > 2 ? gy + 1 : gy;
  var days = 355666 +
      365 * gy +
      (gy2 + 3) ~/ 4 -
      (gy2 + 99) ~/ 100 +
      (gy2 + 399) ~/ 400 +
      date.day +
      monthOffsets[gm - 1];
  var jy = -1595 + 33 * (days ~/ 12053);
  days %= 12053;
  jy += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) {
    jy += (days - 1) ~/ 365;
    days = (days - 1) % 365;
  }
  final jm = days < 186 ? 1 + days ~/ 31 : 7 + (days - 186) ~/ 30;
  final jd = 1 + (days < 186 ? days % 31 : (days - 186) % 30);
  final months = [
    'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
    'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
  ];
  final weekdays = [
    'دوشنبه', 'سه شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه', 'شنبه', 'یکشنبه',
  ];
  final text = '${weekdays[date.weekday - 1]}، $jd ${months[jm - 1]} $jy';
  return text.replaceAllMapped(
    RegExp(r'[0-9]'),
    (match) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(match.group(0)!)],
  );
}

// Salam, name and birthday come from the Python header: app.py SALAM,
// templates/emrooz.html sar-esm, karbar.py tavallod_emrooz.
// Wrap instead of a fixed Row keeps it readable on a narrow phone.

String _salam61(int hour) {
  if (hour >= 5 && hour < 11) return 'صبح بخیر';
  if (hour >= 11 && hour < 16) return 'ظهر بخیر';
  if (hour >= 16 && hour < 20) return 'عصر بخیر';
  return 'شب بخیر';
}

bool _tavallodEmrooz61(String birthday, DateTime today) {
  final parts = birthday.trim().split('-');
  if (parts.length != 2) return false;
  final month = int.tryParse(parts[0]);
  final day = int.tryParse(parts[1]);
  if (month == null || day == null) return false;
  final j = _goalJalali(today);
  return j.$2 == month && j.$3 == day;
}

Widget _salamHesab61(BuildContext context, DateTime today) {
  final account = _PlannerScope.of(context).controller.account;
  final name = (account?.displayName ?? '').trim();
  final birthday = (account?.birthday ?? '').trim();
  const style = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);
  if (name.isEmpty) {
    return const Text('سلام، خوش آمدی', style: style);
  }
  return Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 7,
    runSpacing: 4,
    children: [
      Text(_salam61(today.hour), style: style),
      Text(name, style: style),
      if (_tavallodEmrooz61(birthday, today))
        Text('تولدت مبارک',
            style: TextStyle(
                color: _accentText, fontSize: 12, fontWeight: FontWeight.w700)),
    ],
  );
}

// Daily sentences and their rotation come from angize.py (JOMLEHA, jomle()).
const _jomleha61 = <String>[
  'کار کوچک امروز، از کار بزرگ فردا بهتر است.',
  'قرار نیست عالی باشی. قرار است شروع کنی.',
  'هر روزی که تیک می‌زنی، یک روز از خودت جلو می‌زنی.',
  'پیشرفت صدا ندارد. فقط جمع می‌شود.',
  'امروز را نصفه انجام بده، ولی انجام بده.',
  'کسی که هر روز کم کار می‌کند، از کسی که گاهی زیاد کار می‌کند جلو می‌زند.',
  'انگیزه می‌آید و می‌رود. عادت می‌ماند.',
  'سخت‌ترین قدم، اولین قدم است. بقیه‌اش سرازیری است.',
  'دیروز تمام شد. امروز هنوز دست توست.',
  'به جای اینکه منتظر حس خوب بمانی، شروع کن. حس خوب بعدش می‌آید.',
  'یک ساعت تمرکز، از یک روز پراکندگی بیشتر می‌ارزد.',
  'زنجیره را نشکن. حتی اگر امروز فقط ده دقیقه باشد.',
  'کمال‌گرایی بهانه‌ای است برای شروع نکردن.',
  'تو با کارهایی که تکرار می‌کنی ساخته می‌شوی، نه با کارهایی که یک بار می‌کنی.',
  'خستگی نشانه ضعف نیست. نشانه این است که کار کرده‌ای.',
  'برنامه‌ای که نوشته نشود، آرزو است.',
  'سه کار مهم را انجام بده. بقیه‌اش صدا است.',
  'امروز هم یک فرصت است، نه یک تکرار.',
  'اگر عقب افتادی، از همان‌جا ادامه بده. لازم نیست از اول شروع کنی.',
  'مقایسه با دیروز خودت، تنها مقایسه منصفانه است.',
  'وقتی حوصله نداری، سراغ آسان‌ترین کار برو. حرکت، حرکت می‌آورد.',
  'نظم یعنی تصمیم گرفتن یک بار، به جای هزار بار.',
  'چیزی که اندازه‌گیری شود، بهتر می‌شود.',
  'استراحت هم بخشی از کار است، نه فرار از آن.',
  'به خودت سخت نگیر. فقط ولش نکن.',
  'هر تیک، یک رأی به آدمی است که می‌خواهی بشوی.',
  'روزهای بد هم حساب می‌شوند. آنها هستند که زنجیره را می‌سازند.',
  'تمرکز یعنی نه گفتن به صد چیز خوب.',
  'کاری که امروز نکنی، فردا سنگین‌تر می‌شود.',
  'شروع کن. مسیر خودش را نشان می‌دهد.',
];

String _jomleRooz61(DateTime day) {
  final j = _goalJalali(day);
  final number = j.$1 * 1000 + j.$2 * 40 + j.$3;
  return _jomleha61[number % _jomleha61.length];
}

// Python style.css uses 720px as its desktop/mobile breakpoint
// (.sar, .safhe, .paeen-jomle). Same number, no invented threshold.
bool _desktop61(BuildContext context) => MediaQuery.sizeOf(context).width >= 720;

// Python style.css:1176 -> .do-sotoon becomes one column at max-width:860px.
bool _twoColumn61(BuildContext context) => MediaQuery.sizeOf(context).width > 860;

// Python has no separate heading for these blocks: they sit inside
// «حال امروز» (templates/emrooz.html lines 482-560), each with its own
// question label. Same box as _panel, only the title row is gone.
Widget _untitledPanel61(Widget child) => Container(
  margin: const EdgeInsets.only(bottom: 16),
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    color: _surface,
    border: Border.all(color: _hairline),
    borderRadius: BorderRadius.circular(20),
  ),
  child: child,
);

// ---- the theme ---------------------------------------------------------
//
// The accepted theme, built from the same nine values the palette getters
// return, so a material widget (dialog, chip, checkbox, text field) and a part
// of this library never drift apart. It is called from file 65 with the same
// boolean the notifier holds.
//
// Nothing here is a new colour and nothing here is a second palette: the values
// below are the accepted values of this project, written once as constants so
// that _plannerTheme can build a ThemeData without reading the notifier.

// The app root of file 65 calls this with the value of the light/dark choice.
ThemeData _plannerTheme(bool dark) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  final background = dark ? Color(0xFF0A0C12) : Color(0xFFF6F5F2);
  final surface = dark ? Color(0xFF12151F) : Colors.white;
  final input = dark ? Color(0xFF191D2B) : Color(0xFFFAF9F7);
  final border = dark ? Color(0xFF2F3750) : Color(0xFFD6D2CB);
  final text = dark ? Color(0xFFE8EAF0) : Color(0xFF1C1B19);
  final muted = dark ? Color(0xFF9AA3B8) : Color(0xFF6B675F);
  final purple = dark ? Color(0xFF7C5CFF) : Color(0xFF6B4EFF);
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: background,
    colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: brightness,
      surface: surface).copyWith(primary: purple, onPrimary: Colors.white,
      onSurface: text, outline: border),
    textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
    iconTheme: IconThemeData(color: muted),
    dividerTheme: DividerThemeData(color: border),
    dialogTheme: DialogThemeData(backgroundColor: surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface,
      modalBackgroundColor: surface),
    popupMenuTheme: PopupMenuThemeData(color: surface),
    snackBarTheme: SnackBarThemeData(backgroundColor: input,
      contentTextStyle: TextStyle(color: text)),
    textSelectionTheme: TextSelectionThemeData(cursorColor: purple,
      selectionColor: purple.withAlpha(60), selectionHandleColor: purple),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color?>((states) =>
        states.contains(WidgetState.selected) ? purple : Colors.transparent),
      checkColor: WidgetStateProperty.all(Colors.white),
      side: BorderSide(color: border, width: 1.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
    chipTheme: base.chipTheme.copyWith(backgroundColor: input,
      selectedColor: purple.withAlpha(40), checkmarkColor: purple,
      side: BorderSide(color: border),
      labelStyle: TextStyle(color: text, fontSize: 12)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: input,
      hintStyle: TextStyle(color: muted, fontSize: 13),
      labelStyle: TextStyle(color: muted, fontSize: 12),
      helperStyle: TextStyle(color: muted, fontSize: 10),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: purple, width: 1.5)),
      errorMaxLines: 3,
    ),
  );
}

// ---- the two buttons ---------------------------------------------------
//
// The parts call _ThemeButton (the login page) and _PlannerBackButton (every
// page that has a back arrow). Both are the accepted widgets, unchanged: the
// back button keeps the accepted size, direction and label, and the theme
// button keeps the accepted tooltip that follows the current choice.

class _ThemeButton extends StatelessWidget {
  const _ThemeButton();

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return IconButton(
      onPressed: _toggleTheme,
      tooltip: _darkMode.value ? 'حالت روشن' : 'حالت تیره',
      icon: Icon(
        _darkMode.value ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        color: _muted,
      ),
    );
  }
}

class _PlannerBackButton extends StatelessWidget {
  final VoidCallback onBack;

  const _PlannerBackButton({required this.onBack});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onBack,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          minimumSize: const Size(0, 36),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Icon(Icons.arrow_back_rounded, size: 16, textDirection: TextDirection.ltr),
            SizedBox(width: 5),
            Text('بازگشت', textDirection: TextDirection.rtl, style: TextStyle(fontSize: 11)),
          ],
        ),
      );
}

// ---- the mark on the login card ---------------------------------------
//
// The accepted temporary mark: a rounded square with the accepted gradient and
// the icon of PlannerBrand. It is not a logo and it is replaced with the real
// app icon in a later step; the accepted project says the same.

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'نشان موقت ${PlannerBrand.name}',
      image: true,
      child: Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF9D85FF), Color(0xFF6846F5)],
          ),
          borderRadius: BorderRadius.circular(21),
          boxShadow: [
            BoxShadow(
              color: Color(0x337C5CFF),
              blurRadius: 24,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: Icon(PlannerBrand.icon, size: 37, color: Colors.white),
      ),
    );
  }
}
// ---- the today shell ----
//
// The delivered today part (file 50, planner_ui_today_A / _B) keeps every field
// and every panel of the accepted page, and its build calls
// _plannerBody61(context). The scaffold around those panels — the header, the
// five navigation items, the page switch and the IndexedStack that holds all
// eleven pages — was the part of the accepted main.dart that belonged to the
// library and not to the page, so it lives here, in the library that owns the
// page switch, and it is written exactly as the accepted version wrote it.
//
// Nothing below draws a new panel: every panel is called by name from the
// today part, and every page below is a class that a delivered part declares.

extension _TodayShell61 on _TodayPreviewState {
  // 0 today, 1 goals, 2 month, 3 progress, 4 weekly plan, 5 review,
  // 6 money, 7 period, 8 challenge, 9 settings.
  void _showPlannerPage(int page) {
    if (page == 1 && !_show('اهداف') ||
        page == 4 && !_show('برنامه امروز') ||
        page == 6 && !_show('مدیریت مالی') ||
        page == 7 && !_show('پریود ترکر')) {
      page = 0;
    }
    if (_activePage == page) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _activePage = page);
  }

  void _openMoney() {
    if (_activePage != 6) _moneyReturnPage = _activePage;
    _showPlannerPage(6);
  }

  void _openPeriod() {
    if (_activePage != 7) _periodReturnPage = _activePage;
    _showPlannerPage(7);
  }

  void _openChallenge() {
    if (_activePage != 8) _challengeReturnPage = _activePage;
    _showPlannerPage(8);
  }

  void _openMore() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            ListTile(
              title: const Text('بخش های پلنر', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('صفحه امروز، ماه، اهداف و پیشرفت در دسترس هستند.'),
            ),
            for (final entry in <(IconData, String)>[
              (Icons.history_rounded, 'مرور'),
              if (_show('مدیریت مالی')) (Icons.account_balance_wallet_outlined, 'مالی'),
              if (_show('پریود ترکر')) (Icons.calendar_month_outlined, 'پریود'),
              (Icons.flag_outlined, 'چالش ۷۵ روزه'),
            ])
              ListTile(
                leading: Icon(entry.$1),
                title: Text(entry.$2),
                trailing: const Icon(Icons.chevron_left),
                onTap: () {
                  Navigator.pop(sheetContext);
                  if (entry.$2 == 'مرور') { _openReview(); return; }
                  if (entry.$2 == 'مالی') { _openMoney(); return; }
                  if (entry.$2 == 'پریود') { _openPeriod(); return; }
                  if (entry.$2 == 'چالش ۷۵ روزه') { _openChallenge(); return; }
                  _notice('طراحی و منطق «${entry.$2}» در بخش جداگانه تکمیل می شود.');
                },
              ),
          ],
        ),
      ),
    );
  }

  // The connector: only the width decides which version draws the shell.
  // No layout, colour or text is chosen here.
  Widget _header() =>
      _desktop61(context) ? _headerDesktop61() : _headerMobile61();

  Widget _navigation({bool top = false}) =>
      top ? _navigationDesktop61() : _navigationMobile61();

  Widget _navItem(IconData icon, String label, VoidCallback onTap,
          {bool selected = false}) =>
      Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: selected ? _purple : _muted, size: 23),
                const SizedBox(height: 5),
                Text(label,
                    style: TextStyle(
                      fontSize: 11,
                      color: selected ? _purple : _muted,
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    )),
              ],
            ),
          ),
        ),
      );
}

// ---- the page switch ----
//
// The accepted build, unchanged in order and in geometry: one header, one
// IndexedStack with the eleven pages in their accepted positions, one bottom
// navigation bar. Every page is the delivered class, never a copy:
//
//   0 today (this state)                        4 _WeeklySchedulePage (54)
//   1 _GoalsPage (51)                           5 _ReviewPage (55)
//   2 _MonthPage (51)                           6 _FinancePage (57)
//   3 _ProgressPage (52)                        7 _PeriodPage58 (58)
//                                               8 _ChallengePage59 (59)
//                                               9 _SettingsPage60 (60)
//
// The values handed to the pages are the values the accepted build handed them:
// the day snapshot of the month part, the habits of the today part, the goal
// steps that only the goals page knows, the reminder lists of the weekly part,
// and the fifteen switches of the settings part.

extension _PlannerBody61 on _TodayPreviewState {
  Widget? _khobVaAb61() {
    if (!(_show('خواب') || _show('خواب ظهر') || _show('آب'))) return null;
    return _untitledPanel61(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_show('خواب')) _sleepBlock('دیشب چند ساعت خوابیدی؟'),
            if (_show('خواب ظهر'))
              _sleepBlock('خواب ظهر چقدر بود؟ (اختیاری)', nap: true),
            if (_show('آب'))
              Row(children: [
                _Sticker('water', size: 30),
                const SizedBox(width: 6),
                const Expanded(child: Text('امروز چند لیوان آب خوردی؟')),
                IconButton(
                  tooltip: 'کم کردن آب',
                  onPressed: _water == 0
                      ? null
                      : () => setState(() => _water--),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('${_fa(_water)} لیوان',
                    style: const TextStyle(fontSize: 13)),
                IconButton(
                  tooltip: 'افزودن آب',
                  onPressed: () => setState(() => _water++),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ]),
          ],
        ));
  }

  // Python emrooz.html:480 -> .do-sotoon holds the mood panel (with
  // sleep/water inside it) and the notes panel side by side on desktop.
  Widget _halVaYaddasht61(BuildContext context) {
    final mood = _show('حال امروز') ? _moodPanel() : null;
    final sleep = _khobVaAb61();
    final notes = _show('یادداشت امروز') ? _notesPanel() : null;
    if (!_twoColumn61(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mood != null) mood,
          if (sleep != null) sleep,
          if (notes != null) notes,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mood != null) mood,
              if (sleep != null) sleep,
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: notes ?? const SizedBox.shrink()),
      ],
    );
  }

  // One door: the width picks the version. The pages below are shared.
  Widget _plannerBody61(BuildContext context) => _frame61(
        _desktop61(context)
            ? _plannerBodyDesktop61(context)
            : _plannerBodyMobile61(context),
      );

  Widget _frame61(Widget child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: _darkMode.value ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: _surface,
          systemNavigationBarIconBrightness: _darkMode.value ? Brightness.light : Brightness.dark,
        ),
        child: child,
      );

  // The accepted eleven pages live here once, not once per version.
  Widget _plannerPages61(BuildContext context, double maxWidth) {
    final today = DateTime.now();
    return IndexedStack(
                  index: _activePage,
                  children: [
                    SingleChildScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: maxWidth),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // همان سطر هدر نسخه پایتون:
                              // {{ salam }} + {{ karbar["esm"] }} + «تولدت مبارک».
                              _salamHesab61(context, today),
                              const SizedBox(height: 7),
                              Text(_persianDate(today),
                                  style: TextStyle(color: _muted, fontSize: 13)),
                              const SizedBox(height: 20),
                              IgnorePointer(
                                ignoring: _closed,
                                child: Column(
                                  children: [
                                    if (_show('برنامه امروز')) _weeklyTodayPanel(),
                                    _tasksPanel(),
                                    if (_show('عادت های روزانه')) _habitsPanel(),
                                    if (_show('تایمر')) _timerPanel(),
                                    _halVaYaddasht61(context),
                                  ],
                                ),
                              ),
                              _finishDay(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _GoalsPage(key: _goalsKey, onChanged: _storageRedraw61),
                    _MonthPage(
                      days: _monthSnapshot(),
                      categories: _categories,
                      onToday: () => _showPlannerPage(0),
                    ),
                    _ProgressPage(
                      days: _monthSnapshot(),
                      habits: _habits,
                      habitChecks: _progressHabitChecks53(),
                      goalStepsDone: (_goalsKey.currentState?.goals61 ?? <_PlannerGoal>[])
                          .fold<int>(0, (sum, goal) => sum + goal.done),
                      showXp: _show('امتیاز و سطح'),
                    ),
                    _WeeklySchedulePage(
                      entries: _weeklyEntries,
                      reminders: _weeklyReminders,
                      onSaveEntry: _saveWeeklyEntry,
                      onDeleteEntry: _deleteWeeklyEntry,
                      onSaveReminder: _saveWeeklyReminder,
                      onDeleteReminder: _deleteWeeklyReminder,
                      onBack: () => _showPlannerPage(_weeklyReturnPage),
                    ),
                    _ReviewPage(
                      days: _monthSnapshot(),
                      habits: _habits,
                      habitChecks: _progressHabitChecks53(),
                      showPromise: _show('قول هفتگی'),
                      onBack: () => _showPlannerPage(_reviewReturnPage),
                    ),
                    _FinancePage(
                      onBack: () => _showPlannerPage(_moneyReturnPage),
                      assetsEnabled: _show('مدیریت مالی') && _show('دارایی ها'),
                      active: _activePage == 6,
                    ),
                    _PeriodPage58(
                      enabled: _show('پریود ترکر'),
                      preferences: _periodPreferences42,
                      onSettings: () => _openSettings(tab: 2),
                      sleepQuality: _quality,
                      onEnable: () => setState(() => _visible['پریود ترکر'] = true),
                      onBack: () => _showPlannerPage(_periodReturnPage),
                    ),
                    _ChallengePage59(
                      enabled: _show('چالش ۷۵ روزه'),
                      onEnable: () => setState(() => _visible['چالش ۷۵ روزه'] = true),
                      onBack: () => _showPlannerPage(_challengeReturnPage),
                    ),
                    _SettingsPage60(
                      onBack: () => _showPlannerPage(_settingsReturnPage42),
                      visible: _visible,
                      onToggle: (key, value) => setState(() {
                        _visible[key] = value;
                        if (key == 'تایمر' && !value && _settingsTab42 == 1 ||
                            key == 'پریود ترکر' && !value && _settingsTab42 == 2) {
                          _settingsTab42 = 0;
                        }
                      }),
                      tab: _settingsTab42,
                      onTab: (value) => setState(() => _settingsTab42 = value),
                      timerLook: _timerLook42,
                      onTimerLook: (value) => setState(() => _timerLook42 = value),
                      reducedMotion: _timerReducedMotion42,
                      onReducedMotion: (value) => setState(() => _timerReducedMotion42 = value),
                      darkMode: _darkMode.value,
                      onDarkMode: (value) => setState(() => _darkMode.value = value),
                      period: _periodPreferences42,
                      onPeriodChange: (change) => setState(change),
                      categories: _categories,
                      onAddCategory: _createCategory,
                      onEditCategory: _editCategory,
                      onDeleteCategory: _deleteCategory42,
                    ),
                  ],
    );
  }
}
// ---- the three functions the page switch calls ----
//
// These three were the only page-switch helpers of the accepted main.dart that
// no delivered part owned. They are written exactly as the accepted version
// wrote them, with one change forced by file 60: the settings page now scrolls
// itself to the top when its tab changes, so the global key that used to carry
// that scroll is not read here.

extension _PlannerOpen61 on _TodayPreviewState {
  void _openSettings({int tab = 0}) {
    if (_activePage != 9) _settingsReturnPage42 = _activePage;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _settingsTab42 = tab;
      _activePage = 9;
    });
  }

  Future<void> _deleteCategory42(_Category category) async {
    if (!await _confirm('حذف دسته',
        'دسته «${category.name}» حذف شود؟ کارهای آن بی دسته می شوند اما خود کارها حذف نمی شوند.')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _categories.removeWhere((c) => c.name == category.name);
      for (final task in [..._tasks, ..._tomorrow]) {
        if (task.category == category.name) task.category = null;
      }
    });
  }

  // A redraw that only marks the page dirty. The goals page asks for it after
  // it hydrates or edits, so the progress page counts the new steps without a
  // second write to the today document.
  void _storageRedraw61() {
    if (mounted) setState(() {});
  }
}

// ---- what the today part calls on the settings page ----
//
// The delivered today part already calls _exportSettings60 and
// _restoreSettings60, and the delivered settings page already explains the
// document. The two functions are written here, in the library, so that the
// part does not have to be edited to add them.
//
// values[2] is the third document of the today page, after today and weekly.

extension _PlannerSettingsBridge61 on _TodayPreviewState {
  Map<String, Object?> _exportSettings60() => _settingsEncode60(_UiSettings60(
        dark: _darkMode.value,
        timerLook: _timerLook42,
        reducedMotion: _timerReducedMotion42,
        visible: _visible,
      ));

  void _restoreSettings60(Map<String, Object?>? data) {
    if (data == null) return;
    final stored = _settingsDecode60(data);
    _visible
      ..clear()
      ..addAll(stored.visible);
    _timerLook42 = stored.timerLook;
    _timerReducedMotion42 = stored.reducedMotion;
    if (_darkMode.value != stored.dark) _darkMode.value = stored.dark;
  }
}
// ---- three shared names the delivered pages already use ----
//
// A declared-name pass over the nine delivered page parts and the today part
// found exactly three helpers that are called from a page but declared in no
// page: the Jalali conversion, the day key and the day comparison. They are
// written here once, from the same arithmetic the goals part uses, so no page
// has to be edited and no page keeps a second copy.

// The key of one day in the daily history. The month, review and progress
// parts all read the same history by this key.
String _monthKey(DateTime date) => '${date.year}-${date.month}-${date.day}';

bool _sameMonthDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

// ---- three number helpers of the progress and review parts ----
//
// The progress part reads one stored sleep text and one list of daily means;
// the review part shows the same numbers. Both call the same three helpers.

DateTime _progressDate(DateTime date) => DateTime.utc(date.year, date.month, date.day);

String _progressNumber(num? value, {int digits = 1}) {
  if (value == null) return '—';
  final text = value.toStringAsFixed(digits);
  return _fa(text.endsWith('.0') ? text.substring(0, text.length - 2) : text)
      .replaceAll('.', '٫');
}

double? _progressSleep(String text) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var clean = text.trim().replaceAll('٫', '.').replaceAll(',', '.');
  for (var i = 0; i < 10; i++) {
    clean = clean.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  final number = double.tryParse(clean);
  return number != null && number.isFinite && number >= 0 && number <= 24 ? number : null;
}

double? _progressMean(Iterable<num> values) {
  final list = values.toList();
  return list.isEmpty
      ? null
      : list.fold<double>(0, (sum, value) => sum + value) / list.length;
}
// ---- the day the pages read ----
//
// One value, read from the today part: the data of a stored day, as the month
// and progress parts read it. It is a plain copy, so a page that only shows a
// day can never change the page that owns it.

class _Day50 {
  final DateTime date;
  final List<_Task> tasks;
  final List<_Task> tomorrow;
  final int? mood;
  final int water;
  final String? quality;
  final bool closed;
  final String dayType;
  int savedMinutes;
  final Map<String, String> inputs;
  final Map<String, String> habits;

  _Day50(this.date, {
    List<_Task>? tasks,
    List<_Task>? tomorrow,
    this.mood,
    this.water = 0,
    this.quality,
    this.closed = false,
    this.dayType = '',
    this.savedMinutes = 0,
    Map<String, String>? inputs,
    Map<String, String>? habits,
  })  : tasks = tasks ?? <_Task>[],
        tomorrow = tomorrow ?? <_Task>[],
        inputs = inputs ?? <String, String>{},
        habits = habits ?? <String, String>{};

  Map<String, Object?> toJson() => {
        'date': '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}',
        'tasks': [for (final task in tasks) _taskJson50(task)],
        'tomorrow': [for (final task in tomorrow) _taskJson50(task)],
        'mood': mood,
        'water': water,
        'quality': quality,
        'closed': closed,
        'dayType': dayType,
        'savedMinutes': savedMinutes,
        'inputs': Map<String, String>.of(inputs),
        'habits': Map<String, String>.of(habits),
      };

  static _Day50 read(Object? value) {
    final data = _uiMap(value);
    final split = _uiString(data['date'], max: 10).split('-');
    if (split.length != 3) throw const FormatException('Invalid stored day.');
    final date = DateTime(int.parse(split[0]), int.parse(split[1]), int.parse(split[2]));
    final mood = data['mood'];
    return _Day50(date,
      tasks: [for (final task in _uiList(data['tasks'])) _taskRead50(task)],
      tomorrow: [for (final task in _uiList(data['tomorrow'])) _taskRead50(task)],
      mood: mood == null ? null : _uiInt(mood, min: 1, max: 10),
      water: _uiInt(data['water'], min: 0),
      quality: data['quality'] == null ? null : _uiString(data['quality'], max: 32),
      closed: _uiBool(data['closed']),
      dayType: _uiString(data['dayType'], max: 32, empty: true),
      savedMinutes: _uiInt(data['savedMinutes'], min: 0),
      inputs: {
        for (final entry in _uiMap(data['inputs']).entries)
          entry.key: _uiString(entry.value, max: 8192, empty: true),
      },
      habits: {
        for (final entry in _uiMap(data['habits']).entries)
          entry.key: _uiString(entry.value, max: 2048),
      },
    );
  }
}
// ---- one door for the app root ------------------------------------------
//
// File 65 needs a few names that belong to this library. A private name of a
// part cannot be reached through the part file, but it can be reached inside
// the library, so the root is given exactly what it needs and nothing more:
// the two screens, the theme built from the same choice the palette reads, and
// the four colours and the one failure text its two quiet screens need. None of
// these is a page, and none of them changes a colour.

Widget plannerRootLogin(PlannerAppController controller) =>
    LoginPage(controller: controller);

Widget plannerRootPlanner(PlannerAppController controller) => _PlannerScope(
      session: _UiSession(controller),
      child: TodayPreview(),
    );

ThemeData plannerRootTheme(bool dark) => _plannerTheme(dark);

// The choice itself, so the root can rebuild when the user changes it and read
// the three colours the two quiet screens need. The notifier is the same one
// the palette reads; nothing here can set it to a value the settings page does
// not also store.
ValueListenable<bool> get plannerRootDarkMode => _darkMode;

Color get plannerRootBackground => _background;

Color get plannerRootMuted => _muted;

Color get plannerRootText => _text;

String plannerRootFailureText(Object failure) => _uiFailure(failure);
