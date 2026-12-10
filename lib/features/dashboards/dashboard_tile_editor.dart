import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_values.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'dashboard_canvas.dart';
import 'dashboard_source_picker.dart';
import 'dashboard_visualization_picker.dart';

typedef DashboardTileEdit = ({DashboardPanel? tile, bool remove});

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
  late final _unit = TextEditingController(text: widget.panel?.unit);
  late final _minimum = TextEditingController(
    text: widget.panel?.min?.toString(),
  );
  late final _maximum = TextEditingController(
    text: widget.panel?.max?.toString(),
  );
  late final _sources = {
    for (final source in widget.panel?.sources ?? const <DashboardSource>[])
      source.unitIoUuid: source,
  };
  final _schemas = <String, DashboardSourceSchema>{};
  final _schemaLoading = <String>{};
  final _sourcesRead = <String, ({String unit, String topic, String policy})>{};
  late String _type = widget.panel?.type ?? 'timeseries';
  late String _statistic = widget.panel?.statistic ?? 'last';
  late bool _explicitType = widget.panel != null;
  late bool _overrides =
      widget.panel?.unit != null ||
      widget.panel?.min != null ||
      widget.panel?.max != null;
  bool _validate = false;

  String _t(String ru, String en) => localized(widget.language, ru, en);
  bool get _counts => _type == 'stat' && _statistic == 'count';

  @override
  void initState() {
    super.initState();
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
    _unit.dispose();
    _minimum.dispose();
    _maximum.dispose();
    super.dispose();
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
      _sourcesRead[uuid]?.topic ?? widget.sourceNames[uuid] ?? uuid;

  DashboardField? _field(DashboardSource source) =>
      _schemas[source.unitIoUuid]?.field(source.fieldPath);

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
    } else if (!latest && _supportsType('timeseries')) {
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

  bool _supportsType(String type) {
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
    final acceptsArray = const {
      'timeseries',
      'barchart',
      'trend',
      'candlestick',
      'histogram',
      'heatmap',
      'hourly-heatmap',
    }.contains(type);
    return _sources.values.every((source) {
      final field = _field(source);
      return _canBeNumeric(field?.dataType) ||
          (acceptsArray && field?.isNumericArray == true);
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
    _sourcesRead[io.uuid] = (unit: unit.name, topic: io.topic, policy: policy);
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

  String? _validationError() {
    if (_sources.isEmpty) {
      return _t('Выберите хотя бы один I/O.', 'Choose at least one I/O.');
    }
    if (!_supportsType(_type)) {
      return _t(
        'Выберите визуализацию для текущего набора данных.',
        'Choose a visualization for the current data.',
      );
    }
    if (!_overrides) return null;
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

  DashboardPanel _buildTile() {
    final title = _title.text.trim();
    final unit = _unit.text.trim();
    final position = widget.position;
    return DashboardPanel(
      uuid: _uuid,
      title: title.isEmpty ? _suggestedTitle() : title,
      type: _type,
      statistic: _counts ? 'count' : 'last',
      x: position.x,
      y: position.y,
      w: position.w,
      h: position.h,
      unit: _overrides && unit.isNotEmpty ? unit : null,
      min: _overrides ? _bound(_minimum) : null,
      max: _overrides ? _bound(_maximum) : null,
      sources: _sources.values.toList(growable: false),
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
    final type = field?.isNumericArray == true
        ? _t('Массив чисел', 'Numeric array')
        : _kindLabel(field?.dataType);
    final details = [
      if (declared != null) declared.unit,
      if (type.isNotEmpty) type,
      if (_quantityDetails(field) case final details when details.isNotEmpty)
        details,
    ].join(' · ');
    return WorkspaceSurface(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Row(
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
              IconButton(
                tooltip: _t('Убрать источник', 'Remove source'),
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => _remove(uuid),
              ),
            ],
          ),
          if (_schemaLoading.contains(uuid))
            const LinearProgressIndicator(minHeight: 2),
          if (options.length > 1)
            _labeled(
              _t('Поле из unit.yml', 'Field from unit.yml'),
              WorkspaceSelect<String>(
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
          if (!_counts)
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
      ),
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
    return WorkspaceSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              _t(
                'Переопределить единицы и диапазон',
                'Override units and range',
              ),
            ),
            subtitle: Text(
              unitLabel == null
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
      ),
    );
  }

  Widget _visualization() => _labeled(
    _t('Визуализация', 'Visualization'),
    WorkspaceSurface(
      child: TextButton(
        onPressed: _chooseVisualization,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        child: Row(
          spacing: 10,
          children: [
            const Icon(Icons.insert_chart_outlined, size: 23),
            Expanded(
              child: Text(panelTypeLabel(_type, language: widget.language)),
            ),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    ),
  );

  List<Widget> _settings() => [
    _input(
      _t('Название плитки', 'Tile title'),
      _title,
      hint: _sources.isEmpty ? null : _suggestedTitle(),
      maxLength: 120,
    ),
    if (_type == 'stat')
      _labeled(
        _t('Что показать', 'Value to display'),
        WorkspaceSelect<String>(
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
    if (!_counts) _quantities(),
  ];

  Widget _preview(String? error, double height) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(
        _t('Предпросмотр', 'Preview'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      SizedBox(
        height: height,
        child: WorkspaceSurface(
          padding: const EdgeInsets.all(10),
          child: error == null
              ? widget.preview!(_buildTile())
              : Center(child: _secondary(error)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final editing = widget.panel != null;
    final error = _validationError();
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      constraints: const BoxConstraints(maxWidth: 1360),
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: widget.preview != null ? 1360 : 780,
        height: (MediaQuery.sizeOf(context).height * .94).clamp(240, 1000),
        child: WorkspaceSurface(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      editing
                          ? _t('Настройки плитки', 'Tile settings')
                          : _t('Добавить график', 'Add a chart'),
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
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final hasPreview = widget.preview != null;
                    final beside = hasPreview && bounds.maxWidth >= 800;
                    final previewHeight = beside
                        ? (bounds.maxHeight - 38).clamp(250.0, 680.0)
                        : 300.0;
                    final form = ListView(
                      children: [
                        _visualization(),
                        const SizedBox(height: 14),
                        DashboardSourcePicker(
                          model: widget.model,
                          language: widget.language,
                          selected: _sources.keys.toSet(),
                          onToggle: _toggle,
                        ),
                        if (_sources.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            _t('Выбранные источники', 'Selected sources'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          for (final source in _sources.values)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _source(source),
                            ),
                        ],
                        for (final setting in _settings())
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: setting,
                          ),
                        if (hasPreview && !beside && _sources.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: _preview(error, previewHeight),
                          ),
                      ],
                    );
                    if (!beside) return form;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 16,
                      children: [
                        Expanded(flex: 5, child: form),
                        Expanded(
                          flex: 6,
                          child: SingleChildScrollView(
                            child: _preview(error, previewHeight),
                          ),
                        ),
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
  }
}
