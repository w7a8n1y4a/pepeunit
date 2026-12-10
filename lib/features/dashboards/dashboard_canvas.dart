import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

const _gridStep = 48.0;
const _tileGap = 8.0;
const _fitInset = 4.0;
const _minimumScale = .12;
const _maximumScale = 8.0;
const _coordinateLimit = 1024;
const _sizeLimit = 24;
const _minimumTileWidth = 5;
const _minimumTileHeight = 3;
const _minimumPanelWidth = 160.0;
const _minimumPanelHeight = 108.0;

typedef DashboardTileGeometry = ({int x, int y, int w, int h});

class DashboardTileContent {
  const DashboardTileContent(this.body, {this.notice});

  final Widget body;
  final Widget? notice;
}

Rect _tileRect(DashboardTileGeometry tile) => Rect.fromLTWH(
  tile.x * _gridStep + _tileGap / 2,
  tile.y * _gridStep + _tileGap / 2,
  tile.w * _gridStep - _tileGap,
  tile.h * _gridStep - _tileGap,
);

DashboardTileGeometry _geometry(DashboardPanel tile) =>
    (x: tile.x, y: tile.y, w: tile.w, h: tile.h);

bool _isCompactValue(DashboardPanel tile) =>
    tile.type == 'stat' && tile.sources.length == 1;

DashboardTileGeometry nextDashboardTile(
  List<DashboardPanel> tiles, {
  double? viewportAspectRatio,
}) {
  const width = 8;
  const height = 5;
  final aspectRatio = viewportAspectRatio ?? 16 / 9;
  final spots = tiles.map(_geometry).map(_tileRect).toList();
  final extent = spots.isEmpty
      ? null
      : spots.reduce((a, b) => a.expandToInclude(b));
  for (var ring = 0; ring <= tiles.length; ring++) {
    DashboardTileGeometry? best;
    var requiredHeight = double.infinity;
    for (var y = -ring; y <= ring; y++) {
      for (var x = -ring; x <= ring; x++) {
        if (math.max(x.abs(), y.abs()) != ring) continue;
        final candidate = (
          x: x * width - width ~/ 2,
          y: y * height - height ~/ 2,
          w: width,
          h: height,
        );
        final rect = _tileRect(candidate);
        if (spots.any(rect.overlaps)) continue;
        final combined = extent?.expandToInclude(rect) ?? rect;
        final size = math.max(combined.height, combined.width / aspectRatio);
        if (size >= requiredHeight) continue;
        requiredHeight = size;
        best = candidate;
      }
    }
    if (best != null) return best;
  }
  return (x: -width ~/ 2, y: -height ~/ 2, w: width, h: height);
}

class DashboardCanvas extends StatefulWidget {
  const DashboardCanvas({
    required this.tiles,
    required this.language,
    required this.editing,
    required this.tileBuilder,
    required this.onPlacement,
    required this.onEdit,
    this.bottomInset = 0,
    super.key,
  });

  final List<DashboardPanel> tiles;
  final String language;
  final bool editing;
  final DashboardTileContent Function(DashboardPanel tile) tileBuilder;
  final void Function(String uuid, DashboardTileGeometry geometry) onPlacement;
  final ValueChanged<DashboardPanel> onEdit;
  final double bottomInset;

  @override
  State<DashboardCanvas> createState() => DashboardCanvasState();
}

class DashboardCanvasState extends State<DashboardCanvas> {
  final _visuals = <String, DashboardTileContent>{};
  Offset _pan = Offset.zero;
  double _zoom = 1;
  double _readingZoom = 1;
  double _zoomFloor = _minimumScale;
  bool _fit = true;
  Size _viewport = Size.zero;
  Offset _scaleStartPoint = Offset.zero;
  double _scaleStartZoom = 1;
  _TileGesture? _gesture;
  DashboardTileGeometry? _dragged;

  double get _chartHeight => math.max(0, _viewport.height - widget.bottomInset);
  Offset get _middle => Offset(_viewport.width / 2, _chartHeight / 2);
  Offset get _origin => _middle + _pan;
  double get _zoomCeiling => math.max(_maximumScale, _readingZoom * 3);

  double? get aspectRatio => _viewport.isEmpty || _chartHeight == 0
      ? null
      : _viewport.width / _chartHeight;

  Rect get _tileExtent => widget.tiles
      .map(_geometry)
      .map(_tileRect)
      .reduce((a, b) => a.expandToInclude(b));

  @override
  void didUpdateWidget(DashboardCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tileBuilder != oldWidget.tileBuilder) _visuals.clear();
    if (!widget.editing || !widget.tiles.any((e) => e.uuid == _gesture?.uuid)) {
      _gesture = null;
      _dragged = null;
    }
  }

  void fitTiles() => setState(() => _fit = true);

  void zoomIn() => _zoomAt(_middle, _zoom * 1.25);

  void zoomOut() => _zoomAt(_middle, _zoom / 1.25);

  void centerTiles() {
    if (widget.tiles.isEmpty) return;
    setState(() {
      _fit = false;
      _pan = -_tileExtent.center * _zoom;
    });
  }

  void _applyFit() {
    if (widget.tiles.isEmpty) {
      _zoom = 1;
      _readingZoom = 1;
      _pan = Offset.zero;
      _zoomFloor = _minimumScale;
      return;
    }
    final extent = _tileExtent;
    final width = math.max(1.0, _viewport.width - 2 * _fitInset);
    final height = math.max(1.0, _chartHeight - 2 * _fitInset);
    _zoom = math.min(
      _maximumScale,
      math.min(width / extent.width, height / extent.height),
    );
    _readingZoom = _zoom;
    _zoomFloor = math.min(_minimumScale, _zoom);
    _pan = -extent.center * _zoom;
  }

  void _zoomAt(Offset focal, double zoom) {
    final anchor = (focal - _origin) / _zoom;
    setState(() {
      _fit = false;
      _zoom = zoom.clamp(_zoomFloor, _zoomCeiling);
      _pan = focal - _middle - anchor * _zoom;
    });
  }

  void _startScale(ScaleStartDetails details) {
    _scaleStartZoom = _zoom;
    _scaleStartPoint = (details.localFocalPoint - _origin) / _zoom;
  }

  void _updateScale(ScaleUpdateDetails details) {
    setState(() {
      _fit = false;
      _zoom = (_scaleStartZoom * details.scale).clamp(_zoomFloor, _zoomCeiling);
      _pan = details.localFocalPoint - _middle - _scaleStartPoint * _zoom;
    });
  }

  void _scroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    _handleSignal(event, () => _panBy(event.scrollDelta));
  }

  void _modifiedScroll(PointerSignalEvent event) {
    // Flutter web can deliver Ctrl+wheel and trackpad pinch as scale signals.
    if (event is PointerScaleEvent) {
      _handleSignal(
        event,
        () => _zoomAt(event.localPosition, _zoom * event.scale),
      );
      return;
    }
    if (event is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    final delta = event.scrollDelta;
    if (keys.isControlPressed) {
      final steps = delta.dy == 0 ? delta.dx : delta.dy;
      _handleSignal(
        event,
        () => _zoomAt(event.localPosition, _zoom * math.exp(-steps / 460)),
      );
    } else if (keys.isShiftPressed) {
      final horizontal = delta.dx == 0 ? delta.dy : delta.dx;
      _handleSignal(event, () => _panBy(Offset(horizontal, 0)));
    }
  }

  void _handleSignal(PointerSignalEvent event, VoidCallback action) {
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      action();
      event.respond(allowPlatformDefault: false);
    });
  }

  void _panBy(Offset offset) {
    if (offset == Offset.zero) return;
    setState(() {
      _fit = false;
      _pan -= offset;
    });
  }

  void _startMove(
    DashboardPanel tile,
    DragStartDetails details, {
    required bool resizing,
  }) {
    setState(() {
      _fit = false;
      _dragged = _geometry(tile);
      _gesture = _TileGesture(
        uuid: tile.uuid,
        geometry: _geometry(tile),
        start: details.globalPosition,
        scale: _zoom,
        resizing: resizing,
        minimumWidth: _isCompactValue(tile) ? 2 : _minimumTileWidth,
        minimumHeight: _isCompactValue(tile) ? 2 : _minimumTileHeight,
      );
    });
  }

  void _updateMove(DragUpdateDetails details) {
    final gesture = _gesture;
    if (gesture == null) return;
    final source = gesture.geometry;
    final delta =
        (details.globalPosition - gesture.start) / (_gridStep * gesture.scale);
    final dx = delta.dx.round();
    final dy = delta.dy.round();
    final candidate = gesture.resizing
        ? (
            x: source.x,
            y: source.y,
            w: (source.w + dx)
                .clamp(math.min(gesture.minimumWidth, source.w), _sizeLimit)
                .toInt(),
            h: (source.h + dy)
                .clamp(math.min(gesture.minimumHeight, source.h), _sizeLimit)
                .toInt(),
          )
        : (
            x: (source.x + dx)
                .clamp(-_coordinateLimit, _coordinateLimit)
                .toInt(),
            y: (source.y + dy)
                .clamp(-_coordinateLimit, _coordinateLimit)
                .toInt(),
            w: source.w,
            h: source.h,
          );
    if (candidate == _dragged) return;
    setState(() => _dragged = candidate);
  }

  void _finishMove() {
    final gesture = _gesture;
    final dragged = _dragged;
    _cancelMove();
    if (gesture != null && dragged != null && dragged != gesture.geometry) {
      widget.onPlacement(gesture.uuid, dragged);
    }
  }

  void _cancelMove() => setState(() {
    _gesture = null;
    _dragged = null;
  });

  @override
  Widget build(BuildContext context) => ClipRect(
    child: LayoutBuilder(
      builder: (context, bounds) {
        _viewport = bounds.biggest;
        if (_fit) _applyFit();
        final tiles = [
          ...widget.tiles.where((tile) => tile.uuid != _gesture?.uuid),
          ...widget.tiles.where((tile) => tile.uuid == _gesture?.uuid),
        ];
        return Listener(
          onPointerSignal: _scroll,
          child: Stack(
            children: [
              Positioned.fill(
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onScaleStart: _startScale,
                    onScaleUpdate: _updateScale,
                    child: CustomPaint(
                      painter: _DashboardGrid(
                        origin: _origin,
                        step: _gridStep * _zoom,
                      ),
                    ),
                  ),
                ),
              ),
              for (final tile in tiles) _placeTile(tile),
              // Claim modified wheel events before scrollable chart contents.
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerSignal: _modifiedScroll,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _placeTile(DashboardPanel tile) {
    final moving = tile.uuid == _gesture?.uuid;
    final pose = moving ? _dragged ?? _geometry(tile) : _geometry(tile);
    final rect = _tileRect(pose);
    final position = _origin + rect.topLeft * _zoom;
    final paint = Rect.fromLTWH(
      position.dx,
      position.dy,
      rect.width * _zoom,
      rect.height * _zoom,
    );
    if (!moving && !paint.overlaps(Offset.zero & _viewport)) {
      return const SizedBox.shrink();
    }
    final language = widget.language;
    final compactValue = _isCompactValue(tile);
    // At fit, keep text at its normal screen size. Manual zoom grows both the
    // text and the space available for plot labels instead of only resizing the plot.
    final readingScale = math.min(
      math.max(1.0, math.sqrt(_zoom / _readingZoom)),
      math.min(
        paint.width / _minimumPanelWidth,
        paint.height / _minimumPanelHeight,
      ),
    );
    final content = _visuals.putIfAbsent(
      tile.uuid,
      () => widget.tileBuilder(tile),
    );
    return Positioned.fromRect(
      key: ValueKey(tile.uuid),
      rect: paint,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: paint.width / readingScale,
          height: paint.height / readingScale,
          child: RepaintBoundary(
            child: WorkspaceSurface(
              color: moving
                  ? Theme.of(context).colorScheme.primary
                  : workspaceBorder,
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 5, 6, 1),
                        child: Row(
                          children: [
                            const SizedBox(height: 22),
                            Expanded(
                              child: Tooltip(
                                message: tile.title,
                                child: Text(
                                  tile.title,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    height: 1,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            ?content.notice,
                            if (widget.editing) ...[
                              _handle(
                                tile,
                                resizing: false,
                                description: localized(
                                  language,
                                  'Переместить',
                                  'Move',
                                ),
                                icon: Icons.drag_indicator,
                                cursor: SystemMouseCursors.move,
                              ),
                              IconButton(
                                iconSize: 17,
                                tooltip: localized(
                                  language,
                                  'Настройки плитки',
                                  'Tile settings',
                                ),
                                icon: const Icon(Icons.tune),
                                onPressed: () => widget.onEdit(tile),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: compactValue
                              ? const EdgeInsets.fromLTRB(8, 0, 8, 6)
                              : const EdgeInsets.fromLTRB(8, 2, 8, 8),
                          child: content.body,
                        ),
                      ),
                    ],
                  ),
                  if (widget.editing)
                    PositionedDirectional(
                      bottom: 0,
                      end: 0,
                      child: _handle(
                        tile,
                        resizing: true,
                        description: localized(
                          language,
                          'Изменить размер',
                          'Resize',
                        ),
                        icon: Icons.open_in_full,
                        cursor: SystemMouseCursors.resizeDownRight,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _handle(
    DashboardPanel tile, {
    required bool resizing,
    required String description,
    required IconData icon,
    required MouseCursor cursor,
  }) => Tooltip(
    message: description,
    child: MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: (details) => _startMove(tile, details, resizing: resizing),
        onPanUpdate: _updateMove,
        onPanEnd: (_) => _finishMove(),
        onPanCancel: _cancelMove,
        child: SizedBox(
          height: 34,
          width: 34,
          child: Icon(icon, color: workspaceSecondary, size: 15),
        ),
      ),
    ),
  );
}

class _TileGesture {
  const _TileGesture({
    required this.uuid,
    required this.geometry,
    required this.start,
    required this.scale,
    required this.resizing,
    required this.minimumWidth,
    required this.minimumHeight,
  });

  final String uuid;
  final DashboardTileGeometry geometry;
  final Offset start;
  final double scale;
  final bool resizing;
  final int minimumWidth;
  final int minimumHeight;
}

class _DashboardGrid extends CustomPainter {
  const _DashboardGrid({required this.origin, required this.step});

  final Offset origin;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = workspaceBorder.withValues(alpha: .42)
      ..strokeWidth = 1;
    var gap = step;
    while (gap < 16) {
      gap *= 2;
    }
    for (var x = origin.dx % gap; x < size.width; x += gap) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = origin.dy % gap; y < size.height; y += gap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    if ((Offset.zero & size).contains(origin)) {
      paint.color = addColor;
      canvas.drawCircle(origin, 5, paint);
    }
  }

  @override
  bool shouldRepaint(_DashboardGrid oldDelegate) =>
      oldDelegate.origin != origin || oldDelegate.step != step;
}
