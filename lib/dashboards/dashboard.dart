import 'dart:convert';
import 'dart:math';

import '../locale/failure.dart';
import 'dashboard_formula.dart';

const panelTypes = <({String value, String label, String labelRu})>[
  (value: 'timeseries', label: 'Time series', labelRu: 'Временной ряд'),
  (value: 'barchart', label: 'Bars over time', labelRu: 'Столбцы по времени'),
  (value: 'stat', label: 'Large value', labelRu: 'Крупное значение'),
  (value: 'table', label: 'Sample table', labelRu: 'Таблица значений'),
  (value: 'logs', label: 'Logs', labelRu: 'Журнал'),
  (value: 'text', label: 'Text', labelRu: 'Текст'),
  (value: 'image', label: 'Image', labelRu: 'Изображение'),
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
  static const maxPanels = 32;

  const Dashboard({
    required this.uuid,
    required this.name,
    this.created = '',
    this.revision = 0,
    this.timeRangeSeconds = defaultTimeRangeSeconds,
    this.refreshSeconds = 30,
    this.tiles = const [],
    this.preview = const [],
  });

  final String uuid;
  final String name;
  final String created;
  final int revision;
  final int timeRangeSeconds;
  final int refreshSeconds;
  final List<DashboardPanel> tiles;
  final List<DashboardPreviewTile> preview;

  bool get canAddPanel => tiles.length < maxPanels;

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
    preview: preview,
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
    preview: [
      for (final item in _objects(json['preview']))
        ?DashboardPreviewTile.fromJson(item),
    ],
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'revision': revision,
    'time_range_seconds': timeRangeSeconds,
    'refresh_seconds': refreshSeconds,
    'tiles': tiles.map((tile) => tile.toJson()).toList(),
  };
}

typedef DashboardTileGeometry = ({int x, int y, int w, int h});

class DashboardPreviewTile {
  const DashboardPreviewTile({
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.colors,
  });

  final String type;
  final int x;
  final int y;
  final int w;
  final int h;
  final DashboardColors? colors;

  DashboardTileGeometry get geometry => (x: x, y: y, w: w, h: h);

  static DashboardPreviewTile? fromJson(Map<String, Object?> json) =>
      switch (json) {
        {
          'type': final String type,
          'x': final int x,
          'y': final int y,
          'w': final int w,
          'h': final int h,
        }
            when type.isNotEmpty && w > 0 && h > 0 =>
          DashboardPreviewTile(
            type: type,
            x: x,
            y: y,
            w: w,
            h: h,
            colors: DashboardColors.fromJson(json['colors']),
          ),
        _ => null,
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

const dashboardFirmwareUpdateMode = 'firmware-update';

class DashboardControl {
  const DashboardControl({
    required this.unitIoUuid,
    required this.mode,
    required this.buttons,
    this.number,
    this.messageCodec,
  });

  final String unitIoUuid;
  final String mode;
  final List<DashboardControlButton> buttons;
  final DashboardControlNumber? number;
  final String? messageCodec;

  factory DashboardControl.fromJson(Map<String, Object?> json) =>
      DashboardControl(
        unitIoUuid: json['unit_io_uuid'] as String,
        mode: json['mode'] as String,
        buttons: _objects(json['buttons'])
            .map(DashboardControlButton.fromJson)
            .toList(growable: false),
        number: switch (json['number']) {
          final Map value => DashboardControlNumber.fromJson(
            value.cast<String, Object?>(),
          ),
          _ => null,
        },
        messageCodec: json['message_codec'] as String?,
      );

  Map<String, Object?> toJson() => {
    'unit_io_uuid': unitIoUuid,
    'mode': mode,
    'buttons': buttons.map((button) => button.toJson()).toList(),
    if (number case final range?) 'number': range.toJson(),
    'message_codec': ?messageCodec,
  };
}

class DashboardControlButton {
  const DashboardControlButton({
    required this.label,
    required this.payload,
    this.color,
    this.linkedCommands = const [],
  });

  final String label;
  final String payload;
  final String? color;
  final List<DashboardControlCommand> linkedCommands;

  factory DashboardControlButton.fromJson(Map<String, Object?> json) =>
      DashboardControlButton(
        label: json['label'] as String,
        payload: json['payload'] as String,
        color: json['color'] as String?,
        linkedCommands: _objects(json['linked_commands'])
            .map(DashboardControlCommand.fromJson)
            .toList(growable: false),
      );

  Map<String, Object?> toJson() => {
    'label': label,
    'payload': payload,
    'color': ?color,
    if (linkedCommands.isNotEmpty)
      'linked_commands': linkedCommands
          .map((command) => command.toJson())
          .toList(),
  };
}

class DashboardControlCommand {
  const DashboardControlCommand({
    required this.unitIoUuid,
    required this.payload,
  });

  final String unitIoUuid;
  final String payload;

  factory DashboardControlCommand.fromJson(Map<String, Object?> json) =>
      DashboardControlCommand(
        unitIoUuid: json['unit_io_uuid'] as String,
        payload: json['payload'] as String,
      );

  Map<String, Object?> toJson() => {
    'unit_io_uuid': unitIoUuid,
    'payload': payload,
  };
}

class DashboardControlNumber {
  const DashboardControlNumber({
    required this.minimum,
    required this.maximum,
    required this.step,
    required this.initial,
    this.integer = false,
  });

  final double minimum;
  final double maximum;
  final double step;
  final double initial;
  final bool integer;

  factory DashboardControlNumber.fromJson(Map<String, Object?> json) =>
      DashboardControlNumber(
        minimum: (json['minimum'] as num).toDouble(),
        maximum: (json['maximum'] as num).toDouble(),
        step: (json['step'] as num).toDouble(),
        initial: (json['initial'] as num).toDouble(),
        integer: json['integer'] == true,
      );

  Map<String, Object?> toJson() => {
    'minimum': minimum,
    'maximum': maximum,
    'step': step,
    'initial': initial,
    if (integer) 'integer': true,
  };
}

class DashboardLink {
  const DashboardLink({required this.url, this.label});

  final String url;
  final String? label;

  factory DashboardLink.fromJson(Map<String, Object?> json) => DashboardLink(
    url: json['url'] as String,
    label: json['label'] as String?,
  );

  Map<String, Object?> toJson() => {'url': url, 'label': ?label};
}

enum DashboardImageFormat { png, jpeg }

enum DashboardValueFormat {
  dateTimeMs('datetime-ms'),
  durationMs('duration-ms');

  const DashboardValueFormat(this.wireValue);

  final String wireValue;

  static DashboardValueFormat? fromJson(Object? value) => switch (value) {
    'datetime-ms' => dateTimeMs,
    'duration-ms' => durationMs,
    _ => null,
  };
}

class DashboardValueTransform {
  const DashboardValueTransform({this.formula, this.unit});

  final String? formula;
  final String? unit;

  static DashboardValueTransform? fromJson(Object? json) {
    if (json is! Map) return null;
    final formula = json['formula'];
    final unit = json['unit'];
    if (formula is String && unit == null) {
      return DashboardValueTransform(formula: formula);
    }
    if (unit is String && formula == null) {
      return DashboardValueTransform(unit: unit);
    }
    return null;
  }

  Map<String, Object?> toJson() => {'formula': ?formula, 'unit': ?unit};

  @override
  bool operator ==(Object other) =>
      other is DashboardValueTransform &&
      formula == other.formula &&
      unit == other.unit;

  @override
  int get hashCode => Object.hash(formula, unit);
}

class DashboardPanel {
  static const noteMaxLength = 4096;
  static const gridCoordinateLimit = 1024;
  static const gridSizeLimit = 24;

  const DashboardPanel({
    required this.uuid,
    required this.title,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.unit,
    this.valueFormat,
    this.min,
    this.max,
    this.statistic = 'last',
    this.showTime = true,
    this.showSource = false,
    this.imageFormat = DashboardImageFormat.png,
    this.colors,
    this.control,
    this.link,
    this.note,
    this.xTransform,
    this.yTransform,
    this.sources = const [],
    this.pendingBindings = const [],
  });

  final String uuid;
  final String title;
  final String type;
  final int x;
  final int y;
  final int w;
  final int h;
  final String? unit;
  final DashboardValueFormat? valueFormat;
  final double? min;
  final double? max;
  final String statistic;
  final bool showTime;
  final bool showSource;
  final DashboardImageFormat imageFormat;
  final DashboardColors? colors;
  final DashboardControl? control;
  final DashboardLink? link;
  final String? note;
  final DashboardValueTransform? xTransform;
  final DashboardValueTransform? yTransform;
  final List<DashboardSource> sources;
  final List<DashboardBindingHint> pendingBindings;
  static const _unchanged = Object();

  DashboardTileGeometry get geometry => (x: x, y: y, w: w, h: h);

  /// Order determines XY axes. A conversion can survive a change from
  /// historical to latest samples, while a data read must match both.
  bool matchesSources(
    Iterable<DashboardSource> other, {
    bool includeSamplePolicy = true,
  }) {
    if (sources.length != other.length) return false;
    for (final (index, item) in other.indexed) {
      final source = sources[index];
      if (source.unitIoUuid != item.unitIoUuid ||
          source.fieldPath != item.fieldPath ||
          includeSamplePolicy && source.lastOnly != item.lastOnly) {
        return false;
      }
    }
    return true;
  }

  bool get fitsGrid =>
      x.abs() <= gridCoordinateLimit &&
      y.abs() <= gridCoordinateLimit &&
      w >= 1 &&
      h >= 1 &&
      w <= gridSizeLimit &&
      h <= gridSizeLimit;

  /// Each referenced I/O and whether it needs permission to publish commands.
  Map<String, bool> get ioReferences => {
    for (final source in sources) source.unitIoUuid: false,
    if (control case final control?) ...{
      control.unitIoUuid: true,
      for (final button in control.buttons)
        for (final command in button.linkedCommands) command.unitIoUuid: true,
    },
  };

  DashboardPanel remapIos(Map<String, String> replacements) {
    String remap(String uuid) => replacements[uuid] ?? uuid;
    return copyWith(
      sources: [
        for (final source in sources)
          DashboardSource(
            unitIoUuid: remap(source.unitIoUuid),
            lastOnly: source.lastOnly,
            fieldPath: source.fieldPath,
          ),
      ],
      control: switch (control) {
        final control? => DashboardControl(
          unitIoUuid: remap(control.unitIoUuid),
          mode: control.mode,
          number: control.number,
          messageCodec: control.messageCodec,
          buttons: [
            for (final button in control.buttons)
              DashboardControlButton(
                label: button.label,
                payload: button.payload,
                color: button.color,
                linkedCommands: [
                  for (final command in button.linkedCommands)
                    DashboardControlCommand(
                      unitIoUuid: remap(command.unitIoUuid),
                      payload: command.payload,
                    ),
                ],
              ),
          ],
        ),
        null => null,
      },
      pendingBindings: [
        for (final hint in pendingBindings) hint.withKey(remap(hint.key)),
      ],
    );
  }

  DashboardPanel rebindIo(String key, String unitIoUuid) {
    if (!pendingBindings.any((hint) => hint.key == key)) return this;
    if (key != unitIoUuid &&
        sources.any((source) => source.unitIoUuid == key) &&
        sources.any((source) => source.unitIoUuid == unitIoUuid)) {
      throw const LocalFailure(
        'Этот топик уже используется в этой плитке.',
        'This tile already uses that topic.',
      );
    }
    return remapIos({key: unitIoUuid}).copyWith(
      pendingBindings: pendingBindings
          .where((hint) => hint.key != key)
          .toList(),
    );
  }

  DashboardPanel copyWith({
    String? uuid,
    String? title,
    String? type,
    int? x,
    int? y,
    int? w,
    int? h,
    Object? unit = _unchanged,
    Object? valueFormat = _unchanged,
    Object? min = _unchanged,
    Object? max = _unchanged,
    String? statistic,
    bool? showTime,
    bool? showSource,
    DashboardImageFormat? imageFormat,
    Object? colors = _unchanged,
    Object? control = _unchanged,
    Object? link = _unchanged,
    Object? note = _unchanged,
    Object? xTransform = _unchanged,
    Object? yTransform = _unchanged,
    List<DashboardSource>? sources,
    List<DashboardBindingHint>? pendingBindings,
  }) => DashboardPanel(
    uuid: uuid ?? this.uuid,
    title: title ?? this.title,
    type: type ?? this.type,
    x: x ?? this.x,
    y: y ?? this.y,
    w: w ?? this.w,
    h: h ?? this.h,
    unit: identical(unit, _unchanged) ? this.unit : unit as String?,
    valueFormat: identical(valueFormat, _unchanged)
        ? this.valueFormat
        : valueFormat as DashboardValueFormat?,
    min: identical(min, _unchanged) ? this.min : (min as num?)?.toDouble(),
    max: identical(max, _unchanged) ? this.max : (max as num?)?.toDouble(),
    statistic: statistic ?? this.statistic,
    showTime: showTime ?? this.showTime,
    showSource: showSource ?? this.showSource,
    imageFormat: imageFormat ?? this.imageFormat,
    colors: identical(colors, _unchanged)
        ? this.colors
        : colors as DashboardColors?,
    control: identical(control, _unchanged)
        ? this.control
        : control as DashboardControl?,
    link: identical(link, _unchanged) ? this.link : link as DashboardLink?,
    note: identical(note, _unchanged) ? this.note : note as String?,
    xTransform: identical(xTransform, _unchanged)
        ? this.xTransform
        : xTransform as DashboardValueTransform?,
    yTransform: identical(yTransform, _unchanged)
        ? this.yTransform
        : yTransform as DashboardValueTransform?,
    sources: sources ?? this.sources,
    pendingBindings: pendingBindings ?? this.pendingBindings,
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
    valueFormat: DashboardValueFormat.fromJson(json['value_format']),
    min: (json['min'] as num?)?.toDouble(),
    max: (json['max'] as num?)?.toDouble(),
    statistic: json['statistic'] as String? ?? 'last',
    showTime: json['show_time'] as bool? ?? true,
    showSource: json['show_source'] as bool? ?? false,
    imageFormat: json['image_format'] == 'jpeg'
        ? DashboardImageFormat.jpeg
        : DashboardImageFormat.png,
    colors: DashboardColors.fromJson(json['colors']),
    control: switch (json['control']) {
      final Map value => DashboardControl.fromJson(
        value.cast<String, Object?>(),
      ),
      _ => null,
    },
    link: switch (json['link']) {
      final Map value => DashboardLink.fromJson(value.cast<String, Object?>()),
      _ => null,
    },
    note: json['note'] as String?,
    xTransform: DashboardValueTransform.fromJson(json['x_transform']),
    yTransform: DashboardValueTransform.fromJson(json['y_transform']),
    sources: _objects(json['sources']).map(DashboardSource.fromJson).toList(),
    pendingBindings: _objects(json['pending_bindings'])
        .map(DashboardBindingHint.fromJson)
        .toList(growable: false),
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
    'value_format': ?valueFormat?.wireValue,
    'min': min,
    'max': max,
    'statistic': statistic,
    if (!showTime) 'show_time': false,
    'show_source': showSource,
    if (type == 'image' && imageFormat != DashboardImageFormat.png)
      'image_format': imageFormat.name,
    'colors': ?colors?.toJson(),
    'control': ?control?.toJson(),
    'link': ?link?.toJson(),
    'note': ?note,
    'x_transform': ?xTransform?.toJson(),
    'y_transform': ?yTransform?.toJson(),
    'sources': sources.map((source) => source.toJson()).toList(),
    if (pendingBindings.isNotEmpty)
      'pending_bindings': pendingBindings.map((hint) => hint.toJson()).toList(),
  };
}

class DashboardBindingHint {
  const DashboardBindingHint({
    required this.key,
    this.topic,
    this.direction,
    this.repositoryUrl,
    this.repositoryName,
    this.unitName,
  });

  final String key;
  final String? topic;
  final String? direction;
  final String? repositoryUrl;
  final String? repositoryName;
  final String? unitName;

  DashboardBindingHint withKey(String key) => DashboardBindingHint(
    key: key,
    topic: topic,
    direction: direction,
    repositoryUrl: repositoryUrl,
    repositoryName: repositoryName,
    unitName: unitName,
  );

  factory DashboardBindingHint.fromJson(Map<String, Object?> json) =>
      DashboardBindingHint(
        key: json['key'] as String,
        topic: json['topic'] as String?,
        direction: json['direction'] as String?,
        repositoryUrl: json['repository_url'] as String?,
        repositoryName: json['repository_name'] as String?,
        unitName: json['unit_name'] as String?,
      );

  Map<String, Object?> toJson() => {
    'key': key,
    'topic': ?topic,
    'direction': ?direction,
    'repository_url': ?repositoryUrl,
    'repository_name': ?repositoryName,
    'unit_name': ?unitName,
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

  static List<DashboardPoint> _readPoints(
    Object? raw,
    List<DashboardPoint>? previous,
  ) {
    final old = previous;
    if (old == null) {
      return _objects(raw).map(DashboardPoint.fromJson).toList();
    }
    List<DashboardPoint>? changed;
    var unchangedPrefix = 0;
    var cursor = 0;
    for (final row in _objects(raw)) {
      final time = row['time'] as int;
      // The response is in ascending order, so an overlapping sample can be
      // reused without indexing the old history or instantiating a DateTime.
      while (cursor < old.length &&
          old[cursor].time.millisecondsSinceEpoch < time) {
        cursor++;
      }
      final candidate = cursor < old.length ? old[cursor] : null;
      final DashboardPoint point;
      if (candidate != null &&
          candidate.time.millisecondsSinceEpoch == time &&
          _sameValue(candidate.value, row['value'])) {
        point = candidate;
        cursor++;
      } else {
        point = DashboardPoint.fromJson(row);
      }
      if (changed == null &&
          unchangedPrefix < old.length &&
          identical(point, old[unchangedPrefix])) {
        unchangedPrefix++;
      } else {
        changed ??= old.take(unchangedPrefix).toList();
        changed.add(point);
      }
    }
    return changed ??
        (unchangedPrefix == old.length
            ? old
            : old.take(unchangedPrefix).toList());
  }

  static bool _sameValue(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is num || b is num) return a == b && a.runtimeType == b.runtimeType;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var index = 0; index < a.length; index++) {
        if (!_sameValue(a[index], b[index])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      final entries = b.entries.iterator;
      for (final entry in a.entries) {
        entries.moveNext();
        if (entry.key != entries.current.key ||
            !_sameValue(entry.value, entries.current.value)) {
          return false;
        }
      }
      return true;
    }
    return a == b;
  }
}

class DashboardSeries {
  const DashboardSeries({
    required this.unitIoUuid,
    required this.name,
    this.dataType,
    this.itemDataType,
    this.unit,
    this.min,
    this.max,
    this.points = const [],
    this.error,
    this.sampleCount,
    this.truncated = false,
    this.fieldUnits = const {},
    this.fieldTypes = const {},
    this.fixedUnit = false,
  });

  final String unitIoUuid;
  final String name;
  final String? dataType;
  final String? itemDataType;
  final String? unit;
  final double? min;
  final double? max;
  final List<DashboardPoint> points;
  final String? error;
  final int? sampleCount;
  final bool truncated;
  final Map<String, String> fieldUnits;
  final Map<String, String> fieldTypes;
  final bool fixedUnit;

  factory DashboardSeries.fromJson(
    Map<String, Object?> json, {
    DashboardSeries? previous,
  }) {
    final unitIoUuid = json['unit_io_uuid'] as String;
    final old = previous?.unitIoUuid == unitIoUuid ? previous : null;
    final name = json['name'] as String;
    final dataType = json['data_type'] as String?;
    final unit = json['unit'] as String?;
    final min = (json['min'] as num?)?.toDouble();
    final max = (json['max'] as num?)?.toDouble();
    final points = DashboardPoint._readPoints(json['points'], old?.points);
    final error = json['error'] as String?;
    final sampleCount = json['sample_count'] as int?;
    final truncated = json['truncated'] == true;
    if (old != null &&
        old.name == name &&
        old.dataType == dataType &&
        old.unit == unit &&
        old.min == min &&
        old.max == max &&
        identical(old.points, points) &&
        old.error == error &&
        old.sampleCount == sampleCount &&
        old.truncated == truncated &&
        old.fieldUnits.isEmpty) {
      return old;
    }
    return DashboardSeries(
      unitIoUuid: unitIoUuid,
      name: name,
      dataType: dataType,
      unit: unit,
      min: min,
      max: max,
      points: points,
      error: error,
      sampleCount: sampleCount,
      truncated: truncated,
    );
  }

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
      itemDataType: field.itemDataType,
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
      fieldTypes: field.dataType == 'object'
          ? schema._descendantTypes(fieldPath)
          : const {},
    );
  }

  List<DashboardPoint> _pointsForType(String? type) {
    if (!const {'bool', 'boolean', 'object', 'array'}.contains(type)) {
      return points;
    }
    List<DashboardPoint>? converted;
    for (var index = 0; index < points.length; index++) {
      final point = points[index];
      final value = point.value;
      if (value is! String) continue;
      final cached = _parsedValues[point];
      final parsed = cached != null && cached.type == type
          ? cached.point
          : (_parsedValues[point] = (
              type: type,
              point: _parsePoint(point, value, type),
            )).point;
      if (parsed == null) continue;
      converted ??= List<DashboardPoint>.of(points, growable: false);
      converted[index] = parsed;
    }
    return converted ?? points;
  }

  static final _parsedValues =
      Expando<({String? type, DashboardPoint? point})>();

  static DashboardPoint? _parsePoint(
    DashboardPoint point,
    String value,
    String? type,
  ) {
    try {
      final parsed = jsonDecode(value);
      if ((type == 'object' && parsed is Map) ||
          (type == 'array' && parsed is List) ||
          ((type == 'bool' || type == 'boolean') && parsed is bool)) {
        return DashboardPoint(time: point.time, value: parsed);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static Map<String, List<DashboardSeries>> tiles(
    Map<String, Object?> json, {
    Map<String, List<DashboardSeries>> previous = const {},
  }) {
    final data = <String, List<DashboardSeries>>{};
    var unchanged = true;
    for (final tile in _objects(json['tiles'])) {
      final uuid = tile['uuid'] as String;
      final old = previous[uuid];
      final series = <DashboardSeries>[];
      var sameSeries = old != null;
      for (final item in _objects(tile['series'])) {
        final index = series.length;
        final prior = old != null && index < old.length ? old[index] : null;
        final row = DashboardSeries.fromJson(item, previous: prior);
        sameSeries = sameSeries && identical(row, prior);
        series.add(row);
      }
      final sameTile = sameSeries && old!.length == series.length;
      unchanged = unchanged && sameTile;
      data[uuid] = sameTile ? old : series;
    }
    return unchanged && data.length == previous.length ? previous : data;
  }
}

class DashboardField {
  const DashboardField({
    required this.path,
    this.dataType,
    this.itemDataType,
    this.unit,
    this.min,
    this.max,
    this.addressable = true,
  });

  final String path;
  final String? dataType;
  final String? itemDataType;
  final String? unit;
  final double? min;
  final double? max;
  final bool addressable;

  static const numericTypes = {'int', 'float', 'number'};

  bool get isNumeric => numericTypes.contains(dataType?.toLowerCase());

  bool get isNumericArray =>
      dataType == 'array' && numericTypes.contains(itemDataType?.toLowerCase());

  factory DashboardField.fromDefinition(
    String path,
    Map schema, {
    bool addressable = true,
  }) {
    final items = schema['items'];
    final item = items is Map ? items : null;
    return DashboardField(
      path: path,
      dataType: schema['type'] as String?,
      itemDataType: item?['type'] as String?,
      unit: (schema['unit'] ?? item?['unit']) as String?,
      min: _finite(schema['min'] ?? item?['min']),
      max: _finite(schema['max'] ?? item?['max']),
      addressable: addressable,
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
    void visit(Object? children, String prefix, {bool addressable = true}) {
      if (children is! Map) return;
      for (final MapEntry(key: name, value: definition) in children.entries) {
        if (name is! String || definition is! Map) continue;
        final path = prefix.isEmpty ? name : '$prefix.$name';
        final childAddressable =
            addressable && name.isNotEmpty && !name.contains('.');
        fields.putIfAbsent(
          path,
          () => DashboardField.fromDefinition(
            path,
            definition,
            addressable: childAddressable,
          ),
        );
        visit(definition['fields'], path, addressable: childAddressable);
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

  String? get defaultChartField {
    if (dataType != 'object') return null;
    final numeric = fields.where(
      (field) => field.isNumeric || field.isNumericArray,
    );
    return numeric.length == 1 ? numeric.single.path : null;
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

  Map<String, String> _descendantTypes(String? path) {
    final prefixLength = path == null || path.isEmpty ? 0 : path.length + 1;
    return {
      for (final field in _descendants(path))
        field.path.substring(prefixLength): ?field.dataType,
    };
  }

  Iterable<DashboardField> _descendants(String? path) =>
      path == null || path.isEmpty
      ? fields
      : fields.where((field) => field.path.startsWith('$path.'));
}

/// Numeric field references available in every selected object sample.
List<String> dashboardFormulaFieldTokens(
  Iterable<DashboardSource> sources,
  Map<String, DashboardSourceSchema> schemas,
) {
  Set<String>? common;
  for (final source in sources) {
    final schema = schemas[source.unitIoUuid];
    final path = source.fieldPath;
    final selected = schema?.field(path);
    if (schema == null ||
        selected == null ||
        !selected.addressable ||
        selected.dataType?.toLowerCase() != 'object') {
      return const [];
    }

    final prefixLength = path == null || path.isEmpty ? 0 : path.length + 1;
    final tokens = <String>{
      for (final field in schema._descendants(path))
        if (field.addressable && field.isNumeric)
          ?DashboardFormula.fieldToken(field.path.substring(prefixLength)),
    };
    if (common == null) {
      common = tokens;
    } else {
      common.retainAll(tokens);
    }
    if (common.isEmpty) return const [];
  }
  return common == null ? const [] : (common.toList()..sort());
}

Iterable<Map<String, Object?>> _objects(Object? value) sync* {
  if (value is List) {
    for (final item in value) {
      if (item is Map) yield item.cast<String, Object?>();
    }
  }
}
