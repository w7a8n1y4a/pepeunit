import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_formula.dart';
import '../../dashboards/dashboard_units.dart';
import '../../dashboards/dashboard_values.dart';
import '../../hive/bevel.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../code/editor_text_field.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import '../workspace/workspace_switch.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_source_picker.dart';
import 'dashboard_unit_picker.dart';
import 'dashboard_visualization_picker.dart';

typedef DashboardTileEdit = ({DashboardPanel? tile, bool remove});

enum _ColorMode { automatic, solid, gradient }

enum _DataTab { devices, selected, settings }

enum _TransformMode { unchanged, formula, unit }

enum _Axis { x, y }

class _TransformDraft {
  _TransformDraft(DashboardValueTransform? transform)
    : formula = TextEditingController(text: transform?.formula),
      unit = transform?.unit,
      mode = transform?.formula != null
          ? _TransformMode.formula
          : transform?.unit != null
          ? _TransformMode.unit
          : _TransformMode.unchanged;

  final TextEditingController formula;
  final editor = GlobalKey<EditorTextFieldState>();
  String? unit;
  _TransformMode mode;
  String? _checkedFormula;
  DashboardFormula? _parsedFormula;

  DashboardFormula? get parsedFormula {
    final current = formula.text.trim();
    if (_checkedFormula != current) {
      _checkedFormula = current;
      try {
        _parsedFormula = DashboardFormula.parse(current);
      } on FormatException {
        _parsedFormula = null;
      }
    }
    return _parsedFormula;
  }

  DashboardValueTransform? get value => switch (mode) {
    _TransformMode.unchanged => null,
    _TransformMode.formula => DashboardValueTransform(
      formula: formula.text.trim(),
    ),
    _TransformMode.unit => DashboardValueTransform(unit: unit),
  };

  void insertVariable(String token, {TextSelection? selection}) {
    final selected = selection ?? formula.selection;
    final length = formula.text.length;
    final replaced = selected.isValid && selected.end <= length
        ? selected.end - selected.start
        : 0;
    if (length - replaced + token.length <= DashboardFormula.maxLength) {
      editor.currentState?.insertText(token, selection: selected);
    }
  }
}

const _colorPresets = [
  (hex: '#89C9FF', ru: 'Голубой', en: 'Blue'),
  (hex: '#7EDAB4', ru: 'Мятный', en: 'Mint'),
  (hex: '#B2D18C', ru: 'Зелёный', en: 'Green'),
  (hex: '#EDD685', ru: 'Жёлтый', en: 'Yellow'),
  (hex: '#FFC678', ru: 'Оранжевый', en: 'Orange'),
  (hex: '#FFAC91', ru: 'Коралловый', en: 'Coral'),
  (hex: '#F7A2BF', ru: 'Розовый', en: 'Pink'),
  (hex: '#C5B3FF', ru: 'Фиолетовый', en: 'Purple'),
];

class DashboardTileEditor extends StatefulWidget {
  const DashboardTileEditor({
    required this.model,
    required this.language,
    required this.position,
    required this.inspect,
    this.panel,
    this.sourceNames = const {},
    this.preview,
    super.key,
  });

  final AppModel model;
  final String language;
  final DashboardTileGeometry position;
  final DashboardPanel? panel;
  final Future<DashboardSourceSchema?> Function(String) inspect;
  final Map<String, String> sourceNames;
  final Widget Function(DashboardPanel)? preview;

  @override
  State<DashboardTileEditor> createState() => _DashboardTileEditorState();
}

class _DashboardTileEditorState extends State<DashboardTileEditor> {
  late final _uuid = widget.panel?.uuid ?? newDashboardTileId();
  late final _title = TextEditingController(text: widget.panel?.title);
  final _titleFocus = FocusNode();
  final _formScroll = ScrollController();
  late final _unit = TextEditingController(text: widget.panel?.unit);
  late final _minimum = TextEditingController(
    text: widget.panel?.min?.toString(),
  );
  late final _maximum = TextEditingController(
    text: widget.panel?.max?.toString(),
  );
  late final _colorStart = TextEditingController(
    text: widget.panel?.colors?.start ?? '#89C9FF',
  );
  late final _colorEnd = TextEditingController(
    text: widget.panel?.colors?.end ?? '#FFAC91',
  );
  late final _xTransform = _TransformDraft(widget.panel?.xTransform);
  late final _yTransform = _TransformDraft(widget.panel?.yTransform);
  DashboardUnits? _dashboardUnits;
  bool _unitsLoading = false;
  bool _unitsFailed = false;
  final _targetCache = <String, List<String>>{};
  late final _sources = {
    for (final source in widget.panel?.sources ?? const <DashboardSource>[])
      source.unitIoUuid: source,
  };
  final _schemas = <String, DashboardSourceSchema>{};
  final _schemaLoading = <String>{};
  final _sourcesRead = <String, ({String unit, UnitIo io, String policy})>{};
  late final (String?, String?) _sourceSession;
  String? _openingPipe;
  ({String uuid, String error})? _pipeFailure;
  late String _type = widget.panel?.type ?? 'timeseries';
  late String _statistic = widget.panel?.statistic ?? 'last';
  late DashboardImageFormat _imageFormat =
      widget.panel?.imageFormat ?? DashboardImageFormat.png;
  late _ColorMode _colorMode = switch (widget.panel?.colors) {
    null => _ColorMode.automatic,
    DashboardColors(end: null) => _ColorMode.solid,
    DashboardColors() => _ColorMode.gradient,
  };
  late bool _explicitType = widget.panel != null;
  late bool _overrides =
      widget.panel?.unit != null ||
      widget.panel?.min != null ||
      widget.panel?.max != null;
  late bool _showTime = widget.panel?.showTime ?? true;
  late bool _showSource = widget.panel?.showSource ?? false;
  _DataTab _dataTab = _DataTab.devices;
  bool _validate = false;

  String _t(String ru, String en) => localized(widget.language, ru, en);
  bool get _counts => _type == 'stat' && _statistic == 'count';
  bool get _hasColorSettings => const {
    'timeseries',
    'barchart',
    'candlestick',
    'trend',
    'xychart',
    'histogram',
    'heatmap',
    'hourly-heatmap',
    'gauge',
    'bargauge',
    'stat',
  }.contains(_type);
  bool get _hasRangeSettings =>
      _type != 'image' && (!_counts || _colorMode == _ColorMode.gradient);
  bool get _hasTransformSettings =>
      !_counts && (_hasColorSettings || _type == 'piechart');
  bool get _unitConverted =>
      _hasTransformSettings &&
      (_type == 'xychart' ? _yTransform : _xTransform).mode ==
          _TransformMode.unit;

  bool get _canShowTime => switch (_type) {
    'table' || 'logs' || 'text' || 'timeseries' => true,
    'stat' => _sources.length > 1 && !_counts,
    _ => false,
  };

  bool get _canShowSource => switch (_type) {
    'heatmap' || 'hourly-heatmap' || 'image' => false,
    'stat' => _sources.length > 1,
    _ => true,
  };

  @override
  void initState() {
    super.initState();
    _sourceSession = (widget.model.controlScope, widget.model.target?.token);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final uuid in _sources.keys) {
        _readSchema(uuid);
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    _formScroll.dispose();
    _unit.dispose();
    _minimum.dispose();
    _maximum.dispose();
    _colorStart.dispose();
    _colorEnd.dispose();
    _xTransform.formula.dispose();
    _yTransform.formula.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardUnits() async {
    if (_dashboardUnits != null || _unitsLoading) return;
    _unitsLoading = true;
    try {
      final units = await DashboardUnits.load();
      if (!mounted) return;
      setState(() {
        _dashboardUnits = units;
        _unitsFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _unitsFailed = true);
    } finally {
      _unitsLoading = false;
    }
  }

  Future<void> _readSchema(String uuid, {bool chooseField = false}) async {
    if (_schemas.containsKey(uuid) || !_schemaLoading.add(uuid)) return;
    try {
      final schema = await widget.inspect(uuid);
      if (!mounted || schema == null) return;
      setState(() {
        _schemas[uuid] = schema;
        final source = _sources[uuid];
        if (chooseField && source != null && source.fieldPath == null) {
          final path = _defaultField(schema);
          if (path != null) {
            _sources[uuid] = DashboardSource(
              unitIoUuid: uuid,
              lastOnly: source.lastOnly,
              fieldPath: path,
            );
          }
        }
        _suggestType();
      });
    } catch (_) {
      // A definition may be temporarily unavailable while the I/O is still usable.
    } finally {
      if (mounted) setState(() => _schemaLoading.remove(uuid));
    }
  }

  String? _defaultField(DashboardSourceSchema? schema) {
    if (schema?.dataType != 'object') return null;
    final fields = schema!.fields.where(
      (field) => _numeric(field.dataType) || field.isNumericArray,
    );
    return fields.length == 1 ? fields.single.path : null;
  }

  String _name(String uuid) =>
      _sourcesRead[uuid]?.io.topic ?? widget.sourceNames[uuid] ?? uuid;

  DashboardField? _field(DashboardSource source) =>
      _schemas[source.unitIoUuid]?.field(source.fieldPath);

  _TransformDraft _transform(_Axis axis) => switch (axis) {
    _Axis.x => _xTransform,
    _Axis.y => _yTransform,
  };

  List<DashboardField?> _transformFields(_Axis axis) {
    final sources = _sources.values;
    if (_type != 'xychart') return sources.map(_field).toList();
    if (sources.length == 2) return [_field(sources.elementAt(axis.index))];
    if (sources.length != 1) return const [];
    final source = sources.single;
    final prefix = source.fieldPath;
    final path = prefix == null || prefix.isEmpty
        ? axis.name
        : '$prefix.${axis.name}';
    return [_schemas[source.unitIoUuid]?.field(path)];
  }

  bool _canTransform(_Axis axis) {
    final fields = _transformFields(axis);
    return fields.isNotEmpty &&
        fields.every(
          (field) =>
              _canBeNumeric(field?.dataType) ||
              (_type != 'xychart' &&
                  field?.dataType == 'array' &&
                  _canBeNumeric(field?.itemDataType)),
        );
  }

  bool get _canUseFieldFormula =>
      _sources.isNotEmpty && _sources.values.every(_isNumericObject);

  bool _isNumericObject(DashboardSource source) =>
      _field(source)?.dataType == 'object' &&
      _schemas[source.unitIoUuid]!.hasNumericDescendants(source.fieldPath);

  bool get _requiresFieldFormula =>
      _canUseFieldFormula &&
      _supportsType(_type) &&
      !_supportsType(_type, allowFieldFormula: false);

  String get _fieldFormulaRequired => _t(
    'Выберите «Формула» в настройках, чтобы вычислить число из полей объекта.',
    'Choose Formula in Settings to calculate a number from the object.',
  );

  List<String> _sourceUnits(_Axis axis) {
    final fields = _transformFields(axis);
    if (fields.any(
      (field) =>
          field == null ||
          !(field.isNumeric || (_type != 'xychart' && field.isNumericArray)) ||
          field.unit == null ||
          field.unit!.isEmpty,
    )) {
      return const [];
    }
    return fields.map((field) => field!.unit!).toSet().toList()..sort();
  }

  List<String> _compatibleTargets(List<String> sources) {
    final units = _dashboardUnits;
    if (sources.isEmpty || units == null) return const [];
    return _targetCache.putIfAbsent(
      sources.join('\u0000'),
      () => [
        for (final unit in units.compatibleTargets(sources.first))
          if (sources
              .skip(1)
              .every((source) => units.conversion(source, unit) != null))
            unit,
      ],
    );
  }

  bool _keepsSavedUnit(_Axis axis, String unit) {
    final saved = widget.panel;
    if (saved == null ||
        saved.type != _type ||
        saved.sources.length != _sources.length) {
      return false;
    }
    final transform = axis == _Axis.x ? saved.xTransform : saved.yTransform;
    final sources = _sources.values.toList();
    return transform?.unit == unit &&
        saved.sources.indexed.every((entry) {
          final (index, original) = entry;
          return original.unitIoUuid == sources[index].unitIoUuid &&
              original.fieldPath == sources[index].fieldPath;
        });
  }

  String? _transformError(_Axis axis) {
    final draft = _transform(axis);
    if (draft.mode == _TransformMode.unchanged) {
      return _requiresFieldFormula ? _fieldFormulaRequired : null;
    }
    if (draft.mode == _TransformMode.formula) {
      final formula = draft.parsedFormula;
      if (formula == null) {
        return _canUseFieldFormula
            ? _t(
                r'Введите формулу с путями к полям, например $.field / 1024.',
                r'Enter an expression with field paths, for example $.field / 1024.',
              )
            : _t(
                'Введите выражение с N. Например, (N - 1) / (N + 1).',
                'Enter an expression with N, for example (N - 1) / (N + 1).',
              );
      }
      if (formula.usesFields) {
        return _canUseFieldFormula
            ? null
            : _t(
                'Выберите объект с числовыми полями.',
                'Choose an object with numeric fields.',
              );
      }
      if (_requiresFieldFormula) {
        return _t(
          'Используйте пути к числовым полям объекта.',
          'Use paths to numeric fields in the object.',
        );
      }
      if (_canTransform(axis)) return null;
    }
    if (!_canTransform(axis)) {
      return _t(
        'Выберите числовое поле источника.',
        'Choose a numeric source field.',
      );
    }
    final sources = _sourceUnits(axis);
    final units = _dashboardUnits;
    final target = draft.unit;
    if (target != null) {
      if (sources.isNotEmpty && units != null) {
        if (sources.every(
          (source) => units.conversion(source, target) != null,
        )) {
          return null;
        }
      } else if (_keepsSavedUnit(axis, target)) {
        return null;
      }
    }
    return _t(
      'Выберите единицу, совместимую со всеми источниками оси.',
      'Choose a unit compatible with every source on this axis.',
    );
  }

  String? _axesError() {
    if (!_hasTransformSettings) return null;
    for (final axis in _type == 'xychart' ? _Axis.values : const [_Axis.x]) {
      final error = _transformError(axis);
      if (error != null) return '${axis.name.toUpperCase()} · $error';
    }
    return null;
  }

  bool _numeric(String? type) =>
      const {'int', 'float', 'number'}.contains(type?.toLowerCase());

  bool _canBeNumeric(String? type) =>
      type == null || type.toLowerCase() == 'any' || _numeric(type);

  void _suggestType() {
    if (_sources.isEmpty) return;
    if (_explicitType && _supportsType(_type)) return;
    _explicitType = false;
    final sources = _sources.values;
    final latest = sources.every((source) => source.lastOnly);
    if (sources.every(
      (source) => _name(source.unitIoUuid) == 'log' && source.fieldPath == null,
    )) {
      _type = 'logs';
    } else if (latest &&
        sources.every((source) => _field(source)?.isNumericArray == true)) {
      _type = 'histogram';
    } else if (latest &&
        sources.every((source) => _canBeNumeric(_field(source)?.dataType))) {
      _type = 'stat';
    } else if (!latest &&
        _supportsType(
          'timeseries',
          allowFieldFormula:
              _xTransform.mode == _TransformMode.formula &&
              _xTransform.parsedFormula?.usesFields == true,
        )) {
      _type = 'timeseries';
    } else {
      _type =
          latest &&
              sources.every(
                (source) => const {
                  'text',
                  'string',
                  'bool',
                  'boolean',
                }.contains(_field(source)?.dataType),
              )
          ? 'text'
          : 'table';
    }
  }

  bool _supportsType(String type, {bool allowFieldFormula = true}) {
    if (type == 'image') {
      if (_sources.length != 1) return false;
      return switch (_field(_sources.values.single)?.dataType?.toLowerCase()) {
        null ||
        'any' ||
        'bytes' ||
        'binary' ||
        'text' ||
        'string' ||
        'object' => true,
        _ => false,
      };
    }
    if (const {
      'stat',
      'table',
      'text',
      'logs',
      'state-timeline',
      'status-history',
    }.contains(type)) {
      return true;
    }
    if (type == 'xychart') return _supportsXy();
    if (allowFieldFormula && _canUseFieldFormula) return true;
    final acceptsArray = const {
      'timeseries',
      'barchart',
      'trend',
      'candlestick',
      'histogram',
      'piechart',
      'heatmap',
      'hourly-heatmap',
    }.contains(type);
    return _sources.values.every((source) {
      final field = _field(source);
      return _canBeNumeric(field?.dataType) ||
          (acceptsArray && field?.isNumericArray == true) ||
          (type == 'piechart' && _isNumericObject(source));
    });
  }

  bool _supportsXy() {
    switch (_sources.length) {
      case 0:
        return true;
      case 1:
        final source = _sources.values.single;
        final schema = _schemas[source.unitIoUuid];
        final kind = schema?.field(source.fieldPath)?.dataType?.toLowerCase();
        if (kind == null || kind == 'any') return true;
        if (kind != 'object') return false;
        final prefix = source.fieldPath == null ? '' : '${source.fieldPath}.';
        if (!schema!.fields.any((field) => field.path.startsWith(prefix))) {
          return true;
        }
        final x = schema.field('${prefix}x');
        final y = schema.field('${prefix}y');
        return x != null &&
            y != null &&
            _canBeNumeric(x.dataType) &&
            _canBeNumeric(y.dataType);
      case 2:
        return _sources.values.every(
          (source) => _canBeNumeric(_field(source)?.dataType),
        );
      default:
        return false;
    }
  }

  void _toggle(Unit unit, UnitIo io, String policy, bool selected) {
    if (!selected) {
      _remove(io.uuid);
      return;
    }
    _sourcesRead[io.uuid] = (unit: unit.name, io: io, policy: policy);
    _changeSource(
      DashboardSource(
        unitIoUuid: io.uuid,
        lastOnly: policy == 'LastValue',
        fieldPath: _defaultField(_schemas[io.uuid]),
      ),
    );
    _readSchema(io.uuid, chooseField: true);
  }

  void _remove(String uuid) {
    setState(() {
      _sources.remove(uuid);
      _sourcesRead.remove(uuid);
      if (_pipeFailure?.uuid == uuid) _pipeFailure = null;
      _suggestType();
    });
  }

  void _changeSource(DashboardSource source) {
    setState(() {
      _sources[source.unitIoUuid] = source;
      _suggestType();
    });
  }

  double? _bound(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  String _colorHex(TextEditingController controller) {
    final value = controller.text.trim().toUpperCase();
    return value.startsWith('#') ? value : '#$value';
  }

  DashboardColors? _tileColors() {
    if (!_hasColorSettings) return widget.panel?.colors;
    if (_colorMode == _ColorMode.automatic) return null;
    return DashboardColors(
      start: _colorHex(_colorStart),
      end: _colorMode == _ColorMode.gradient ? _colorHex(_colorEnd) : null,
    );
  }

  String? _validationError({bool preview = false}) {
    if (_sources.isEmpty) {
      return _t('Выберите хотя бы один I/O.', 'Choose at least one I/O.');
    }
    if (!_supportsType(_type)) {
      return _t(
        'Выберите визуализацию для текущего набора данных.',
        'Choose a visualization for the current data.',
      );
    }
    if (!preview || _requiresFieldFormula) {
      if (_axesError() case final error?) return error;
    }
    if (_tileColors() case DashboardColors(:final start, :final end)
        when _hasColorSettings &&
            (!dashboardColorValid(start) ||
                (end != null && !dashboardColorValid(end)))) {
      return _t(
        'Введите цвет в формате #RRGGBB.',
        'Enter colors in #RRGGBB format.',
      );
    }
    if (!_overrides || !_hasRangeSettings) return null;
    final min = _bound(_minimum);
    final max = _bound(_maximum);
    if ((_minimum.text.trim().isNotEmpty && (min == null || !min.isFinite)) ||
        (_maximum.text.trim().isNotEmpty && (max == null || !max.isFinite))) {
      return _t('Введите числа для диапазона.', 'Enter numbers for the range.');
    }
    if (min != null && max != null && min >= max) {
      return _t(
        'Минимум должен быть меньше максимума.',
        'Minimum must be below maximum.',
      );
    }
    return null;
  }

  DashboardPanel _buildTile({bool preview = false}) {
    final title = _title.text.trim();
    final unit = _unit.text.trim();
    final position = widget.position;
    final range = _overrides && _hasRangeSettings;
    return DashboardPanel(
      uuid: _uuid,
      title: title.isEmpty ? _suggestedTitle() : title,
      type: _type,
      statistic: _counts ? 'count' : 'last',
      valueFormat: _type == 'stat' && !_counts
          ? widget.panel?.valueFormat
          : null,
      x: position.x,
      y: position.y,
      w: position.w,
      h: position.h,
      unit: _type != 'image' && _overrides && unit.isNotEmpty && !_unitConverted
          ? unit
          : null,
      min: range ? _bound(_minimum) : null,
      max: range ? _bound(_maximum) : null,
      colors: _tileColors(),
      xTransform:
          _hasTransformSettings &&
              (!preview || _transformError(_Axis.x) == null)
          ? _xTransform.value
          : null,
      yTransform:
          _type == 'xychart' && (!preview || _transformError(_Axis.y) == null)
          ? _yTransform.value
          : null,
      imageFormat: _type == 'image' ? _imageFormat : DashboardImageFormat.png,
      showTime: _showTime,
      showSource: _showSource,
      sources: [
        for (final source in _sources.values)
          if (_type == 'image')
            DashboardSource(
              unitIoUuid: source.unitIoUuid,
              fieldPath: source.fieldPath,
              lastOnly: true,
            )
          else
            source,
      ],
    );
  }

  String _suggestedTitle() {
    final source = _sources.values.first;
    final name = _name(source.unitIoUuid);
    final path = source.fieldPath;
    final title = path == null || name.endsWith('.$path')
        ? name
        : '$name.$path';
    return String.fromCharCodes(title.runes.take(120));
  }

  void _apply() {
    if (_validationError() != null) {
      setState(() => _validate = true);
      return;
    }
    Navigator.of(context)
        .pop<DashboardTileEdit>((tile: _buildTile(), remove: false));
  }

  Future<void> _chooseVisualization() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => DashboardVisualizationPicker(
        language: widget.language,
        selected: _type,
        supports: _supportsType,
      ),
    );
    if (!mounted || chosen == null || !_supportsType(chosen)) return;
    setState(() {
      _type = chosen;
      _explicitType = true;
    });
  }

  String _kindLabel(String? type) => switch (type?.toLowerCase()) {
    'int' => _t('Целое число', 'Integer'),
    'float' || 'number' => _t('Число', 'Number'),
    'string' || 'text' => _t('Строка', 'String'),
    'bool' || 'boolean' => _t('Логическое значение', 'Boolean'),
    'array' => _t('Массив', 'Array'),
    'object' => _t('Объект', 'Object'),
    'bytes' => _t('Бинарные данные', 'Binary data'),
    'any' => _t('Любой тип', 'Any type'),
    _ => '',
  };

  String _quantityDetails(DashboardField? field) {
    final min = field?.min;
    final max = field?.max;
    return [
      if (field?.unit case final unit?)
        dashboardUnitLabel(unit, language: widget.language),
      if (min != null && max != null)
        '${_number(min)}…${_number(max)}'
      else if (min != null)
        '≥ ${_number(min)}'
      else if (max != null)
        '≤ ${_number(max)}',
    ].join(' · ');
  }

  String _number(double value) =>
      (value == value.truncateToDouble() ? value.toStringAsFixed(0) : '$value')
          .replaceFirst('.', widget.language == 'ru' ? ',' : '.');

  bool get _pipeAvailable =>
      _sourceSession.$1 != null &&
      _sourceSession ==
          (widget.model.controlScope, widget.model.target?.token) &&
      widget.model.dataPipeEnabled;

  Future<void> _openPipe(GoRouter router, String uuid) async {
    if (_openingPipe != null || !_pipeAvailable) return;
    setState(() {
      _openingPipe = uuid;
      _pipeFailure = null;
    });
    try {
      // Saved sources carry only the topic UUID. Resolve the unit on demand.
      final io = _sourcesRead[uuid]?.io ?? await widget.model.readUnitIo(uuid);
      if (!mounted ||
          !_pipeAvailable ||
          !_sources.containsKey(uuid) ||
          _dataTab != _DataTab.selected ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (io.uuid != uuid ||
          io.unitUuid.isEmpty ||
          !unitOwnedBy(io.creatorUuid, widget.model.target?.userUuid)) {
        throw const LocalFailure(
          'Настройки DataPipe доступны владельцу топика.',
          'Only the topic owner can open DataPipe settings.',
        );
      }
      final unit = Uri.encodeComponent(io.unitUuid);
      final topic = Uri.encodeComponent(uuid);
      await router.push<void>('/units/$unit/io/$topic?view=pipe');
    } catch (error) {
      if (mounted && _pipeAvailable && _sources.containsKey(uuid)) {
        setState(() => _pipeFailure = (uuid: uuid, error: '$error'));
      }
    } finally {
      if (mounted) setState(() => _openingPipe = null);
    }
  }

  Widget _source(DashboardSource source) {
    final uuid = source.unitIoUuid;
    final schema = _schemas[uuid];
    final field = _field(source);
    final path = source.fieldPath;
    final options = <String, DashboardField?>{
      '': null,
      ?path: field,
      for (final field in schema?.fields ?? const <DashboardField>[])
        field.path: field,
    };
    final declared = _sourcesRead[uuid];
    final router = GoRouter.maybeOf(context);
    final type = field?.isNumericArray == true
        ? _t('Массив чисел', 'Numeric array')
        : _kindLabel(field?.dataType);
    final details = [
      if (declared != null) declared.unit,
      if (type.isNotEmpty) type,
      if (_quantityDetails(field) case final details when details.isNotEmpty)
        details,
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        LayoutBuilder(
          builder: (context, bounds) => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name(uuid),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (details.isNotEmpty) _secondary(details),
                  ],
                ),
              ),
              if (router != null &&
                  _pipeAvailable &&
                  (declared == null ||
                      unitOwnedBy(
                        declared.io.creatorUuid,
                        widget.model.target?.userUuid,
                      )))
                CatalogButton(
                  key: ValueKey('dashboard-source-pipe:$uuid'),
                  label: 'DataPipe',
                  semanticLabel: _t(
                    'Открыть DataPipe для ${_name(uuid)}',
                    'Open DataPipe for ${_name(uuid)}',
                  ),
                  icon: Icons.storage_outlined,
                  iconOnly: bounds.maxWidth < 355,
                  hint: 'dashboard-source-pipe',
                  busy: _openingPipe == uuid,
                  onPressed: _openingPipe != null
                      ? null
                      : () => _openPipe(router, uuid),
                ),
              IconButton(
                tooltip: _t('Убрать источник', 'Remove source'),
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => _remove(uuid),
              ),
            ],
          ),
        ),
        if (_pipeFailure case final failure? when failure.uuid == uuid)
          CatalogError(language: widget.language, error: failure.error),
        if (_schemaLoading.contains(uuid))
          const LinearProgressIndicator(minHeight: 2),
        if (options.length > 1)
          _labeled(
            _t('Поле из unit.yml', 'Field from unit.yml'),
            WorkspaceSelect<String>(
              accent: dashboardEditorAccent,
              label: _t('Поле из unit.yml', 'Field from unit.yml'),
              value: path ?? '',
              options: [
                for (final entry in options.entries)
                  WorkspaceSelectOption(
                    entry.key,
                    _fieldOption(entry.key, entry.value),
                  ),
              ],
              onChanged: (choice) => _changeSource(
                DashboardSource(
                  unitIoUuid: uuid,
                  fieldPath: choice.isEmpty ? null : choice,
                  lastOnly: source.lastOnly,
                ),
              ),
            ),
          ),
        if (!_counts && _type != 'image')
          if (declared?.policy == 'LastValue')
            _secondary(
              _t(
                'DataPipe хранит только последнее значение.',
                'DataPipe keeps only the last value.',
              ),
            )
          else
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(_t('Только последнее значение', 'Last value only')),
              dense: true,
              value: source.lastOnly,
              onChanged: (checked) => _changeSource(
                DashboardSource(
                  unitIoUuid: uuid,
                  fieldPath: path,
                  lastOnly: checked ?? false,
                ),
              ),
            ),
      ],
    );
  }

  String _fieldOption(String path, DashboardField? field) {
    if (path.isEmpty) return _t('Значение целиком', 'Whole value');
    final type = field?.isNumericArray == true
        ? _t('массив чисел', 'numeric array')
        : _kindLabel(field?.dataType);
    return type.isEmpty ? path : '$path · $type';
  }

  Widget _secondary(String text) => Text(
    text,
    style: const TextStyle(color: workspaceSecondary, fontSize: 15),
  );

  Widget _labeled(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [_secondary(label), child],
  );

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      ...children,
    ],
  );

  Widget _input(
    String label,
    TextEditingController controller, {
    String? hint,
    int? maxLength,
    bool numeric = false,
  }) => _labeled(
    label,
    Semantics(
      label: label,
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: hint, isDense: true),
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        inputFormatters: [
          if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
        ],
      ),
    ),
  );

  T? _sharedDefault<T>(T? Function(DashboardField) property) {
    final fields = _sources.values.map(_field).toList();
    if (fields.isEmpty || fields.first == null) return null;
    final value = property(fields.first!);
    return value != null &&
            fields.every((field) => field != null && property(field) == value)
        ? value
        : null;
  }

  Widget _quantities() {
    final unit = _sharedDefault((field) => field.unit);
    final unitLabel = unit == null
        ? null
        : dashboardUnitLabel(unit, language: widget.language);
    return _section(
      _counts
          ? _t('Диапазон', 'Range')
          : _t('Единицы и диапазон', 'Units and range'),
      [
        WorkspaceSwitch(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            _counts
                ? _t('Задать границы градиента', 'Set gradient bounds')
                : _unitConverted
                ? _t('Переопределить диапазон', 'Override range')
                : _t(
                    'Переопределить единицы и диапазон',
                    'Override units and range',
                  ),
          ),
          subtitle: Text(
            _unitConverted
                ? _t(
                    'Границы в выбранных единицах',
                    'Bounds in the selected unit',
                  )
                : unitLabel == null || _counts
                ? _t(
                    'Диапазон по фактическим значениям',
                    'Range from recorded values',
                  )
                : _t(
                    '$unitLabel из unit.yml · диапазон по данным',
                    '$unitLabel from unit.yml · range from data',
                  ),
          ),
          value: _overrides,
          onChanged: (value) => setState(() => _overrides = value),
        ),
        if (_overrides) ...[
          if (!_counts && !_unitConverted)
            _input(
              _t('Единица измерения', 'Unit of measurement'),
              _unit,
              hint: unitLabel ?? _t('По источнику', 'From source'),
              maxLength: 32,
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: _input(
                  _t('Минимум', 'Minimum'),
                  _minimum,
                  hint: _t('По данным', 'From data'),
                  numeric: true,
                ),
              ),
              Expanded(
                child: _input(
                  _t('Максимум', 'Maximum'),
                  _maximum,
                  hint: _t('По данным', 'From data'),
                  numeric: true,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _visualization() => _labeled(
    _t('Тип графика', 'Chart type'),
    BevelFrame(
      color: workspaceBorder,
      radius: 8,
      width: 1,
      child: Material(
        type: MaterialType.transparency,
        child: TextButton(
          onPressed: _chooseVisualization,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            textStyle: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
            overlayColor: dashboardEditorAccent,
            shape: const BeveledRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
          ),
          child: Row(
            spacing: 10,
            children: [
              Icon(dashboardVisualizationIcon(_type), size: 23),
              Expanded(
                child: Text(panelTypeLabel(_type, language: widget.language)),
              ),
              const Icon(Icons.expand_more),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _titleField(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _titleFocus,
      builder: (context, child) => BevelFrame(
        color: _titleFocus.hasFocus ? dashboardEditorAccent : workspaceBorder,
        radius: 8,
        width: _titleFocus.hasFocus ? 1.5 : 1,
        child: child!,
      ),
      child: TextField(
        controller: _title,
        focusNode: _titleFocus,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: _t('Название плитки', 'Tile title'),
          hintText: _sources.isEmpty ? null : _suggestedTitle(),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          isCollapsed: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          prefixIcon: const Icon(Icons.edit_outlined, size: 20),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
        inputFormatters: [LengthLimitingTextInputFormatter(120)],
      ),
    );
  }

  Widget _displaySettings() => _section(_t('Отображение', 'Display'), [
    if (_type == 'stat')
      _labeled(
        _t('Что показать', 'Value to display'),
        WorkspaceSelect<String>(
          accent: dashboardEditorAccent,
          label: _t('Что показать', 'Value to display'),
          value: _statistic,
          options: [
            WorkspaceSelectOption(
              'last',
              _t('Последнее значение', 'Last value'),
            ),
            WorkspaceSelectOption(
              'count',
              _t('Число записей DataPipe', 'DataPipe record count'),
            ),
          ],
          onChanged: (value) => setState(() => _statistic = value),
        ),
      ),
    if (_canShowTime)
      WorkspaceSwitch(
        title: Text(
          _type == 'timeseries'
              ? _t('Показывать время в подсказке', 'Show time in tooltip')
              : _t('Показывать время', 'Show time'),
        ),
        value: _showTime,
        dense: true,
        contentPadding: EdgeInsets.zero,
        onChanged: (value) => setState(() => _showTime = value),
      ),
    if (_canShowSource)
      WorkspaceSwitch(
        title: Text(_t('Показывать источник', 'Show source')),
        value: _showSource,
        dense: true,
        contentPadding: EdgeInsets.zero,
        onChanged: (value) => setState(() => _showSource = value),
      ),
  ]);

  Color? _swatchColor(String hex) => dashboardColorValid(hex)
      ? Color(0xFF000000 | int.parse(hex.substring(1), radix: 16))
      : null;

  Widget _colorInput(String label, TextEditingController controller) {
    final hex = _colorHex(controller);
    final color = _swatchColor(hex);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        TextField(
          controller: controller,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            hintText: '#RRGGBB',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            isCollapsed: false,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            prefixIcon: Icon(Icons.square_rounded, color: color, size: 18),
            border: const OutlineInputBorder(),
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: workspaceBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: dashboardEditorAccent),
            ),
          ),
        ),
        Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (final preset in _colorPresets)
              Semantics(
                selected: preset.hex == hex,
                child: IconButton(
                  tooltip: '${_t(preset.ru, preset.en)} · ${preset.hex}',
                  onPressed: () => setState(() => controller.text = preset.hex),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(40),
                    padding: const EdgeInsets.all(6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const BeveledRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  icon: Container(
                    alignment: Alignment.center,
                    width: 24,
                    height: 24,
                    decoration: ShapeDecoration(
                      color: _swatchColor(preset.hex),
                      shape: const BeveledRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                      ),
                    ),
                    child: preset.hex == hex
                        ? const Icon(Icons.check, color: Colors.black, size: 16)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _colorSettings() {
    final label = _t('Цвета графика', 'Chart colors');
    final gradient = _colorMode == _ColorMode.gradient;
    final start = gradient ? _swatchColor(_colorHex(_colorStart)) : null;
    final end = gradient ? _swatchColor(_colorHex(_colorEnd)) : null;
    return _section(label, [
      WorkspaceSelect<_ColorMode>(
        accent: dashboardEditorAccent,
        label: label,
        value: _colorMode,
        options: [
          WorkspaceSelectOption(
            _ColorMode.automatic,
            _t('Автоматически', 'Automatic'),
          ),
          WorkspaceSelectOption(
            _ColorMode.solid,
            _t('Один цвет', 'Single color'),
          ),
          WorkspaceSelectOption(
            _ColorMode.gradient,
            _t('Градиент', 'Gradient'),
          ),
        ],
        onChanged: (mode) => setState(() => _colorMode = mode),
      ),
      if (start != null && end != null)
        DecoratedBox(
          decoration: ShapeDecoration(
            gradient: LinearGradient(colors: [start, end]),
            shape: const BeveledRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ),
          child: const SizedBox(height: 12),
        ),
      if (_colorMode != _ColorMode.automatic)
        _colorInput(
          gradient
              ? _t('Цвет минимума', 'Color at minimum')
              : _t('Цвет', 'Color'),
          _colorStart,
        ),
      if (gradient)
        _colorInput(_t('Цвет максимума', 'Color at maximum'), _colorEnd),
    ]);
  }

  Widget _axisSettings(_Axis axis) {
    final draft = _transform(axis);
    final symbol = axis.name.toUpperCase();
    final numeric = _canTransform(axis);
    final object = _canUseFieldFormula;
    final units = _dashboardUnits;
    final sources = _sourceUnits(axis);
    final compatible = _compatibleTargets(sources);
    final label = _t('Преобразование $symbol', '$symbol transformation');
    final target = draft.unit;
    final unitLabel = target == null
        ? _t('Выбрать единицу', 'Choose unit')
        : dashboardUnitChoice(target, widget.language);
    final chosenError = _transformError(axis);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _labeled(
          label,
          WorkspaceSelect<_TransformMode>(
            key: ValueKey('dashboard-transform-${axis.name}-mode'),
            accent: dashboardEditorAccent,
            label: label,
            value: draft.mode,
            options: [
              WorkspaceSelectOption(
                _TransformMode.unchanged,
                _t('Без преобразования', 'Unchanged'),
              ),
              WorkspaceSelectOption(
                _TransformMode.formula,
                _t('Формула', 'Formula'),
                enabled: numeric || object,
              ),
              WorkspaceSelectOption(
                _TransformMode.unit,
                _t('Перевод единиц', 'Unit conversion'),
                enabled: numeric && compatible.isNotEmpty,
              ),
            ],
            onChanged: (mode) => setState(() => draft.mode = mode),
          ),
        ),
        if (_type == 'xychart' && _sources.length == 2)
          _secondary(_name(_sources.values.elementAt(axis.index).unitIoUuid)),
        if (draft.mode == _TransformMode.formula)
          ..._formulaInput(
            axis,
            object: object,
            numeric: numeric,
            error: chosenError,
          )
        else if (draft.mode == _TransformMode.unit) ...[
          if (sources.isNotEmpty)
            _secondary(
              sources
                  .map((unit) => dashboardUnitChoice(unit, widget.language))
                  .join(' · '),
            ),
          CatalogButton(
            key: ValueKey('dashboard-transform-${axis.name}-unit'),
            label: unitLabel,
            icon: Icons.straighten,
            fullWidth: true,
            onPressed: units == null || compatible.isEmpty
                ? null
                : () => _pickTransformUnit(draft, units, sources, compatible),
          ),
          if ((_validate || target != null) && chosenError != null)
            _secondary(chosenError),
        ] else if (!numeric && !object)
          _secondary(
            _t('Нужен числовой источник.', 'A numeric source is required.'),
          )
        else if (_requiresFieldFormula)
          _secondary(_fieldFormulaRequired)
        else if (_unitsFailed)
          _secondary(
            _t(
              'Не удалось загрузить единицы.',
              'Could not load measurement units.',
            ),
          )
        else if (_unitsLoading && sources.isNotEmpty)
          _secondary(_t('Загрузка единиц…', 'Loading units…'))
        else if (units != null && compatible.isEmpty)
          _secondary(
            _t(
              'Перевод единиц доступен для источников с совместимыми единицами UCUM.',
              'Unit conversion is available when the sources have compatible UCUM units.',
            ),
          ),
      ],
    );
  }

  List<Widget> _formulaInput(
    _Axis axis, {
    required bool object,
    required bool numeric,
    required String? error,
  }) {
    final draft = _transform(axis);
    final symbol = axis.name.toUpperCase();
    final fields = object
        ? dashboardFormulaFieldTokens(_sources.values, _schemas)
        : const <String>[];
    final formulaError = _validate || draft.formula.text.trim().isNotEmpty
        ? error
        : null;
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
      borderSide: BorderSide(color: workspaceBorder),
    );
    final errorColor = Theme.of(context).colorScheme.error;
    return [
      KeyedSubtree(
        key: ValueKey('dashboard-transform-${axis.name}-formula'),
        child: EditorTextField(
          key: draft.editor,
          controller: draft.formula,
          maxLines: 1,
          onChanged: (_) => setState(() {}),
          inputFormatters: [
            LengthLimitingTextInputFormatter(DashboardFormula.maxLength),
          ],
          decoration: InputDecoration(
            labelText: _t('Формула $symbol', '$symbol formula'),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            isCollapsed: false,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            prefixText: '$symbol = ',
            hintText: object ? fields.firstOrNull ?? r'$.field' : 'N / 1024',
            helper: _secondary(
              object
                  ? _t(
                      r'Пути отсчитываются от выбранного объекта. Для его поля используйте $.field.',
                      r'Object field paths start at the selected object. Use $.field for a direct field.',
                    )
                  : _t('N — исходное число', 'N is the original number'),
            ),
            error: formulaError == null ? null : Text(formulaError),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: dashboardEditorAccent),
            ),
            errorBorder: border.copyWith(
              borderSide: BorderSide(color: errorColor),
            ),
            focusedErrorBorder: border.copyWith(
              borderSide: BorderSide(color: errorColor, width: 1.5),
            ),
          ),
        ),
      ),
      if (fields.isNotEmpty || (numeric && !object))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CatalogButton(
            label: object
                ? _t('Вставить поле', 'Insert field')
                : _t('Вставить N', 'Insert N'),
            icon: Icons.add,
            onPressed: object
                ? () => _pickFormulaField(draft, fields)
                : () => draft.insertVariable('N'),
          ),
        ),
      _secondary(
        '+, −, *, /, ^, abs, sqrt, exp, ln, log10, sin, cos, round, min, max',
      ),
    ];
  }

  Future<void> _pickFormulaField(
    _TransformDraft draft,
    List<String> fields,
  ) async {
    final selection = draft.formula.selection;
    var query = '';
    final field = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final matches = query.isEmpty
              ? fields
              : fields
                    .where((field) => field.toLowerCase().contains(query))
                    .toList();
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: SizedBox(
              width: 440,
              height: MediaQuery.sizeOf(context).height * .6,
              child: WorkspaceSurface(
                opacity: modalFillOpacity,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _t('Вставить поле', 'Insert field'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: _t('Закрыть', 'Close'),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    TextField(
                      autofocus: true,
                      autocorrect: false,
                      onChanged: (value) =>
                          update(() => query = value.trim().toLowerCase()),
                      onSubmitted: (_) {
                        if (matches.length == 1) {
                          Navigator.pop(context, matches.single);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: _t('Поиск полей', 'Search fields'),
                        isCollapsed: false,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(Icons.search),
                      ),
                    ),
                    Expanded(
                      child: matches.isEmpty
                          ? Center(
                              child: Text(
                                _t('Поля не найдены', 'No matching fields'),
                              ),
                            )
                          : ListView.builder(
                              itemCount: matches.length,
                              itemBuilder: (context, index) {
                                final token = matches[index];
                                return ListTile(
                                  title: Text(
                                    token,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  onTap: () => Navigator.pop(context, token),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && field != null) {
      draft.insertVariable(field, selection: selection);
    }
  }

  Future<void> _pickTransformUnit(
    _TransformDraft draft,
    DashboardUnits units,
    List<String> sources,
    List<String> compatible,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => DashboardUnitPicker(
        language: widget.language,
        selected: draft.unit,
        targets: compatible,
        compatible: (target) =>
            sources.every((source) => units.conversion(source, target) != null),
      ),
    );
    if (mounted && result != null) setState(() => draft.unit = result);
  }

  List<Widget> _settings() => [
    if (_type == 'image')
      _labeled(
        _t('Формат изображения', 'Image format'),
        WorkspaceSelect<DashboardImageFormat>(
          accent: dashboardEditorAccent,
          label: _t('Формат изображения', 'Image format'),
          value: _imageFormat,
          options: const [
            WorkspaceSelectOption(DashboardImageFormat.png, 'PNG'),
            WorkspaceSelectOption(DashboardImageFormat.jpeg, 'JPEG'),
          ],
          onChanged: (value) => setState(() => _imageFormat = value),
        ),
      ),
    if (_type == 'stat' || _canShowTime || _canShowSource) _displaySettings(),
    if (_hasTransformSettings)
      _section(_t('Преобразование данных', 'Value transformations'), [
        _axisSettings(_Axis.x),
        if (_type == 'xychart') _axisSettings(_Axis.y),
      ]),
    if (_hasColorSettings) _colorSettings(),
    if (_hasRangeSettings) _quantities(),
  ];

  Widget _tabs() => DashboardEditorTabs(
    current: _dataTab,
    labels: {
      _DataTab.devices: _t('Устройства', 'Devices'),
      _DataTab.selected: _t('Выбранные I/O', 'Selected I/O'),
      _DataTab.settings: _t('Настройки', 'Settings'),
    },
    onChanged: (tab) {
      if (_dataTab == tab) return;
      if (_formScroll.hasClients) _formScroll.jumpTo(0);
      setState(() => _dataTab = tab);
      if (tab == _DataTab.settings) _loadDashboardUnits();
    },
  );

  Widget _tabContent(_DataTab tab, Widget child) =>
      Visibility(visible: _dataTab == tab, maintainState: true, child: child);

  Widget _dataPane({required bool hasPreview, Widget? inlinePreview}) {
    final settings = _settings();
    return Column(
      key: const ValueKey('dashboard-editor-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (!hasPreview) _visualization(),
        _tabs(),
        Expanded(
          child: SingleChildScrollView(
            controller: _formScroll,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tabContent(
                  _DataTab.devices,
                  DashboardSourcePicker(
                    model: widget.model,
                    language: widget.language,
                    selected: _sources.keys.toSet(),
                    onToggle: _toggle,
                  ),
                ),
                _tabContent(
                  _DataTab.selected,
                  _sources.isEmpty
                      ? _secondary(
                          _t(
                            'Выберите I/O на вкладке «Устройства».',
                            'Choose I/O on the Devices tab.',
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (index, source)
                                in _sources.values.indexed) ...[
                              if (index != 0) const Divider(height: 24),
                              _source(source),
                            ],
                          ],
                        ),
                ),
                _tabContent(
                  _DataTab.settings,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, group) in settings.indexed) ...[
                        if (index != 0) const Divider(height: 26),
                        group,
                      ],
                    ],
                  ),
                ),
                if (inlinePreview != null) ...[
                  const Divider(height: 28),
                  inlinePreview,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewPane(
    Widget Function(DashboardPanel) render,
    String? error,
    double height,
  ) => Column(
    key: const ValueKey('dashboard-editor-preview'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      _visualization(),
      Semantics(
        header: true,
        child: Text(
          _t('Предпросмотр', 'Preview'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      SizedBox(
        height: height,
        child: error == null
            ? render(_buildTile(preview: true))
            : Center(child: _secondary(error)),
      ),
    ],
  );

  Widget _header(BuildContext context, bool editing) {
    final heading = Semantics(
      header: true,
      child: Text(
        editing
            ? _t('Настройки плитки', 'Tile settings')
            : _t('Добавить график', 'Add a chart'),
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(child: heading),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: _t('Закрыть', 'Close'),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _titleField(context),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.panel != null;
    final previewError = _validationError(preview: true);
    final error = previewError ?? _axesError();
    final dialog = Dialog(
      insetPadding: const EdgeInsets.all(14),
      constraints: const BoxConstraints(maxWidth: 1360),
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: widget.preview != null ? 1360 : 780,
        height: (MediaQuery.sizeOf(context).height * .94).clamp(240, 1000),
        child: WorkspaceSurface(
          padding: const EdgeInsets.all(14),
          opacity: modalFillOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              _header(context, editing),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final render = widget.preview;
                    final hasPreview = render != null;
                    final beside = hasPreview && bounds.maxWidth >= 800;
                    final previewHeight = beside
                        ? (bounds.maxHeight - 120).clamp(220.0, 680.0)
                        : _sources.isEmpty
                        ? 96.0
                        : 300.0;
                    final preview = render == null
                        ? null
                        : _previewPane(render, previewError, previewHeight);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Expanded(
                          child: _dataPane(
                            hasPreview: hasPreview,
                            inlinePreview: beside ? null : preview,
                          ),
                        ),
                        if (beside) ...[
                          const VerticalDivider(width: 1),
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              child: preview,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              if (_validate && error != null)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (editing)
                    CatalogButton(
                      label: _t('Удалить плитку', 'Remove tile'),
                      icon: Icons.delete_outline,
                      danger: true,
                      onPressed: () => Navigator.pop<DashboardTileEdit>(
                        context,
                        (tile: null, remove: true),
                      ),
                    ),
                  CatalogButton(
                    label: editing
                        ? _t('Применить', 'Apply')
                        : _t('Добавить', 'Add'),
                    icon: Icons.check,
                    primary: true,
                    onPressed: _apply,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return Theme(data: dashboardEditorTheme(context), child: dialog);
  }
}
