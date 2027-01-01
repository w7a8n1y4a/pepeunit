import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderMetaData, RendererBinding;

/// Marks content with its own Ctrl+wheel zoom, including its interactive tiles.
class WheelZoomRegion extends MetaData {
  const WheelZoomRegion({required super.child, super.key})
    : super(metaData: WheelZoomRegion);

  static bool hitTest(Offset position, int viewId) {
    final result = HitTestResult();
    RendererBinding.instance.hitTestInView(result, position, viewId);
    return result.path.any((entry) {
      final target = entry.target;
      return target is RenderMetaData && target.metaData == WheelZoomRegion;
    });
  }
}

/// One way to scroll on every platform. The stock behavior follows the
/// system: iOS and macOS bounce past the edge, Android stretches it, the
/// desktop shows a scrollbar and the phone does not. Here every platform
/// stops at the edge, draws no overscroll effect, and shows the same
/// scrollbar on a vertical list.
class UniformScrollBehavior extends MaterialScrollBehavior {
  const UniformScrollBehavior({this.externalScrollbar});

  final ScrollController? externalScrollbar;

  @override
  bool shouldNotify(UniformScrollBehavior oldDelegate) =>
      oldDelegate.externalScrollbar != externalScrollbar;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  GestureVelocityTrackerBuilder velocityTrackerBuilder(BuildContext context) =>
      (event) => VelocityTracker.withKind(event.kind);

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (axisDirectionToAxis(details.direction) == Axis.horizontal ||
        (externalScrollbar != null &&
            details.controller == externalScrollbar)) {
      return child;
    }
    return Scrollbar(controller: details.controller, child: child);
  }
}
