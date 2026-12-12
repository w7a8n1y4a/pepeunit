import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../hive/hint.dart';
import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../code/code_modal.dart';
import '../dashboards/dashboard_editor_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';

class InstanceDashboardLogContent extends StatefulWidget {
  const InstanceDashboardLogContent({
    required this.window,
    required this.scrollController,
    this.refreshRevision = 0,
    super.key,
  });

  final String window;
  final ScrollController scrollController;
  final int refreshRevision;

  @override
  State<InstanceDashboardLogContent> createState() =>
      _InstanceDashboardLogContentState();
}

class _InstanceDashboardLogContentState
    extends State<InstanceDashboardLogContent> {
  static const _backend = 'backend';
  static const _levels = ['DEBUG', 'INFO', 'WARNING', 'ERROR', 'CRITICAL'];

  var _query = '';
  var _container = _backend;
  var _pickedLevels = <String>{};
  var _grouped = false;
  final _containers = <String>{};
  var _legacySourcesRequested = false;
  Future<InstanceDashboardLogs>? _logs;
  Completer<void>? _pending;
  Completer<void>? _legacyAbort;

  @override
  void didUpdateWidget(InstanceDashboardLogContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window != widget.window ||
        (oldWidget.refreshRevision != widget.refreshRevision &&
            _pending == null)) {
      _invalidateLogs();
    }
  }

  @override
  void dispose() {
    _pending?.complete();
    _legacyAbort?.complete();
    super.dispose();
  }

  void _invalidateLogs() {
    _pending?.complete();
    _pending = null;
    _logs = null;
  }

  Future<InstanceDashboardLogs> _load() async {
    final pending = Completer<void>();
    _pending = pending;
    final window = widget.window;
    try {
      final logs = await AppScope.of(context).instanceDashboardLogs(
        window: window,
        source: _container == _backend ? _backend : 'docker',
        container: _container == _backend ? null : _container,
        search: _query,
        levels: _levels.where(_pickedLevels.contains).toList(),
        view: _grouped ? 'grouped' : 'full',
        abortTrigger: pending.future,
      );
      if (mounted && _pending == pending && window == widget.window) {
        _rememberContainers(logs);
        if (!logs.hasContainerInventory && !_legacySourcesRequested) {
          _legacySourcesRequested = true;
          unawaited(_loadLegacyContainers());
        }
      }
      return logs;
    } finally {
      if (_pending == pending) _pending = null;
    }
  }

  void _rememberContainers(InstanceDashboardLogs logs) => _containers.addAll(
    [
      ...logs.containers,
      for (final entry in logs.entries) entry.container,
    ].where((name) => name.isNotEmpty && name != _backend),
  );

  Future<void> _loadLegacyContainers() async {
    final abort = Completer<void>();
    _legacyAbort = abort;
    final InstanceDashboardLogs logs;
    try {
      logs = await AppScope.of(context).instanceDashboardLogs(
        window: '6h',
        source: 'docker',
        search: '',
        view: 'full',
        abortTrigger: abort.future,
      );
    } catch (_) {
      return;
    } finally {
      _legacyAbort = null;
    }
    if (mounted) setState(() => _rememberContainers(logs));
  }

  Future<void> _search(String language) async {
    String t(String ru, String en) => localized(language, ru, en);
    var value = _query;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) {
        void submit() => Navigator.of(dialog).pop(value.trim());
        return _LogFilterDialog(
          title: t('Поиск по тексту', 'Search log messages'),
          content: WorkspaceSurface(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: TextFormField(
              autofocus: true,
              initialValue: value,
              maxLength: 200,
              textInputAction: TextInputAction.search,
              cursorColor: dashboardEditorAccent,
              decoration: InputDecoration(
                hintText: t('Текст сообщения', 'Message text'),
                counterText: '',
                border: InputBorder.none,
              ),
              onChanged: (text) => value = text,
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            CatalogButton(
              label: t('Очистить', 'Clear'),
              icon: Icons.clear,
              hint: 'dashboard-logs-search',
              onPressed: () => Navigator.of(dialog).pop(''),
            ),
            CatalogButton(
              label: t('Найти', 'Search'),
              icon: Icons.search,
              hint: 'dashboard-logs-search',
              primary: true,
              onPressed: submit,
            ),
          ],
        );
      },
    );
    if (result == null || !mounted || result == _query) return;
    setState(() {
      _query = result;
      _invalidateLogs();
    });
  }

  Future<void> _chooseLevels(String language) async {
    String t(String ru, String en) => localized(language, ru, en);
    final selected = _pickedLevels.isEmpty
        ? _levels.toSet()
        : {..._pickedLevels};
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) {
          final all = selected.length == _levels.length;
          Widget option(String label, bool active, VoidCallback toggle) =>
              CatalogButton(
                label: label,
                hint: 'button-log-level',
                icon: active ? Icons.check : Icons.circle_outlined,
                selected: active,
                selectedColor: dashboardEditorAccent,
                onPressed: toggle,
              );
          return _LogFilterDialog(
            title: t('Уровни журнала', 'Log levels'),
            content: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                option(t('Все уровни', 'All levels'), all, () {
                  change(() {
                    selected.clear();
                    if (!all) selected.addAll(_levels);
                  });
                }),
                for (final level in _levels)
                  option(level, selected.contains(level), () {
                    change(() {
                      if (!selected.remove(level)) selected.add(level);
                    });
                  }),
              ],
            ),
            actions: [
              CatalogButton(
                label: t('Отмена', 'Cancel'),
                icon: Icons.close,
                hint: 'button-close',
                onPressed: () => Navigator.of(dialog).pop(),
              ),
              CatalogButton(
                label: t('Применить', 'Apply'),
                icon: Icons.check,
                hint: 'save',
                primary: true,
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.of(dialog).pop(selected),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _pickedLevels = result.length == _levels.length ? {} : result;
      _invalidateLogs();
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return FutureBuilder(
      key: ValueKey((
        widget.window,
        _container,
        _pickedLevels,
        _grouped,
        _query,
      )),
      future: _logs ??= _load(),
      builder: (context, snapshot) {
        final containers = _containers.toList()..sort();
        return WorkspaceSurface(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 164,
                    child: HintTarget(
                      id: 'dashboard-logs-source',
                      title: t('Контейнер', 'Container'),
                      color: workspaceSecondary,
                      child: WorkspaceSelect(
                        label: t('Контейнер', 'Container'),
                        value: _container,
                        accent: dashboardEditorAccent,
                        options: [
                          const WorkspaceSelectOption(_backend, 'Backend'),
                          for (final name in containers)
                            WorkspaceSelectOption(name, name),
                        ],
                        onChanged: (value) {
                          if (value == _container) return;
                          setState(() {
                            _container = value;
                            _invalidateLogs();
                          });
                        },
                      ),
                    ),
                  ),
                  CatalogButton(
                    label: _pickedLevels.isEmpty
                        ? t('Все уровни', 'All levels')
                        : _levels.where(_pickedLevels.contains).join(', '),
                    hint: 'dashboard-logs-levels',
                    icon: Icons.filter_list,
                    selected: _pickedLevels.isNotEmpty,
                    selectedColor: dashboardEditorAccent,
                    onPressed: () => _chooseLevels(language),
                  ),
                  SizedBox(
                    width: 158,
                    child: HintTarget(
                      id: 'dashboard-logs-view',
                      title: t('Вид журнала', 'Log view'),
                      color: workspaceSecondary,
                      child: WorkspaceSelect(
                        label: t('Вид журнала', 'Log view'),
                        value: _grouped,
                        accent: dashboardEditorAccent,
                        options: [
                          WorkspaceSelectOption(
                            false,
                            t('Полный журнал', 'Full log'),
                          ),
                          WorkspaceSelectOption(
                            true,
                            t('По группам', 'Grouped'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          _grouped = value;
                          _invalidateLogs();
                        }),
                      ),
                    ),
                  ),
                  CatalogButton(
                    label: t('Поиск по тексту', 'Search log messages'),
                    hint: 'dashboard-logs-search',
                    icon: Icons.search,
                    selected: _query.isNotEmpty,
                    selectedColor: dashboardEditorAccent,
                    onPressed: () => _search(language),
                  ),
                ],
              ),
              if (_query.isNotEmpty)
                Text(
                  _query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: workspaceSecondary),
                ),
              if (snapshot.connectionState != ConnectionState.done)
                const LinearProgressIndicator(color: workspaceSecondary),
              Expanded(
                child: _LogConsole(
                  logs: snapshot.data,
                  grouped: _grouped,
                  language: language,
                  scrollController: widget.scrollController,
                  error: snapshot.hasError
                      ? CatalogError(
                          language: language,
                          error: '${snapshot.error}',
                          retry: () => setState(_invalidateLogs),
                        )
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LogFilterDialog extends StatelessWidget {
  const _LogFilterDialog({
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = dashboardEditorTheme(context);
    return Theme(
      data: theme,
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        constraints: const BoxConstraints(maxWidth: 480),
        backgroundColor: Colors.transparent,
        child: WorkspaceSurface(
          opacity: modalFillOpacity,
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                content,
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LogConsole extends StatelessWidget {
  const _LogConsole({
    required this.logs,
    required this.grouped,
    required this.language,
    required this.scrollController,
    this.error,
  });

  final InstanceDashboardLogs? logs;
  final bool grouped;
  final String language;
  final ScrollController scrollController;
  final Widget? error;

  @override
  Widget build(BuildContext context) {
    final logs = this.logs;
    final groups = logs?.groups ?? const [];
    final entries = logs?.entries ?? const [];
    final count = grouped ? groups.length : entries.length;
    String t(String ru, String en) => localized(language, ru, en);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (logs?.truncated == true)
          Text(
            grouped
                ? t(
                    'Показаны самые частые сообщения. Сузьте период для остальных.',
                    'Showing the most frequent messages. Shorten the range to see more.',
                  )
                : t(
                    'Показаны последние совпадения. Сузьте период для остальных.',
                    'Showing recent matches. Shorten the range to see more.',
                  ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: workspaceBorder),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: ListView.builder(
                    key: const ValueKey('instance-log-console'),
                    controller: scrollController,
                    primary: false,
                    reverse: !grouped,
                    itemCount: count,
                    padding: const EdgeInsetsDirectional.fromSTEB(0, 6, 8, 6),
                    itemBuilder: (context, index) {
                      if (grouped) {
                        final row = groups[index];
                        return _ConsoleRow(
                          message: row.message,
                          detail: '×${row.count}',
                          traceback: row.traceback,
                          traceLabel: t('Стек ошибки', 'Traceback'),
                        );
                      }
                      final row = entries[count - index - 1];
                      final timestamp = row.timestamp
                          .toLocal()
                          .toIso8601String()
                          .replaceFirst('T', ' ')
                          .split('.')
                          .first;
                      return _ConsoleRow(
                        message: row.message,
                        prefix: [
                          timestamp,
                          if (row.container.isNotEmpty) '[${row.container}]',
                          if (row.level case final level? when level.isNotEmpty)
                            level,
                        ].join(' '),
                        traceback: row.traceback,
                        traceLabel: t('Стек ошибки', 'Traceback'),
                      );
                    },
                  ),
                ),
                if (error case final error?)
                  Align(alignment: Alignment.topCenter, child: error)
                else if (logs != null && count == 0)
                  Center(
                    child: Text(
                      grouped && !logs.aggregationAvailable
                          ? t(
                              'Группировка журнала недоступна',
                              'Log grouping is unavailable',
                            )
                          : t('Нет записей по запросу', 'No matching logs'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConsoleRow extends StatelessWidget {
  const _ConsoleRow({
    required this.message,
    required this.traceLabel,
    this.prefix,
    this.detail,
    this.traceback,
  });

  static const _mono = TextStyle(fontFamily: 'JetBrains Mono', fontSize: 12);
  static const _muted = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontSize: 12,
    color: workspaceSecondary,
  );

  final String message;
  final String? prefix;
  final String? detail;
  final String? traceback;
  final String traceLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              style: _mono,
              children: [
                if (prefix case final text?)
                  TextSpan(text: '$text  ', style: _muted),
                TextSpan(text: message),
              ],
            ),
          ),
        ),
        if (detail case final count?) Text(count, style: _muted),
        if (traceback case final trace? when trace.isNotEmpty)
          IconButton(
            icon: const Icon(
              Icons.segment,
              color: workspaceSecondary,
              size: 16,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 26, height: 20),
            tooltip: traceLabel,
            onPressed: () => showCodeText(
              context,
              title: traceLabel,
              color: workspaceSecondary,
              text: trace,
            ),
          ),
      ],
    ),
  );
}
