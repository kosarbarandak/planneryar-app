// File 70 of the access client. The one screen that explains why the planner
// is not available. It is drawn INSTEAD of the planner when access was denied
// at startup, and OVER the planner (blocking interaction but keeping the
// widget tree and unsaved form text alive) when a denial happens mid-session.
//
// It never deletes data, never signs out by itself, never starts a trial and
// never computes an expiry. It only shows the decision that file 66 already
// made from a signed document, plus two explicit user actions.

import 'package:flutter/material.dart';

import 'planner_access_client.dart';
import 'planner_access_document.dart';
import 'planner_app_controller.dart';
import 'planner_ui.dart';

Widget plannerRootAccess(
  PlannerAppController controller, {
  bool overlay = false,
}) {
  final screen = AnimatedBuilder(
    animation: controller,
    builder: (context, _) => _PlannerAccessView(controller: controller),
  );

  if (!overlay) return screen;

  // A full-screen, opaque layer. Taps never reach the planner underneath,
  // but that widget stays mounted so unfinished form input is not lost.
  return Positioned.fill(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: screen,
    ),
  );
}

class _PlannerAccessView extends StatelessWidget {
  final PlannerAppController controller;

  const _PlannerAccessView({required this.controller});

  @override
  Widget build(BuildContext context) {
    final decision = controller.accessDecision;
    final problem = decision?.problem;
    final refresh = controller.lastAccessRefresh;
    final busy = controller.busy;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: plannerRootBackground,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 44,
                    color: plannerRootMuted,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _title(problem),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: plannerRootText,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _body(problem, decision),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: plannerRootMuted,
                      fontSize: 13,
                      height: 1.9,
                    ),
                  ),
                  if (decision?.expiresAt != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      'پایان دوره: ${_date(decision!.expiresAt!)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: plannerRootMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (refresh != null && !refresh.success) ...[
                    const SizedBox(height: 12),
                    Text(
                      _refreshNote(refresh.code),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: plannerRootMuted,
                        fontSize: 11,
                        height: 1.7,
                      ),
                    ),
                  ],
                  const SizedBox(height: 26),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => _run(controller.refreshAccess()),
                    child: const Text('بروزرسانی وضعیت دسترسی'),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => _run(controller.backToLogin()),
                    child: const Text('ورود دوباره با حساب دیگر'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اطلاعات شما روی این دستگاه حفظ شده و حذف نمیشود.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: plannerRootMuted,
                      fontSize: 11,
                      height: 1.7,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static void _run(Future<void> action) {
    // Failures are already recorded on the controller; nothing here throws
    // into the widget tree.
    action.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
  }

  static String _title(PlannerAccessProblem? problem) {
    return switch (problem) {
      PlannerAccessProblem.expired => 'دورهٔ آزمایشی به پایان رسید',
      PlannerAccessProblem.noDocument => 'دسترسی تعریف نشده است',
      PlannerAccessProblem.notYetValid => 'سند دسترسی هنوز فعال نیست',
      PlannerAccessProblem.wrongAccount => 'سند مربوط به حساب دیگری است',
      _ => 'استفاده از پلنر در حال حاضر ممکن نیست',
    };
  }

  static String _body(
    PlannerAccessProblem? problem,
    PlannerAccessDecision? decision,
  ) {
    if (problem == PlannerAccessProblem.expired) {
      return 'دورهٔ آزمایشی ۲۴۰ ساعته تمام شده است. ورود به حساب همچنان '
          'انجام میشود، ولی تا زمانی که دسترسی دائمی برای این حساب ثبت شود '
          'نمیتوان از پلنر استفاده کرد. اطلاعات قبلی دستنخورده باقی میماند.';
    }
    if (problem == PlannerAccessProblem.noDocument) {
      return 'روی این دستگاه سند دسترسی معتبری وجود ندارد. برای دریافت سند، '
          'یک بار به صورت آنلاین وارد شوید. هیچ دورهٔ جدیدی به صورت خودکار '
          'ساخته نمیشود.';
    }
    if (problem == PlannerAccessProblem.notYetValid ||
        problem == PlannerAccessProblem.wrongAccount) {
      return 'سند ذخیرهشده با این حساب همخوان نیست. یک بار وضعیت را '
          'بروزرسانی کنید یا دوباره وارد شوید.';
    }
    if (decision?.isPermanent ?? false) {
      return 'وضعیت دسترسی قابل تأیید نیست.';
    }
    return 'سند دسترسی معتبری در دسترس نیست. وضعیت را بروزرسانی کنید یا '
        'دوباره وارد شوید.';
  }

  static String _refreshNote(PlannerAccessRefreshCode code) {
    return switch (code) {
      PlannerAccessRefreshCode.network ||
      PlannerAccessRefreshCode.timeout ||
      PlannerAccessRefreshCode.serverUnavailable =>
        'ارتباط با سرور برقرار نشد؛ سند ذخیرهشده همچنان ملاک است.',
      PlannerAccessRefreshCode.noEntitlement =>
        'برای این حساب ردیف دسترسی تعریف نشده است.',
      PlannerAccessRefreshCode.authFailed =>
        'نشست ورود منقضی شده است؛ دوباره وارد شوید.',
      PlannerAccessRefreshCode.rateLimited =>
        'درخواستها زیاد بود؛ کمی بعد دوباره تلاش کنید.',
      PlannerAccessRefreshCode.throttled =>
        'بررسی اخیر انجام شده است؛ کمی بعد دوباره تلاش کنید.',
      _ => 'آخرین بروزرسانی ناموفق بود؛ سند ذخیرهشده پاک نشد.',
    };
  }

  static String _date(int epochSeconds) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      epochSeconds * 1000,
    ).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)}'
        '  ${two(local.hour)}:${two(local.minute)}';
  }
}
