import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../hive/scroll_behavior.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

const _gridStep = 48.0;
const _tileGap = 8.0;
const _fitInset = 4.0;
const _minimumScale = .12;
const _maximumScale = 8.0;
const _minimumTileWidth = 5;
const _minimumTileHeight = 3;
const _minimumPanelWidth = 160.0;
const _minimumPanelHeight = 108.0;
const _resizeMargin = 10.0;
const _zoomSettleDelay = Duration(milliseconds: 120);

class DashboardTileContent {
  const DashboardTileContent(this.body, {this.notice});

  final Widget body;
  final Widget? notice;
}

Rect dashboardTileRect(DashboardTileGeometry tile) => Rect.fromLTWH(
  tile.x * _gridStep + _tileGap / 2,
  tile.y * _gridStep + _tileGap / 2,
  tile.w * _gridStep - _tileGap,
  tile.h * _gridStep - _tileGap,
);

bool _isCompactValue(DashboardPanel tile) =>
    tile.type == 'stat' && tile.sources.length == 1;

DashboardTileGeometry nextDashboardTile(
  List<DashboardPanel> tiles, {
  double? viewportAspectRatio,
}) {
  const width = 8;
  const height = 5;
  final aspectRatio = viewportAspectRatio ?? 16 / 9;
  final spots = [for (final tile in tiles) dashboardTileRect(tile.geometry)];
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
        final rect = dashboardTileRect(candidate);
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
  final _cards = <String, _TileCard>{};
  int _contentRevision = 0;
  Offset _pan = Offset.zero;
  double _zoom = 1;
  double? _layoutZoom;
  Timer? _zoomSettle;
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
      .map((tile) => dashboardTileRect(tile.geometry))
      .reduce((a, b) => a.expandToInclude(b));

  @override
  void didUpdateWidget(DashboardCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tileBuilder != oldWidget.tileBuilder) _contentRevision++;
    if (widget.language != oldWidget.language ||
        widget.editing != oldWidget.editing) {
      _cards.clear();
    }
    if (!identical(widget.tiles, oldWidget.tiles)) {
      final ids = widget.tiles.map((tile) => tile.uuid).toSet();
      _cards.removeWhere((id, _) => !ids.contains(id));
    }
    if (!widget.editing || !widget.tiles.any((e) => e.uuid == _gesture?.uuid)) {
      _gesture = null;
      _dragged = null;
    }
  }

  @override
  void dispose() {
    _zoomSettle?.cancel();
    super.dispose();
  }

  void fitTiles() => setState(() {
    _finishZoom();
    _fit = true;
  });

  void zoomIn() => _zoomAt(_middle, _zoom * 1.25);

  void zoomOut() => _zoomAt(_middle, _zoom / 1.25);

  void centerTiles() {
    if (widget.tiles.isEmpty) return;
    setState(() {
      _fit = false;
      _pan = -_tileExtent.center * _zoom;
    });
  }

  bool focusTile(String uuid) {
    final tile = widget.tiles.where((tile) => tile.uuid == uuid).firstOrNull;
    if (tile == null || _viewport.isEmpty || _chartHeight == 0) return false;
    final rect = dashboardTileRect(tile.geometry);
    final scale =
        math.min(_viewport.width / rect.width, _chartHeight / rect.height) *
        .86;
    setState(() {
      _finishZoom();
      _fit = false;
      _zoom = scale.clamp(_zoomFloor, _zoomCeiling);
      _pan = -rect.center * _zoom;
    });
    return true;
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

  void _zoomAt(Offset focal, double zoom, {bool deferLayout = false}) {
    final anchor = (focal - _origin) / _zoom;
    setState(() {
      _fit = false;
      _updateZoom(zoom, deferLayout: deferLayout);
      _pan = focal - _middle - anchor * _zoom;
    });
  }

  void _updateZoom(double value, {required bool deferLayout}) {
    final zoom = value.clamp(_zoomFloor, _zoomCeiling);
    if (!deferLayout) _finishZoom();
    if (zoom == _zoom) return;
    if (deferLayout) {
      // During a gesture FittedBox scales the last chart layout. Refresh its
      // constraints occasionally on large changes and once the gesture stops.
      final layout = _layoutZoom ?? _zoom;
      _layoutZoom = zoom < layout / 2 || zoom > layout * 2 ? zoom : layout;
      _zoomSettle?.cancel();
      _zoomSettle = Timer(_zoomSettleDelay, () => setState(_finishZoom));
    }
    _zoom = zoom;
  }

  void _finishZoom() {
    _zoomSettle?.cancel();
    _zoomSettle = null;
    _layoutZoom = null;
  }

  void _startScale(ScaleStartDetails details) {
    _scaleStartZoom = _zoom;
    _scaleStartPoint = (details.localFocalPoint - _origin) / _zoom;
  }

  void _updateScale(ScaleUpdateDetails details) {
    setState(() {
      _fit = false;
      _updateZoom(_scaleStartZoom * details.scale, deferLayout: true);
      _pan = details.localFocalPoint - _middle - _scaleStartPoint * _zoom;
    });
  }

  void _scroll(PointerSignalEvent event) {
    if (_modifiedScroll(event)) return;
    if (event is! PointerScrollEvent) return;
    _handleSignal(event, () => _panBy(event.scrollDelta));
  }

  bool _modifiedScroll(PointerSignalEvent event) {
    // Flutter web can deliver Ctrl+wheel and trackpad pinch as scale signals.
    if (event is PointerScaleEvent) {
      _zoomFromSignal(event, event.scale);
      return true;
    }
    if (event is! PointerScrollEvent) return false;
    final keys = HardwareKeyboard.instance;
    final delta = event.scrollDelta;
    if (keys.isControlPressed || keys.isAltPressed) {
      final steps = delta.dy == 0 ? delta.dx : delta.dy;
      _zoomFromSignal(event, math.exp(-steps / 460));
      return true;
    }
    if (keys.isShiftPressed ||
        (event.kind == PointerDeviceKind.mouse &&
            delta.dy == 0 &&
            delta.dx != 0)) {
      final horizontal = delta.dx == 0 ? delta.dy : delta.dx;
      _handleSignal(event, () => _panBy(Offset(horizontal, 0)));
      return true;
    }
    return false;
  }

  void _zoomFromSignal(PointerSignalEvent event, double multiplier) {
    _handleSignal(event, () {
      final canvas = context.findRenderObject()! as RenderBox;
      _zoomAt(
        canvas.globalToLocal(event.position),
        _zoom * multiplier,
        deferLayout: true,
      );
    });
  }

  void _keepContentSignal(PointerSignalEvent event) {
    // A Scrollable claims the event only if it can move in its direction.
    if (event is PointerScrollEvent || event is PointerScaleEvent) {
      _handleSignal(event);
    }
  }

  void _handleSignal(PointerSignalEvent event, [VoidCallback? action]) {
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      action?.call();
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
    _TileResize? resize,
  }) {
    final geometry = tile.geometry;
    setState(() {
      _fit = false;
      _dragged = geometry;
      _gesture = _TileGesture(
        uuid: tile.uuid,
        geometry: geometry,
        start: details.globalPosition,
        scale: _zoom,
        resize: resize,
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
    final resize = gesture.resize;
    final DashboardTileGeometry candidate;
    if (resize == null) {
      const limit = DashboardPanel.gridCoordinateLimit;
      candidate = (
        x: (source.x + dx).clamp(-limit, limit),
        y: (source.y + dy).clamp(-limit, limit),
        w: source.w,
        h: source.h,
      );
    } else {
      final (x, width) = _resizeAxis(
        source.x,
        source.w,
        dx,
        resize.horizontal,
        gesture.minimumWidth,
      );
      final (y, height) = _resizeAxis(
        source.y,
        source.h,
        dy,
        resize.vertical,
        gesture.minimumHeight,
      );
      candidate = (x: x, y: y, w: width, h: height);
    }
    if (candidate == _dragged) return;
    setState(() => _dragged = candidate);
  }

  (int, int) _resizeAxis(
    int start,
    int extent,
    int delta,
    int edge,
    int minimum,
  ) {
    if (edge == 0) return (start, extent);
    final smallest = math.min(minimum, extent);
    const sizeLimit = DashboardPanel.gridSizeLimit;
    if (edge > 0) return (start, (extent + delta).clamp(smallest, sizeLimit));
    final anchor = start + extent;
    const coordinateLimit = DashboardPanel.gridCoordinateLimit;
    final next = (start + delta)
        .clamp(
          math.max(-coordinateLimit, anchor - sizeLimit),
          math.min(coordinateLimit, anchor - smallest),
        )
        .toInt();
    return (next, anchor - next);
  }

  void _finishMove() {
    final gesture = _gesture;
    final dragged = _dragged;
    _cancelMove();
    if (gesture != null && dragged != null && dragged != gesture.geometry) {
      widget.onPlacement(gesture.uuid, dragged);
    }
  }

  void _cancelMove() {
    if (_gesture == null) return;
    setState(() {
      _gesture = null;
      _dragged = null;
    });
  }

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
        return WheelZoomRegion(
          child: Listener(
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
                for (final tile in tiles) ?_placeTile(tile),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget? _placeTile(DashboardPanel tile) {
    final moving = tile.uuid == _gesture?.uuid;
    final pose = (moving ? _dragged : null) ?? tile.geometry;
    final rect = dashboardTileRect(pose);
    final position = _origin + rect.topLeft * _zoom;
    final paint = Rect.fromLTWH(
      position.dx,
      position.dy,
      rect.width * _zoom,
      rect.height * _zoom,
    );
    if (!moving && !paint.overlaps(Offset.zero & _viewport)) {
      _cards.remove(tile.uuid);
      return null;
    }
    final layoutZoom = _layoutZoom ?? _zoom;
    final width = rect.width * layoutZoom;
    final height = rect.height * layoutZoom;
    // Let added space go mainly to the plot as the user zooms. A small lift
    // in the text scale still helps when inspecting a single chart.
    final readingScale = math.min(
      math.max(1.0, math.sqrt(math.sqrt(layoutZoom / _readingZoom))),
      math.min(width / _minimumPanelWidth, height / _minimumPanelHeight),
    );
    final layoutSize = Size(width / readingScale, height / readingScale);
    // Preserve the zoomed bounds while limiting layout and painting inside a
    // chart to a viewport-sized surface, even when only one edge is visible.
    final layoutScale = math.min(
      1.0,
      math.min(
        math.max(_minimumPanelWidth, _viewport.width) / layoutSize.width,
        math.max(_minimumPanelHeight, _viewport.height) / layoutSize.height,
      ),
    );
    final card = _card(tile, moving);
    return Positioned.fromRect(
      key: ValueKey(tile.uuid),
      rect: paint,
      child: card.atSize(layoutSize * layoutScale),
    );
  }

  _TileCard _card(DashboardPanel tile, bool moving) {
    final previous = _cards[tile.uuid];
    final sameTile = previous != null && identical(previous.tile, tile);
    final content = sameTile && previous.contentRevision == _contentRevision
        ? previous.content
        : widget.tileBuilder(tile);
    if (sameTile &&
        previous.moving == moving &&
        identical(previous.content, content)) {
      previous.contentRevision = _contentRevision;
      return previous;
    }
    return _cards[tile.uuid] = _TileCard(
      tile: tile,
      moving: moving,
      content: content,
      contentRevision: _contentRevision,
      body: _buildCard(tile, moving, content),
    );
  }

  Widget _buildCard(
    DashboardPanel tile,
    bool moving,
    DashboardTileContent content,
  ) {
    final language = widget.language;
    final compactValue = _isCompactValue(tile);
    final editing = widget.editing;
    final scrollsWithinPanel =
        !editing &&
        (tile.type == 'logs' || tile.type == 'text' || tile.type == 'table');
    final panel = WorkspaceSurface(
      color: moving ? addColor : workspaceBorder,
      isolateGrainPaint: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 4, 8, 0),
            child: Row(
              children: [
                const SizedBox(height: 20),
                Expanded(
                  child: Tooltip(
                    message: tile.title,
                    child: Text(
                      tile.title,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 14, height: 1),
                    ),
                  ),
                ),
                ?content.notice,
                if (editing)
                  IconButton(
                    iconSize: 17,
                    visualDensity: VisualDensity.compact,
                    tooltip: localized(
                      language,
                      'Настройки плитки',
                      'Tile settings',
                    ),
                    icon: const Icon(Icons.tune),
                    onPressed: () => widget.onEdit(tile),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: compactValue
                  ? const EdgeInsets.fromLTRB(6, 0, 6, 4)
                  : const EdgeInsets.fromLTRB(6, 1, 6, 5),
              child: editing
                  ? IgnorePointer(child: content.body)
                  : scrollsWithinPanel
                  ? Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerSignal: _keepContentSignal,
                      child: content.body,
                    )
                  : content.body,
            ),
          ),
        ],
      ),
    );
    return RepaintBoundary(
      child: scrollsWithinPanel
          ? panel
          : Stack(
              fit: StackFit.expand,
              children: [
                editing ? _tileDrag(tile, child: panel) : panel,
                if (editing)
                  for (final resize in _TileResize.values)
                    Positioned(
                      left: resize.horizontal == 1 ? null : resize.insetX,
                      right: resize.horizontal == -1 ? null : resize.insetX,
                      top: resize.vertical == 1 ? null : resize.insetY,
                      bottom: resize.vertical == -1 ? null : resize.insetY,
                      width: resize.horizontal == 0 ? null : _resizeMargin,
                      height: resize.vertical == 0 ? null : _resizeMargin,
                      child: _tileDrag(tile, resize: resize),
                    ),
                // Offer shortcuts to the board before the chart sees the wheel.
                Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerSignal: _modifiedScroll,
                ),
              ],
            ),
    );
  }

  Widget _tileDrag(DashboardPanel tile, {_TileResize? resize, Widget? child}) =>
      MouseRegion(
        cursor: resize?.cursor ?? SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (details) => _startMove(tile, details, resize: resize),
          onPanUpdate: _updateMove,
          onPanEnd: (_) => _finishMove(),
          onPanCancel: _cancelMove,
          child: child,
        ),
      );
}

enum _TileResize {
  left(-1, 0, SystemMouseCursors.resizeLeft),
  right(1, 0, SystemMouseCursors.resizeRight),
  top(0, -1, SystemMouseCursors.resizeUp),
  bottom(0, 1, SystemMouseCursors.resizeDown),
  topLeft(-1, -1, SystemMouseCursors.resizeUpLeft),
  topRight(1, -1, SystemMouseCursors.resizeUpRight),
  bottomLeft(-1, 1, SystemMouseCursors.resizeDownLeft),
  bottomRight(1, 1, SystemMouseCursors.resizeDownRight);

  const _TileResize(this.horizontal, this.vertical, this.cursor);

  final int horizontal;
  final int vertical;
  final MouseCursor cursor;

  double get insetX => horizontal == 0 ? _resizeMargin : 0;
  double get insetY => vertical == 0 ? _resizeMargin : 0;
}

class _TileCard {
  _TileCard({
    required this.tile,
    required this.moving,
    required this.content,
    required this.contentRevision,
    required this.body,
  });

  final DashboardPanel tile;
  final bool moving;
  final DashboardTileContent content;
  final Widget body;
  int contentRevision;
  Size? _size;
  Widget? _fitted;

  Widget atSize(Size size) {
    if (size == _size) return _fitted!;
    _size = size;
    return _fitted = FittedBox(
      fit: BoxFit.contain,
      child: SizedBox.fromSize(size: size, child: body),
    );
  }
}

class _TileGesture {
  const _TileGesture({
    required this.uuid,
    required this.geometry,
    required this.start,
    required this.scale,
    required this.resize,
    required this.minimumWidth,
    required this.minimumHeight,
  });

  final String uuid;
  final DashboardTileGeometry geometry;
  final Offset start;
  final double scale;
  final _TileResize? resize;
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
