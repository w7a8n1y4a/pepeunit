import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_transfer.dart';
import '../../instances/instance.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_source_picker.dart';
import 'dashboard_tile_editor.dart' show DashboardTileEdit;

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
  return showDialog<Dashboard>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ImportDashboardDialog(
      session: session,
      file: file,
      initialName: name,
      language: language,
    ),
  );
}

class _ImportDashboardDialog extends StatefulWidget {
  const _ImportDashboardDialog({
    required this.session,
    required this.file,
    required this.initialName,
    required this.language,
  });

  final DashboardTransferSession session;
  final DashboardTransfer file;
  final String initialName;
  final String language;

  @override
  State<_ImportDashboardDialog> createState() => _ImportDashboardDialogState();
}

class _ImportDashboardDialogState extends State<_ImportDashboardDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  List<DashboardPanel>? _tiles;
  String? _error;
  bool _busy = false;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (_busy || name.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = widget.session;
      final file = widget.file;
      final tiles = _tiles ??= await session.resolve(file);
      session.check();
      final dashboard = await session.model.importDashboard(
        Dashboard(
          uuid: '',
          name: name,
          tiles: tiles,
          timeRangeSeconds: file.timeRangeSeconds,
          refreshSeconds: file.refreshSeconds,
        ),
      );
      if (mounted) Navigator.of(context).pop(dashboard);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: _TransferDialog(
      title: _t('Импорт дашборда', 'Import dashboard'),
      content: [
        TextField(
          key: const ValueKey('dashboard-import-name'),
          autofocus: true,
          controller: _name,
          enabled: !_busy,
          inputFormatters: [LengthLimitingTextInputFormatter(120)],
          decoration: InputDecoration(
            labelText: _t('Имя дашборда', 'Dashboard name'),
          ),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _submit(),
        ),
        if (_error case final error?)
          CatalogError(language: widget.language, error: error),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
      ],
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(_t('Отмена', 'Cancel')),
        ),
        FilledButton(
          onPressed: _busy || _name.text.trim().isEmpty ? null : _submit,
          child: Text(_t('Импорт', 'Import')),
        ),
      ],
    ),
  );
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
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(14),
    child: Theme(
      data: dashboardEditorTheme(context),
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 580,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: content,
                  ),
                ),
              ),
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
