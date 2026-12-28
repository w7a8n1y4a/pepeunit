import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/pepeunit_api.dart';
import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_transfer.dart';
import '../../instances/instance.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_dialog.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_source_picker.dart';
import 'dashboards_chrome.dart';

const wrongPanelFile = LocalFailure(
  'Выберите JSON-файл с экспортированными плитками.',
  'Choose a JSON file with exported panels.',
);

const wrongDashboardFile = LocalFailure(
  'Выберите JSON-файл с целым дашбордом.',
  'Choose a JSON file with a complete dashboard.',
);

const _sessionChanged = LocalFailure(
  'Активный инстанс или сеанс изменился.',
  'The active instance or session changed.',
);

class DashboardTransferSession {
  DashboardTransferSession(this.model)
    : _target = model.target,
      _token = model.target?.token;

  final AppModel model;
  final InstanceRecord? _target;
  final String? _token;

  bool get current =>
      _target != null &&
      identical(_target, model.target) &&
      _token != null &&
      _token == _target.token;

  void check() {
    if (!current) throw _sessionChanged;
  }

  Future<Dashboard> rename(
    Dashboard dashboard,
    String name, {
    required bool fromList,
  }) async {
    check();
    // List entries contain only a preview. PUT replaces every tile.
    final board = fromList
        ? await model.readDashboard(dashboard.uuid)
        : dashboard;
    check();
    if (board.uuid != dashboard.uuid || board.name != dashboard.name) {
      throw const LocalFailure(
        'Название изменилось. Обновите список панелей.',
        'The name has changed. Refresh the dashboard list.',
      );
    }
    if (!model.dataPipeEnabled) {
      throw const LocalFailure(
        'На инстансе отключён DataPipe.',
        'DataPipe is disabled on this instance.',
      );
    }
    final saved = await model.saveDashboard(board.copyWith(name: name));
    check();
    return saved;
  }

  Future<void> export(
    Dashboard dashboard,
    String language, {
    List<DashboardPanel>? panels,
  }) async {
    check();
    final references = {
      for (final panel in panels ?? dashboard.tiles)
        for (final entry in panel.ioReferences.entries)
          if (!panel.pendingBindings.any((hint) => hint.key == entry.key))
            (uuid: entry.key, control: entry.value),
    };
    final hints = <String, DashboardBindingHint>{};
    await _forEachBatch(references, (reference) async {
      final hint = await model.dashboardBinding(
        reference.uuid,
        control: reference.control,
      );
      if (hint != null) hints[reference.uuid] = hint;
    });
    final file = DashboardTransfer.export(
      dashboard: dashboard,
      origin: _target!.url,
      panels: panels,
      hints: hints,
    );
    await model.files.save(
      fileName: file.fileName,
      bytes: file.encode(),
      dialogTitle: localized(language, 'Экспорт в JSON', 'Export to JSON'),
    );
  }

  Future<List<DashboardPanel>> resolve(DashboardTransfer file) async {
    check();
    if (!file.matchesOrigin(_target!.url)) return file.materialize();
    final references = {
      for (final panel in file.tiles)
        for (final entry in panel.ioReferences.entries)
          (key: entry.key, control: entry.value),
    };
    final resolved = <({String key, bool control}), String>{};
    await _forEachBatch(references, (reference) async {
      final binding = file.bindings[reference.key]!;
      final uuid = binding.originUuid;
      if (uuid == null) return;
      final available = reference.control
          ? await _checkControls(file.tiles, reference.key, uuid)
          : await model.dashboardBinding(uuid, control: false);
      final hint = binding.hint;
      if (available != null &&
          available.key == uuid &&
          (hint.topic == null || hint.topic == available.topic) &&
          (hint.direction == null || hint.direction == available.direction) &&
          (hint.repositoryUrl == null ||
              available.repositoryUrl == null ||
              hint.repositoryUrl == available.repositoryUrl)) {
        resolved[reference] = uuid;
      }
    });
    return file.materialize(resolved: resolved);
  }

  Future<DashboardBindingHint?> _checkControls(
    List<DashboardPanel> tiles,
    String key,
    String uuid,
  ) async {
    DashboardBindingHint? available;
    for (final tile in tiles) {
      if (tile.ioReferences[key] != true) continue;
      check();
      available = await model.dashboardBinding(
        uuid,
        control: true,
        command: _controlBindingRequest(tile.control!, key),
      );
      if (available == null) return null;
    }
    return available;
  }

  Future<void> _forEachBatch<T>(
    Iterable<T> references,
    Future<void> Function(T) action,
  ) async {
    final items = references.toList();
    for (var start = 0; start < items.length; start += 8) {
      check();
      await Future.wait(items.skip(start).take(8).map(action));
    }
    check();
  }
}

Map<String, Object?> _controlBindingRequest(
  DashboardControl control,
  String key,
) {
  final primary = control.unitIoUuid == key;
  return {
    'mode': control.mode,
    'payloads': [
      if (primary)
        for (final button in control.buttons) button.payload,
      for (final button in control.buttons)
        for (final command in button.linkedCommands)
          if (command.unitIoUuid == key) command.payload,
    ],
    'message_codec': ?control.messageCodec,
    if (primary && control.number != null) 'number': control.number!.toJson(),
  };
}

Future<DashboardTransfer?> pickDashboardTransfer(
  AppModel model,
  String language,
) async {
  final bytes = await model.files.pick(
    dialogTitle: localized(language, 'Импорт из JSON', 'Import from JSON'),
    extensions: const ['json'],
    maxBytes: DashboardTransfer.maxFileBytes,
  );
  return bytes == null ? null : DashboardTransfer.decode(bytes);
}

Future<Dashboard?> importDashboardDialog(
  BuildContext context, {
  required DashboardTransferSession session,
  required DashboardTransfer file,
  required String language,
  String? currentName,
}) {
  if (file.kind != DashboardTransferKind.dashboard) throw wrongDashboardFile;
  final name = file.name == currentName
      ? '${String.fromCharCodes(file.name.runes.take(112))} ${localized(language, '(копия)', '(copy)')}'
      : file.name;
  List<DashboardPanel>? tiles;
  return showDialog<Dashboard>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _DashboardNameDialog(
      initialName: name,
      language: language,
      submit: (name) async {
        final panels = tiles ??= await session.resolve(file);
        session.check();
        return session.model.importDashboard(
          Dashboard(
            uuid: '',
            name: name,
            tiles: panels,
            timeRangeSeconds: file.timeRangeSeconds,
            refreshSeconds: file.refreshSeconds,
          ),
        );
      },
    ),
  );
}

Future<Dashboard?> renameDashboardDialog(
  BuildContext context, {
  required DashboardTransferSession session,
  required Dashboard dashboard,
  required bool fromList,
}) => showDialog<Dashboard>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DashboardNameDialog(
    initialName: dashboard.name,
    language: session.model.vault.language,
    rename: true,
    submit: (name) => session.rename(dashboard, name, fromList: fromList),
  ),
);

class _DashboardNameDialog extends StatefulWidget {
  const _DashboardNameDialog({
    required this.initialName,
    required this.language,
    required this.submit,
    this.rename = false,
  });

  final String initialName;
  final String language;
  final Future<Dashboard> Function(String name) submit;
  final bool rename;

  @override
  State<_DashboardNameDialog> createState() => _DashboardNameDialogState();
}

class _DashboardNameDialogState extends State<_DashboardNameDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  String? _error;
  bool _busy = false;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  bool get _canSubmit =>
      !_busy &&
      dashboardNameOk(_name.text) &&
      (!widget.rename || _name.text.trim() != widget.initialName);

  void _cancel() {
    if (!_busy) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dashboard = await widget.submit(_name.text.trim());
      if (mounted) Navigator.of(context).pop(dashboard);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = dashboardNameFailure(error, widget.language);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: _TransferDialog(
      title: widget.rename
          ? _t('Переименовать дашборд', 'Rename dashboard')
          : _t('Импорт дашборда', 'Import dashboard'),
      content: [
        TextField(
          key: ValueKey(
            widget.rename ? 'dashboard-rename-name' : 'dashboard-import-name',
          ),
          autofocus: true,
          controller: _name,
          enabled: !_busy,
          inputFormatters: [
            if (!widget.rename) LengthLimitingTextInputFormatter(120),
          ],
          decoration: InputDecoration(
            labelText: _t('Имя дашборда', 'Dashboard name'),
            errorText: dashboardNameOk(_name.text)
                ? null
                : dashboardNameIssue(widget.language),
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _submit(),
        ),
        if (_error case final error?)
          CatalogError(language: widget.language, error: error),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
      ],
      actions: [
        EscapeTarget(
          kind: EscapeKind.close,
          onEscape: _cancel,
          child: TextButton(
            onPressed: _busy ? null : _cancel,
            child: Text(_t('Отмена', 'Cancel')),
          ),
        ),
        FilledButton(
          onPressed: _canSubmit ? _submit : null,
          child: Text(
            widget.rename ? _t('Сохранить', 'Save') : _t('Импорт', 'Import'),
          ),
        ),
      ],
    ),
  );
}

String dashboardNameFailure(Object error, String language) {
  // The error code list may still be loading when the first PUT completes.
  const names = {
    287112: 'DASHBOARD_NAME_NOT_UNIQUE',
    287113: 'DASHBOARD_REVISION_CONFLICT',
  };
  if (error is ApiException &&
      names.containsKey(backendErrorCode(error.body))) {
    return describeFailure('$error', language, names: names);
  }
  return '$error';
}

Future<List<DashboardPanel>?> selectDashboardPanels(
  BuildContext context,
  Dashboard dashboard,
  String language,
) {
  final selected = <String>{};
  return showDialog<List<DashboardPanel>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => _TransferDialog(
        title: localized(language, 'Экспорт плиток', 'Export panels'),
        content: [
          CheckboxListTile(
            title: Text(localized(language, 'Выбрать все', 'Select all')),
            value: selected.length == dashboard.tiles.length,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => update(() {
              selected.clear();
              if (value == true) {
                selected.addAll(dashboard.tiles.map((panel) => panel.uuid));
              }
            }),
          ),
          const Divider(),
          for (final panel in dashboard.tiles)
            CheckboxListTile(
              key: ValueKey('dashboard-export:${panel.uuid}'),
              title: Text(panel.title),
              value: selected.contains(panel.uuid),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (value) => update(() {
                if (value == true) {
                  selected.add(panel.uuid);
                } else {
                  selected.remove(panel.uuid);
                }
              }),
            ),
        ],
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(localized(language, 'Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.of(context).pop([
                    for (final panel in dashboard.tiles)
                      if (selected.contains(panel.uuid)) panel,
                  ]),
            child: Text(localized(language, 'Экспорт', 'Export')),
          ),
        ],
      ),
    ),
  );
}

String dashboardBindingLabel(DashboardBindingHint hint, String language) {
  final direction = switch (hint.direction) {
    'Input' => localized(language, 'Вход', 'Input'),
    'Output' => localized(language, 'Выход', 'Output'),
    _ => 'I/O',
  };
  return [direction, ?hint.topic].join(' · ');
}

String? dashboardBindingRepository(DashboardBindingHint hint) =>
    hint.repositoryName ?? hint.repositoryUrl;

class DashboardPendingTile extends StatelessWidget {
  const DashboardPendingTile({
    super.key,
    required this.panel,
    required this.language,
    this.onPressed,
  });

  final DashboardPanel panel;
  final String language;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = localized(language, 'Привязать I/O', 'Connect I/O');
    final first = panel.pendingBindings.first;
    final others = panel.pendingBindings.length - 1;
    final details = [
      for (final hint in panel.pendingBindings)
        [
          dashboardBindingLabel(hint, language),
          ?dashboardBindingRepository(hint),
        ].join(' · '),
    ].join('\n');
    return Center(
      child: Tooltip(
        message: details,
        child: TextButton(
          key: ValueKey('dashboard-bind:${panel.uuid}'),
          onPressed: onPressed,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, overflow: TextOverflow.ellipsis),
              Text(
                [
                  first.topic ?? dashboardBindingLabel(first, language),
                  if (others > 0) '+$others',
                ].join(' · '),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              if (dashboardBindingRepository(first) case final repository?)
                Text(
                  repository,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<DashboardTileEdit?> bindDashboardPanel(
  BuildContext context, {
  required DashboardPanel panel,
  required AppModel model,
  required String language,
  required bool editing,
}) {
  var draft = panel;
  String? error;
  var checking = false;
  final session = DashboardTransferSession(model);
  return showDialog<DashboardTileEdit>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => _TransferDialog(
        title: panel.title,
        content: [
          for (final hint in draft.pendingBindings)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(dashboardBindingLabel(hint, language)),
              subtitle: Text(
                [
                  ?hint.unitName,
                  ?hint.repositoryName,
                  ?hint.repositoryUrl,
                ].join('\n'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: checking
                  ? null
                  : () async {
                      final selected = await _chooseBinding(
                        context,
                        draft,
                        hint,
                        model,
                        language,
                      );
                      if (!context.mounted || selected == null) return;
                      update(() {
                        checking = true;
                        error = null;
                      });
                      try {
                        session.check();
                        final control = draft.control;
                        if (control != null &&
                            await model.dashboardBinding(
                                  selected,
                                  control: true,
                                  command: _controlBindingRequest(
                                    control,
                                    hint.key,
                                  ),
                                ) ==
                                null) {
                          throw const LocalFailure(
                            'Этот вход не принимает сохранённые команды.',
                            'This input cannot accept the saved commands.',
                          );
                        }
                        session.check();
                        final bound = draft.rebindIo(hint.key, selected);
                        if (context.mounted) update(() => draft = bound);
                      } catch (failure) {
                        if (context.mounted) update(() => error = '$failure');
                      } finally {
                        if (context.mounted) update(() => checking = false);
                      }
                    },
            ),
          if (draft.pendingBindings.isEmpty)
            Text(localized(language, 'Все I/O выбраны.', 'All I/O selected.')),
          if (error case final text?)
            CatalogError(language: language, error: text),
          if (checking) const LinearProgressIndicator(minHeight: 2),
        ],
        actions: [
          if (editing)
            TextButton(
              onPressed: checking
                  ? null
                  : () => Navigator.of(context).pop((tile: null, remove: true)),
              child: Text(
                localized(language, 'Удалить плитку', 'Delete panel'),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(localized(language, 'Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: checking || identical(draft, panel)
                ? null
                : () => Navigator.of(context).pop((tile: draft, remove: false)),
            child: Text(localized(language, 'Сохранить', 'Save')),
          ),
        ],
      ),
    ),
  );
}

Future<String?> _chooseBinding(
  BuildContext context,
  DashboardPanel panel,
  DashboardBindingHint hint,
  AppModel model,
  String language,
) {
  final control = panel.ioReferences[hint.key] == true;
  final firmware = panel.control?.mode == dashboardFirmwareUpdateMode;
  final otherSources = {
    for (final source in panel.sources)
      if (source.unitIoUuid != hint.key) source.unitIoUuid,
  };
  return showDialog<String>(
    context: context,
    builder: (context) => _TransferDialog(
      title: localized(language, 'Выбрать I/O', 'Select I/O'),
      content: [
        Text(dashboardBindingLabel(hint, language)),
        if (dashboardBindingRepository(hint) case final repository?)
          Text(repository),
        DashboardSourcePicker(
          model: model,
          language: language,
          selected: const {},
          inputOnly: control,
          accepts: (io) {
            if (control) {
              return firmware == (io.topic == firmwareUpdateInputTopic);
            }
            return !otherSources.contains(io.uuid) &&
                (hint.direction == null ||
                    hint.direction == (io.input ? 'Input' : 'Output'));
          },
          onToggle: (_, io, _, selected) {
            if (selected) Navigator.of(context).pop(io.uuid);
          },
        ),
      ],
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(localized(language, 'Отмена', 'Cancel')),
        ),
      ],
    ),
  );
}

class _TransferDialog extends StatelessWidget {
  const _TransferDialog({
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final List<Widget> content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Theme(
    data: dashboardEditorTheme(context),
    child: WorkspaceDialog(
      title: title,
      width: 580,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: content,
      ),
      actions: actions,
    ),
  );
}
