// File 65 of 65. The app root.
//
// Everything below is wiring: it builds the storage, the runtime, the
// controller and the theme, and it shows one of three screens — the login page
// while no account is open, the accepted interface while one is open, and a
// short line that says what happened when opening the account failed.
//
// No page is drawn here. Every page belongs to the library of file 61, and this
// file does not edit, restyle or replace any of them.

import 'dart:async';

import 'package:flutter/material.dart';

import 'planner_app_controller.dart';
import 'planner_runtime.dart';
import 'planner_runtime_config.dart';
import 'planner_storage.dart';
import 'planner_ui.dart';
import 'planner_ui_access.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PlannerApp(storage: createPlannerStorageForApp()));
}

class PlannerApp extends StatefulWidget {
  final PlannerStorage storage;

  const PlannerApp({super.key, required this.storage});

  @override
  State<PlannerApp> createState() => _PlannerAppState();
}

class _PlannerAppState extends State<PlannerApp>
    with WidgetsBindingObserver {
  PlannerAppController? _controller;
  Object? _startFailure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _onResumed();
  }

  void _onResumed() {
    final controller = _controller;
    if (controller == null) return;
    try {
      // One throttled access refresh on foreground. Errors stay on the
      // controller; they never replace the current screen.
      unawaited(
        controller.resume().then<void>(
          (_) {},
          onError: (Object _, StackTrace __) {},
        ),
      );
    } catch (_) {
      // No ready workspace yet (login screen or access screen).
    }
  }

  Future<void> _start() async {
    try {
      final controller = PlannerAppController(
        runtime: _createRuntime(widget.storage),
      );
      await controller.restore();
      if (!mounted) {
        await controller.close();
        return;
      }
      setState(() => _controller = controller);
    } catch (error) {
      if (mounted) setState(() => _startFailure = error);
    }
  }

  Future<void> _retry() async {
    final failed = _controller;
    setState(() {
      _controller = null;
      _startFailure = null;
    });
    if (failed != null) {
      try {
        await failed.close();
      } catch (_) {
        // A controller that failed to start may fail to close as well; the new
        // attempt below is what the user asked for.
      }
    }
    await _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller?.close() ?? Future<void>.value());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: plannerRootDarkMode,
      builder: (context, dark, child) => MaterialApp(
        title: 'پلنر',
        debugShowCheckedModeBanner: false,
        theme: plannerRootTheme(dark),
        builder: (context, pageChild) => Directionality(
          textDirection: TextDirection.rtl,
          child: pageChild ?? const SizedBox.shrink(),
        ),
        home: child,
      ),
      child: _home(),
    );
  }

  Widget _home() {
    final controller = _controller;
    if (controller == null) {
      final failure = _startFailure;
      if (failure == null) return const _StartupScreen();
      return _FailureScreen(failure: failure, onRetry: _retry);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final issue = controller.issue;
        switch (controller.phase) {
          case PlannerAppPhase.needsLogin:
          case PlannerAppPhase.loading:
            return plannerRootLogin(controller);
          case PlannerAppPhase.ready:
            final planner = plannerRootPlanner(controller);
            if (!controller.accessDenied) return planner;
            // Drawn OVER the planner, not instead of it: unfinished form
            // input survives while all interaction is blocked.
            return Stack(
              children: [
                planner,
                plannerRootAccess(controller, overlay: true),
              ],
            );
          case PlannerAppPhase.accessRequired:
            return plannerRootAccess(controller);
          case PlannerAppPhase.failed:
            return _FailureScreen(
              failure: issue ?? const PlannerStorageFailure('unknown'),
              onRetry: _retry,
            );
          case PlannerAppPhase.closed:
            return _FailureScreen(
              failure: issue ?? const PlannerStorageFailure('closed'),
              onRetry: _retry,
            );
        }
      },
    );
  }
}

// The runtime for this launch: with the supplied server when the build gave one,
// and local-only when it did not. The two branches differ only in the client the
// runtime is given; every screen above is the same in both.
PlannerRuntime _createRuntime(PlannerStorage storage) {
  final deviceId = createPlannerDeviceIdForApp();
  final client = createPlannerApiClientForApp();
  return client == null
      ? PlannerRuntime.local(storage: storage, deviceId: deviceId)
      : PlannerRuntime(storage: storage, client: client, deviceId: deviceId);
}

// ---- the two quiet screens ------------------------------------------------
//
// They are not pages of the planner: they hold the same colours as the accepted
// theme, say one sentence, and never replace or imitate an accepted panel.

class _StartupScreen extends StatelessWidget {
  const _StartupScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: plannerRootBackground,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text(
              'در حال آماده کردن پلنر...',
              style: TextStyle(color: plannerRootMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailureScreen extends StatelessWidget {
  final Object failure;
  final Future<void> Function() onRetry;

  const _FailureScreen({required this.failure, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: plannerRootBackground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'باز کردن اطلاعات ممکن نشد.',
                textAlign: TextAlign.center,
                style: TextStyle(color: plannerRootText, fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                plannerRootFailureText(failure),
                textAlign: TextAlign.center,
                style: TextStyle(color: plannerRootMuted, fontSize: 12, height: 1.7),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => unawaited(onRetry()),
                child: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}