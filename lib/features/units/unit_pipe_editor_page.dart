import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../units/pipe.dart';
import '../../units/unit.dart';
import '../code/code_highlight.dart';
import '../code/code_panel.dart';
import '../code/code_view.dart';
import '../library/docs_page.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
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
  static const _debounce = Duration(milliseconds: 500);
  static const _article = 'user/datapipe/datapipe';

  final _text = CodeController(language: CodeLanguage.yaml);
  UnitIo? _io;
  String _baseline = '';
  String? _message;
  String? _options;
  final _exitPromptKey = GlobalKey();
  Completer<bool>? _exitRequest;
  int _generation = 0;
  Timer? _timer;

  PipeSyntax? _syntax;
  List<PipeIssue> _issues = const [];
  String? _verdictFor;

  bool get _dirty => _text.text != _baseline;
  bool get _requiresConfirmation => pending == 'save' || _dirty;
  bool get _verified => _verdictFor == _text.text;
  bool get _flawed => _syntax != null || (_verified && _issues.isNotEmpty);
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
  void dispose() {
    final editors = widget.exit._editors;
    if (identical(editors[widget.routeKey], this)) {
      editors.remove(widget.routeKey);
    }
    _exitRequest?.complete(false);
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final notice = _notice(language);
    final hasError =
        notice.label.isNotEmpty && notice.tone == WorkspaceStatusTone.error;
    final title = localized(language, 'Редактор DataPipe', 'DataPipe editor');
    final toolbar = _toolbar(language);
    final embedded = widget.initialIo != null;
    final Widget content = loading
        ? const LinearProgressIndicator(minHeight: 2)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_exitRequest != null) _exitPrompt(language),
              if (hasError)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _status(notice),
                  ),
                ),
              if (_io != null)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final editor = _editor(
                      note: !hasError && notice.label.isNotEmpty
                          ? _status(notice)
                          : null,
                      heading: embedded
                          ? Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 12,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                ),
                                toolbar,
                              ],
                            )
                          : null,
                    );
                    final reference = _reference(language);
                    if (constraints.maxWidth < 850) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 16,
                        children: [editor, reference],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 20,
                      children: [
                        Expanded(child: editor),
                        SizedBox(width: 285, child: reference),
                      ],
                    );
                  },
                ),
            ],
          );
    if (embedded) return content;
    return WorkspacePage(
      title: title,
      subtitle: _io?.topic,
      onBack: _back,
      actions: [toolbar],
      child: content,
    );
  }

  Widget _status(({String label, WorkspaceStatusTone tone}) notice) =>
      SelectionArea(
        child: WorkspaceStatus(
          label: notice.label,
          tone: notice.tone,
          live: true,
        ),
      );

  Widget _editor({Widget? heading, Widget? note}) {
    final embedded = heading != null;
    final viewport = MediaQuery.sizeOf(context).height;
    final height = embedded
        ? (viewport - 420).clamp(240.0, 680.0)
        : (viewport - 320).clamp(280.0, 900.0);
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading != null) ...[heading, const Divider(height: 16)],
          if (embedded && note != null) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: note),
            const Divider(height: 12),
          ],
          SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, constraints) => CodeEditor(
                controller: _text,
                layout: CodeLayout.of(
                  context,
                  text: _text.text,
                  fontSize: 14,
                  width: max(1.0, constraints.maxWidth - codeBarRoom),
                ),
                errorLine: _syntax?.line,
                onChanged: _changed,
              ),
            ),
          ),
          if (!embedded && note != null) ...[
            const Divider(height: 12),
            Align(alignment: AlignmentDirectional.centerStart, child: note),
          ],
        ],
      ),
    );
  }

  Widget _toolbar(String language) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final showIcons = constraints.maxWidth >= 380 * scale;
      final compact = constraints.maxWidth < 300 * scale;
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
            operation: 'check',
          ),
          _tool(
            language,
            'Сохранить',
            'Save',
            'button-pipe-save',
            _idle && !_flawed ? _save : null,
            icon: showIcons ? Icons.save_outlined : null,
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
      builder: (_, controller, _) => CatalogButton(
        label: label,
        icon: showIcon ? Icons.description_outlined : null,
        iconOnly: compact,
        hint: 'button-pipe-file',
        busy: const {'copy', 'import', 'export'}.contains(pending),
        onPressed: _idle
            ? () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                }
              }
            : null,
      ),
    );
  }

  Widget _reference(String language) {
    return WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localized(language, 'Этапы DataPipe', 'DataPipe stages'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          for (final (key, ru, en) in _stages) ...[
            Text(key, style: codeMono(12, color: unitPipeColor)),
            const SizedBox(height: 3),
            Text(localized(language, ru, en)),
            const SizedBox(height: 12),
          ],
          _tool(
            language,
            'Документация',
            'Documentation',
            'button-pipe-docs',
            _openDocs,
          ),
          _tool(
            language,
            _options == null ? 'Допустимые параметры' : 'Скрыть параметры',
            _options == null ? 'Allowed options' : 'Hide options',
            'button-pipe-options',
            _idle ? _showOptions : null,
            operation: 'options',
          ),
          if (_options case final options?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localized(
                      language,
                      'Параметры DataPipe',
                      'DataPipe options',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(options, style: codeMono(14)),
                ],
              ),
            ),
          const Divider(height: 20),
          Text(localized(language, 'Скопировать пример', 'Copy an example')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in pipeExamples.keys)
                _tool(
                  language,
                  name,
                  name,
                  'button-pipe-example-${name.toLowerCase()}',
                  _idle ? () => _copyExample(name) : null,
                ),
            ],
          ),
        ],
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
  }) => CatalogButton(
    label: localized(language, ru, en),
    icon: icon,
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

  ({String label, WorkspaceStatusTone tone}) _notice(String language) {
    if (failure case final failed?) {
      return (label: failed, tone: WorkspaceStatusTone.error);
    }
    if (_syntax case final syntax?) {
      return (
        label: pipeSyntaxText(language, syntax),
        tone: WorkspaceStatusTone.error,
      );
    }
    if (_verified && _issues.isNotEmpty) {
      return (
        label: [for (final issue in _issues) pipeIssueText(issue)].join('\n'),
        tone: WorkspaceStatusTone.error,
      );
    }
    return (label: _message ?? '', tone: WorkspaceStatusTone.success);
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
    await _check();
  }

  void _put(String text) {
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _changed() {
    _timer?.cancel();
    _generation++;
    setState(() {
      failure = null;
      _message = null;
      _syntax = pipeSyntaxIssue(_text.text);
    });
    if (_syntax == null) _timer = Timer(_debounce, _check);
  }

  Future<bool> _check() async {
    _timer?.cancel();
    final text = _text.text;
    final ticket = ++_generation;
    final syntax = pipeSyntaxIssue(text);
    setState(() => _syntax = syntax);
    if (syntax != null) return false;
    final model = AppScope.of(context);
    if (!_currentSession(model)) return false;
    bool current() =>
        _currentSession(model) && ticket == _generation && _text.text == text;
    try {
      final issues = await model.checkPipe(widget.uuid, utf8.encode(text));
      if (!current()) return false;
      setState(() {
        _issues = issues;
        _verdictFor = text;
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

  Future<void> _showOptions() async {
    if (_options != null) {
      setState(() => _options = null);
      return;
    }
    final model = AppScope.of(context);
    String? options;
    final ok = await work('options', () async {
      options = const JsonEncoder.withIndent('  ')
          .convert(await model.pipeOptions(widget.uuid));
    }, hold: false);
    if (ok) setState(() => _options = options);
  }

  Future<void> _save() async {
    if (!_idle || _flawed) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final text = _text.text;
    _message = null;
    var sent = false;
    final ok = await work('save', () async {
      if (!_verified && !await _check()) return;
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

const _stages = [
  (
    'active_period',
    'Определяет, в какое время принимать сообщения.',
    'Sets when messages are accepted.',
  ),
  (
    'filters',
    'Отбирает сообщения по значениям, размеру и частоте.',
    'Filters messages by value, size, and rate.',
  ),
  (
    'transformations',
    'При необходимости меняет числа или выделяет часть текста.',
    'Optionally changes numbers or extracts part of the text.',
  ),
  (
    'processing_policy',
    'Задаёт, какие значения хранить и как долго.',
    'Controls which values to store and how long to keep them.',
  ),
  (
    'alerts',
    'При необходимости отправляет уведомления по обработанным значениям.',
    'Optionally sends alerts based on processed values.',
  ),
];
