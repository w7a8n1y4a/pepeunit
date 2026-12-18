import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../instances/instance.dart';
import '../locale/failure.dart';
import 'dashboard.dart';

enum DashboardTransferKind { dashboard, panels }

class DashboardTransferBinding {
  const DashboardTransferBinding({required this.hint, this.originUuid});

  final DashboardBindingHint hint;

  /// Only useful on the origin instance, after an authorization check.
  final String? originUuid;

  Map<String, Object?> toJson() => {
    ...hint.toJson(),
    'origin_uuid': ?originUuid,
  };
}

/// A dashboard or panel selection with local, file-scoped I/O references.
class DashboardTransfer {
  static const maxFileBytes = 2 * 1024 * 1024;
  static const maxPanels = 32;
  static const _format = 'pepeunit.dashboard';
  static const _version = 1;

  const DashboardTransfer._({
    required this.kind,
    required this.name,
    required this.origin,
    required this.timeRangeSeconds,
    required this.refreshSeconds,
    required this.tiles,
    required this.bindings,
  });

  final DashboardTransferKind kind;
  final String name;
  final String origin;
  final int timeRangeSeconds;
  final int refreshSeconds;
  final List<DashboardPanel> tiles;
  final Map<String, DashboardTransferBinding> bindings;

  factory DashboardTransfer.export({
    required Dashboard dashboard,
    required String origin,
    List<DashboardPanel>? panels,
    Map<String, DashboardBindingHint> hints = const {},
  }) {
    final selected = panels ?? dashboard.tiles;
    if (selected.length > maxPanels || panels != null && panels.isEmpty) {
      throw _invalidFile;
    }
    final selectedIds = selected.map((tile) => tile.uuid).toSet();
    final bindings = <String, DashboardTransferBinding>{};
    final keys = <(String, bool), String>{};
    final tiles = <DashboardPanel>[];
    for (final tile in selected) {
      final pending = {for (final hint in tile.pendingBindings) hint.key: hint};
      final replacements = <String, String>{};
      for (final reference in tile.ioReferences.entries) {
        final uuid = reference.key;
        final pendingHint = pending[uuid];
        final key = keys.putIfAbsent((
          uuid,
          pendingHint != null,
        ), newDashboardTileId);
        bindings.putIfAbsent(key, () {
          final hint =
              pendingHint ??
              hints[uuid] ??
              DashboardBindingHint(
                key: uuid,
                direction: reference.value ? 'Input' : null,
              );
          return DashboardTransferBinding(
            hint: hint.withKey(key),
            originUuid: pendingHint == null ? uuid : null,
          );
        });
        replacements[uuid] = key;
      }
      tiles.add(
        tile
            .remapIos(replacements)
            .copyWith(
              pendingBindings: const [],
              link: _localLink(tile.link, dashboard.uuid, selectedIds),
            ),
      );
    }
    return DashboardTransfer._(
      kind: panels == null
          ? DashboardTransferKind.dashboard
          : DashboardTransferKind.panels,
      name: dashboard.name,
      origin: canonicalInstanceUrl(origin),
      timeRangeSeconds: dashboard.timeRangeSeconds,
      refreshSeconds: dashboard.refreshSeconds,
      tiles: List.unmodifiable(tiles),
      bindings: Map.unmodifiable(bindings),
    );
  }

  factory DashboardTransfer.decode(Uint8List bytes) {
    if (bytes.length > maxFileBytes) throw _largeFile;
    try {
      final json = _object(jsonDecode(utf8.decode(bytes)));
      if (json['format'] != _format) throw _invalidFile;
      if (json['version'] != _version) {
        throw const LocalFailure(
          'Эта версия файла дашборда не поддерживается.',
          'This dashboard file version is unsupported.',
        );
      }
      final kind = switch (json['kind']) {
        'dashboard' => DashboardTransferKind.dashboard,
        'panels' => DashboardTransferKind.panels,
        _ => throw _invalidFile,
      };
      final full = kind == DashboardTransferKind.dashboard;
      final name = json['name'] as String;
      if (!_isText(name, 120)) throw _invalidFile;
      final origin = canonicalInstanceUrl(json['origin'] as String);
      final range = full
          ? json['time_range_seconds'] as int
          : Dashboard.defaultTimeRangeSeconds;
      final refresh = full ? json['refresh_seconds'] as int : 30;
      if (range < 60 ||
          range > 90 * 24 * 3600 ||
          refresh != 0 && (refresh < 5 || refresh > 3600)) {
        throw _invalidFile;
      }
      final tiles = <DashboardPanel>[];
      final tileIds = <String>{};
      final references = <String, bool>{};
      final records = json['tiles'] as List;
      if (records.length > maxPanels || !full && records.isEmpty) {
        throw _invalidFile;
      }
      for (final object in records) {
        final parsed = _object(object);
        if (parsed.containsKey('pending_bindings')) throw _invalidFile;
        _checkCollections(parsed);
        final tile = DashboardPanel.fromJson(parsed);
        if (!_isUuid(tile.uuid) ||
            !tileIds.add(tile.uuid) ||
            !_fitsGrid(tile) ||
            !_isText(tile.title, 120) ||
            tile.sources.map((source) => source.unitIoUuid).toSet().length !=
                tile.sources.length) {
          throw _invalidFile;
        }
        tiles.add(tile);
        for (final entry in tile.ioReferences.entries) {
          references.update(
            entry.key,
            (value) => value || entry.value,
            ifAbsent: () => entry.value,
          );
        }
      }
      final bindings = <String, DashboardTransferBinding>{};
      for (final object in json['bindings'] as List) {
        final row = _object(object);
        final hint = DashboardBindingHint.fromJson(row);
        final originUuid = row['origin_uuid'] as String?;
        if (!_isUuid(hint.key) ||
            !references.containsKey(hint.key) ||
            bindings.containsKey(hint.key) ||
            originUuid != null && !_isUuid(originUuid) ||
            hint.direction != null &&
                hint.direction != 'Input' &&
                hint.direction != 'Output' ||
            references[hint.key] == true && hint.direction == 'Output' ||
            !_validHintText(hint)) {
          throw _invalidFile;
        }
        bindings[hint.key] = DashboardTransferBinding(
          hint: hint,
          originUuid: originUuid,
        );
      }
      if (references.length != bindings.length) throw _invalidFile;
      return DashboardTransfer._(
        kind: kind,
        name: name,
        origin: origin,
        timeRangeSeconds: range,
        refreshSeconds: refresh,
        tiles: List.unmodifiable(tiles),
        bindings: Map.unmodifiable(bindings),
      );
    } on FormatException {
      throw _invalidFile;
    } on TypeError {
      throw _invalidFile;
    }
  }

  bool matchesOrigin(String current) => canonicalInstanceUrl(current) == origin;

  String get fileName {
    var stem = name
        .replaceAll(_fileNameCharacters, '_')
        .trim()
        .replaceFirst(_trailingDots, '');
    if (stem.isEmpty) stem = 'dashboard';
    if (_reservedFileNames.hasMatch(stem)) stem = '_$stem';
    final truncated = StringBuffer();
    var size = 0;
    for (final rune in stem.runes) {
      final character = String.fromCharCode(rune);
      size += utf8.encode(character).length;
      if (size > 240) break;
      truncated.write(character);
    }
    final suffix = kind == DashboardTransferKind.panels
        ? '-panels.json'
        : '.json';
    return '$truncated$suffix';
  }

  Uint8List encode() {
    final payload = {
      'format': _format,
      'version': _version,
      'kind': kind.name,
      'origin': origin,
      'name': name,
      if (kind == DashboardTransferKind.dashboard) ...{
        'time_range_seconds': timeRangeSeconds,
        'refresh_seconds': refreshSeconds,
      },
      'tiles': tiles.map((tile) => tile.toJson()).toList(),
      'bindings': bindings.values.map((binding) => binding.toJson()).toList(),
    };
    final pretty = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(payload),
    );
    if (pretty.length <= maxFileBytes) return pretty;
    final compact = utf8.encode(jsonEncode(payload));
    if (compact.length > maxFileBytes) throw _largeFile;
    return compact;
  }

  /// Attach I/Os already approved by the receiving instance. Every other key
  /// becomes a fresh pending reference so it can never address a real I/O.
  List<DashboardPanel> materialize({
    Map<({String key, bool control}), String> resolved = const {},
  }) {
    final tileIds = {for (final tile in tiles) tile.uuid: newDashboardTileId()};
    final pendingKeys = <String, String>{};
    return [
      for (final tile in tiles)
        _materializeTile(tile, tileIds, pendingKeys, resolved),
    ];
  }

  DashboardPanel _materializeTile(
    DashboardPanel tile,
    Map<String, String> tileIds,
    Map<String, String> pendingKeys,
    Map<({String key, bool control}), String> resolved,
  ) {
    final usedDataUuids = <String>{};
    final pending = <DashboardBindingHint>[];
    final replacements = <String, String>{};
    for (final reference in tile.ioReferences.entries) {
      final key = reference.key;
      final control = reference.value;
      final binding = bindings[key]!;
      final approved = resolved[(key: key, control: control)];
      if (approved != null &&
          approved == binding.originUuid &&
          (control || usedDataUuids.add(approved))) {
        replacements[key] = approved;
      } else {
        final pendingKey = pendingKeys.putIfAbsent(key, newDashboardTileId);
        replacements[key] = pendingKey;
        pending.add(binding.hint.withKey(pendingKey));
      }
    }
    return tile
        .remapIos(replacements)
        .copyWith(
          uuid: tileIds[tile.uuid],
          link: _remapLink(tile.link, tileIds),
          pendingBindings: pending,
        );
  }
}

const _invalidFile = LocalFailure(
  'Файл не содержит корректного дашборда или набора плиток.',
  'The file does not contain a valid dashboard or panel selection.',
);
const _largeFile = LocalFailure(
  'Файл дашборда превышает 2 МБ.',
  'The dashboard file exceeds 2 MB.',
);
final _canonicalUuid = RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$');
const _nilUuid = '00000000-0000-0000-0000-000000000000';
final _controls = RegExp(r'[\x00-\x1f\x7f-\x9f]');
final _fileNameCharacters = RegExp(r'[<>:"/\\|?*\x00-\x1f]');
final _trailingDots = RegExp(r'[. ]+$');
final _reservedFileNames = RegExp(
  r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)',
  caseSensitive: false,
);
const _coordinateLimit = 1024;

bool _isUuid(String value) =>
    _canonicalUuid.hasMatch(value) && value != _nilUuid;

bool _isText(String value, int maxLength) =>
    value.trim().isNotEmpty &&
    value.runes.length <= maxLength &&
    !_controls.hasMatch(value);

bool _validHintText(DashboardBindingHint hint) => [
  (hint.topic, 512),
  (hint.repositoryUrl, 2048),
  (hint.repositoryName, 256),
  (hint.unitName, 256),
].every((field) => field.$1 == null || _isText(field.$1!, field.$2));

Map<String, Object?> _object(Object? value) =>
    (value as Map).cast<String, Object?>();

void _checkCollections(Map<String, Object?> panel) {
  for (final source in panel['sources'] as List) {
    _object(source);
  }
  if (panel['control'] case final Object control) {
    final configuration = _object(control);
    final buttons = configuration['buttons'] as List;
    if (buttons.length > 16) throw _invalidFile;
    for (final value in buttons) {
      final button = _object(value);
      if (button['linked_commands'] case final Object commands) {
        final links = commands as List;
        if (links.length > 8) throw _invalidFile;
        for (final command in links) {
          _object(command);
        }
      }
    }
    if (configuration['number'] case final Object number) _object(number);
  }
  for (final name in ['colors', 'link', 'x_transform', 'y_transform']) {
    if (panel[name] case final Object item) _object(item);
  }
}

bool _fitsGrid(DashboardPanel tile) =>
    tile.x.abs() <= _coordinateLimit &&
    tile.y.abs() <= _coordinateLimit &&
    tile.w >= 1 &&
    tile.h >= 1 &&
    tile.w <= 24 &&
    tile.h <= 24;

DashboardLink? _localLink(
  DashboardLink? link,
  String boardUuid,
  Set<String> selectedIds,
) {
  if (link == null) return null;
  final uri = Uri.tryParse(link.url);
  if (uri == null ||
      uri.hasAuthority ||
      uri.hasScheme ||
      uri.path != '/dashboards/$boardUuid') {
    return link;
  }
  try {
    final target = uri.hasQuery
        ? uri.queryParameters['tile']
        : uri.fragment.startsWith('tile=')
        ? uri.fragment.substring(5)
        : null;
    return selectedIds.contains(target)
        ? DashboardLink(url: '#tile=$target', label: link.label)
        : link;
  } on FormatException {
    return link;
  }
}

DashboardLink? _remapLink(DashboardLink? link, Map<String, String> tileIds) {
  if (link == null || !link.url.startsWith('#tile=')) return link;
  final replacement = tileIds[link.url.substring(6)];
  return replacement == null
      ? link
      : DashboardLink(url: '#tile=$replacement', label: link.label);
}

/// Add a group of imported panels without moving any of the existing panels.
/// Move the group as one block using the nearest free translation on the grid.
List<DashboardPanel> appendDashboardPanels(
  List<DashboardPanel> existing,
  List<DashboardPanel> imported,
) {
  if (existing.length + imported.length > DashboardTransfer.maxPanels) {
    throw const LocalFailure(
      'Дашборд вмещает до 32 плиток.',
      'A dashboard can hold up to 32 panels.',
    );
  }
  if (existing.isEmpty || imported.isEmpty) return [...existing, ...imported];

  final minX =
      -_coordinateLimit - imported.map((tile) => tile.x).reduce(math.min);
  final maxX =
      _coordinateLimit - imported.map((tile) => tile.x).reduce(math.max);
  final minY =
      -_coordinateLimit - imported.map((tile) => tile.y).reduce(math.min);
  final maxY =
      _coordinateLimit - imported.map((tile) => tile.y).reduce(math.max);
  final overlaps = [
    for (final fixed in existing)
      for (final moving in imported)
        (
          minX: fixed.x - moving.x - moving.w + 1,
          maxX: fixed.x + fixed.w - moving.x - 1,
          minY: fixed.y - moving.y - moving.h + 1,
          maxY: fixed.y + fixed.h - moving.y - 1,
        ),
  ]..sort((a, b) => a.minX.compareTo(b.minX));

  // Collision intervals are constant between their Y edges. On each such
  // span, only its row nearest zero can produce the shortest translation.
  final rows =
      {
          0,
          minY,
          maxY,
          for (final rect in overlaps) ...{rect.minY - 1, rect.maxY + 1},
        }.where((y) => y >= minY && y <= maxY).toList()
        ..sort((a, b) => _offsetOrder(a, b));

  (int, int)? best;
  var distance = double.infinity;
  for (final y in rows) {
    if (y.abs() >= distance) break;
    var gapStart = minX;
    void checkGap(int gapEnd) {
      if (gapEnd < gapStart) return;
      final x = 0.clamp(gapStart, gapEnd);
      final length = x.abs() + y.abs();
      if (length < distance) {
        best = (x, y);
        distance = length.toDouble();
      }
    }

    for (final rect in overlaps) {
      if (rect.minX > maxX) break;
      if (y < rect.minY || y > rect.maxY || rect.maxX < gapStart) continue;
      checkGap(rect.minX - 1);
      gapStart = rect.maxX + 1;
      if (gapStart > maxX) break;
    }
    checkGap(maxX);
  }
  if (best case (final x, final y)) {
    return [
      ...existing,
      for (final tile in imported) tile.copyWith(x: tile.x + x, y: tile.y + y),
    ];
  }
  throw const LocalFailure(
    'На дашборде не хватает места для выбранного расположения плиток.',
    'There is no room for the selected panel layout on this dashboard.',
  );
}

int _offsetOrder(int a, int b) {
  final byDistance = a.abs().compareTo(b.abs());
  return byDistance == 0 ? b.compareTo(a) : byDistance;
}
