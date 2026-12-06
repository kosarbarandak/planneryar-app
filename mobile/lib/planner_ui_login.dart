part of 'planner_ui.dart';

class LoginPage extends StatefulWidget {
  final PlannerAppController controller;
  const LoginPage({super.key, required this.controller});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _hidePassword = true;
  bool _working = false;
  bool _loadingAccounts = true;
  String? _error;
  String? _accountsError;
  List<PlannerStoredAccount> _accounts = const [];
  int _accountRequest = 0;

  bool get _busy => _working || widget.controller.busy;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_controllerChanged);
    unawaited(_loadAccounts());
  }

  @override
  void didUpdateWidget(covariant LoginPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.controller, widget.controller)) return;
    oldWidget.controller.removeListener(_controllerChanged);
    widget.controller.addListener(_controllerChanged);
    _accountRequest++;
    _accounts = const [];
    _password.clear();
    _error = null;
    unawaited(_loadAccounts());
  }

  void _controllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadAccounts() async {
    final request = ++_accountRequest;
    final controller = widget.controller;
    if (mounted) setState(() {
      _loadingAccounts = true;
      _accountsError = null;
    });
    try {
      // Local verified profiles only; no HTTP, token refresh or permission prompt.
      final accounts = await controller.cachedAccounts();
      if (!mounted || request != _accountRequest) return;
      setState(() => _accounts = List<PlannerStoredAccount>.unmodifiable(accounts));
    } catch (_) {
      if (!mounted || request != _accountRequest) return;
      setState(() => _accountsError =
          'خواندن حساب های این دستگاه انجام نشد. اطلاعات را پاک نکن؛ دوباره بررسی کن.');
    } finally {
      if (mounted && request == _accountRequest) {
        setState(() => _loadingAccounts = false);
      }
    }
  }

  String _loginFailure(Object error) {
    if (error is PlannerAuthFailure) {
      switch (error.kind) {
        case PlannerAuthFailureKind.invalidCredentials:
          return 'نام کاربری یا رمز عبور درست نیست.';
        case PlannerAuthFailureKind.accountUnavailable:
          return 'حساب در سرور اجازه ورود ندارد. با مدیر بررسی کن.';
        case PlannerAuthFailureKind.rateLimited:
          return 'تعداد تلاش ها زیاد شده است. کمی بعد دوباره تلاش کن.';
        case PlannerAuthFailureKind.serverUnavailable:
          return 'سرور پاسخگو نیست. کمی بعد دوباره تلاش کن.';
        case PlannerAuthFailureKind.invalidResponse:
          return 'پاسخ ورود معتبر نبود. تنظیمات سرور باید بررسی شود.';
      }
    }
    if (error is PlannerHttpFailure) {
      return 'ارتباط امن با سرور برقرار نشد. اینترنت و آدرس سرور را بررسی کن.';
    }
    if (error is PlannerConcurrentWrite) {
      return 'اطلاعات حساب همزمان تغییر کرده است. دوباره حساب های دستگاه را بررسی کن.';
    }
    if (error is PlannerStorageFailure) {
      return 'باز کردن یا ثبت اطلاعات محلی حساب انجام نشد. اطلاعات را پاک نکن.';
    }
    if (error is PlannerAccountFailure) {
      return 'حساب با تنظیمات فعلی برنامه باز نشد. حساب و آدرس سرور باید بررسی شود.';
    }
    return 'ورود کامل نشد. تنظیمات برنامه یا سرور باید بررسی شود.';
  }

  Future<void> _signIn() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final controller = widget.controller;
    final username = _username.text.trim();
    final password = _password.text;
    // Never put the password in preferences, saved forms, logs or error text.
    _password.clear();
    setState(() { _working = true; _error = null; });
    try {
      await controller.signIn(username: username, password: password);
      // Root navigation follows controller.phase; no local authentication bypass.
    } catch (error) {
      if (mounted && identical(controller, widget.controller)) {
        setState(() => _error = _loginFailure(error));
        await _loadAccounts();
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openOffline(PlannerStoredAccount stored) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final controller = widget.controller;
    _password.clear();
    setState(() { _working = true; _error = null; });
    try {
      await controller.openOffline(stored.account.localId);
    } catch (error) {
      if (mounted && identical(controller, widget.controller)) {
        setState(() => _error = _loginFailure(error));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _offlineAccounts() {
    if (_loadingAccounts) {
      return Padding(padding: const EdgeInsets.only(top: 18), child: Center(
        child: Text('در حال خواندن حساب های دستگاه...',
          style: TextStyle(color: _muted, fontSize: 12))));
    }
    final accountsError = _accountsError;
    if (accountsError != null) {
      return Padding(padding: const EdgeInsets.only(top: 14), child: Column(children: [
        Text(accountsError, textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 12)),
        TextButton(onPressed: _busy ? null : _loadAccounts,
          child: const Text('بررسی دوباره حساب ها')),
      ]));
    }
    if (_accounts.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 18), child: Container(
      decoration: BoxDecoration(color: _surface, border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(18)),
      child: ExpansionTile(
        shape: const Border(), collapsedShape: const Border(),
        title: const Text('حساب های تایید شده این دستگاه', style: TextStyle(fontSize: 13)),
        subtitle: Text('باز کردن اطلاعات محلی بدون اینترنت',
          style: TextStyle(color: _muted, fontSize: 11)),
        children: [for (final stored in _accounts) ListTile(
          enabled: !_busy,
          leading: Icon(Icons.person_outline_rounded, color: _muted),
          title: Text(stored.account.displayName,
            maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(stored.account.username,
            textDirection: TextDirection.ltr, textAlign: TextAlign.right),
          trailing: const Icon(Icons.chevron_left),
          onTap: _busy ? null : () => _openOffline(stored),
        )],
      )));
  }

  @override
  void dispose() {
    _accountRequest++;
    widget.controller.removeListener(_controllerChanged);
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 9),
      child: Text(text, style: TextStyle(color: _muted, fontSize: 14)),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _darkMode.value ? Brightness.light : Brightness.dark,
        statusBarBrightness: _darkMode.value ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: _background,
        systemNavigationBarIconBrightness: _darkMode.value ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0.95, -0.95),
                      radius: 0.9,
                      colors: [Color(0x407C5CFF), Color(0x007C5CFF)],
                      stops: [0, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(top: 4, left: 8,
              child: SafeArea(child: _ThemeButton())),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final minHeight = constraints.maxHeight > 48
                      ? constraints.maxHeight - 48
                      : 0.0;
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 420),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(child: _BrandMark()),
                              SizedBox(height: 18),
                              Text(
                                PlannerBrand.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 42,
                                  height: 1.35,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 7),
                              Text(
                                'سلام، خوش آمدی',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _muted, fontSize: 17),
                              ),
                              SizedBox(height: 34),
                              Container(
                                padding: EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: _border),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x157C5CFF),
                                      blurRadius: 24,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                                child: Form(
                                  key: _formKey,
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _fieldLabel('نام کاربری'),
                                      TextFormField(
                                        controller: _username,
                                        enabled: !_busy,
                                        maxLength: 100,
                                        textDirection: TextDirection.ltr,
                                        textAlign: TextAlign.left,
                                        keyboardType: TextInputType.text,
                                        textInputAction: TextInputAction.next,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        decoration: InputDecoration(
                                          hintText: 'username',
                                          counterText: '',
                                          prefixIcon: Icon(
                                            Icons.person_outline_rounded,
                                            color: _muted,
                                          ),
                                        ),
                                        onFieldSubmitted: (_) =>
                                            _passwordFocus.requestFocus(),
                                        validator: (value) {
                                          final name = (value ?? '').trim();
                                          if (name.isEmpty) {
                                            return 'نام کاربری را وارد کن.';
                                          }
                                          if (name.length > 100 || !RegExp(r'^[A-Za-z0-9_.-]+$')
                                              .hasMatch(name)) {
                                            return 'نام کاربری باید انگلیسی و بدون فاصله باشد.';
                                          }
                                          return null;
                                        },
                                      ),
                                      SizedBox(height: 23),
                                      _fieldLabel('رمز عبور'),
                                      TextFormField(
                                        controller: _password,
                                        enabled: !_busy,
                                        maxLength: 4096,
                                        enableIMEPersonalizedLearning: false,
                                        focusNode: _passwordFocus,
                                        obscureText: _hidePassword,
                                        textDirection: TextDirection.ltr,
                                        textAlign: TextAlign.right,
                                        textInputAction: TextInputAction.done,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        decoration: InputDecoration(
                                          hintText: '••••••••',
                                          counterText: '',
                                          suffixIcon: IconButton(
                                            tooltip: _hidePassword
                                                ? 'نمایش رمز عبور'
                                                : 'پنهان کردن رمز عبور',
                                            onPressed: _busy ? null : () => setState(() {
                                              _hidePassword = !_hidePassword;
                                            }),
                                            icon: Icon(
                                              _hidePassword
                                                  ? Icons.visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              color: _muted,
                                            ),
                                          ),
                                        ),
                                        onFieldSubmitted: (_) => _signIn(),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'رمز عبور را وارد کن.';
                                          }
                                          if (value.length > 4096 || value.contains('\u0000')) {
                                            return 'رمز عبور معتبر نیست.';
                                          }
                                          return null;
                                        },
                                      ),
                                      if (_error != null) Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: Text(_error!, textAlign: TextAlign.center,
                                          style: const TextStyle(color: Colors.orange, fontSize: 12))),
                                      SizedBox(height: 28),
                                      FilledButton(
                                        onPressed: _busy ? null : _signIn,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: _purple,
                                          foregroundColor: Colors.white,
                                          minimumSize: Size.fromHeight(52),
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 18,
                                            vertical: 13,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        child: Text(
                                          _busy ? 'در حال باز کردن حساب...' : 'ورود',
                                          style: TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(padding: const EdgeInsets.only(top: 14),
                                child: Text('اولین ورود به حساب به اینترنت نیاز دارد. پس از تایید، اطلاعات محلی به صورت آفلاین قابل استفاده است.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _muted, fontSize: 11, height: 1.7))),
                              _offlineAccounts(),
                              SizedBox(height: 44),
                              Text(
                                _persianDate(DateTime.now()),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}