part of 'planner_ui.dart';

// ---- MOBILE VERSION (Android) ----------------------------------------------
//
// Only this file owns how the phone looks. It is a part of the same library,
// so it reads the same palette, the same notifier, the same pages and the same
// controller as the desktop version, without a second copy of any of them.
// The connector planner_ui.dart picks this file below 720px.
//
// Kept exactly as accepted: the five bottom navigation items, every header
// button, the daily sentence in the header only, 760/728 widths, and every
// panel (sleep, water, mood, notes, tasks, habits, timer, goals, month,
// progress, weekly, review, finance, period, challenge, settings).

extension _MobileShell61 on _TodayPreviewState {
  Widget _headerMobile61() => Container(
        decoration: BoxDecoration(
          color: _background,
          border: Border(bottom: BorderSide(color: _hairline)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _purple,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(PlannerBrand.icon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 9),
                    Text(PlannerBrand.name,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const Spacer(),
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
                  ...[
                    const SizedBox(height: 6),
                    Text(
                      _jomleRooz61(DateTime.now()),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: _muted, fontSize: 11.5, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
  Widget _navigationMobile61() => Container(
        decoration: BoxDecoration(
          color: _surface,
          border: Border(
            top: BorderSide(color: _hairline),
            bottom: BorderSide.none,
          ),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 760),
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
                  _navItem(Icons.grid_view_rounded, 'بیشتر', _openMore,
                      selected: _activePage == 5 ||
                          _activePage == 6 ||
                          _activePage == 7 ||
                          _activePage == 8),
                ],
              ),
            ),
          ),
        ),
      );

  // Mobile version: bottom navigation, header sentence, 760/728 widths.
  Widget _plannerBodyMobile61(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: true,
        bottomNavigationBar: _navigation(),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(),
              Expanded(child: _plannerPages61(context, 728)),
            ],
          ),
        ),
      );
}
