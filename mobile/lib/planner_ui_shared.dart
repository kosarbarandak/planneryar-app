part of 'planner_ui.dart';

Map<String, Object?> _uiMap(Object? value) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw const FormatException('Invalid stored object.');
  }
  return Map<String, Object?>.from(value);
}

List<Object?> _uiList(Object? value) {
  if (value is! List) throw const FormatException('Invalid stored list.');
  return List<Object?>.from(value);
}

int _uiInt(Object? value, {int min = 0, int max = plannerMaxSafeInteger}) {
  if (value is! int || value < min || value > max) {
    throw const FormatException('Invalid stored integer.');
  }
  return value;
}

bool _uiBool(Object? value) {
  if (value is! bool) throw const FormatException('Invalid stored flag.');
  return value;
}

String _uiString(Object? value, {int max = 200, bool empty = false}) {
  if (value is! String || value.length > max || value.contains('\u0000') ||
      (!empty && value.trim().isEmpty)) {
    throw const FormatException('Invalid stored text.');
  }
  return value;
}

void _uiSchema(Map<String, Object?> data) {
  if (data['schema'] is! int || data['schema'] != 1) {
    throw const FormatException('Unsupported stored UI format.');
  }
}

String _uiDateText(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

DateTime _uiDate(Object? value) {
  final text = _uiString(value, max: 10);
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) throw const FormatException('Invalid stored date.');
  final date = DateTime(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  if (_uiDateText(date) != text) throw const FormatException('Invalid stored date.');
  return date;
}

String _uiFailure(Object error) => error is PlannerConcurrentWrite
    ? 'اطلاعات این بخش تغییر کرده است. قبل از ادامه، دوباره بارگذاری کن.'
    : 'خواندن یا ثبت اطلاعات این بخش انجام نشد. اطلاعات قبلی پاک نشده است.';

class _PlannerScope extends InheritedWidget {
  final _UiSession session;
  const _PlannerScope({required this.session, required super.child});

  static _UiSession of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_PlannerScope>();
    if (scope == null) throw StateError('Planner UI scope is missing.');
    return scope.session;
  }

  @override
  bool updateShouldNotify(covariant _PlannerScope oldWidget) =>
      !identical(session, oldWidget.session);
}

class _UiSession {
  final PlannerAppController controller;
  final String accountId;
  final int epoch;
  final Set<_UiBinding> _bindings = {};

  _UiSession(this.controller)
      : accountId = controller.account?.localId ??
            (throw StateError('A verified account is required.')),
        epoch = controller.workspaceEpoch;

  void check() {
    if (controller.account?.localId != accountId || controller.workspaceEpoch != epoch ||
        controller.phase != PlannerAppPhase.ready) {
      throw const PlannerConcurrentWrite();
    }
  }

  // The root awaits this before sync, account switch, sign-out and conflict UI.
  Future<void> flush() async {
    check();
    for (final binding in List<_UiBinding>.of(_bindings)) {
      await binding.flush();
    }
  }
}

class _UiBinding {
  final _UiSession session;
  final PlannerArea area;
  final String id;
  final VoidCallback onChange;
  final Future<PlannerDocument?> Function()? customRead;
  final Future<PlannerDocument> Function(Map<String, Object?> data, int revision)? customWrite;
  int _revision = 0;
  bool _loaded = false;
  bool _disposed = false;
  Object? failure;
  String? _savedCanonical;
  Map<String, Object?>? _pending;
  Future<void>? _writing;

  _UiBinding({
    required this.session,
    required this.area,
    this.id = 'state',
    required this.onChange,
    this.customRead,
    this.customWrite,
  }) {
    session._bindings.add(this);
  }

  bool get dirty => _pending != null;
  bool get saving => _writing != null;

  void _notify() {
    if (!_disposed) onChange();
  }

  Future<Map<String, Object?>?> load({bool discardPending = false}) async {
    session.check();
    if (saving || (dirty && !discardPending)) {
      throw const PlannerStorageFailure('Pending UI changes must be handled explicitly.');
    }
    if (discardPending) _pending = null;
    final read = customRead;
    final document = await (read == null
        ? session.controller.readState(area, id: id)
        : read());
    session.check();
    if (document != null && document.deleted) {
      throw const PlannerStorageFailure('A deleted UI document must not be silently restored.');
    }
    _revision = document?.localRevision ?? 0;
    _savedCanonical = document == null ? null : plannerCanonicalJson(document.data);
    _loaded = true;
    failure = null;
    return document?.data;
  }

  void capture(Map<String, Object?> value) {
    if (!_loaded || _disposed) return;
    session.check();
    // Freeze immediately; never retain mutable widget model maps.
    final frozen = PlannerSyncWrite(
      collection: 'planner.${area.name}.v1', id: id,
      expectedServerRevision: 0, deleted: false, data: value,
    ).data;
    final canonical = plannerCanonicalJson(frozen);
    if (_pending != null && plannerCanonicalJson(_pending) == canonical) return;
    if (_pending == null && _savedCanonical == canonical) return;
    _pending = frozen;
    _notify();
  }

  Future<void> flush() {
    final running = _writing;
    if (running != null) return running;
    final error = failure;
    if (error != null) return Future<void>.error(error);
    if (_pending == null) return Future<void>.value();
    final result = _drain();
    _writing = result;
    result.then<void>((_) {
      _writing = null;
      if (_disposed && !dirty) session._bindings.remove(this);
      _notify();
    }, onError: (Object error, StackTrace _) {
      _writing = null;
      failure = error;
      _notify();
    });
    return result;
  }

  Future<void> _drain() async {
    while (_pending != null) {
      session.check();
      final data = _pending!;
      final canonical = plannerCanonicalJson(data);
      if (canonical == _savedCanonical) {
        _pending = null;
        break;
      }
      final write = customWrite;
      final saved = await (write == null
          ? session.controller.saveState(
              area: area, id: id, expectedLocalRevision: _revision, data: data,
            )
          : write(data, _revision));
      _revision = saved.localRevision;
      _savedCanonical = canonical;
      if (identical(_pending, data)) _pending = null;
    }
  }

  void dispose() {
    _disposed = true;
    if (dirty || saving) {
      // Frozen pending data can finish without reading disposed text fields.
      unawaited(flush().then<void>((_) {
        if (!dirty) session._bindings.remove(this);
      }, onError: (Object _, StackTrace __) {
        // Keep the failed binding/pending data in the session; root flush fails.
      }));
    } else {
      session._bindings.remove(this);
    }
  }
}

mixin _StoredPage<T extends StatefulWidget> on State<T> {
  _UiSession? _session;
  List<_UiBinding> _bindings = [];
  bool _loading = true;
  bool _loadedOnce = false;
  bool _reloading = false;
  Object? _loadFailure;
  Timer? _saveTimer;
  int _seenVersion = -1;

  List<_UiBinding> createStoredBindings(_UiSession session);
  List<Map<String, Object?>> exportStoredValues();
  void restoreStoredValues(List<Map<String, Object?>?> values);

  void storageChanged() {
    if (_loading || _loadFailure != null || !mounted) return;
    try {
      final values = exportStoredValues();
      if (values.length != _bindings.length) throw StateError('UI binding count mismatch.');
      for (var index = 0; index < values.length; index++) {
        _bindings[index].capture(values[index]);
      }
      _saveTimer?.cancel();
      if (_bindings.any((binding) => binding.dirty && binding.failure == null)) {
        _saveTimer = Timer(const Duration(milliseconds: 200), () {
          unawaited(flushStored().then<void>((_) {}, onError: (Object _, StackTrace __) {}));
        });
      }
    } catch (error) {
      _loadFailure = error;
      storageRedraw();
    }
  }

  void storageRedraw() {
    if (mounted) super.setState(() {});
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    storageChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_session != null) return;
    final session = _PlannerScope.of(context);
    _session = session;
    _bindings = createStoredBindings(session);
    session.controller.addListener(_onStoreChange);
    unawaited(_loadStored());
  }

  void _onStoreChange() {
    final session = _session;
    if (session == null || !mounted || _loading || _loadFailure != null ||
        _bindings.any((binding) => binding.dirty || binding.saving || binding.failure != null) ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (_seenVersion == session.controller.dataVersion) return;
    unawaited(_loadStored());
  }

  Future<void> _loadStored({bool discardPending = false}) async {
    if (!mounted) return;
    // Only the first read replaces the page with the reading screen. A later
    // read is quiet: the form stays visible, typing is still captured, and a
    // pending write is never interrupted or overwritten.
    final quiet = _loadedOnce && !discardPending;
    bool hasPending() => _bindings.any((binding) =>
        binding.dirty || binding.saving || binding.failure != null);
    if (quiet) {
      if (_reloading) return;
      if (hasPending()) {
        _seenVersion = _session?.controller.dataVersion ?? _seenVersion;
        return;
      }
      _reloading = true;
    } else {
      _loading = true;
      _loadFailure = null;
      storageRedraw();
    }
    try {
      final values = await Future.wait(_bindings.map(
        (binding) => binding.load(discardPending: discardPending),
      ));
      if (!mounted) return;
      if (quiet && hasPending()) {
        _seenVersion = _session?.controller.dataVersion ?? _seenVersion;
        return;
      }
      restoreStoredValues(values);
      _seenVersion = _session!.controller.dataVersion;
    } catch (error) {
      if (quiet) {
        // Keep the last known good values on screen; a failed background
        // read is not reported as a save result and does not retry in a storm.
        _seenVersion = _session?.controller.dataVersion ?? _seenVersion;
      } else if (mounted) {
        _loadFailure = error;
      }
    } finally {
      _reloading = false;
      if (mounted) {
        _loadedOnce = true;
        if (!quiet) _loading = false;
        storageRedraw();
      }
    }
  }

  Future<void> flushStored() async {
    _saveTimer?.cancel();
    if (_loadFailure != null) throw _loadFailure!;
    for (final binding in _bindings) {
      await binding.flush();
    }
    storageRedraw();
  }

  Future<void> _reloadStored() async {
    if (_bindings.any((binding) => binding.saving)) return;
    if (_bindings.any((binding) => binding.dirty)) {
      final discard = await showDialog<bool>(context: context, builder: (dialogContext) =>
        AlertDialog(title: const Text('بارگذاری دوباره'),
          content: const Text('تغییرات ثبت نشده این بخش کنار گذاشته می شوند. ادامه می دهی؟'),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('بارگذاری'))]));
      if (discard != true || !mounted) return;
    }
    await _loadStored(discardPending: true);
  }

  Widget storedBody(Widget Function() builder) {
    if (_loading) {
      return Scaffold(backgroundColor: _background, body: Center(child: Column(
        mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(),
          const SizedBox(height: 12), Text('در حال خواندن اطلاعات...', style: TextStyle(color: _muted))])));
    }
    final loadError = _loadFailure;
    if (loadError != null) {
      return Scaffold(backgroundColor: _background, body: Center(child: Padding(
        padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_uiFailure(loadError), textAlign: TextAlign.center, style: TextStyle(color: _text)),
          const SizedBox(height: 12), FilledButton(onPressed: _reloadStored, child: const Text('بارگذاری دوباره'))]))));
    }
    final failed = _bindings.any((binding) => binding.failure != null);
    final pending = _bindings.any((binding) => binding.dirty || binding.saving);
    return Stack(children: [builder(), if (failed || pending) Positioned(left: 12, bottom: 12,
      child: Material(color: _surface, elevation: 3, borderRadius: BorderRadius.circular(12),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), child: Row(
          mainAxisSize: MainAxisSize.min, children: [
            Text(failed ? 'ثبت انجام نشد' : 'در حال ثبت...', style: TextStyle(color: failed ? Colors.orange : _muted, fontSize: 11)),
            if (failed) TextButton(onPressed: _reloadStored, child: const Text('بررسی'))]))))]);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _session?.controller.removeListener(_onStoreChange);
    for (final binding in _bindings) { binding.dispose(); }
    super.dispose();
  }
}

final _embeddedStickers = plannerMainStickerData;
final _periodEmbeddedStickers = plannerPeriodStickerData;
final _fluentEmojiLicense = plannerFluentEmojiLicense;

// Shared dialogs and sticker controls retained from the accepted UI.
class _TaskComposer extends StatefulWidget {
  final List<_Category> categories;
  final String hint;
  final bool Function(_Draft) onAdd;
  final Future<String?> Function(String) onCreateCategory;
  final Future<void> Function() onManageCategories;
  _TaskComposer({super.key, required this.categories, required this.hint,
    required this.onAdd, required this.onCreateCategory, required this.onManageCategories});
  @override
  State<_TaskComposer> createState() => _TaskComposerState();
}

class _TaskComposerState extends State<_TaskComposer> {
  final _title = TextEditingController();
  final _details = TextEditingController();
  String? _category;
  bool _expanded = false;
  String? _error;
  @override
  void dispose() { _title.dispose(); _details.dispose(); super.dispose(); }
  void _submit() {
    final name = _title.text.trim();
    if (name.isEmpty) { setState(() => _error = 'عنوان کار را بنویس.'); return; }
    final category = widget.categories.any((c) => c.name == _category) ? _category : null;
    if (widget.onAdd(_Draft(name, _details.text.trim(), category))) {
      _title.clear(); _details.clear();
      setState(() { _error = null; _expanded = false; });
    }
  }
  @override
  Widget build(BuildContext context) {
    final selected = widget.categories.any((c) => c.name == _category) ? _category! : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _title, maxLength: 120, textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(), decoration: InputDecoration(hintText: widget.hint,
          errorText: _error, counterText: ''),
        onChanged: (_) { if (_error != null) setState(() => _error = null); }),
      SizedBox(height: 9),
      _categoryField(widget.categories, selected, () async {
        final value = await _chooseCategory(context, widget.categories, _category,
          onCreate: widget.onCreateCategory, onManage: widget.onManageCategories);
        if (mounted && value != null) {
          setState(() => _category = value.isEmpty ? null : value);
        } else if (mounted) {
          setState(() {});
        }
      }),
      if (_expanded) Padding(padding: EdgeInsets.only(top: 9),
        child: TextField(controller: _details, maxLines: 3, maxLength: 500,
          decoration: InputDecoration(labelText: 'جزئیات (اختیاری)',
            hintText: 'توضیح، لینک یا نکته...'))),
      SizedBox(height: 5),
      Row(children: [TextButton.icon(onPressed: () => setState(() => _expanded = !_expanded),
        icon: Icon(_expanded ? Icons.expand_less : Icons.add, size: 16),
        label: Text('جزئیات', style: TextStyle(fontSize: 12))),
        Spacer(), FilledButton(onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: _purple), child: Text('افزودن'))]),
    ]);
  }
}

class _TaskEditSheet extends StatefulWidget {
  final _Task task;
  final List<_Category> categories;
  final Future<String?> Function(String) onCreateCategory;
  final Future<void> Function() onManageCategories;
  _TaskEditSheet({required this.task, required this.categories,
    required this.onCreateCategory, required this.onManageCategories});
  @override
  State<_TaskEditSheet> createState() => _TaskEditSheetState();
}
class _TaskEditSheetState extends State<_TaskEditSheet> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _details;
  String? _category;
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task.title);
    _details = TextEditingController(text: widget.task.details);
    _category = widget.task.category;
  }
  @override
  void dispose() { _title.dispose(); _details.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return SafeArea(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(
      20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Form(key: _key, child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('ویرایش کار', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          SizedBox(height: 18),
          TextFormField(controller: _title, maxLength: 120,
            decoration: InputDecoration(labelText: 'عنوان کار'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'عنوان کار را بنویس.' : null),
          SizedBox(height: 10),
          _categoryField(widget.categories, _category, () async {
            final value = await _chooseCategory(context, widget.categories, _category,
              onCreate: widget.onCreateCategory, onManage: widget.onManageCategories);
            if (mounted && value != null) {
              setState(() => _category = value.isEmpty ? null : value);
            }
          }),
          SizedBox(height: 14),
          TextField(controller: _details, maxLines: 3, maxLength: 500,
            decoration: InputDecoration(labelText: 'جزئیات (اختیاری)')),
          FilledButton(onPressed: () {
            if (_key.currentState!.validate()) Navigator.pop(context,
              _Draft(_title.text.trim(), _details.text.trim(), _category));
          }, child: Text('اعمال تغییرات')),
        ])),
    ));
  }
}

Widget _popupField(String label, String text, VoidCallback? onTap) =>
  Material(color: _input, borderRadius: BorderRadius.circular(12),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12),
      child: InputDecorator(decoration: InputDecoration(labelText: label, enabled: onTap != null),
        child: Row(children: [Expanded(child: Text(text, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: onTap == null ? _muted : _text))),
          Icon(Icons.open_in_new, color: _muted, size: 17)]))));

class _TimerSubjectDialog extends StatefulWidget {
  final Map<String, String> subjects;
  final String selected;
  const _TimerSubjectDialog({required this.subjects, required this.selected});
  @override
  State<_TimerSubjectDialog> createState() => _TimerSubjectDialogState();
}
class _TimerSubjectDialogState extends State<_TimerSubjectDialog> {
  late final TextEditingController _custom;
  String? _error;
  @override
  void initState() {
    super.initState();
    _custom = TextEditingController(text: widget.selected.startsWith('custom:') ?
      widget.selected.substring(7) : '');
  }
  @override
  void dispose() { _custom.dispose(); super.dispose(); }
  void _useCustom() {
    final title = _custom.text.trim();
    if (title.isEmpty) { setState(() => _error = 'عنوان را بنویس.'); return; }
    Navigator.pop(context, 'custom:$title');
  }
  Widget _option(MapEntry<String, String> e) => ListTile(
    contentPadding: EdgeInsets.zero, title: Text(e.value),
    trailing: e.key == widget.selected ? Icon(Icons.check, color: _purple) : null,
    onTap: () => Navigator.pop(context, e.key));
  @override
  Widget build(BuildContext context) {
    final sections = <String, String>{'category:': 'دسته های تعریف شده',
      'task:': 'کارهای امروز', 'habit:': 'عادت ها'};
    return AlertDialog(title: _dialogTitle(context, 'موضوع تمرکز'),
      content: SizedBox(width: 380, height: MediaQuery.sizeOf(context).height * .48,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _custom, maxLength: 80, textInputAction: TextInputAction.done,
            onSubmitted: (_) => _useCustom(),
            decoration: InputDecoration(labelText: 'عنوان دلخواه خودت',
              errorText: _error, counterText: '')),
          SizedBox(height: 10),
          Expanded(child: ListView(children: [
            _option(MapEntry('free', 'تمرکز آزاد')),
            for (final section in sections.entries)
              if (widget.subjects.keys.any((key) => key.startsWith(section.key))) ...[
                Padding(padding: EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(section.value, style: TextStyle(fontSize: 11, color: _muted))),
                for (final e in widget.subjects.entries.where((e) => e.key.startsWith(section.key)))
                  _option(e),
              ],
          ])),
        ])),
      actions: [FilledButton(onPressed: _useCustom, child: Text('انتخاب عنوان دلخواه'))]);
  }
}

Widget _dialogTitle(BuildContext context, String title) => Row(children: [
  Expanded(child: Text(title, style: TextStyle(fontSize: 18,
    fontWeight: FontWeight.bold))),
  IconButton(tooltip: 'بستن', onPressed: () => Navigator.of(context).pop(),
    icon: Icon(Icons.close)),
]);

Widget _categoryField(List<_Category> categories, String? selected, VoidCallback onTap) {
  final matches = categories.where((c) => c.name == selected);
  final category = matches.isEmpty ? null : matches.first;
  return Material(color: _input, borderRadius: BorderRadius.circular(12),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12),
      child: Container(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          if (category != null) ...[_Sticker(category.sticker, size: 25), SizedBox(width: 8)],
          Expanded(child: Text(category?.name ?? 'بدون دسته',
            style: TextStyle(color: category == null ? _muted : _readableAccent(category.color),
              fontSize: 13))),
          Icon(Icons.unfold_more, color: _muted, size: 20),
        ]))));
}

Future<String?> _chooseCategory(BuildContext context, List<_Category> categories,
  String? selected, {Future<String?> Function(String)? onCreate,
  Future<void> Function()? onManage}) => showDialog<String>(context: context,
    builder: (_) => _CategoryPickerDialog(categories: categories, selected: selected,
      onCreate: onCreate, onManage: onManage));

class _CategoryPickerDialog extends StatefulWidget {
  final List<_Category> categories;
  final String? selected;
  final Future<String?> Function(String)? onCreate;
  final Future<void> Function()? onManage;
  const _CategoryPickerDialog({required this.categories, required this.selected,
    this.onCreate, this.onManage});
  @override
  State<_CategoryPickerDialog> createState() => _CategoryPickerDialogState();
}
class _CategoryPickerDialogState extends State<_CategoryPickerDialog> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _name.dispose(); super.dispose(); }
  Future<void> _create() async {
    final name = _name.text.trim();
    if (_busy) return;
    if (name.isEmpty) { setState(() => _error = 'نام دسته را بنویس.'); return; }
    final existing = widget.categories.where((c) => c.name == name);
    if (existing.isNotEmpty) { Navigator.pop(context, existing.first.name); return; }
    final create = widget.onCreate;
    if (create == null) return;
    setState(() => _busy = true);
    final result = await create(name);
    if (!mounted) return;
    if (result != null) { Navigator.pop(context, result); }
    else { setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) {
    final query = _name.text.trim();
    final visible = widget.categories.where((c) => c.name.contains(query)).toList();
    return AlertDialog(
      title: _dialogTitle(context, 'انتخاب دسته'),
      content: SizedBox(width: 380,
        height: MediaQuery.sizeOf(context).height * .48,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _name, maxLength: 30,
            decoration: InputDecoration(labelText: 'نام دسته را بنویس',
              hintText: 'انتخاب دسته قبلی یا ساخت دسته جدید', errorText: _error,
              counterText: ''),
            textInputAction: TextInputAction.done, onSubmitted: (_) => _create(),
            onChanged: (_) => setState(() => _error = null)),
          SizedBox(height: 10),
          Expanded(child: ListView(children: [
            ListTile(contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.do_not_disturb_alt_outlined, color: _muted),
              title: Text('بدون دسته'),
              trailing: !widget.categories.any((c) => c.name == widget.selected) ?
                Icon(Icons.check, color: _purple) : null,
              onTap: () => Navigator.pop(context, '')),
            for (final category in visible)
              ListTile(contentPadding: EdgeInsets.zero,
                leading: _Sticker(category.sticker, size: 30),
                title: Text(category.name, style: TextStyle(color: _readableAccent(category.color))),
                trailing: category.name == widget.selected ? Icon(Icons.check, color: category.color) : null,
                onTap: () => Navigator.pop(context, category.name)),
            if (visible.isEmpty) Padding(padding: EdgeInsets.all(10),
              child: Text('دسته ای با این نام نیست؛ می توانی آن را بسازی.',
                style: TextStyle(fontSize: 12, color: _muted))),
          ])),
        ])),
      actions: [
        if (widget.onManage != null) TextButton(onPressed: _busy ? null : () async {
          await widget.onManage!();
          if (mounted) setState(() {});
        }, child: Text('مدیریت دسته ها')),
        if (widget.onCreate != null) FilledButton.icon(onPressed: _busy ? null : _create,
          icon: Icon(Icons.add, size: 18), label: Text('ساخت دسته')),
      ],
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  final _Category? initial;
  final String initialName;
  _CategoryDialog({this.initial, this.initialName = ''});
  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}
class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _name;
  Color _color = Color(0xFFB19AFF);
  String _sticker = 'book';
  String? _error;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name ?? widget.initialName);
    _color = widget.initial?.color ?? _color;
    _sticker = widget.initial?.sticker ?? _sticker;
  }
  @override
  void dispose() { _name.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final colors = [Color(0xFFB19AFF), Color(0xFF75B5FF), Color(0xFF61D9B0),
      Color(0xFFFFBD75), Color(0xFFFF8E9D), Color(0xFFF4DB72)];
    return AlertDialog(title: _dialogTitle(context,
      widget.initial == null ? 'دسته جدید' : 'ویرایش دسته'),
      content: SizedBox(width: 360, child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _name, maxLength: 30,
              decoration: InputDecoration(labelText: 'نام دسته', errorText: _error)),
            SizedBox(height: 12),
            Text('رنگ دسته', style: TextStyle(color: _muted, fontSize: 12)),
            SizedBox(height: 8),
            Wrap(spacing: 7, runSpacing: 7, children: colors.map((color) =>
              IconButton(tooltip: 'انتخاب رنگ',
                onPressed: () => setState(() => _color = color),
                style: IconButton.styleFrom(backgroundColor: color.withAlpha(35)),
                icon: Icon(_color == color ? Icons.check_circle : Icons.circle,
                  color: color))).toList()),
            SizedBox(height: 20),
            Text('استیکر دسته را خودت انتخاب کن',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            SizedBox(height: 12),
            LayoutBuilder(builder: (_, constraints) {
              final columns = constraints.maxWidth >= 270 ? 5 :
                (constraints.maxWidth >= 190 ? 4 : 3);
              final width = (constraints.maxWidth - (columns - 1) * 7) / columns;
              return SizedBox(height: 220, child: GridView.count(
                crossAxisCount: columns, crossAxisSpacing: 7, mainAxisSpacing: 7,
                children: _categoryStickerNames.entries.map((entry) =>
                  _StickerOption(sticker: entry.key, label: entry.value,
                    selected: _sticker == entry.key, width: width,
                    imageSize: (width - 10).clamp(20.0, 36.0).toDouble(),
                    showLabel: false, compact: true,
                    onTap: () => setState(() => _sticker = entry.key))).toList()));
            }),
            SizedBox(height: 10),
            TextButton(onPressed: () => setState(() => _sticker = ''),
              child: Text(_sticker.isEmpty ? 'بدون استیکر انتخاب شد' : 'بدون استیکر')),
          ]),
      )),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('انصراف')),
        FilledButton(onPressed: () {
          final name = _name.text.trim();
          if (name.isEmpty || name == '__new__' || name == '__manage__') {
            setState(() => _error = 'یک نام معتبر برای دسته بنویس.'); return;
          }
          Navigator.pop(context, _Category(name, _color, sticker: _sticker));
        }, child: Text(widget.initial == null ? 'ساخت دسته' : 'اعمال تغییرات'))],
    );
  }
}

// Saturday through Friday: automatic colours shared by all habit rows.
const _weekdayColors = <Color>[
  Color(0xFFB19AFF), Color(0xFF75B5FF), Color(0xFF61D9B0),
  Color(0xFFF4DB72), Color(0xFFFFBD75), Color(0xFFFF8E9D), Color(0xFF5FCEDA),
];

final _moodLabels = ['خیلی خسته', 'بی حال', 'کسل', 'معمولی', 'خوب',
  'سرحال', 'پرانرژی', 'عالی', 'فوق العاده', 'بی نظیر'];
final _sleepQualityStickers = {'راحت': 'sleepGood', 'منقطع': 'sleepBroken', 'بی خوابی': 'sleepAwake'};
final _categoryStickerNames = <String, String>{
  'book': 'مطالعه', 'study': 'آموزش', 'work': 'کار', 'home': 'خانه',
  'walk': 'ورزش', 'laptop': 'رایانه', 'art': 'هنر', 'target': 'هدف',
  'money': 'مالی', 'plant': 'شخصی', 'food': 'تغذیه', 'music': 'موسیقی',
  'extra_airplane': 'هواپیما',
  'extra_alarm_clock': 'ساعت',
  'extra_automobile': 'ماشین',
  'extra_basketball': 'توپ بسکتبال',
  'extra_bed': 'تخت',
  'extra_bicycle': 'دوچرخه',
  'extra_broom': 'جارو',
  'extra_calendar': 'تقویم',
  'extra_camera': 'دوربین',
  'extra_cat_face': 'گربه',
  'extra_clapper_board': 'کلاکت',
  'extra_dog_face': 'سگ',
  'extra_headphone': 'هدفون',
  'extra_hospital': 'بیمارستان',
  'extra_memo': 'یادداشت',
  'extra_microscope': 'میکروسکوپ',
  'extra_mobile_phone': 'تلفن',
  'extra_pencil': 'مداد',
  'extra_pill': 'قرص',
  'extra_puzzle_piece': 'پازل',
  'extra_rocket': 'موشک',
  'extra_shopping_bags': 'کیسه خرید',
  'extra_shopping_cart': 'سبد خرید',
  'extra_soccer_ball': 'توپ فوتبال',
  'extra_sparkles': 'درخشش',
  'extra_star': 'ستاره',
  'extra_sun': 'خورشید',
  'extra_tooth': 'دندان',
  'extra_trophy': 'جام',
  'extra_video_game': 'دسته بازی',
  'extra_world_map': 'نقشه',
  'extra_wrapped_gift': 'هدیه',

};

String _taskSticker(String title, String? categorySticker) {
  // A chosen category sticker takes priority. Uncategorised sample tasks can
  // still use a suitable book or walking sticker.
  if (categorySticker != null) return categorySticker;
  if (title.contains('کتاب') || title.contains('مطالعه')) return 'book';
  if (title.contains('زبان') || title.contains('درس')) return 'study';
  if (title.contains('پیاده') || title.contains('ورزش')) return 'walk';
  return 'target';
}

class _Sticker extends StatelessWidget {
  final String sticker;
  final double size;
  _Sticker(this.sticker, {this.size = 32});
  @override
  Widget build(BuildContext context) {
    if (sticker.isEmpty) return SizedBox(width: size, height: size);
    final encoded = _embeddedStickers[sticker] ?? _periodEmbeddedStickers[sticker];
    if (encoded == null) return Icon(Icons.category_outlined, size: size, color: _muted);
    final bytes = _stickerCache.putIfAbsent(sticker, () => base64Decode(encoded));
    return Image.memory(bytes, width: size, height: size, fit: BoxFit.contain,
      filterQuality: FilterQuality.medium, gaplessPlayback: true,
      excludeFromSemantics: true);
  }
}
final _stickerCache = <String, Uint8List>{};

class _StickerOption extends StatelessWidget {
  final String sticker;
  final String label;
  final bool showLabel;
  final bool compact;
  final bool selected;
  final double width;
  final double imageSize;
  final Color? swatch;
  final VoidCallback onTap;
  const _StickerOption({super.key, required this.sticker, required this.label,
    required this.selected, required this.width, required this.onTap,
    this.imageSize = 44, this.showLabel = true, this.compact = false, this.swatch});
  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return SizedBox(width: width, child: Semantics(button: true,
      selected: selected, label: label,
      child: Material(color: selected ? Color(0x267C5CFF) : _input,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(borderRadius: BorderRadius.circular(13), onTap: onTap,
          child: Container(padding: EdgeInsets.symmetric(horizontal: 3, vertical: compact ? 4 : 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(13),
              border: Border.all(color: selected ? _purple : _border,
                width: selected ? 1.5 : 1)),
            child: ExcludeSemantics(child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (swatch == null) _Sticker(sticker, size: imageSize)
              else SizedBox(width: imageSize, height: imageSize, child: Center(child: Container(
                width: imageSize * .85, height: imageSize * .85,
                decoration: BoxDecoration(color: swatch, shape: BoxShape.circle)))),
              if (showLabel) ...[
                SizedBox(height: compact ? 3 : 6),
                SizedBox(height: compact ? 24 : 30, child: Center(child: Text(label,
                  textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: compact ? 8.5 : 10.5, height: 1.2,
                    color: selected ? _text : _muted)))),
              ],
            ])),
          ),
        ),
      ),
    ));
  }
}