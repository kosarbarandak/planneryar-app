part of 'planner_ui.dart';

// ---- WINDOWS / DESKTOP VERSION ---------------------------------------------
//
// Only this file owns how the installed Windows app looks. Its shape follows
// the Python reference (.sar header with the date, .rahbari top navigation,
// .paeen fixed footer, .do-sotoon two columns above 860px, 1120 max width).
// The daily sentence lives here, in the footer only, never in the header.
// Flutter-only capabilities are kept; Python is a reference, not a limit.
// Windows is visibly larger than mobile: 1120 width, more breathing room,
// top navigation shows all tabs (no "بیشتر" collapse).

extension _DesktopShell61 on _TodayPreviewState {
  Widget _headerDesktop61() => Container(
        decoration: BoxDecoration(
          color: _background,
          border: Border(bottom: BorderSide(color: _hairline)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _purple,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(PlannerBrand.icon, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 10),
                    Text(PlannerBrand.name,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          _persianDate(DateTime.now()),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: _muted, fontSize: 13),
                        ),
                      ),
                    ),
                    _ThemeButton(),
                    if (_show('برنامه امروز'))
                      IconButton(
                        tooltip: 'برنامه هفتگی',
                        onPressed: _openWeeklySchedule,
                        icon: Icon(Icons.event_note_outlined,
                            color: _activePage == 4 ? _purple : null),
                      ),
                    IconButton(
                      tooltip: 'تنظیمات',
                      onPressed: _openSettings,
                      icon: Icon(Icons.settings_outlined,
                          color: _activePage == 9 ? _purple : null),
                    ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  Widget _navigationDesktop61() => Container(
        decoration: BoxDecoration(
          color: _surface,
          border: Border(
            top: BorderSide.none,
            bottom: BorderSide(color: _hairline),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 1120),
              child: Row(
                children: [
                  _navItem(Icons.home_outlined, 'امروز', () {
                    if (_activePage != 0) {
                      _showPlannerPage(0);
                    } else {
                      _scroll.animateTo(0,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut);
                    }
                  }, selected: _activePage == 0),
                  _navItem(Icons.calendar_month_outlined, 'ماه',
                      () => _showPlannerPage(2), selected: _activePage == 2),
                  if (_show('اهداف'))
                    _navItem(Icons.track_changes, 'اهداف',
                        () => _showPlannerPage(1), selected: _activePage == 1),
                  _navItem(Icons.bar_chart_rounded, 'پیشرفت',
                      () => _showPlannerPage(3), selected: _activePage == 3),
                  _navItem(Icons.fact_check_outlined, 'مرور هفته',
                      () => _showPlannerPage(5), selected: _activePage == 5),
                  _navItem(Icons.account_balance_wallet_outlined, 'مالی',
                      () => _showPlannerPage(6), selected: _activePage == 6),
                  _navItem(Icons.favorite_border, 'پریود',
                      () => _showPlannerPage(7), selected: _activePage == 7),
                  _navItem(Icons.flag_outlined, 'چالش',
                      () => _showPlannerPage(8), selected: _activePage == 8),
                ],
              ),
            ),
          ),
        ),
      );

  // paeen-jomle: the fixed footer sentence of all eight Python templates
  // (emrooz, barname, hadaf, mah, moroor, period, pishraft, tanzimat).
  // CSS .paeen lines 440-455: surface, one top hairline, centred 12.5px muted.
  Widget _footerDesktop61() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
        decoration: BoxDecoration(
          color: _surface,
          border: Border(top: BorderSide(color: _hairline)),
        ),
        child: Text(
          _jomleRooz61(DateTime.now()),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: _muted, fontSize: 12.5),
        ),
      );
  // Windows/desktop version: Python .sar header, top navigation with all tabs,
  // fixed .paeen footer sentence, 1120 width, >860 two-column mood/notes.
  // Larger than mobile: header 38/22, nav 8 tabs, more padding.
  Widget _plannerBodyDesktop61(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(),
              _navigation(top: true),
              Expanded(child: _plannerPages61(context, 1120)),
              _footerDesktop61(),
            ],
          ),
        ),
      );
}
