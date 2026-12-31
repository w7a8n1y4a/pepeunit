import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../locale/failure.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../units/pipe.dart';
import '../../units/pipe_language.dart';
import '../../units/unit.dart';
import '../code/code_highlight.dart';
import '../code/code_panel.dart';
import '../library/docs_page.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'pipe_code_field.dart';
import 'units_chrome.dart' show unitPipeColor;

/// Coordinates route exits with the current editor.
class PipeEditorExit {
  final _editors = <ValueKey<String>, _PipeEditorState>{};

  bool get isOpen => _editors.isNotEmpty;

  FutureOr<bool> confirmRoute(ValueKey<String> routeKey) =>
      _editors[routeKey]?._requestExit() ?? true;
}

class UnitPipeEditorPage extends StatelessWidget {
  const UnitPipeEditorPage({
    required this.uuid,
    required this.exit,
    required this.routeKey,
    this.initialIo,
    this.onSaved,
    super.key,
  });

  final String uuid;
  final PipeEditorExit exit;
  final ValueKey<String> routeKey;
  final UnitIo? initialIo;
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) {
    final target = AppScope.of(context).target;
    return _PipeEditor(
      key: ValueKey((uuid, target?.url, target?.userUuid)),
      uuid: uuid,
      exit: exit,
      routeKey: routeKey,
      initialIo: initialIo,
      onSaved: onSaved,
      session: (target?.url, target?.userUuid),
    );
  }
}

class _PipeEditor extends StatefulWidget {
  const _PipeEditor({
    required this.uuid,
    required this.exit,
    required this.routeKey,
    required this.session,
    required this.initialIo,
    required this.onSaved,
    super.key,
  });

  final String uuid;
  final PipeEditorExit exit;
  final ValueKey<String> routeKey;
  final (String?, String?) session;
  final UnitIo? initialIo;
  final VoidCallback? onSaved;

  @override
  State<_PipeEditor> createState() => _PipeEditorState();
}

class _PipeEditorState extends State<_PipeEditor> with CodePanelState {
  static const _article = 'user/datapipe/datapipe';

  final _text = CodeController(language: CodeLanguage.yaml);
  UnitIo? _io;
  String _baseline = '';
  String? _message;
  final _editorKey = GlobalKey<PipeCodeFieldState>();
  late PipeLanguage _service;
  Map<String, Object?>? _options;
  Timer? _debounce;
  Future<bool>? _checking;
  List<PipeDiagnostic> _diagnostics = const [];
  Map<int, String> _lineMessages = const {};
  final _exitPromptKey = GlobalKey();
  Completer<bool>? _exitRequest;
  int _generation = 0;

  PipeSyntax? _syntax;
  List<PipeIssue> _issues = const [];
  String? _verdictFor;

  bool get _dirty => _text.text != _baseline;
  bool get _requiresConfirmation => pending == 'save' || _dirty;
  bool get _verified => _verdictFor == _text.text;
  bool get _idle => !loading && _io != null && pending == null;

  @override
  void initState() {
    super.initState();
    widget.exit._editors[widget.routeKey] = this;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _service = PipeLanguage(
      language: AppScope.of(context).vault.language,
      options: _options,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    final editors = widget.exit._editors;
    if (identical(editors[widget.routeKey], this)) {
      editors.remove(widget.routeKey);
    }
    _exitRequest?.complete(false);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final title = localized(language, 'Редактор DataPipe', 'DataPipe editor');
    final toolbar = _toolbar(language);
    final embedded = widget.initialIo != null;
    final Widget content = loading
        ? const LinearProgressIndicator(minHeight: 2)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_exitRequest != null) _exitPrompt(language),
              if (_io == null && failure != null)
                CatalogError(language: language, error: failure!, retry: _load),
              if (_io != null)
                _editor(language, embedded ? title : null, toolbar),
            ],
          );
    if (embedded) return content;
    return WorkspacePage(
      title: title,
      subtitle: _io?.topic,
      onBack: _back,
      actions: [toolbar],
      compactActions: [_toolbar(language, iconOnly: true)],
      child: content,
    );
  }

  Widget _editor(String language, String? heading, Widget toolbar) {
    final viewport = MediaQuery.sizeOf(context).height;
    final height = heading == null
        ? (viewport - 294).clamp(280.0, 980.0)
        : (viewport - 462).clamp(264.0, 780.0);
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading != null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    heading,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                toolbar,
              ],
            ),
          _assistance(language),
          const Divider(height: 12),
          SizedBox(
            height: height,
            child: PipeCodeField(
              key: _editorKey,
              controller: _text,
              language: language,
              service: _service,
              onChanged: _changed,
              lineMessages: _lineMessages,
            ),
          ),
          const Divider(height: 12),
          _feedback(language),
        ],
      ),
    );
  }

  Widget _feedback(String language) {
    String t(String ru, String en) => localized(language, ru, en);
    final checked = _verified && _issues.isEmpty;
    final status =
        failure ??
        _message ??
        (checked
            ? t('Проверка пройдена', 'Validation passed')
            : t('Проверка…', 'Checking…'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (failure != null || _message != null || _diagnostics.isEmpty)
          WorkspaceStatusText(
            label: status,
            tone: failure != null
                ? WorkspaceStatusTone.error
                : checked || _message != null
                ? WorkspaceStatusTone.success
                : WorkspaceStatusTone.neutral,
            live: true,
          ),
        for (final (index, issue) in _diagnostics.indexed)
          TextButton(
            key: ValueKey('pipe-problem-$index'),
            style: TextButton.styleFrom(
              foregroundColor: WorkspaceStatusTone.error.color,
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _editorKey.currentState?.jump(issue.line),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, size: 18),
                const SizedBox(width: 8),
                if (_syntax == null) ...[
                  Text(t('Строка ${issue.line}', 'Line ${issue.line}')),
                  const SizedBox(width: 12),
                ],
                Expanded(child: Text(issue.message)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _assistance(String language) => LayoutBuilder(
    builder: (_, box) {
      String t(String ru, String en) => localized(language, ru, en);
      final scale = layoutTextScalerOf(context).scale(14) / 14;
      final compact = box.maxWidth < 570 * scale;
      Widget action(
        String label,
        String hint,
        IconData icon,
        VoidCallback? invoke, {
        bool iconOnly = false,
      }) {
        final content = TextButton(
          onPressed: invoke,
          style: TextButton.styleFrom(
            foregroundColor: workspaceSecondary,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(40, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17),
              if (!iconOnly) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        );
        return HintTarget(
          id: hint,
          title: label,
          color: unitPipeColor,
          child: iconOnly ? Tooltip(message: label, child: content) : content,
        );
      }

      return Row(
        children: [
          TextFieldTapRegion(
            child: action(
              t('Подсказки · Ctrl+Space', 'Suggestions · Ctrl+Space'),
              'button-pipe-suggest',
              Icons.auto_fix_high_outlined,
              () => _editorKey.currentState?.suggest(),
              iconOnly: compact,
            ),
          ),
          Expanded(
            child: Align(
              alignment: compact
                  ? Alignment.center
                  : AlignmentDirectional.centerEnd,
              child: _menu(
                [
                  for (final name in pipeExamples.keys)
                    (
                      name,
                      'button-pipe-example-${name.toLowerCase()}',
                      Icons.copy_outlined,
                      () => _copyExample(name),
                    ),
                ],
                (open) => action(
                  t('Скопировать пример', 'Copy example'),
                  'button-pipe-examples',
                  Icons.content_copy_rounded,
                  open,
                  iconOnly: box.maxWidth < 238 * scale,
                ),
              ),
            ),
          ),
          action(
            t('Документация', 'Documentation'),
            'button-pipe-docs',
            Icons.menu_book_outlined,
            _openDocs,
            iconOnly: compact,
          ),
        ],
      );
    },
  );

  Widget _toolbar(String language, {bool iconOnly = false}) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = layoutTextScalerOf(context).scale(16) / 16;
      final showIcons = iconOnly || constraints.maxWidth >= 380 * scale;
      final compact = iconOnly || constraints.maxWidth < 300 * scale;
      return Wrap(
        alignment: WrapAlignment.end,
        spacing: compact ? 4 : 8,
        runSpacing: 8,
        children: [
          _fileMenu(language, compact: compact, showIcon: showIcons || compact),
          _tool(
            language,
            'Проверить',
            'Check',
            'button-pipe-check',
            _idle ? _checkTap : null,
            icon: showIcons ? Icons.check : null,
            iconOnly: iconOnly,
            operation: 'check',
          ),
          _tool(
            language,
            'Сохранить',
            'Save',
            'button-pipe-save',
            _idle ? _save : null,
            icon: showIcons ? Icons.save_outlined : null,
            iconOnly: iconOnly,
            operation: 'save',
            primary: true,
          ),
        ],
      );
    },
  );

  Widget _fileMenu(
    String language, {
    required bool compact,
    required bool showIcon,
  }) {
    final label = localized(language, 'Файл YAML', 'YAML file');
    final actions = [
      (
        localized(language, 'Копировать', 'Copy'),
        'button-copy',
        Icons.copy_outlined,
        _copy,
      ),
      (
        localized(language, 'Загрузить', 'Upload'),
        'button-pipe-import',
        Icons.file_upload_outlined,
        _import,
      ),
      (
        localized(language, 'Выгрузить', 'Download'),
        'button-pipe-export',
        Icons.file_download_outlined,
        _export,
      ),
    ];
    return _menu(
      actions,
      (open) => CatalogButton(
        label: label,
        icon: showIcon ? Icons.description_outlined : null,
        iconOnly: compact,
        hint: 'button-pipe-file',
        busy: const {'copy', 'import', 'export'}.contains(pending),
        onPressed: open,
      ),
    );
  }

  Widget _menu(
    List<(String, String, IconData, VoidCallback)> actions,
    Widget Function(VoidCallback?) button,
  ) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      style: const MenuStyle(
        alignment: AlignmentDirectional.bottomStart,
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      ),
      menuChildren: [
        WorkspaceSurface(
          opacity: 1,
          padding: const EdgeInsets.all(4),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (label, hint, icon, invoke) in actions)
                  HintTarget(
                    id: hint,
                    title: label,
                    color: unitPipeColor,
                    child: MenuItemButton(
                      leadingIcon: Icon(icon, size: 18),
                      onPressed: invoke,
                      child: Text(label),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
      builder: (_, controller, _) => button(
        !_idle
            ? null
            : controller.isOpen
            ? controller.close
            : controller.open,
      ),
    );
  }

  Widget _tool(
    String language,
    String ru,
    String en,
    String hint,
    VoidCallback? onTap, {
    IconData? icon,
    String? operation,
    bool primary = false,
    bool iconOnly = false,
  }) => CatalogButton(
    label: localized(language, ru, en),
    icon: icon,
    iconOnly: iconOnly,
    hint: hint,
    onPressed: onTap,
    primary: primary,
    busy: operation != null && pending == operation,
  );

  Widget _exitPrompt(String language) {
    final saving = pending == 'save';
    return Padding(
      key: _exitPromptKey,
      padding: const EdgeInsets.only(bottom: 16),
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WorkspaceStatus(
              label: saving
                  ? localized(
                      language,
                      'Дождитесь сохранения YAML.',
                      'Waiting for YAML to save.',
                    )
                  : localized(
                      language,
                      'Есть несохранённые изменения.',
                      'There are unsaved changes.',
                    ),
              tone: WorkspaceStatusTone.warning,
              live: true,
            ),
            _tool(
              language,
              'Продолжить правки',
              'Keep editing',
              'button-pipe-continue',
              () => _resolveExit(false),
            ),
            if (!saving)
              _tool(
                language,
                'Выйти без сохранения',
                'Discard changes',
                'button-pipe-discard',
                _discard,
              ),
          ],
        ),
      ),
    );
  }

  FutureOr<bool> _requestExit() {
    if (!_requiresConfirmation) return true;
    // Only the latest navigation attempt may leave the editor.
    _exitRequest?.complete(false);
    final request = Completer<bool>();
    setState(() => _exitRequest = request);
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final prompt = _exitPromptKey.currentContext;
      if (prompt != null && _exitRequest == request) {
        Scrollable.ensureVisible(prompt);
      }
    });
    return request.future;
  }

  void _resolveExit(bool allow) {
    final request = _exitRequest;
    if (request == null) return;
    setState(() => _exitRequest = null);
    request.complete(allow);
  }

  void _discard() {
    _put(_baseline);
    _changed();
    _resolveExit(true);
  }

  Future<void> _openDocs() async {
    final address = docsAddress(doc: _article);
    if (!_requiresConfirmation) {
      context.push(address);
      return;
    }
    if (await _requestExit() && mounted) context.go(address);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final path = GoRouterState.of(context).uri.path;
    context.go(path.substring(0, path.lastIndexOf('/')));
  }

  bool _currentSession(AppModel model) {
    final target = model.target;
    return mounted &&
        model.signedIn &&
        widget.session == (target?.url, target?.userUuid);
  }

  Future<void> _load() async {
    final data = await ask<({(UnitIo, String)? data})>((model) async {
      final io = widget.initialIo ?? await model.readUnitIo(widget.uuid);
      if (!_currentSession(model)) return (data: null);
      if (!unitOwnedBy(io.creatorUuid, model.target?.userUuid) ||
          model.portraitOf(model.target?.url ?? '')?.datapipe == false) {
        throw const LocalFailure(
          'Редактор доступен создателю входа или выхода на инстансе с DataPipe.',
          'The editor is available to the IO creator on an instance with DataPipe.',
        );
      }
      if (!io.pipeActive) {
        throw const LocalFailure(
          'Включите DataPipe для этого входа или выхода.',
          'Enable DataPipe for this input or output.',
        );
      }
      final text = (io.pipeYml ?? '').trim().isEmpty
          ? pipeConfigTemplate
          : utf8.decode(
              await model.pipeConfig(widget.uuid),
              allowMalformed: true,
            );
      return (data: _currentSession(model) ? (io, text) : null);
    });
    final loaded = data?.data;
    if (loaded == null) return;
    final (io, text) = loaded;
    _put(text);
    setState(() {
      _io = io;
      _baseline = text;
      loading = false;
    });
    unawaited(_readOptions());
    await _check();
  }

  Future<void> _readOptions() async {
    final model = AppScope.of(context);
    try {
      final options = await model.pipeOptions(widget.uuid);
      if (!_currentSession(model)) return;
      setState(() {
        _options = options;
        _service = PipeLanguage(
          language: model.vault.language,
          options: options,
        );
        _diagnose();
      });
    } catch (_) {
      // Compatible servers without options still support validation and save.
    }
  }

  void _put(String text) {
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _diagnose() {
    final text = _text.text;
    _syntax = pipeSyntaxIssue(text);
    if (_syntax case final syntax?) {
      _diagnostics = [
        PipeDiagnostic(syntax.line, pipeSyntaxText(_service.language, syntax)),
      ];
    } else if (_verified) {
      _diagnostics = [
        for (final issue in _issues)
          PipeDiagnostic(_service.issueLine(text, issue), pipeIssueText(issue)),
      ];
    } else {
      _diagnostics = _service.diagnose(text);
    }
    final grouped = <int, List<String>>{};
    for (final issue in _diagnostics) {
      (grouped[issue.line] ??= []).add(issue.message);
    }
    _lineMessages = grouped.map(
      (line, list) => MapEntry(line, list.join('\n')),
    );
    _text.problemLines = grouped.keys.toSet();
  }

  void _changed() {
    _generation++;
    _checking = null;
    _debounce?.cancel();
    setState(() {
      failure = null;
      _message = null;
      _verdictFor = null;
      _diagnose();
    });
    if (_diagnostics.isEmpty) {
      _debounce = Timer(const Duration(milliseconds: 650), _check);
    }
  }

  Future<bool> _check() {
    _debounce?.cancel();
    final running = _checking;
    if (running != null) return running;
    final ticket = ++_generation;
    return _checking = _validate(ticket).whenComplete(() {
      if (ticket == _generation) _checking = null;
    });
  }

  Future<bool> _validate(int ticket) async {
    final text = _text.text;
    final model = AppScope.of(context);
    bool current() =>
        _currentSession(model) && ticket == _generation && _text.text == text;
    try {
      if (!current()) return false;
      setState(_diagnose);
      if (_syntax != null) return false;
      final issues = await model.checkPipe(widget.uuid, utf8.encode(text));
      if (!current()) return false;
      setState(() {
        _issues = issues;
        _verdictFor = text;
        _diagnose();
      });
      return issues.isEmpty;
    } catch (error) {
      if (current()) {
        setState(
          () => failure = describeFailure('$error', model.vault.language),
        );
      }
      return false;
    }
  }

  Future<void> _checkTap() async {
    if (!_idle) return;
    _message = null;
    final language = AppScope.of(context).vault.language;
    var valid = false;
    await work('check', () async => valid = await _check(), hold: false);
    if (mounted && valid) {
      setState(
        () => _message = localized(
          language,
          'Проверка пройдена',
          'Validation passed',
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!_idle) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final text = _text.text;
    _message = null;
    var sent = false;
    final ok = await work('save', () async {
      if (_verified ? _issues.isNotEmpty : !await _check()) return;
      if (!_currentSession(model) || text != _text.text) return;
      await model.setPipe(widget.uuid, utf8.encode(text));
      sent = true;
    }, hold: false);
    if (!_currentSession(model)) return;
    if (ok && sent) {
      setState(() {
        _baseline = text;
        if (!_dirty) _message = localized(language, 'Сохранено', 'Saved');
      });
      widget.onSaved?.call();
    }
    if (!_dirty) _resolveExit(ok);
  }

  Future<void> _copy() async {
    final language = AppScope.of(context).vault.language;
    await _copyText(
      _text.text,
      localized(language, 'YAML скопирован', 'YAML copied'),
    );
  }

  Future<void> _copyExample(String name) async {
    final language = AppScope.of(context).vault.language;
    await _copyText(
      pipeExamples[name]!,
      localized(language, 'Пример $name скопирован', 'Example $name copied'),
    );
  }

  Future<void> _copyText(String text, String message) async {
    if (await work(
      'copy',
      () => Clipboard.setData(ClipboardData(text: text)),
      hold: false,
    )) {
      setState(() => _message = message);
    }
  }

  Future<void> _import() async {
    final model = AppScope.of(context);
    final language = model.vault.language;
    Uint8List? bytes;
    final ok = await work('import', () async {
      bytes = await model.files.pick(
        dialogTitle: localized(language, 'Конфиг DataPipe', 'DataPipe config'),
      );
    }, hold: false);
    if (!ok || bytes == null) return;
    _put(utf8.decode(bytes!, allowMalformed: true));
    _changed();
  }

  Future<void> _export() async {
    final model = AppScope.of(context);
    final stem = pipeFileStem(_io?.topic ?? '', 'data_pipe');
    await work(
      'export',
      () => model.saveBytes('$stem.yml', utf8.encode(_text.text)),
      hold: false,
    );
  }
}
