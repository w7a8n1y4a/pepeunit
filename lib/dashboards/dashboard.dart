import 'dart:convert';
import 'dart:math';

const panelTypes = <({String value, String label, String labelRu})>[
  (value: 'timeseries', label: 'Time series', labelRu: 'Временной ряд'),
  (value: 'barchart', label: 'Bars over time', labelRu: 'Столбцы по времени'),
  (value: 'stat', label: 'Large value', labelRu: 'Крупное значение'),
  (value: 'table', label: 'Sample table', labelRu: 'Таблица значений'),
  (value: 'logs', label: 'Logs', labelRu: 'Журнал'),
  (value: 'text', label: 'Text', labelRu: 'Текст'),
  (
    value: 'state-timeline',
    label: 'State intervals',
    labelRu: 'Интервалы состояний',
  ),
  (
    value: 'status-history',
    label: 'State samples',
    labelRu: 'Отдельные состояния',
  ),
  (
    value: 'histogram',
    label: 'Histogram (distribution)',
    labelRu: 'Гистограмма распределения',
  ),
  (value: 'heatmap', label: 'Heatmap', labelRu: 'Тепловая карта'),
  (value: 'gauge', label: 'Dial', labelRu: 'Круговая шкала'),
  (value: 'bargauge', label: 'Progress bar', labelRu: 'Полоса диапазона'),
  (value: 'piechart', label: 'Pie chart', labelRu: 'Доли от суммы'),
  (value: 'candlestick', label: 'Candlestick', labelRu: 'Диапазон по времени'),
  (
    value: 'hourly-heatmap',
    label: 'Hourly heatmap',
    labelRu: 'Почасовая тепловая карта',
  ),
  (value: 'trend', label: 'Trend', labelRu: 'Тренд'),
  (value: 'xychart', label: 'XY chart', labelRu: 'Диаграмма XY'),
];

String panelTypeLabel(String type, {String language = 'en'}) {
  for (final item in panelTypes) {
    if (item.value == type) return language == 'ru' ? item.labelRu : item.label;
  }
  return type;
}

String newDashboardTileId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}'
      '-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class Dashboard {
  static const defaultTimeRangeSeconds = 6 * 60 * 60;

  const Dashboard({
    required this.uuid,
    required this.name,
    this.created = '',
    this.revision = 0,
    this.timeRangeSeconds = defaultTimeRangeSeconds,
    this.refreshSeconds = 30,
    this.tiles = const [],
  });

  final String uuid;
  final String name;
  final String created;
  final int revision;
  final int timeRangeSeconds;
  final int refreshSeconds;
  final List<DashboardPanel> tiles;

  Dashboard copyWith({
    String? name,
    int? revision,
    int? timeRangeSeconds,
    int? refreshSeconds,
    List<DashboardPanel>? tiles,
  }) => Dashboard(
    uuid: uuid,
    name: name ?? this.name,
    created: created,
    revision: revision ?? this.revision,
    timeRangeSeconds: timeRangeSeconds ?? this.timeRangeSeconds,
    refreshSeconds: refreshSeconds ?? this.refreshSeconds,
    tiles: tiles ?? this.tiles,
  );

  factory Dashboard.fromJson(Map<String, Object?> json) => Dashboard(
    uuid: json['uuid'] as String,
    name: json['name'] as String,
    created: json['create_datetime'] as String? ?? '',
    revision: json['revision'] as int? ?? 0,
    timeRangeSeconds:
        json['time_range_seconds'] as int? ?? defaultTimeRangeSeconds,
    refreshSeconds: json['refresh_seconds'] as int? ?? 30,
    tiles: _objects(json['tiles']).map(DashboardPanel.fromJson).toList(),
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'revision': revision,
    'time_range_seconds': timeRangeSeconds,
    'refresh_seconds': refreshSeconds,
    'tiles': tiles.map((tile) => tile.toJson()).toList(),
  };
}

final _dashboardHexColor = RegExp(r'^#[0-9a-fA-F]{6}$');

bool dashboardColorValid(String value) =>
    value.length == 7 && _dashboardHexColor.hasMatch(value);

class DashboardColors {
  const DashboardColors({required this.start, this.end});

  final String start;
  final String? end;

  static DashboardColors? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = json['start'];
    final end = json['end'];
    if (start is! String || !dashboardColorValid(start)) return null;
    if (end == null) return DashboardColors(start: start);
    if (end is! String || !dashboardColorValid(end)) return null;
    return DashboardColors(start: start, end: end);
  }

  Map<String, Object?> toJson() => {'start': start, 'end': ?end};
}

class DashboardPanel {
  const DashboardPanel({
    required this.uuid,
    required this.title,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.unit,
    this.min,
    this.max,
    this.statistic = 'last',
    this.showTime = true,
    this.showSource = true,
    this.colors,
    this.sources = const [],
  });

  final String uuid;
  final String title;
  final String type;
  final int x;
  final int y;
  final int w;
  final int h;
  final String? unit;
  final double? min;
  final double? max;
  final String statistic;
  final bool showTime;
  final bool showSource;
  final DashboardColors? colors;
  final List<DashboardSource> sources;
  static const _unchanged = Object();

  DashboardPanel copyWith({
    String? title,
    String? type,
    int? x,
    int? y,
    int? w,
    int? h,
    Object? unit = _unchanged,
    Object? min = _unchanged,
    Object? max = _unchanged,
    String? statistic,
    bool? showTime,
    bool? showSource,
    Object? colors = _unchanged,
    List<DashboardSource>? sources,
  }) => DashboardPanel(
    uuid: uuid,
    title: title ?? this.title,
    type: type ?? this.type,
    x: x ?? this.x,
    y: y ?? this.y,
    w: w ?? this.w,
    h: h ?? this.h,
    unit: identical(unit, _unchanged) ? this.unit : unit as String?,
    min: identical(min, _unchanged) ? this.min : (min as num?)?.toDouble(),
    max: identical(max, _unchanged) ? this.max : (max as num?)?.toDouble(),
    statistic: statistic ?? this.statistic,
    showTime: showTime ?? this.showTime,
    showSource: showSource ?? this.showSource,
    colors: identical(colors, _unchanged)
        ? this.colors
        : colors as DashboardColors?,
    sources: sources ?? this.sources,
  );

  factory DashboardPanel.fromJson(Map<String, Object?> json) => DashboardPanel(
    uuid: json['uuid'] as String,
    title: json['title'] as String,
    type: json['type'] as String,
    x: json['x'] as int,
    y: json['y'] as int,
    w: json['w'] as int,
    h: json['h'] as int,
    unit: json['unit'] as String?,
    min: (json['min'] as num?)?.toDouble(),
    max: (json['max'] as num?)?.toDouble(),
    statistic: json['statistic'] as String? ?? 'last',
    showTime: json['show_time'] as bool? ?? true,
    showSource: json['show_source'] as bool? ?? true,
    colors: DashboardColors.fromJson(json['colors']),
    sources: _objects(json['sources']).map(DashboardSource.fromJson).toList(),
  );

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'title': title,
    'type': type,
    'x': x,
    'y': y,
    'w': w,
    'h': h,
    'unit': unit,
    'min': min,
    'max': max,
    'statistic': statistic,
    if (!showTime) 'show_time': false,
    if (!showSource) 'show_source': false,
    'colors': ?colors?.toJson(),
    'sources': sources.map((source) => source.toJson()).toList(),
  };
}

class DashboardSource {
  const DashboardSource({
    required this.unitIoUuid,
    this.lastOnly = false,
    this.fieldPath,
  });

  final String unitIoUuid;
  final bool lastOnly;
  final String? fieldPath;

  factory DashboardSource.fromJson(Map<String, Object?> json) =>
      DashboardSource(
        unitIoUuid: json['unit_io_uuid'] as String,
        lastOnly: json['last_only'] as bool? ?? false,
        fieldPath: json['field_path'] as String?,
      );

  Map<String, Object?> toJson() => {
    'unit_io_uuid': unitIoUuid,
    'last_only': lastOnly,
    'field_path': fieldPath,
  };
}

class DashboardPoint {
  const DashboardPoint({required this.time, required this.value});

  final DateTime time;
  final Object? value;

  factory DashboardPoint.fromJson(Map<String, Object?> json) => DashboardPoint(
    time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int, isUtc: true),
    value: json['value'],
  );
}

class DashboardSeries {
  const DashboardSeries({
    required this.unitIoUuid,
    required this.name,
    this.dataType,
    this.unit,
    this.min,
    this.max,
    this.points = const [],
    this.error,
    this.sampleCount,
    this.truncated = false,
    this.fieldUnits = const {},
  });

  final String unitIoUuid;
  final String name;
  final String? dataType;
  final String? unit;
  final double? min;
  final double? max;
  final List<DashboardPoint> points;
  final String? error;
  final int? sampleCount;
  final bool truncated;
  final Map<String, String> fieldUnits;

  factory DashboardSeries.fromJson(Map<String, Object?> json) =>
      DashboardSeries(
        unitIoUuid: json['unit_io_uuid'] as String,
        name: json['name'] as String,
        dataType: json['data_type'] as String?,
        unit: json['unit'] as String?,
        min: (json['min'] as num?)?.toDouble(),
        max: (json['max'] as num?)?.toDouble(),
        points: _objects(json['points']).map(DashboardPoint.fromJson).toList(),
        error: json['error'] as String?,
        sampleCount: json['sample_count'] as int?,
        truncated: json['truncated'] == true,
      );

  DashboardSeries withSchema(
    DashboardSourceSchema schema, {
    String? fieldPath,
  }) {
    final field = schema.field(fieldPath);
    if (field == null) return this;
    return DashboardSeries(
      unitIoUuid: unitIoUuid,
      name: name,
      dataType: field.dataType ?? dataType,
      unit: unit ?? field.unit,
      min: min ?? field.min,
      max: max ?? field.max,
      points: _pointsForType(field.dataType),
      error: error,
      sampleCount: sampleCount,
      truncated: truncated,
      fieldUnits: field.dataType == 'object'
          ? schema._descendantUnits(fieldPath)
          : const {},
    );
  }

  List<DashboardPoint> _pointsForType(String? type) {
    if (!const {'bool', 'boolean', 'object', 'array'}.contains(type)) {
      return points;
    }
    return [
      for (final point in points)
        DashboardPoint(
          time: point.time,
          value: _valueForType(point.value, type),
        ),
    ];
  }

  static Object? _valueForType(Object? value, String? type) {
    if (value is! String) return value;
    try {
      final parsed = jsonDecode(value);
      if ((type == 'object' && parsed is Map) ||
          (type == 'array' && parsed is List) ||
          ((type == 'bool' || type == 'boolean') && parsed is bool)) {
        return parsed;
      }
    } on FormatException {
      return value;
    }
    return value;
  }

  static Map<String, List<DashboardSeries>> tiles(Map<String, Object?> json) =>
      {
        for (final tile in _objects(json['tiles']))
          tile['uuid'] as String: _objects(tile['series'])
              .map(DashboardSeries.fromJson)
              .toList(),
      };
}

class DashboardField {
  const DashboardField({
    required this.path,
    this.dataType,
    this.itemDataType,
    this.unit,
    this.min,
    this.max,
  });

  final String path;
  final String? dataType;
  final String? itemDataType;
  final String? unit;
  final double? min;
  final double? max;

  bool get isNumeric => _numericTypes.contains(dataType?.toLowerCase());

  bool get isNumericArray =>
      dataType == 'array' &&
      _numericTypes.contains(itemDataType?.toLowerCase());

  static const _numericTypes = {'int', 'float', 'number'};

  factory DashboardField.fromDefinition(String path, Map schema) {
    final items = schema['items'];
    final item = items is Map ? items : null;
    return DashboardField(
      path: path,
      dataType: schema['type'] as String?,
      itemDataType: item?['type'] as String?,
      unit: (schema['unit'] ?? item?['unit']) as String?,
      min: _finite(schema['min'] ?? item?['min']),
      max: _finite(schema['max'] ?? item?['max']),
    );
  }

  static double? _finite(Object? value) {
    final number = value is num ? value.toDouble() : null;
    return number != null && number.isFinite ? number : null;
  }
}

class DashboardSourceSchema {
  const DashboardSourceSchema({
    this.dataType,
    this.itemDataType,
    this.unit,
    this.min,
    this.max,
    this.fields = const [],
  });

  final String? dataType;
  final String? itemDataType;
  final String? unit;
  final double? min;
  final double? max;
  final List<DashboardField> fields;

  factory DashboardSourceSchema.fromDefinition(Object? definition) {
    if (definition is! Map) return const DashboardSourceSchema();
    final root = DashboardField.fromDefinition('', definition);
    final fields = <String, DashboardField>{};
    void visit(Object? children, String prefix) {
      if (children is! Map) return;
      for (final MapEntry(key: name, value: definition) in children.entries) {
        if (name is! String || definition is! Map) continue;
        final path = prefix.isEmpty ? name : '$prefix.$name';
        fields.putIfAbsent(
          path,
          () => DashboardField.fromDefinition(path, definition),
        );
        visit(definition['fields'], path);
      }
    }

    visit(definition['fields'], '');
    final variants = definition['variants'];
    if (variants is Map) {
      for (final variant in variants.values) {
        visit(variant, '');
      }
    }
    return DashboardSourceSchema(
      dataType: root.dataType,
      itemDataType: root.itemDataType,
      unit: root.unit,
      min: root.min,
      max: root.max,
      fields: fields.values.toList(),
    );
  }

  DashboardField? field(String? path) {
    if (path == null || path.isEmpty) {
      return DashboardField(
        path: '',
        dataType: dataType,
        itemDataType: itemDataType,
        unit: unit,
        min: min,
        max: max,
      );
    }
    for (final entry in fields) {
      if (entry.path == path) return entry;
    }
    return null;
  }

  bool hasNumericDescendants(String? path) {
    final descendants = _descendants(path);
    return descendants.isEmpty ||
        descendants.any(
          (field) =>
              field.isNumeric ||
              field.isNumericArray ||
              field.dataType == null ||
              field.dataType == 'any' ||
              (field.dataType == 'array' &&
                  (field.itemDataType == null || field.itemDataType == 'any')),
        );
  }

  Map<String, String> _descendantUnits(String? path) {
    final prefixLength = path == null || path.isEmpty ? 0 : path.length + 1;
    return {
      for (final field in _descendants(path))
        field.path.substring(prefixLength): ?field.unit,
    };
  }

  Iterable<DashboardField> _descendants(String? path) =>
      path == null || path.isEmpty
      ? fields
      : fields.where((field) => field.path.startsWith('$path.'));
}

Iterable<Map<String, Object?>> _objects(Object? value) sync* {
  if (value is List) {
    for (final item in value) {
      if (item is Map) yield item.cast<String, Object?>();
    }
  }
}
