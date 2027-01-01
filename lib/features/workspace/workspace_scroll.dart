part of 'workspace_page.dart';

class WorkspaceScrollTargets extends InheritedWidget {
  const WorkspaceScrollTargets(this._routes, {required super.child, super.key});

  final Map<ScrollController, ModalRoute<dynamic>?> _routes;

  static WorkspaceScrollTargets? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceScrollTargets>();

  void register(ScrollController controller, ModalRoute<dynamic>? route) =>
      _routes[controller] = route;

  void unregister(ScrollController controller) => _routes.remove(controller);

  @override
  bool updateShouldNotify(WorkspaceScrollTargets oldWidget) =>
      !identical(_routes, oldWidget._routes);
}

void forwardWorkspaceWheel(
  ScrollController controller,
  PointerSignalEvent signal,
) {
  if (signal is! PointerScrollEvent || controller.positions.length != 1) return;
  // Shift+wheel targets horizontal lists. Never forward it to the vertical
  // page when the list has reached an edge or the pointer is over a sidebar.
  if (signal.kind == PointerDeviceKind.mouse &&
      HardwareKeyboard.instance.isShiftPressed) {
    return;
  }
  final position = controller.position;
  if (!position.hasContentDimensions) return;
  final delta = axisDirectionIsReversed(position.axisDirection)
      ? -signal.scrollDelta.dy
      : signal.scrollDelta.dy;
  final destination = (position.pixels + delta).clamp(
    position.minScrollExtent,
    position.maxScrollExtent,
  );
  if (delta == 0 || destination == position.pixels) return;
  GestureBinding.instance.pointerSignalResolver.register(signal, (_) {
    if (!controller.positions.contains(position)) return;
    position.pointerScroll(delta);
    signal.respond(allowPlatformDefault: false);
  });
}

class WorkspaceWheelRegion extends StatelessWidget {
  const WorkspaceWheelRegion({
    required this.onWheel,
    required this.child,
    super.key,
  });

  final ValueChanged<PointerSignalEvent> onWheel;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      // Handle the wheel before a scrollable under this region can claim it.
      Positioned.fill(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: onWheel,
        ),
      ),
    ],
  );
}

/// One track at the edge of the workspace, even when the main content is
/// centered or has a fixed header. Nested lists keep their own scrollbars.
class _WorkspaceScrollbar extends StatefulWidget {
  const _WorkspaceScrollbar({
    required this.controller,
    required this.enabled,
    required this.scrollbarKey,
    required this.child,
  });

  final ScrollController? controller;
  final bool enabled;
  final Key? scrollbarKey;
  final Widget child;

  @override
  State<_WorkspaceScrollbar> createState() => _WorkspaceScrollbarState();
}

class _WorkspaceScrollbarState extends State<_WorkspaceScrollbar> {
  ScrollController? _owned;
  WorkspaceScrollTargets? _targets;
  ScrollController get controller =>
      widget.controller ?? (_owned ??= ScrollController());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targets = WorkspaceScrollTargets.maybeOf(context);
    if (!identical(_targets, targets)) {
      _targets?.unregister(controller);
      _targets = targets;
    }
    targets?.register(controller, ModalRoute.of(context));
  }

  @override
  void didUpdateWidget(_WorkspaceScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _targets?.unregister(oldWidget.controller ?? _owned!);
      _targets?.register(controller, ModalRoute.of(context));
    }
  }

  @override
  void dispose() {
    _targets?.unregister(controller);
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) {
      final compact = viewport.maxWidth < 680;
      BuildContext? scrollbarContext;

      bool update(ScrollMetrics metrics, BuildContext? source) {
        final origin = scrollbarContext;
        if (origin != null &&
            source != null &&
            controller.positions.length == 1 &&
            identical(
              Scrollable.maybeOf(source)?.position,
              controller.position,
            )) {
          // The track spans the page, while the scroll position belongs to the
          // content below the fixed headers. Keep the real scroll range.
          ScrollMetricsNotification(
            metrics: metrics.copyWith(viewportDimension: viewport.maxHeight),
            context: origin,
          ).dispatch(origin);
        }
        return false;
      }

      return RawScrollbar(
        key:
            widget.scrollbarKey ??
            const ValueKey('workspace-content-scrollbar'),
        controller: controller,
        notificationPredicate: (notification) =>
            identical(notification.context, scrollbarContext),
        scrollbarOrientation: ScrollbarOrientation.right,
        padding: EdgeInsets.zero,
        thumbVisibility: widget.enabled,
        trackVisibility: widget.enabled && !compact,
        thumbColor: workspaceSecondary.withValues(alpha: .7),
        trackColor: workspaceBorder.withValues(alpha: .45),
        interactive: widget.enabled,
        thickness: compact ? 5 : 10,
        radius: const Radius.circular(5),
        child: Builder(
          builder: (context) {
            scrollbarContext = context;
            return NotificationListener<ScrollMetricsNotification>(
              onNotification: (event) => update(event.metrics, event.context),
              child: NotificationListener<ScrollNotification>(
                onNotification: (event) {
                  if (event is ScrollUpdateNotification ||
                      event is OverscrollNotification) {
                    return update(event.metrics, event.context);
                  }
                  return false;
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerSignal: (event) =>
                      forwardWorkspaceWheel(controller, event),
                  child: ScrollConfiguration(
                    behavior: UniformScrollBehavior(
                      externalScrollbar: controller,
                    ),
                    child: widget.controller == null
                        ? SingleChildScrollView(
                            controller: controller,
                            primary: false,
                            child: widget.child,
                          )
                        : widget.child,
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
