import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/escape.dart';
import '../../registry/repo.dart' show shortStamp;
import '../../units/code_format.dart';
import '../../units/pipe.dart';
import '../../units/unit.dart';
import '../code/code_highlight.dart';
import '../code/code_modal.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'unit_pipe_editor_page.dart';
import 'units_chrome.dart';

export 'unit_pipe_editor_page.dart';

class UnitPipeDataPage extends StatefulWidget {
  const UnitPipeDataPage({
    required this.uuid,
    required this.scope,
    this.initialType,
    super.key,
  });

  final String uuid;
  final int scope;
  final String? initialType;

  @override
  State<UnitPipeDataPage> createState() => _UnitPipeDataPageState();
}

class _UnitPipeDataPageState extends State<UnitPipeDataPage>
    with PagedSearch<UnitPipeDataPage> {
  late String _type = _initialType;
  List<PipeRow> _rows = const [];
  var _count = 0;

  String get _initialType => pipePolicies.contains(widget.initialType)
      ? widget.initialType!
      : 'LastValue';

  @override
  int scopeOf(UnitPipeDataPage widget) => widget.scope;

  @override
  void didUpdateWidget(UnitPipeDataPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid != oldWidget.uuid ||
        widget.initialType != oldWidget.initialType) {
      _select(_initialType);
    }
  }

  void _select(String type) {
    _type = type;
    _rows = const [];
    _count = 0;
    retune();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final policy = localized(language, 'Политика хранения', 'Storage policy');
    final title = localized(language, 'Данные DataPipe', 'DataPipe data');
    return CatalogPage(
      language: language,
      title: title,
      onBack: () => popOrHome(context),
      filters: [
        HintTarget(
          id: 'filter',
          title: policy,
          color: unitPipeColor,
          child: CatalogFilterGroup(
            label: policy,
            choices: [
              for (final type in pipePolicies)
                (
                  label: pipePolicyLabel(language, type),
                  selected: type == _type,
                  onTap: () {
                    if (type != _type) _select(type);
                  },
                ),
            ],
          ),
        ),
      ],
      pagination: CatalogPagination(
        language: language,
        offset: offset,
        limit: limit,
        count: _count,
        busy: loading,
        onStep: (direction) =>
            step(direction, limit: limit, count: _count, capacity: limit),
      ),
      busy: loading,
      failure: failure,
      retry: load,
      items: [
        for (final row in _rows)
          CatalogCard(
            title: row.text.trim().isEmpty
                ? localized(language, 'Пустое значение', 'Empty value')
                : row.text,
            detail: shortStamp(row.time),
            icon: 'assets/icons/objects/file.svg',
            hint: 'row',
            onTap: () => showCodeText(
              context,
              title: localized(language, 'Значение DataPipe', 'DataPipe value'),
              color: unitPipeColor,
              text: prettyJson(row.text) ?? row.text,
              language: CodeLanguage.auto,
            ),
          ),
      ],
    );
  }

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    final page = await model.pipeData(
      uuid: widget.uuid,
      type: _type,
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
    );
    return () {
      _rows = page.rows;
      _count = page.count;
    };
  }
}

class UnitPipePage extends StatefulWidget {
  const UnitPipePage({
    required this.uuid,
    this.initialIo,
    this.editorExit,
    this.editorRouteKey,
    this.onChanged,
    super.key,
  });

  final String uuid;
  final UnitIo? initialIo;
  final PipeEditorExit? editorExit;
  final ValueKey<String>? editorRouteKey;
  final ValueChanged<UnitIo>? onChanged;

  @override
  State<UnitPipePage> createState() => _UnitPipePageState();
}

class _UnitPipePageState extends State<UnitPipePage> {
  UnitIo? _io;
  String? _failure;
  var _loading = true;
  String? _pending;
  var _confirming = false;
  var _done = false;
  Timer? _doneTimer;
  final _localExit = PipeEditorExit();

  PipeEditorExit get _exit => widget.editorExit ?? _localExit;
  ValueKey<String> get _routeKey =>
      widget.editorRouteKey ?? ValueKey(widget.uuid);

  bool get _ready => _io != null && !_loading && _pending == null;
  bool get _on => _io?.pipeActive == true;
  bool get _embedded => widget.initialIo != null;

  @override
  void initState() {
    super.initState();
    if (widget.initialIo case final io?) {
      _io = io;
      _loading = false;
    } else {
      _loadAfterLayout();
    }
  }

  @override
  void didUpdateWidget(UnitPipePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid != oldWidget.uuid) {
      _doneTimer?.cancel();
      _io = widget.initialIo;
      _failure = null;
      _loading = _io == null;
      _pending = null;
      _confirming = false;
      _done = false;
      if (_loading) _loadAfterLayout();
    } else if (widget.initialIo != oldWidget.initialIo && _pending == null) {
      _io = widget.initialIo;
    }
  }

  void _loadAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final io = _io;
    final policy = pipePolicyOfStored(io?.pipeYml);
    final policyLabel = policy == null
        ? null
        : pipePolicyLabel(language, policy);
    final enabled = _ready && _on && !_confirming;
    final title = localized(
      language,
      'Обработка DataPipe',
      'DataPipe processing',
    );
    final status = _on
        ? localized(language, 'Включён', 'Enabled')
        : localized(language, 'Выключен', 'Disabled');
    final flag = HintTarget(
      id: 'node-pipe-flag',
      title: title,
      color: unitPipeColor,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: _embedded,
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WorkspaceStatus(
              label: status,
              tone: _on
                  ? WorkspaceStatusTone.success
                  : WorkspaceStatusTone.neutral,
              compact: true,
            ),
            if (_embedded && _on && policyLabel != null) Text(policyLabel),
          ],
        ),
        value: _on,
        activeThumbColor: addColor,
        activeTrackColor: addColor.withValues(alpha: 0.28),
        onChanged: _ready && !_confirming ? (_) => _toggle() : null,
      ),
    );
    final pipeError = io?.pipeError;
    final data = _dataControls(language, policy, enabled: enabled);
    final content = Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          CatalogError(
            language: language,
            error: failure,
            retry: io == null ? _load : null,
          ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (pipeError != null && pipeError.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SelectionArea(
              child: WorkspaceStatus(
                label: pipeError,
                tone: WorkspaceStatusTone.error,
                live: true,
              ),
            ),
          ),
        if (io != null)
          if (_embedded) ...[
            WorkspaceSurface(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [flag, data],
              ),
            ),
            if (_on)
              UnitPipeEditorPage(
                uuid: widget.uuid,
                exit: _exit,
                routeKey: _routeKey,
                initialIo: io,
                onSaved: () => unawaited(_load()),
              ),
          ] else ...[
            DetailSection(
              title: localized(language, 'Обработка', 'Processing'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  flag,
                  if (policyLabel != null)
                    Text(
                      policyLabel,
                      style: const TextStyle(color: workspaceSecondary),
                    ),
                  CatalogButton(
                    label: localized(language, 'Редактор', 'Editor'),
                    icon: Icons.edit_outlined,
                    hint: 'node-pipe-editor',
                    onPressed: enabled ? _openEditor : null,
                  ),
                ],
              ),
            ),
            DetailSection(
              title: localized(language, 'Данные DataPipe', 'DataPipe data'),
              child: data,
            ),
          ],
      ],
    );
    if (_embedded) return content;
    return WorkspacePage(
      title: 'DataPipe',
      subtitle: _io?.topic,
      maxWidth: 720,
      onBack: () {
        if (_confirming && _ready) {
          _cancel();
        } else {
          popOrHome(context);
        }
      },
      child: content,
    );
  }

  Widget _dataControls(
    String language,
    String? policy, {
    required bool enabled,
  }) {
    final deleteLabel = localized(
      language,
      'Удалить все данные',
      'Delete all data',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            CatalogButton(
              label: localized(language, 'Данные', 'Data'),
              icon: Icons.storage_outlined,
              hint: 'node-pipe-data',
              onPressed: enabled ? () => _openData(policy) : null,
            ),
            if (policy != 'LastValue') ...[
              CatalogButton(
                label: _embedded
                    ? localized(language, 'Загрузить CSV', 'Upload CSV')
                    : localized(language, 'Загрузить данные', 'Upload data'),
                icon: Icons.file_upload_outlined,
                hint: 'node-pipe-import',
                busy: _pending == 'import',
                onPressed: enabled ? _importData : null,
              ),
              CatalogButton(
                label: _embedded
                    ? localized(language, 'Скачать ZIP', 'Download ZIP')
                    : localized(language, 'Выгрузить данные', 'Download data'),
                icon: Icons.file_download_outlined,
                hint: 'node-pipe-export',
                busy: _pending == 'export',
                onPressed: enabled ? _exportData : null,
              ),
            ],
            if (!_confirming)
              CatalogButton(
                label: deleteLabel,
                icon: Icons.delete_outline,
                hint: 'node-pipe-clear',
                primary: true,
                danger: true,
                onPressed: enabled
                    ? () => setState(() => _confirming = true)
                    : null,
              ),
          ],
        ),
        if (_confirming)
          EscapeTarget(
            kind: EscapeKind.close,
            onEscape: _ready ? _cancel : null,
            child: Column(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  localized(
                    language,
                    'Удалить все сохранённые значения этого топика?',
                    'Delete all stored values for this topic?',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CatalogButton(
                      label: localized(language, 'Отмена', 'Cancel'),
                      hint: 'pipe-cancel',
                      onPressed: _ready ? _cancel : null,
                    ),
                    CatalogButton(
                      label: deleteLabel,
                      icon: Icons.delete_outline,
                      hint: 'node-pipe-confirm',
                      primary: true,
                      danger: true,
                      busy: _pending == 'confirm',
                      onPressed: _ready && _on ? _clear : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_done)
          WorkspaceStatus(
            label: localized(language, 'Готово', 'Done'),
            tone: WorkspaceStatusTone.success,
            live: true,
          ),
      ],
    );
  }

  void _cancel() => setState(() => _confirming = false);

  Future<void> _openData(String? policy) async {
    if (_embedded && !await _exit.confirmRoute(_routeKey)) return;
    if (!mounted) return;
    context.push(
      '/units/pipe/${widget.uuid}/data?type=${policy ?? 'LastValue'}',
    );
  }

  Future<void> _openEditor() async {
    final path = '${GoRouterState.of(context).uri.path}/editor';
    await context.push(path);
    if (mounted) await _load();
  }

  Future<bool> _run(String id, Future<void> Function() job) async {
    if (!_ready) return false;
    final uuid = widget.uuid;
    setState(() {
      _pending = id;
      _failure = null;
      _done = false;
    });
    try {
      await job();
      if (!mounted || widget.uuid != uuid) return false;
      setState(() => _pending = null);
      return true;
    } catch (error) {
      if (!mounted || widget.uuid != uuid) return false;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
      return false;
    }
  }

  void _flash() {
    _doneTimer?.cancel();
    setState(() => _done = true);
    _doneTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _done = false);
    });
  }

  Future<void> _toggle() async {
    final io = _io;
    if (io == null || !_ready) return;
    if (_embedded && io.pipeActive && !await _exit.confirmRoute(_routeKey)) {
      return;
    }
    if (!mounted || _io?.pipeActive != io.pipeActive) return;
    final model = AppScope.of(context);
    UnitIo? saved;
    await _run('flag', () async {
      saved = await model.updateUnitIo(widget.uuid, {
        'is_data_pipe_active': !io.pipeActive,
      });
    });
    if (saved case final next? when mounted && next.uuid == widget.uuid) {
      _take(next);
    }
  }

  Future<void> _importData() async {
    if (!_on) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final uuid = widget.uuid;
    var imported = false;
    final finished = await _run('import', () async {
      final file = await model.files.pick(
        dialogTitle: localized(language, 'CSV с данными', 'CSV with data'),
      );
      if (file == null || !mounted || widget.uuid != uuid) return;
      await model.uploadPipeCsv(uuid, file);
      imported = true;
    });
    if (finished && imported) _flash();
  }

  Future<void> _exportData() async {
    if (!_on) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    var saved = false;
    final stem = pipeFileStem(_io?.topic ?? '', 'data_pipe');
    final finished = await _run('export', () async {
      final bytes = await model.pipeCsv(uuid);
      if (!mounted || widget.uuid != uuid) return;
      saved = await model.saveBytes('$stem.zip', bytes);
    });
    if (finished && saved) _flash();
  }

  Future<void> _clear() async {
    if (!_on || !_confirming) return;
    final model = AppScope.of(context);
    final cleared = await _run(
      'confirm',
      () => model.deletePipeData(widget.uuid),
    );
    if (cleared) {
      _cancel();
      _flash();
    }
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final session = (model.target?.url, model.target?.userUuid);
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session == (model.target?.url, model.target?.userUuid);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(uuid);
      if (current()) _take(io);
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  void _take(UnitIo io) {
    setState(() => _io = io);
    widget.onChanged?.call(io);
  }
}
