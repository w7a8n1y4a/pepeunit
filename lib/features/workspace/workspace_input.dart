import 'package:flutter/material.dart';

import 'workspace_page.dart';

InputDecoration workspaceInputDecoration(BuildContext context, {String? hint}) {
  final normal = BeveledRectangleBorder(
    borderRadius: BorderRadius.circular(5),
    side: const BorderSide(color: workspaceBorder),
  );
  final shape = _WorkspaceInputBorder(normal);
  return InputDecoration(
    isCollapsed: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    hintText: hint,
    border: shape,
    enabledBorder: shape,
    disabledBorder: shape,
    focusedBorder: shape.copyWith(
      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _WorkspaceInputBorder extends InputBorder {
  _WorkspaceInputBorder(this.shape) : super(borderSide: shape.side);

  final BeveledRectangleBorder shape;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => shape.dimensions;

  @override
  InputBorder copyWith({BorderSide? borderSide}) =>
      _WorkspaceInputBorder(shape.copyWith(side: borderSide));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getOuterPath(rect, textDirection: textDirection);

  @override
  InputBorder scale(double t) => _WorkspaceInputBorder(
    shape.copyWith(
      side: shape.side.scale(t),
      borderRadius: shape.borderRadius * t,
    ),
  );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) => shape.paint(canvas, rect, textDirection: textDirection);
}
