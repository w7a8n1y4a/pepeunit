import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_control_values.dart';
import '../../dashboards/dashboard_shortcut.dart';
import '../../hive/hex_scene.dart' show errorColor, modalFillOpacity;
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../code/editor_text_field.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'dashboard_control_tile.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_source_picker.dart';
import 'dashboard_tile_editor.dart';

part 'dashboard_control_payload_editor.dart';

enum _ControlTab { devices, commands, settings, preview }

typedef _ControlInput = ({
  String uuid,
  String unitUuid,
  String creatorUuid,
  String unitName,
  String topic,
});

class DashboardControlEditor extends StatefulWidget {
  const DashboardControlEditor({
    required this.model,
    required this.language,
    required this.position,
    this.panel,
    this.dashboardUuid,
    this.shortcuts,
    this.checkShortcuts,
    this.onShortcuts,
    super.key,
  });

  final AppModel model;
  final String language;
  final DashboardTileGeometry position;
  final DashboardPanel? panel;
  final String? dashboardUuid;
  final Map<DashboardShortcutTarget, String>? shortcuts;
  final ValueChanged<Map<DashboardShortcutTarget, String>>? checkShortcuts;
  final ValueChanged<Map<DashboardShortcutTarget, String>>? onShortcuts;

  @override
  State<DashboardControlEditor> createState() => _DashboardControlEditorState();
}

class _DashboardControlEditorState extends State<DashboardControlEditor> {
  late final _uuid = widget.panel?.uuid ?? newDashboardTileId();
  late final String? _scope;
  late final _title = TextEditingController(text: widget.panel?.title);
  late final _buttons = [
    for (final button
        in widget.panel?.control?.buttons ?? const <DashboardControlButton>[])
      _DraftButton.fromControl(button),
  ];
  late _ControlTab _tab = widget.panel == null
      ? _ControlTab.devices
      : _ControlTab.commands;
  late String _mode = widget.panel?.control?.mode ?? 'buttons';
  final _verified = <(String, String)>{};
  final _range = <String, String>{};
  var _rangeRevision = 0;
  _ControlInput? _input;
  UnitIoSchema? _schema;
  int _request = 0;
  bool _loading = false;
  bool _validating = false;
  String? _sourceError;
  String? _formError;
  String? _commandError;

  String get _codec => dashboardControlCodec(_schema, _input?.topic ?? '');
  DashboardControlNumber? get _recommendedRange =>
      dashboardControlNumber(_schema, _input?.topic ?? '');
  Iterable<_DraftButton> get _currentButtons =>
      _mode == 'toggle' ? _buttons.take(2) : _buttons;
  bool get _usesButtons =>
      _mode != 'number' &&
      _mode != 'message' &&
      _mode != dashboardFirmwareUpdateMode;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void initState() {
    super.initState();
    _scope = widget.model.controlScope;
    if (widget.panel?.control?.number case final range?) _setRange(range);
    if (widget.dashboardUuid case final board?) {
      final tile = widget.panel;
      if (tile != null) {
        final bindings =
            widget.shortcuts ??
            {
              for (final binding in widget.model.dashboardShortcuts)
                binding.target: binding.shortcut,
            };
        for (final (index, row) in _buttons.indexed) {
          final target = dashboardShortcutTarget(board, tile, index);
          row.shortcut = bindings[target] ?? '';
        }
      }
    }
    if (widget.panel?.control?.unitIoUuid case final uuid?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _restoreTarget(uuid);
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _restoreTarget(String uuid) async {
    final request = ++_request;
    setState(() => _loading = true);
    try {
      final model = widget.model;
      final io = await model.readUnitIo(uuid);
      if (!mounted || request != _request) return;
      if (!canDashboardControlInput(
        io,
        model.target?.userUuid,
        shared: !model.federationApiAvailable,
      )) {
        throw const LocalFailure(
          'Вход недоступен для управления.',
          'This input is unavailable for controls.',
        );
      }
      var name = '';
      try {
        name = (await model.readUnit(io.unitUuid)).name;
      } catch (_) {
        // The input can be shared separately from its device.
      }
      if (!mounted || request != _request) return;
      await _loadTarget((
        uuid: io.uuid,
        unitUuid: io.unitUuid,
        creatorUuid: io.creatorUuid,
        unitName: name,
        topic: io.topic,
      ));
    } catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _sourceError = '$error';
        });
      }
    }
  }

  Future<void> _loadTarget(_ControlInput input, {bool replace = false}) async {
    final request = ++_request;
    final firmware = input.topic == firmwareUpdateInputTopic;
    setState(() {
      _input = input;
      _schema = null;
      _loading = !firmware;
      _sourceError = null;
      _clearFormError();
      if (replace) {
        _buttons.clear();
        _range.clear();
        _verified.clear();
        _tab = _ControlTab.commands;
      }
      if (firmware) _mode = dashboardFirmwareUpdateMode;
    });
    if (firmware) return;
    try {
      final schema = await widget.model.readUnitIoSchema(input.uuid);
      if (!mounted || request != _request) return;
      setState(() {
        _schema = schema;
        _loading = false;
        if (replace) _useSchema();
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _sourceError = '$error';
        _loading = false;
        if (replace) _useSchema();
      });
    }
  }

  void _useSchema() {
    final input = _input;
    if (input == null) return;
    final defaults = dashboardControlDefaults(
      _schema,
      input.topic,
      widget.language,
    );
    final previous = _buttons.toList();
    final added = <_DraftButton>[];
    _buttons.clear();
    for (final button in defaults.buttons) {
      final index = previous.indexWhere(
        (row) => row.label == button.label && row.payload == button.payload,
      );
      if (index >= 0) {
        _buttons.add(previous.removeAt(index));
      } else {
        final row = _DraftButton.fromControl(button);
        _buttons.add(row);
        if (button.color == null) added.add(row);
      }
    }
    // Reserve all retained colors before assigning colors to new commands.
    for (final row in added) {
      row.color = _nextCommandColor(_buttons);
    }
    if (_recommendedRange case final range?) _setRange(range);
    _setMode(defaults.mode);
  }

  void _addButton() {
    _buttons.add(_DraftButton()..color = _nextCommandColor(_buttons));
  }

  void _setMode(String mode) {
    _mode = mode;
    final count = mode == 'toggle' ? 2 : 1;
    while (_buttons.length < count) {
      _addButton();
    }
    if (mode == 'number' && _range.isEmpty && _recommendedRange != null) {
      _setRange(_recommendedRange!);
    }
    _clearFormError();
  }

  void _setRange(DashboardControlNumber range) {
    String number(double value) =>
        value == value.roundToDouble() ? '${value.toInt()}' : '$value';
    _range.addAll({
      'minimum': number(range.minimum),
      'maximum': number(range.maximum),
      'step': number(range.step),
      'initial': number(range.initial),
    });
    _rangeRevision++;
  }

  DashboardControlNumber? _readRange() {
    double? value(String name) =>
        double.tryParse((_range[name] ?? '').trim().replaceAll(',', '.'));
    final minimum = value('minimum');
    final maximum = value('maximum');
    final step = value('step');
    final initial = value('initial');
    if (minimum == null || maximum == null || step == null || initial == null) {
      return null;
    }
    final range = DashboardControlNumber(
      minimum: minimum,
      maximum: maximum,
      step: step,
      initial: initial,
      integer:
          _recommendedRange?.integer ??
          widget.panel?.control?.number?.integer ??
          false,
    );
    return dashboardControlNumberValid(range) ? range : null;
  }

  DashboardControl? _draftControl() {
    final input = _input;
    if (input == null || _loading) return null;
    if (_mode == dashboardFirmwareUpdateMode) {
      return DashboardControl(
        unitIoUuid: input.uuid,
        mode: _mode,
        buttons: const [],
      );
    }
    if (_mode == 'message') {
      return DashboardControl(
        unitIoUuid: input.uuid,
        mode: _mode,
        buttons: const [],
        messageCodec: _codec,
      );
    }
    if (_mode == 'number') {
      final range = _readRange();
      return range == null
          ? null
          : DashboardControl(
              unitIoUuid: input.uuid,
              mode: _mode,
              buttons: const [],
              number: range,
            );
    }
    final buttons = <DashboardControlButton>[];
    for (final row in _currentButtons) {
      final label = row.label.trim();
      final payload = row.wirePayload(_codec);
      if (label.isEmpty ||
          label.runes.length > 120 ||
          label.runes.any(_controlCharacter) ||
          payload == null) {
        return null;
      }
      buttons.add(
        DashboardControlButton(
          label: label,
          payload: payload,
          color: row.colorHex,
          linkedCommands: row.linkedCommands,
        ),
      );
    }
    if (buttons.isEmpty ||
        _mode == 'toggle' &&
            (buttons.length != 2 || buttons[0].payload == buttons[1].payload)) {
      return null;
    }
    return DashboardControl(
      unitIoUuid: input.uuid,
      mode: _mode,
      buttons: buttons,
    );
  }

  Future<void> _apply() async {
    final input = _input;
    if (input == null || _loading || _validating) return;
    if (_usesButtons && _currentButtons.any((row) => row.invalidColor)) {
      setState(() => _tab = _ControlTab.settings);
      return;
    }
    final control = _draftControl();
    if (control == null) {
      setState(() {
        _tab = _ControlTab.commands;
        _formError = switch (_mode) {
          'number' => _t(
            'Проверьте диапазон, шаг и начальное значение.',
            'Check the range, step and initial value.',
          ),
          'toggle' => _t(
            'Укажите две подписанные команды с разными значениями.',
            'Enter two labeled commands with different values.',
          ),
          _ => _t(
            'Проверьте названия кнопок и формат сообщений.',
            'Check button labels and message formats.',
          ),
        };
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _validating = true;
      _clearFormError();
    });
    String? checking;
    try {
      if (control.number case final range?) {
        for (final value in {range.minimum, range.maximum, range.initial}) {
          await _validatePayload(
            input.uuid,
            dashboardControlNumberPayload(range, value),
          );
        }
      }
      for (final button in control.buttons) {
        checking = button.label;
        await _validatePayload(input.uuid, button.payload);
      }
      if (!mounted) return;
      _checkScope();
      final tile = _tile(control, input);
      if (widget.dashboardUuid case final board?) {
        final shortcuts = <DashboardShortcutTarget, String>{};
        if (control.buttons.isNotEmpty) {
          for (final (index, row) in _currentButtons.indexed) {
            final raw = row.shortcut.trim();
            if (raw.isEmpty) continue;
            final target = dashboardShortcutTarget(board, tile, index);
            if (target == null) {
              checking = row.label;
              throw const LocalFailure(
                'Горячая клавиша требует уникальной команды.',
                'A shortcut needs a unique command.',
              );
            }
            shortcuts[target] = raw;
          }
        }
        widget.checkShortcuts?.call(shortcuts);
        widget.onShortcuts?.call(shortcuts);
      }
      Navigator.pop<DashboardTileEdit>(context, (tile: tile, remove: false));
    } catch (error) {
      if (mounted) {
        setState(() {
          _tab = _ControlTab.commands;
          _formError = '$error';
          _commandError = checking;
        });
      }
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  DashboardPanel _tile(DashboardControl control, _ControlInput input) {
    final position = widget.position;
    final title = _title.text.trim();
    return DashboardPanel(
      uuid: _uuid,
      title: title.isEmpty
          ? String.fromCharCodes(input.topic.runes.take(120))
          : title,
      type: 'controls',
      x: position.x,
      y: position.y,
      w: position.w,
      h: position.h,
      control: control,
    );
  }

  void _checkScope() {
    if (_scope == null || _scope != widget.model.controlScope) {
      throw const LocalFailure('Сеанс изменился.', 'The session has changed.');
    }
  }

  Future<void> _validatePayload(String input, String payload) async {
    _checkScope();
    final pair = (input, payload);
    if (_verified.contains(pair)) return;
    await widget.model.validateDashboardControlPayload(input, payload);
    if (mounted) _verified.add(pair);
  }

  void _clearFormError() {
    _formError = null;
    _commandError = null;
  }

  void _update(VoidCallback update) => setState(() {
    update();
    _clearFormError();
  });

  @override
  Widget build(BuildContext context) {
    final editing = widget.panel != null;
    return Theme(
      data: dashboardEditorTheme(context),
      child: Dialog(
        insetPadding: const EdgeInsets.all(14),
        constraints: const BoxConstraints(maxWidth: 1200),
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: 1200,
          height: (MediaQuery.sizeOf(context).height * .92).clamp(240, 900),
          child: WorkspaceSurface(
            opacity: modalFillOpacity,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        editing
                            ? _t('Настройки управления', 'Control settings')
                            : _t('Добавить управление', 'Add controls'),
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                    IconButton(
                      tooltip: _t('Закрыть', 'Close'),
                      onPressed: _validating
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final sidePreview = bounds.maxWidth >= 820;
                      final activeTab =
                          sidePreview && _tab == _ControlTab.preview
                          ? _ControlTab.commands
                          : _tab;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 18,
                        children: [
                          Expanded(child: _form(activeTab, sidePreview)),
                          if (sidePreview)
                            Expanded(
                              child: SingleChildScrollView(
                                primary: false,
                                child: _preview(),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (_formError case final error?) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 120),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          if (_commandError case final label?)
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          CatalogError(language: widget.language, error: error),
                        ],
                      ),
                    ),
                  ),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (editing)
                      CatalogButton(
                        label: _t('Удалить плитку', 'Remove tile'),
                        icon: Icons.delete_outline,
                        danger: true,
                        onPressed: _validating
                            ? null
                            : () => Navigator.pop<DashboardTileEdit>(context, (
                                tile: null,
                                remove: true,
                              )),
                      ),
                    CatalogButton(
                      label: _t('Применить', 'Apply'),
                      icon: Icons.check,
                      primary: true,
                      busy: _validating,
                      onPressed: _input == null || _loading || _validating
                          ? null
                          : _apply,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(_ControlTab activeTab, bool sidePreview) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      DashboardEditorTabs(
        current: activeTab,
        labels: {
          _ControlTab.devices: _t('Устройства', 'Devices'),
          _ControlTab.commands: _t('Команды', 'Commands'),
          _ControlTab.settings: _t('Настройки', 'Settings'),
          if (!sidePreview) _ControlTab.preview: _t('Предпросмотр', 'Preview'),
        },
        onChanged: (tab) {
          if (!_validating) setState(() => _tab = tab);
        },
      ),
      Expanded(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: activeTab != _ControlTab.devices,
              child: SingleChildScrollView(
                primary: false,
                child: DashboardSourcePicker(
                  model: widget.model,
                  language: widget.language,
                  inputOnly: true,
                  selected: {if (_input case final input?) input.uuid},
                  onToggle: (unit, io, _, _) {
                    if (_validating) return;
                    if (io.uuid == _input?.uuid) {
                      setState(() => _tab = _ControlTab.commands);
                    } else {
                      final previous =
                          _input?.uuid ?? widget.panel?.control?.unitIoUuid;
                      if (io.uuid == previous) {
                        setState(() => _tab = _ControlTab.commands);
                      }
                      _loadTarget((
                        uuid: io.uuid,
                        unitUuid: unit.uuid,
                        creatorUuid: io.creatorUuid,
                        unitName: unit.name,
                        topic: io.topic,
                      ), replace: io.uuid != previous);
                    }
                  },
                ),
              ),
            ),
            if (activeTab != _ControlTab.devices)
              SingleChildScrollView(
                primary: false,
                key: ValueKey(activeTab),
                child: switch (activeTab) {
                  _ControlTab.commands => _commands(),
                  _ControlTab.settings => _settings(),
                  _ControlTab.preview => _preview(),
                  _ControlTab.devices => const SizedBox.shrink(),
                },
              ),
          ],
        ),
      ),
    ],
  );

  Widget _settings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      TextField(
        controller: _title,
        enabled: !_validating,
        inputFormatters: [LengthLimitingTextInputFormatter(120)],
        decoration: _controlFieldDecoration(
          _t('Название плитки', 'Tile title'),
          hint: _input?.topic,
        ),
        onChanged: (_) => setState(() {}),
      ),
      if (_usesButtons && _buttons.isNotEmpty) ...[
        Text(
          _mode == 'select'
              ? _t('Цвета вариантов', 'Option colors')
              : _mode == 'toggle'
              ? _t('Цвета переключателя', 'Switch colors')
              : _t('Цвета кнопок', 'Button colors'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        for (final (index, row) in _currentButtons.indexed)
          _ControlColorField(
            key: ObjectKey(row),
            row: row,
            label: row.label.trim().isNotEmpty
                ? row.label.trim()
                : _t('Команда ${index + 1}', 'Command ${index + 1}'),
            enabled: !_validating,
            language: widget.language,
            onChanged: () => _update(() {}),
          ),
      ],
    ],
  );

  Widget _commands() {
    final input = _input;
    final router = GoRouter.maybeOf(context);
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (input != null)
          WorkspaceSurface(
            padding: const EdgeInsets.only(left: 14, top: 4, bottom: 4),
            child: ListTile(
              contentPadding: const EdgeInsets.only(right: 6),
              leading: router == null ? null : const Icon(Icons.open_in_new),
              onTap: router == null || _validating || input.unitUuid.isEmpty
                  ? null
                  : () {
                      final model = widget.model;
                      if (_scope == null || model.controlScope != _scope) {
                        return;
                      }
                      final pipe =
                          input.topic != firmwareUpdateInputTopic &&
                          model.dataPipeEnabled &&
                          unitOwnedBy(
                            input.creatorUuid,
                            model.target?.userUuid,
                          );
                      final unit = Uri.encodeComponent(input.unitUuid);
                      final io = Uri.encodeComponent(input.uuid);
                      router.push<void>(
                        '/units/$unit/io/$io${pipe ? '/pipe' : ''}',
                      );
                    },
              title: Text(
                input.topic,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: input.unitName.isEmpty
                  ? null
                  : Text(
                      input.unitName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: IconButton(
                tooltip: _t('Выбрать другой вход', 'Choose another input'),
                onPressed: _validating
                    ? null
                    : () => setState(() => _tab = _ControlTab.devices),
                icon: const Icon(Icons.swap_horiz),
              ),
            ),
          ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_sourceError case final error?)
          CatalogError(language: widget.language, error: error),
        if (input == null && !_loading)
          Text(
            _t(
              'Выберите вход на вкладке «Устройства».',
              'Choose an input on the Devices tab.',
            ),
          ),
        if (_mode == dashboardFirmwareUpdateMode && input != null && !_loading)
          Text(
            _t(
              'Кнопка запросит установку выбранной версии прошивки аппарата.',
              'The button requests installation of the unit’s selected firmware version.',
            ),
          ),
        if (_mode != dashboardFirmwareUpdateMode &&
            input != null &&
            !_loading) ...[
          WorkspaceSelect<String>(
            label: _t('Вид управления', 'Control type'),
            value: _mode,
            accent: dashboardEditorAccent,
            options: [
              WorkspaceSelectOption(
                'buttons',
                _t('Кнопки команд', 'Command buttons'),
              ),
              WorkspaceSelectOption('toggle', _t('Переключатель', 'Toggle')),
              WorkspaceSelectOption(
                'select',
                _t('Выбор варианта', 'Option selector'),
              ),
              if (!hasDashboardControlPreset(input.topic) && _schema != null ||
                  _mode == 'message')
                WorkspaceSelectOption(
                  'message',
                  _t('Поле сообщения', 'Message input'),
                ),
              if (_recommendedRange != null || _mode == 'number')
                WorkspaceSelectOption(
                  'number',
                  _t('Число и ползунок', 'Number and slider'),
                ),
            ],
            onChanged: _validating
                ? null
                : (value) => _update(() => _setMode(value)),
          ),
          if (_schema != null || hasDashboardControlPreset(input.topic))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                onPressed: _validating ? null : () => _update(_useSchema),
                icon: Icons.data_object,
                label: _t('Подставить из схемы', 'Use schema defaults'),
              ),
            ),
          if (_mode == 'number')
            _numberForm()
          else if (_mode == 'message')
            Text(switch (_codec) {
              'raw' => _t(
                'В плитке можно вводить байты в HEX или Base64.',
                'Enter bytes as HEX or Base64 in the tile.',
              ),
              'utf8' => _t(
                'В плитке можно вводить текст.',
                'Enter text in the tile.',
              ),
              _ => _t(
                'В плитке можно вводить JSON.',
                'Enter JSON in the tile.',
              ),
            })
          else ...[
            for (final (index, row) in _currentButtons.indexed)
              KeyedSubtree(key: ObjectKey(row), child: _button(row, index)),
            if (_mode != 'toggle' &&
                _buttons.length < dashboardControlMaxButtons)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  onPressed: _validating ? null : () => _update(_addButton),
                  icon: Icons.add,
                  label: _t('Добавить кнопку', 'Add a button'),
                ),
              ),
          ],
        ],
      ],
    );
  }

  Widget _numberForm() => LayoutBuilder(
    builder: (context, bounds) {
      final columns = bounds.maxWidth >= 360 ? 2 : 1;
      final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (key, label) in [
            ('minimum', _t('Минимум', 'Minimum')),
            ('maximum', _t('Максимум', 'Maximum')),
            ('step', _t('Шаг', 'Step')),
            ('initial', _t('Начальное значение', 'Initial value')),
          ])
            SizedBox(
              width: width,
              child: TextFormField(
                key: ValueKey((_rangeRevision, key)),
                initialValue: _range[key],
                enabled: !_validating,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: _controlFieldDecoration(label),
                onChanged: (value) => _update(() => _range[key] = value),
              ),
            ),
        ],
      );
    },
  );

  Widget _button(_DraftButton row, int index) => WorkspaceSurface(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 6,
          children: [
            Expanded(
              child: TextFormField(
                initialValue: row.label,
                enabled: !_validating,
                maxLength: 120,
                decoration: _controlFieldDecoration(
                  _mode == 'toggle'
                      ? index == 0
                            ? _t('Выключено', 'Off')
                            : _t('Включено', 'On')
                      : _t('Подпись кнопки', 'Button label'),
                ),
                onChanged: (value) => _update(() => row.label = value),
              ),
            ),
            if (_mode != 'toggle' && _buttons.length > 1)
              IconButton(
                tooltip: _t('Удалить кнопку', 'Remove button'),
                onPressed: _validating
                    ? null
                    : () => _update(() => _buttons.remove(row)),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        _PayloadField(
          row: row,
          codec: _codec,
          enabled: !_validating,
          language: widget.language,
          onChanged: () => _update(() {}),
        ),
        if (widget.dashboardUuid != null)
          TextFormField(
            initialValue: row.shortcut,
            enabled: !_validating,
            decoration: _controlFieldDecoration(
              _t('Горячая клавиша', 'Global shortcut'),
              hint: 'Ctrl+Alt+K',
            ),
            onChanged: (value) => _update(() => row.shortcut = value),
          ),
      ],
    ),
  );

  Widget _preview() {
    final control = _draftControl();
    final title = _title.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          _t('Предпросмотр', 'Preview'),
          style: const TextStyle(fontSize: 21),
        ),
        WorkspaceSurface(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 224,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (control != null)
                  Text(
                    title.isEmpty ? _input!.topic : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Expanded(
                  child: control == null
                      ? Center(
                          child: Text(
                            _t(
                              'Настройте плитку, чтобы увидеть результат.',
                              'Configure the tile to see the preview.',
                            ),
                          ),
                        )
                      : DashboardControlTile(
                          model: widget.model,
                          language: widget.language,
                          control: control,
                          tileUuid: _uuid,
                          preview: true,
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
