import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_canvas.dart';
import 'panel_visualization.dart';

class DashboardThumbnail extends StatelessWidget {
  const DashboardThumbnail({required this.tiles, super.key});

  static const aspectRatio = 16 / 10;

  final List<DashboardPreviewTile> tiles;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _ThumbnailPainter(tiles)),
  );
}

List<Rect> dashboardThumbnailRects(
  List<DashboardPreviewTile> tiles,
  Size viewport,
) {
  if (tiles.isEmpty || viewport.isEmpty) return const [];
  final rects = [
    for (final tile in tiles)
      dashboardTileRect((x: tile.x, y: tile.y, w: tile.w, h: tile.h)),
  ];
  final extent = rects.reduce((a, b) => a.expandToInclude(b));
  final inset = math.min(10.0, viewport.shortestSide * .08);
  final factor = math.min(
    (viewport.width - 2 * inset) / extent.width,
    (viewport.height - 2 * inset) / extent.height,
  );
  final origin = viewport.center(Offset.zero) - extent.center * factor;
  return [
    for (final rect in rects)
      Rect.fromPoints(
        origin + rect.topLeft * factor,
        origin + rect.bottomRight * factor,
      ),
  ];
}

class _ThumbnailPainter extends CustomPainter {
  const _ThumbnailPainter(this.tiles);

  static const _sample = [.26, .37, .31, .56, .47, .68, .59, .78, .68];

  final List<DashboardPreviewTile> tiles;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = hexFill);
    if (tiles.isEmpty) {
      final dot = Paint()..color = workspaceBorder.withValues(alpha: .64);
      for (var y = 1; y < 5; y++) {
        for (var x = 1; x < 8; x++) {
          canvas.drawCircle(
            Offset(size.width * x / 8, size.height * y / 5),
            .7,
            dot,
          );
        }
      }
      return;
    }
    final rects = dashboardThumbnailRects(tiles, size);
    for (final (index, rect) in rects.indexed) {
      if (rect.shortestSide < 1) continue;
      final tile = tiles[index];
      final color = tile.colors;
      final accent = _hexColor(color?.start) ?? panelSeriesColor(index);
      final end = _hexColor(color?.end);
      final shape = BeveledRectangleBorder(
        borderRadius: BorderRadius.circular(
          math.min(3.0, rect.shortestSide / 4),
        ),
      ).getOuterPath(rect);
      canvas.drawPath(
        shape,
        Paint()..color = Color.lerp(sceneBackground, accent, .12)!,
      );
      canvas.drawPath(
        shape,
        Paint()
          ..color = workspaceBorder.withValues(alpha: .88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .65,
      );
      if (rect.shortestSide < 8) continue;

      final inset = math.min(5.0, rect.shortestSide * .14);
      final inner = rect.deflate(inset);
      final header = math.min(2.0, inner.height * .12);
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawRect(
        Rect.fromLTWH(inner.left, inner.top, inner.width * .37, header),
        Paint()..color = workspaceSecondary.withValues(alpha: .54),
      );
      final body = Rect.fromLTRB(
        inner.left,
        inner.top + header + math.min(4.0, inner.height * .09),
        inner.right,
        inner.bottom,
      );
      _paintPanel(canvas, body, tile.type, accent.withValues(alpha: .92), end);
      canvas.restore();
    }
  }

  void _paintPanel(
    Canvas canvas,
    Rect rect,
    String type,
    Color color,
    Color? end,
  ) {
    if (rect.isEmpty) return;
    final paint = Paint()..color = color;
    Rect box(double x, double y, double w, double h) => Rect.fromLTWH(
      rect.left + rect.width * x,
      rect.top + rect.height * y,
      rect.width * w,
      rect.height * h,
    );

    switch (type) {
      case 'stat':
        canvas.drawRect(box(0, .18, .48, .34), paint);
        canvas.drawRect(
          box(0, .73, .26, .12),
          paint..color = color.withValues(alpha: color.a * .38),
        );
      case 'bargauge':
        final track = box(0, .39, 1, .32);
        canvas.drawRect(
          track,
          paint..color = color.withValues(alpha: color.a * .2),
        );
        final value = box(0, .39, .66, .32);
        canvas.drawRect(
          value,
          paint
            ..color = color
            ..shader = _gradient(value, color, end),
        );
      case 'gauge' || 'piechart':
        final dial = Rect.fromCircle(
          center: rect.center,
          radius: rect.shortestSide * .4,
        );
        final start = type == 'gauge' ? .78 * math.pi : -math.pi / 2;
        final extent = type == 'gauge' ? 1.44 * math.pi : 2 * math.pi;
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.min(3.0, rect.shortestSide * .16)
          ..color = color.withValues(alpha: color.a * .22);
        canvas.drawArc(dial, start, extent, false, paint);
        canvas.drawArc(
          dial,
          start,
          extent * .67,
          false,
          paint..color = end ?? color,
        );
      case 'controls':
        final first = box(0, .23, .42, .55);
        final second = box(.49, .23, .42, .55);
        final radius = Radius.circular(math.min(1.6, first.height * .25));
        canvas.drawRRect(
          RRect.fromRectAndRadius(first, radius),
          paint..color = color.withValues(alpha: color.a * .68),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(second, radius),
          paint..color = color.withValues(alpha: color.a * .3),
        );
      case 'barchart' || 'histogram' || 'candlestick':
        paint.shader = _gradient(rect, color, end);
        for (final (i, value) in _sample.indexed) {
          final band = 1 / _sample.length;
          final y = type == 'candlestick' ? .18 + .44 * (1 - value) : 1 - value;
          canvas.drawRect(
            box(i * band, y, band * .66, type == 'candlestick' ? .28 : value),
            paint,
          );
        }
      case 'timeseries' || 'trend' || 'xychart':
        _paintPlot(canvas, rect, type, color, end);
      case 'heatmap' ||
          'hourly-heatmap' ||
          'state-timeline' ||
          'status-history':
        for (var row = 0; row < 3; row++) {
          for (var column = 0; column < 7; column++) {
            final level = _sample[(column + row * 3) % _sample.length];
            paint.color = (Color.lerp(color, end ?? color, level) ?? color)
                .withValues(alpha: color.a * level);
            canvas.drawRect(box(column / 7, row / 3, .128, .27), paint);
          }
        }
      case 'image':
        final ridge = Path()
          ..moveTo(rect.left, rect.bottom)
          ..lineTo(rect.left + rect.width * .31, rect.top + rect.height * .24)
          ..lineTo(rect.left + rect.width * .57, rect.top + rect.height * .66)
          ..lineTo(rect.left + rect.width * .76, rect.top + rect.height * .34)
          ..lineTo(rect.right, rect.bottom)
          ..close();
        canvas.drawPath(
          ridge,
          paint..color = color.withValues(alpha: color.a * .46),
        );
        canvas.drawCircle(
          box(.73, 0, .19, .23).center,
          rect.shortestSide * .09,
          paint..color = color,
        );
      default:
        for (var row = 0; row < 3; row++) {
          final y = .11 + row * .31;
          if (type == 'logs' || type == 'table') {
            canvas.drawRect(box(0, y, .14, .12), paint..color = color);
          }
          final start = type == 'logs' || type == 'table' ? .22 : 0.0;
          canvas.drawRect(
            box(start, y, .7 - row * .12, .12),
            paint..color = color.withValues(alpha: color.a * .46),
          );
        }
    }
  }

  void _paintPlot(
    Canvas canvas,
    Rect rect,
    String type,
    Color color,
    Color? end,
  ) {
    final paint = Paint()..color = color;
    final grid = Paint()
      ..color = workspaceSecondary.withValues(alpha: color.a * .17)
      ..strokeWidth = .65;
    for (final step in [.25, .6, .95]) {
      final y = rect.top + step * rect.height;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
    }
    final points = [
      for (final (index, value) in _sample.indexed)
        Offset(
          rect.left + index * rect.width / (_sample.length - 1),
          rect.bottom - value * rect.height,
        ),
    ];
    if (type == 'xychart') {
      for (final point in points) {
        canvas.drawCircle(point, math.min(1.5, rect.shortestSide * .08), paint);
      }
      return;
    }
    final line = Path()..addPolygon(points, false);
    final fill = Path.from(line)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (end ?? color).withValues(alpha: color.a * .34),
            color.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    canvas.drawPath(
      line,
      paint
        ..shader = _gradient(rect, color, end)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.min(1.5, math.max(.65, rect.shortestSide * .10))
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static Color? _hexColor(String? hex) =>
      hex != null && dashboardColorValid(hex)
      ? Color(0xFF000000 | int.parse(hex.substring(1), radix: 16))
      : null;

  static Shader? _gradient(Rect bounds, Color start, Color? end) => end == null
      ? null
      : LinearGradient(colors: [start, end]).createShader(bounds);

  @override
  bool shouldRepaint(_ThumbnailPainter oldDelegate) =>
      oldDelegate.tiles != tiles;
}
