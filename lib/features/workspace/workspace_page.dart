import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app_scope.dart';
import '../../hive/bevel.dart';
import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import 'workspace_selection.dart';

const workspaceBorder = Color(0xFF414149);
const workspaceSecondary = Color(0xFFC0C0C9);
const workspaceFillOpacity = .84;

const workspaceTableHeading = TextStyle(
  color: Color(0xFFD8D8E1),
  fontSize: 18,
  height: 4 / 3,
);
const workspaceTableTitle = TextStyle(
  color: Colors.white,
  fontSize: 18,
  height: 4 / 3,
);

/// Keep room for larger labels without shrinking the touch targets.
double workspaceLabelScale(BuildContext context) =>
    (layoutTextScalerOf(context).scale(16) / 16).clamp(1.0, double.infinity);

void forwardWorkspaceWheel(
  ScrollController controller,
  PointerSignalEvent signal,
) {
  if (signal is! PointerScrollEvent || controller.positions.length != 1) return;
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

final workspaceDangerButtonGrain = GrainTile(errorColor, 5, seed: 23);
final _workspaceErrorGrain = GrainTile(
  Color.lerp(hexFill, errorColor, .27)!,
  5,
);

int workspaceGridColumns(double width) => switch (width) {
  < 480 => 1,
  < 660 => 2,
  < 1024 => 3,
  _ => 4,
};

/// A control that sizes itself vertically inside a panel.
abstract interface class WorkspaceFieldContent implements Widget {}

class WorkspaceSurface extends StatelessWidget {
  const WorkspaceSurface({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.fit = StackFit.loose,
    this.color,
    this.opacity = workspaceFillOpacity,
    this.grain,
    this.isolateGrainPaint = true,
    this.isError = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final StackFit fit;
  final Color? color;
  final double opacity;
  final GrainTile? grain;
  final bool isolateGrainPaint;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tile = isError ? _workspaceErrorGrain : grain ?? cellGrain;
    return BevelFrame(
      color: isError
          ? errorColor.withValues(alpha: .72)
          : color ?? workspaceBorder,
      radius: 8,
      width: 1,
      child: Stack(
        fit: fit,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: GrainBox(
                key: ValueKey(tile),
                tile: tile,
                opacity: opacity,
                isolatePaint: isolateGrainPaint,
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

enum WorkspaceStatusTone {
  neutral(workspaceSecondary),
  success(addColor),
  pending(Color(0xFFFFD54F)),
  warning(Color(0xFFFFA392)),
  error(Color(0xFFFF7777));

  const WorkspaceStatusTone(this.color);

  final Color color;

  static WorkspaceStatusTone fromResult(String? status) => switch (status) {
    'Success' => success,
    'Warning' => warning,
    'Error' => error,
    _ => neutral,
  };

  static WorkspaceStatusTone fromVisibility(String visibility) =>
      switch (visibility) {
        'Public' => success,
        'Internal' => pending,
        'Private' => error,
        _ => neutral,
      };
}

class WorkspaceStatus extends StatelessWidget {
  const WorkspaceStatus({
    required this.label,
    this.tone = WorkspaceStatusTone.neutral,
    this.live = false,
    this.compact = false,
    super.key,
  });

  final String label;
  final WorkspaceStatusTone tone;
  final bool live;
  final bool compact;

  static const _compactInset = 3.0;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    color: tone == WorkspaceStatusTone.neutral
        ? workspaceBorder
        : tone.color.withValues(alpha: .5),
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 8 : 12,
      vertical: compact ? _compactInset : 7,
    ),
    child: WorkspaceStatusText(
      label: label,
      tone: tone,
      compact: compact,
      live: live,
    ),
  );
}

/// The status starts in the same column for every row of a compact table.
class WorkspaceTableDetails extends StatelessWidget {
  const WorkspaceTableDetails({
    required this.detail,
    required this.status,
    super.key,
  });

  final Widget detail;
  final Widget status;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxWidth < 216 * workspaceLabelScale(context)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [detail, status],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Expanded(child: detail),
          Expanded(child: status),
        ],
      );
    },
  );
}

class WorkspaceStatusText extends StatelessWidget {
  const WorkspaceStatusText({
    required this.label,
    this.tone = WorkspaceStatusTone.neutral,
    this.compact = false,
    this.live = false,
    super.key,
  });

  final String label;
  final WorkspaceStatusTone tone;
  final bool compact;
  final bool live;

  static const _compactSize = 16.0;
  static const _lineHeight = 1.2;

  static double compactHeight(TextScaler scaler) =>
      scaler.scale(_compactSize) * _lineHeight;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: live,
    child: Text(
      label,
      maxLines: compact ? 1 : null,
      overflow: compact ? TextOverflow.ellipsis : null,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: tone.color,
        fontSize: compact ? _compactSize : 17,
        height: _lineHeight,
      ),
    ),
  );
}

class WorkspacePage extends StatelessWidget {
  const WorkspacePage({
    required this.title,
    required this.child,
    this.compactTitle,
    this.subtitle,
    this.subtitleContent,
    this.actions = const [],
    this.primaryAction,
    this.compactActions,
    this.preferActionWidth = false,
    this.titleStyle,
    this.matchBottomInset = false,
    this.onBack,
    this.maxWidth = 1280,
    this.scrollable = true,
    this.selectable = true,
    this.dense = false,
    this.contentBuilder,
    super.key,
  });

  final String title;
  final String? compactTitle;
  final String? subtitle;
  final Widget? subtitleContent;
  final List<Widget> actions;
  final Widget? primaryAction;
  final List<Widget>? compactActions;
  final bool preferActionWidth;
  final TextStyle? titleStyle;
  final bool matchBottomInset;
  final VoidCallback? onBack;
  final Widget child;
  final double maxWidth;
  final bool scrollable;
  final bool selectable;
  final bool dense;
  final Widget Function(
    BuildContext context,
    Widget header,
    EdgeInsetsGeometry padding,
    Widget child,
  )?
  contentBuilder;

  @override
  Widget build(BuildContext context) {
    final language = context
        .dependOnInheritedWidgetOfExactType<AppScope>()
        ?.notifier
        ?.vault
        .language;
    final backLabel = localized(language ?? 'en', 'Назад', 'Back');
    final headerActions = [...actions, ?primaryAction];
    final back = onBack == null
        ? null
        : _WorkspaceBackButton(label: backLabel, onPressed: onBack!);
    Widget heading({bool compact = false}) => Semantics(
      header: true,
      child: Text(
        compact ? compactTitle ?? title : title,
        semanticsLabel: compact && compactTitle != null ? title : null,
        maxLines: dense
            ? 1
            : compact
            ? (compactTitle == null ? 1 : 2)
            : null,
        overflow: dense || compact ? TextOverflow.ellipsis : null,
        style:
            (dense || compact
                    ? Theme.of(context).textTheme.titleLarge
                    : Theme.of(context).textTheme.headlineMedium)
                ?.copyWith(height: 1.12)
                .merge(titleStyle),
      ),
    );
    final page = EscapeTarget(
      kind: EscapeKind.back,
      onEscape: onBack,
      child: Theme(
        data: Theme.of(context)
            .copyWith(splashFactory: InkRipple.splashFactory),
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final gap = constraints.maxWidth < 560 ? 16.0 : 28.0;
              final bottom = MediaQuery.paddingOf(context).bottom;
              final inset = constraints.maxWidth < 560 ? 8.0 : 14.0;
              final padding = dense
                  ? EdgeInsets.fromLTRB(
                      inset,
                      8,
                      inset,
                      (matchBottomInset ? inset : 6) + bottom,
                    )
                  : EdgeInsets.fromLTRB(gap, gap, gap, gap + 12 + bottom);
              final pageWidth = constraints.maxWidth.clamp(0.0, maxWidth);
              final labelScale = workspaceLabelScale(context);
              final compact =
                  pageWidth < (preferActionWidth ? 560 : 740) * labelScale
                  ? compactActions
                  : null;
              final inlineActions =
                  compact == null &&
                  headerActions.isNotEmpty &&
                  pageWidth >= (preferActionWidth ? 860 : 740);
              final separateActions =
                  compact == null &&
                  preferActionWidth &&
                  headerActions.isNotEmpty &&
                  pageWidth >= 560 &&
                  !inlineActions;
              final header = heading();
              final innerWidth = pageWidth - padding.horizontal;
              const compactGap = 6.0;
              final compactTitleWidth = innerWidth < 280 ? 48.0 : 80.0;
              const titleGap = 20.0;
              const minimumTitleWidth = 120.0;
              final actionRow = Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: headerActions,
              );
              final controls = back == null
                  ? actionRow
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 8,
                      children: [
                        Flexible(child: actionRow),
                        back,
                      ],
                    );
              final description =
                  subtitleContent ??
                  (subtitle == null
                      ? null
                      : Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: workspaceSecondary),
                        ));
              final headerContent = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (compact != null)
                    Row(
                      spacing: compactGap,
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: title,
                            triggerMode: TooltipTriggerMode.manual,
                            excludeFromSemantics: true,
                            child: heading(compact: true),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                (innerWidth - compactTitleWidth - compactGap)
                                    .clamp(0.0, double.infinity),
                          ),
                          child: Wrap(
                            spacing: compactGap,
                            runSpacing: compactGap,
                            alignment: WrapAlignment.end,
                            children: [...compact, ?back],
                          ),
                        ),
                      ],
                    )
                  else if (dense)
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(child: header),
                        ...headerActions,
                        ?back,
                      ],
                    )
                  else if (inlineActions)
                    Row(
                      spacing: titleGap,
                      children: [
                        Expanded(flex: 2, child: header),
                        if (preferActionWidth)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  pageWidth -
                                  padding.horizontal -
                                  titleGap -
                                  minimumTitleWidth,
                            ),
                            child: controls,
                          )
                        else
                          Expanded(
                            flex: 3,
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: controls,
                            ),
                          ),
                      ],
                    )
                  else if (back != null &&
                      (headerActions.isEmpty || separateActions))
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: header),
                        back,
                      ],
                    )
                  else
                    header,
                  if (description != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: description,
                    ),
                  if (!dense &&
                      !inlineActions &&
                      compact == null &&
                      headerActions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: separateActions ? actionRow : controls,
                      ),
                    ),
                ],
              );
              final headerWithGap = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerContent,
                  SizedBox(height: dense ? 6 : 22),
                ],
              );
              final builder = contentBuilder;
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerWithGap,
                  if (scrollable) child else Expanded(child: child),
                ],
              );
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: builder != null
                      ? builder(context, headerWithGap, padding, child)
                      : scrollable
                      ? SingleChildScrollView(padding: padding, child: content)
                      : Padding(padding: padding, child: content),
                ),
              );
            },
          ),
        ),
      ),
    );
    return selectable ? WorkspaceSelection(page) : page;
  }
}

class _WorkspaceBackButton extends StatelessWidget {
  const _WorkspaceBackButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: 'back',
    title: label,
    color: hexMuted,
    child: Semantics(
      label: label,
      button: true,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: WorkspaceSurface(
          child: Material(
            type: MaterialType.transparency,
            child: TextButton(
              key: const ValueKey('workspace-back'),
              onPressed: onPressed,
              style: TextButton.styleFrom(
                minimumSize: const Size.square(44),
                padding: EdgeInsets.zero,
                shape: const RoundedRectangleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: SvgPicture.asset(
                'assets/icons/actions/back.svg',
                width: 25,
                height: 25,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
