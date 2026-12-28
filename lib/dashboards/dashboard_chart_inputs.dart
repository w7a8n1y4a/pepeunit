import 'dashboard.dart';

enum DashboardAxis { x, y }

/// A live view of the selected I/O and their definitions. Sources can arrive
/// before their schemas, so an unknown type keeps numeric charts available.
class DashboardChartInputs {
  const DashboardChartInputs(this._sources, this._schemas);

  final Iterable<DashboardSource> _sources;
  final Map<String, DashboardSourceSchema> _schemas;

  DashboardField? field(DashboardSource source) =>
      _schemas[source.unitIoUuid]?.field(source.fieldPath);

  String? get sharedUnit {
    final units = _sources.map((source) => field(source)?.unit);
    final first = units.firstOrNull;
    return first != null && units.skip(1).every((unit) => unit == first)
        ? first
        : null;
  }

  bool _isNumericObject(DashboardSource source) =>
      field(source)?.dataType == 'object' &&
      _schemas[source.unitIoUuid]!.hasNumericDescendants(source.fieldPath);

  bool get canUseFieldFormula =>
      _sources.isNotEmpty && _sources.every(_isNumericObject);

  bool requiresFieldFormula(String type) =>
      canUseFieldFormula &&
      supports(type) &&
      !supports(type, allowFieldFormula: false);

  String? suggest(
    String Function(String uuid) name, {
    required bool fieldFormula,
  }) {
    if (_sources.isEmpty) return null;
    if (_sources.every(
      (s) => name(s.unitIoUuid) == 'log' && s.fieldPath == null,
    )) {
      return 'logs';
    }
    if (!_sources.every((s) => s.lastOnly)) {
      return supports('timeseries', allowFieldFormula: fieldFormula)
          ? 'timeseries'
          : 'table';
    }
    final fields = _sources.map(field).toList();
    if (fields.every((f) => f?.isNumericArray == true)) return 'histogram';
    if (fields.every((f) => _canBeNumeric(f?.dataType))) return 'stat';
    const textTypes = {'text', 'string', 'bool', 'boolean'};
    return fields.every((f) => textTypes.contains(f?.dataType))
        ? 'text'
        : 'table';
  }

  bool supports(String type, {bool allowFieldFormula = true}) {
    if (type == 'image') {
      if (_sources.length != 1) return false;
      const imageTypes = {
        null,
        'any',
        'bytes',
        'binary',
        'text',
        'string',
        'object',
      };
      return imageTypes.contains(
        field(_sources.single)?.dataType?.toLowerCase(),
      );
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
    if (allowFieldFormula && canUseFieldFormula) return true;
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
    return _sources.every((source) {
      final selected = field(source);
      return _canBeNumeric(selected?.dataType) ||
          (acceptsArray && selected?.isNumericArray == true) ||
          (type == 'piechart' && _isNumericObject(source));
    });
  }

  bool _supportsXy() {
    switch (_sources.length) {
      case 0:
        return true;
      case 1:
        final source = _sources.single;
        final kind = field(source)?.dataType?.toLowerCase();
        if (kind == null || kind == 'any') return true;
        if (kind != 'object') return false;
        final schema = _schemas[source.unitIoUuid]!;
        final prefix = source.fieldPath == null ? '' : '${source.fieldPath}.';
        if (!schema.fields.any((field) => field.path.startsWith(prefix))) {
          return true;
        }
        return DashboardAxis.values.every((axis) {
          final member = schema.field('$prefix${axis.name}');
          return member != null && _canBeNumeric(member.dataType);
        });
      case 2:
        return _sources.every(
          (source) => _canBeNumeric(field(source)?.dataType),
        );
      default:
        return false;
    }
  }

  static bool _canBeNumeric(String? type) =>
      type == null ||
      type.toLowerCase() == 'any' ||
      DashboardField.numericTypes.contains(type.toLowerCase());

  /// XY plots use either two ordered I/O or the x and y fields of one object.
  Iterable<DashboardField?> _axisFields(String type, DashboardAxis axis) {
    if (type != 'xychart') return _sources.map(field);
    if (_sources.length == 2) return [field(_sources.elementAt(axis.index))];
    if (_sources.length != 1) return const [];
    final source = _sources.single;
    final prefix = source.fieldPath;
    final path = prefix == null || prefix.isEmpty
        ? axis.name
        : '$prefix.${axis.name}';
    return [_schemas[source.unitIoUuid]?.field(path)];
  }

  bool canTransform(String type, DashboardAxis axis) {
    final fields = _axisFields(type, axis);
    return fields.isNotEmpty &&
        fields.every(
          (field) =>
              _canBeNumeric(field?.dataType) ||
              (type != 'xychart' &&
                  field?.dataType == 'array' &&
                  _canBeNumeric(field?.itemDataType)),
        );
  }

  List<String> sourceUnits(String type, DashboardAxis axis) {
    final units = <String>{};
    for (final field in _axisFields(type, axis)) {
      final unit = field?.unit;
      if (field == null ||
          unit == null ||
          unit.isEmpty ||
          !(field.isNumeric || (type != 'xychart' && field.isNumericArray))) {
        return const [];
      }
      units.add(unit);
    }
    return units.toList()..sort();
  }

  bool keepsSavedUnit(
    DashboardPanel? saved,
    String type,
    DashboardAxis axis,
    String unit,
  ) {
    if (saved == null || saved.type != type) return false;
    final transform = axis == DashboardAxis.x
        ? saved.xTransform
        : saved.yTransform;
    return transform?.unit == unit &&
        saved.matchesSources(_sources, includeSamplePolicy: false);
  }
}
