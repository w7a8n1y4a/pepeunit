import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/code_format.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../code/code_highlight.dart';
import '../code/code_modal.dart';
import '../code/code_panel.dart';
import '../code/code_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';

Color logLevelColor(String level) {
  switch (level.toLowerCase()) {
    case 'info':
      return const Color(0xFF00C853);
    case 'warning':
      return const Color(0xFFFFA392);
    case 'error':
      return errorColor;
    case 'critical':
      return const Color(0xFFC77DFF);
    default:
      return const Color(0xFFFFFFFF);
  }
}

String _logRow(UnitLog log) =>
    '${log.level.toUpperCase()} - ${shortStamp(log.created)} - ${log.text}';

/// Console of one unit. The newest line is in view. Scrolling up asks for
/// the older page. Line numbers stay off.
class UnitLogPanel extends StatefulWidget {
  const UnitLogPanel({
    required this.uuid,
    required this.heightLimit,
    super.key,
  });

  final String uuid;
  final double heightLimit;

  @override
  State<UnitLogPanel> createState() => _UnitLogPanelState();
}

class _UnitLogPanelState extends State<UnitLogPanel> with CodePanelState {
  final Set<String> _levels = {...logLevels};

  /// Newest first. Older pages are added at the end.
  List<UnitLog> _logs = const [];
  var _count = 0;
  var _offset = 0;
  var _loadingOlder = false;
  var _saving = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final panel = CodeModal(
      embedded: true,
      stackActions: true,
      title: localized(language, 'Логи', 'Logs'),
      color: unitsColor,
      note: failure,
      copy: _transcript,
      onDownload: _download,
      downloading: _saving,
      actions: (font) => [
        for (final level in logLevels)
          CodeChip(
            label: level,
            on: _levels.contains(level),
            font: font,
            color: logLevelColor(level),
            onTap: () => _toggle(level),
            hint: 'button-log-level',
          ),
        SizedBox(width: font * 0.3),
      ],
      body: (codeFont, _) => loading && _logs.isEmpty
          ? const SizedBox.expand()
          : _logs.isEmpty && _offset >= _count && failure == null
          ? Align(
              alignment: AlignmentDirectional.topStart,
              child: Text(
                localized(language, 'Записей пока нет', 'No log entries yet'),
              ),
            )
          : LogView(
              count: _logs.length,
              fontSize: codeFont,
              canLoadOlder: !loading && !_loadingOlder && _offset < _count,
              onOlder: _older,
              itemBuilder: (context, index) {
                final log = _logs[index];
                return Text.rich(
                  TextSpan(
                    style: codeMono(codeFont),
                    children: [
                      TextSpan(
                        text: log.level.toUpperCase(),
                        style: codeMono(
                          codeFont,
                          color: logLevelColor(log.level),
                        ),
                      ),
                      TextSpan(
                        text: ' - ${shortStamp(log.created)} - ${log.text}',
                      ),
                    ],
                  ),
                );
              },
            ),
    );
    return SizedBox(
      height: (112.0 + _logs.length * 26)
          .clamp(220.0, widget.heightLimit)
          .toDouble(),
      child: panel,
    );
  }

  /// Oldest line first, as a person reads a file.
  String _transcript() => _logs.reversed.map(_logRow).join('\n');

  List<String>? get _filter =>
      _levels.length == logLevels.length ? null : _levels.toList();

  void _toggle(String level) {
    if (_levels.contains(level)) {
      if (_levels.length == 1) return;
      _levels.remove(level);
    } else {
      _levels.add(level);
    }
    _reload();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    setState(() {
      loading = true;
      _logs = const [];
      _count = 0;
      _offset = 0;
      _loadingOlder = false;
      failure = null;
    });
    final page = await ask(
      (model) => model.unitLogs(
        uuid: widget.uuid,
        offset: 0,
        limit: model.pageLimit,
        levels: _filter,
      ),
    );
    if (page == null || generation != _generation) return;
    setState(() {
      _logs = page.logs;
      _count = page.count;
      _offset = page.logs.length;
      loading = false;
    });
  }

  Future<void> _older() async {
    if (_loadingOlder || loading || _offset >= _count) return;
    final generation = _generation;
    setState(() => _loadingOlder = true);
    final page = await ask(
      (model) => model.unitLogs(
        uuid: widget.uuid,
        offset: _offset,
        limit: model.pageLimit,
        levels: _filter,
      ),
    );
    if (generation != _generation) return;
    if (page == null) {
      if (mounted) setState(() => _loadingOlder = false);
      return;
    }
    final known = {for (final log in _logs) log.uuid};
    final fresh = [
      for (final log in page.logs)
        if (!known.contains(log.uuid)) log,
    ];
    setState(() {
      _loadingOlder = false;
      if (fresh.isEmpty) {
        _offset = _count;
      } else {
        _logs = [..._logs, ...fresh];
        _offset += page.logs.length;
      }
    });
  }

  Future<void> _download() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      failure = null;
    });
    await ask(
      (model) async => model.saveBytes(
        'unit-${widget.uuid}.log',
        await model.downloadUnitLogs(widget.uuid),
      ),
    );
    if (mounted) setState(() => _saving = false);
  }
}

/// State storage of one unit, with line numbers.
class UnitStoragePanel extends StatefulWidget {
  const UnitStoragePanel({
    required this.uuid,
    this.onClose,
    this.embedded = false,
    super.key,
  });

  final String uuid;
  final VoidCallback? onClose;
  final bool embedded;

  @override
  State<UnitStoragePanel> createState() => _UnitStoragePanelState();
}

class _UnitStoragePanelState extends State<UnitStoragePanel>
    with CodePanelState {
  String _text = '';
  var _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return CodeModal(
      fullPage: true,
      embedded: widget.embedded,
      title: localized(language, 'Хранилище аппарата', 'Unit storage'),
      color: unitsColor,
      onClose: widget.onClose,
      note: failure,
      text: _text,
      copy: () => _text,
      onDownload: _download,
      downloading: _saving,
      body: (_, layout) => CodeView(layout: layout!),
    );
  }

  Future<void> _load() async {
    final raw = await ask((model) => model.unitStateStorage(widget.uuid));
    if (raw == null) return;
    setState(() {
      _text = presentStorage(raw);
      loading = false;
    });
  }

  Future<void> _download() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      failure = null;
    });
    final name =
        'storage-${widget.uuid}.${prettyJson(_text) == null ? 'txt' : 'json'}';
    await ask(
      (model) => model.saveBytes(name, Uint8List.fromList(utf8.encode(_text))),
    );
    if (mounted) setState(() => _saving = false);
  }
}

/// JSON editor for the unit environment.
class UnitEnvPanel extends StatefulWidget {
  const UnitEnvPanel({
    required this.uuid,
    this.onClose,
    this.embedded = false,
    super.key,
  });

  final String uuid;
  final VoidCallback? onClose;
  final bool embedded;

  @override
  State<UnitEnvPanel> createState() => _UnitEnvPanelState();
}

class _UnitEnvPanelState extends State<UnitEnvPanel> with CodePanelState {
  final _text = CodeController(language: CodeLanguage.json);
  String _baseline = '';
  bool _loaded = false;
  bool _hasEmptySettings = false;
  num? _maxChars;
  String? _schema;
  String? _schemaFailure;
  EnvNote? _issue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      _loadSchema();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final clean = _text.text == _baseline;
    final problem = _issue?.text ?? failure;
    final maxChars = _maxChars;
    final hints = [
      if (_hasEmptySettings)
        localized(
          language,
          'Заполните обязательные поля по манифесту.',
          'Fill in the required settings from the manifest.',
        ),
      if (maxChars != null)
        localized(
          language,
          'Максимум $maxChars симв. в окружении',
          'Maximum of $maxChars characters in the environment',
        ),
    ];
    return CodeModal(
      fullPage: true,
      embedded: widget.embedded,
      stackActions: widget.embedded,
      title: localized(
        language,
        'Переменные окружения',
        'Environment variables',
      ),
      color: unitsColor,
      onClose: widget.onClose,
      barrierCloses: clean && pending == null,
      note: problem ?? (hints.isEmpty ? null : hints.join('\n')),
      noteColor: problem == null ? hexMuted : errorColor,
      noteLines: 3,
      noteBelowBody: true,
      text: _text.text,
      copy: () => _text.text,
      actions: (font) => [
        CodeWordButton(
          label: localized(language, 'Сохранить', 'Save'),
          font: font,
          color: unitAddColor,
          enabled: _loaded && !loading && pending == null,
          busy: pending == 'save',
          onTap: _save,
          hint: 'button-env-save',
        ),
        CodeWordButton(
          label: localized(language, 'Сброс', 'Reset'),
          font: font,
          color: accessColor,
          enabled: _loaded && !loading && pending == null,
          busy: pending == 'reset',
          onTap: _reset,
          hint: 'button-env-reset',
        ),
      ],
      body: (font, layout) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Expanded(
            flex: 3,
            child: CodeEditor(
              controller: _text,
              layout: layout!,
              errorLine: _issue?.line,
              readOnly: !_loaded || loading || pending == 'reset',
              onChanged: () => setState(() {
                _issue = null;
                failure = null;
              }),
            ),
          ),
          Expanded(
            flex: 2,
            child: WorkspaceSurface(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Text('unit.yml · env', maxLines: 1, style: codeMono(font)),
                  if (_schema case final yaml?)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => CodeView(
                          language: CodeLanguage.yaml,
                          layout: CodeLayout.of(
                            context,
                            text: yaml,
                            fontSize: font,
                            width: constraints.maxWidth - codeBarRoom,
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          _schemaFailure ??
                              localized(
                                language,
                                'Загружаем раздел env…',
                                'Loading the env section…',
                              ),
                          style: codeMono(font, color: hexMuted),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    if (!loading) setState(() => loading = true);
    final env = await ask((model) => model.unitEnv(widget.uuid));
    if (env == null) return;
    final pretty = envText(env);
    _text.value = TextEditingValue(
      text: pretty,
      selection: TextSelection.collapsed(offset: pretty.length),
    );
    setState(() {
      _baseline = pretty;
      _loaded = true;
      _issue = null;
      _hasEmptySettings = env.values.any(
        (value) => value == null || value == '',
      );
      failure = null;
    });
    final maxChars =
        _maxChars ?? await ask((model) => model.unitEnvMaxChars(widget.uuid));
    if (!mounted) return;
    setState(() {
      _maxChars = maxChars;
      loading = false;
    });
  }

  Future<void> _loadSchema() async {
    final model = AppScope.of(context);
    try {
      final schema = model.signedIn
          ? await model.unitEnvSchema(widget.uuid)
          : null;
      if (!mounted) return;
      setState(() {
        _schema = schema;
        if (schema == null) {
          _schemaFailure = localized(
            model.vault.language,
            'Раздел env из unit.yml недоступен.',
            'The env section of unit.yml is unavailable.',
          );
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _schemaFailure = describeFailure('$error', model.vault.language);
      });
    }
  }

  Future<void> _save() async {
    if (!_loaded || loading || pending != null) return;
    final language = AppScope.of(context).vault.language;
    final draft = _text.text;
    final syntax = envIssue(language, draft);
    if (syntax != null) {
      setState(() => _issue = syntax);
      return;
    }
    final env = envObject(draft);
    if (env == null) return;
    final model = AppScope.of(context);
    EnvNote? issue;
    Map<String, Object?>? stored;
    final completed = await work('save', () async {
      setState(() => _issue = null);
      try {
        await model.setUnitEnv(widget.uuid, env);
      } on ApiException catch (error) {
        issue = envServerIssue(language, error.body);
        if (issue == null) rethrow;
        return;
      }
      if (mounted) stored = await ask((model) => model.unitEnv(widget.uuid));
    });
    if (!completed) return;
    setState(() {
      if (issue != null) {
        if (_text.text == draft) _issue = issue;
      } else {
        final saved = stored ?? env;
        final identicalValues =
            env.length == saved.length &&
            saved.entries.every(
              (entry) =>
                  env.containsKey(entry.key) &&
                  jsonEncode(env[entry.key]) == jsonEncode(entry.value),
            );
        _baseline = identicalValues ? draft : envText(saved);
        if (_text.text == draft && !identicalValues) {
          final selection = _text.selection;
          final end = _baseline.length;
          _text.value = TextEditingValue(
            text: _baseline,
            selection: TextSelection(
              baseOffset: selection.baseOffset.clamp(0, end),
              extentOffset: selection.extentOffset.clamp(0, end),
            ),
          );
        }
        _hasEmptySettings = saved.values.any(
          (value) => value == null || value == '',
        );
      }
    });
  }

  Future<void> _reset() async {
    final model = AppScope.of(context);
    if (await work('reset', () => model.resetUnitEnv(widget.uuid))) {
      await _load();
    }
  }
}

/// The full value of an input or an output.
class UnitIoValuePanel extends StatelessWidget {
  const UnitIoValuePanel({required this.io, super.key});

  final UnitIo io;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final text = ioValueShown(io.state);
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (io.lastMessageError case final error? when error.isNotEmpty)
          CatalogError(language: language, error: error),
        SizedBox(
          height: 360,
          child: CodeModal(
            embedded: true,
            title: localized(language, 'Последнее значение', 'Latest value'),
            color: unitIoTone(io.input),
            minFont: 15,
            minCodeFont: 14,
            text: text.isEmpty
                ? localized(language, 'Значения пока нет', 'No value yet')
                : text,
            copy: () => text,
            body: (_, layout) => CodeView(layout: layout!),
          ),
        ),
      ],
    );
  }
}
