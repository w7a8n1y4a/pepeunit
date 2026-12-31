import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../account/icon_file.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import 'catalog_page.dart';
import 'workspace_dialog.dart';
import 'workspace_page.dart';

Future<Rect?> showAvatarCrop(
  BuildContext context,
  ui.Image image,
  String language,
) async {
  final route = DialogRoute<Rect>(
    context: context,
    builder: (_) => _AvatarCrop(image, language),
  );
  final result = await Navigator.of(context, rootNavigator: true).push(route);
  // The caller owns the image. Keep it alive through the closing animation.
  await route.completed;
  return result;
}

class _AvatarCrop extends StatefulWidget {
  const _AvatarCrop(this.image, this.language);

  final ui.Image image;
  final String language;

  @override
  State<_AvatarCrop> createState() => _AvatarCropState();
}

class _AvatarCropState extends State<_AvatarCrop> {
  String _t(String ru, String en) => localized(widget.language, ru, en);

  late final _size = Size(
    widget.image.width.toDouble(),
    widget.image.height.toDouble(),
  );
  late final _initial = Rect.fromCenter(
    center: _size.center(Offset.zero),
    width: _size.shortestSide,
    height: _size.shortestSide,
  );
  // Source coordinates stay independent of the preview and window size.
  late Rect _crop = _initial;
  double? _gestureSide;
  double get _zoom => _initial.width / _crop.width;
  double get _maxZoom => _initial.width / iconSide;

  Rect _bounded(Offset center, double side) => Rect.fromLTWH(
    (center.dx - side / 2).clamp(0.0, _size.width - side),
    (center.dy - side / 2).clamp(0.0, _size.height - side),
    side,
    side,
  );

  // Preview and export the same pixel-aligned square. Keep fractional movement
  // in _crop so slow drags also work at maximum zoom.
  Rect get _pixels {
    final side = _crop.width.roundToDouble();
    final start = _crop.topLeft;
    return Rect.fromLTWH(
      start.dx.roundToDouble().clamp(0.0, _size.width - side),
      start.dy.roundToDouble().clamp(0.0, _size.height - side),
      side,
      side,
    );
  }

  void _move(
    double zoom, {
    Offset focal = Offset.zero,
    Offset delta = Offset.zero,
  }) {
    final side = _initial.width / zoom.clamp(1.0, _maxZoom);
    final center =
        _crop.center + focal * (_crop.width - side) - delta * _crop.width;
    setState(() => _crop = _bounded(center, side));
  }

  void _reset() => setState(() => _crop = _initial);

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    final move = switch (key) {
      LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
      LogicalKeyboardKey.arrowRight => Offset(step, 0),
      LogicalKeyboardKey.arrowUp => Offset(0, -step),
      LogicalKeyboardKey.arrowDown => Offset(0, step),
      _ => null,
    };
    if (move != null) {
      setState(() => _crop = _bounded(_crop.center + move, _crop.width));
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd) {
      _move(_zoom * 1.2);
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _move(_zoom / 1.2);
    } else if (key == LogicalKeyboardKey.home) {
      _reset();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _preview(BoxConstraints bounds, double available) {
    final height = math.min(bounds.maxWidth, math.max(136.0, available));
    final size = Size(bounds.maxWidth, height);
    final side = math.max(1.0, size.shortestSide - 32);
    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    Offset focal(Offset point) => (point - frame.center) / side;
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: MouseRegion(
        cursor: _gestureSide == null
            ? SystemMouseCursors.grab
            : SystemMouseCursors.grabbing,
        child: Listener(
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent || _maxZoom == 1) return;
            GestureBinding.instance.pointerSignalResolver.register(event, (_) {
              _move(
                _zoom * math.exp(-event.scrollDelta.dy / 500),
                focal: focal(event.localPosition),
              );
            });
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => setState(() => _gestureSide = _crop.width),
            onScaleUpdate: (details) => _move(
              _initial.width / _gestureSide! * details.scale,
              focal: focal(details.localFocalPoint),
              delta: details.focalPointDelta / side,
            ),
            onScaleEnd: (_) => setState(() => _gestureSide = null),
            child: CustomPaint(
              painter: _CropPainter(
                widget.image,
                _pixels,
                frame,
                _gestureSide != null,
              ),
              child: SizedBox(
                height: height,
                child: Center(
                  child: SizedBox.square(
                    key: const ValueKey('avatar-crop-frame'),
                    dimension: side,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    void cancel() => navigator.pop();
    final percent = '${(_zoom * 100).round()}%';
    final screen = MediaQuery.sizeOf(context);
    final horizontal = screen.height < 500 && screen.width >= 520;
    final preview = LayoutBuilder(
      builder: (_, bounds) =>
          _preview(bounds, screen.height - (horizontal ? 170 : 258)),
    );
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (_maxZoom > 1)
          Row(
            children: [
              IconButton(
                tooltip: _t('Уменьшить', 'Zoom out'),
                onPressed: _zoom > 1 ? () => _move(_zoom / 1.2) : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Semantics(
                  label: _t('Масштаб', 'Zoom'),
                  child: Slider(
                    key: const ValueKey('avatar-crop-zoom'),
                    value: math.log(_zoom).clamp(0.0, math.log(_maxZoom)),
                    max: math.log(_maxZoom),
                    semanticFormatterCallback: (_) => percent,
                    onChanged: (value) => _move(math.exp(value)),
                  ),
                ),
              ),
              IconButton(
                tooltip: _t('Увеличить', 'Zoom in'),
                onPressed: _zoom < _maxZoom ? () => _move(_zoom * 1.2) : null,
                icon: const Icon(Icons.add),
              ),
              Text(percent, style: const TextStyle(color: workspaceSecondary)),
            ],
          ),
        Text(
          _t(
            'Перетащите изображение внутри рамки.',
            'Drag the image inside the frame.',
          ),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: workspaceSecondary),
        ),
      ],
    );
    return EscapeTarget(
      kind: EscapeKind.close,
      onEscape: cancel,
      child: WorkspaceDialog(
        title: '${_t('Аватар', 'Avatar')} · $iconSide × $iconSide',
        width: horizontal ? 610 : 460,
        opacity: modalFillOpacity,
        content: horizontal
            ? Row(
                spacing: 16,
                children: [
                  Expanded(child: preview),
                  Expanded(child: controls),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [preview, controls],
              ),
        actions: [
          CatalogButton(
            key: const ValueKey('avatar-crop-reset'),
            label: _t('Сбросить', 'Reset'),
            iconOnly: true,
            icon: Icons.restart_alt,
            onPressed: _crop == _initial ? null : _reset,
          ),
          CatalogButton(
            key: const ValueKey('avatar-crop-cancel'),
            label: _t('Отмена', 'Cancel'),
            onPressed: cancel,
          ),
          CatalogButton(
            key: const ValueKey('avatar-crop-apply'),
            label: _t('Применить', 'Apply'),
            primary: true,
            onPressed: () => navigator.pop(_pixels),
          ),
        ],
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.crop, this.frame, this.grid);

  final ui.Image image;
  final Rect crop;
  final Rect frame;
  final bool grid;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final scale = frame.width / crop.width;
    final destination = Rect.fromLTWH(
      frame.left - crop.left * scale,
      frame.top - crop.top * scale,
      image.width * scale,
      image.height * scale,
    );
    canvas.save();
    canvas.clipRect(area);
    canvas.drawColor(hexFill, BlendMode.srcOver);
    final paint = Paint()..color = const Color(0xff42464e);
    canvas.drawRect(frame, paint);
    paint.color = const Color(0xff545962);
    const tile = 12.0;
    for (var y = frame.top; y < frame.bottom; y += tile) {
      final alternate = ((y - frame.top) / tile).round().isOdd;
      for (
        var x = frame.left + (alternate ? tile : 0);
        x < frame.right;
        x += 2 * tile
      ) {
        canvas.drawRect(
          Rect.fromLTWH(x, y, tile, tile).intersect(frame),
          paint,
        );
      }
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      destination,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(area)
        ..addRect(frame),
      paint..color = const Color(0xaa000000),
    );
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (grid) {
      paint.color = Colors.white54;
      for (final fraction in [1 / 3, 2 / 3]) {
        final shift = frame.width * fraction;
        canvas.drawLine(
          frame.topLeft + Offset(shift, 0),
          frame.bottomLeft + Offset(shift, 0),
          paint,
        );
        canvas.drawLine(
          frame.topLeft + Offset(0, shift),
          frame.topRight + Offset(0, shift),
          paint,
        );
      }
    }
    canvas.drawRect(frame, paint..color = Colors.white);
    paint.strokeWidth = 3;
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ]) {
      final direction = frame.center - corner;
      canvas.drawLine(
        corner,
        corner + Offset(direction.dx.sign * 16, 0),
        paint,
      );
      canvas.drawLine(
        corner,
        corner + Offset(0, direction.dy.sign * 16),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      image != old.image ||
      crop != old.crop ||
      frame != old.frame ||
      grid != old.grid;
}
