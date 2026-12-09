import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../hive/bevel.dart';
import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';

const workspaceBorder = Color(0xFF414149);
const workspaceSecondary = Color(0xFFC0C0C9);

int workspaceGridColumns(double width) => switch (width) {
  < 480 => 1,
  < 1024 => 2,
  _ => 4,
};

/// A control that sizes itself vertically inside a panel.
abstract interface class WorkspaceFieldContent implements Widget {}

class WorkspaceSurface extends StatelessWidget {
  const WorkspaceSurface({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color,
    this.opacity = 0.84,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double opacity;

  @override
  Widget build(BuildContext context) => BevelFrame(
    color: color ?? workspaceBorder,
    radius: 8,
    width: 1,
    child: Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: GrainBox(tile: cellGrain, opacity: opacity),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    ),
  );
}

class WorkspacePage extends StatelessWidget {
  const WorkspacePage({
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.onBack,
    this.maxWidth = 1280,
    this.scrollable = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget child;
  final double maxWidth;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final language = context
        .dependOnInheritedWidgetOfExactType<AppScope>()
        ?.notifier
        ?.vault
        .language;
    final backLabel = localized(language ?? 'en', 'Назад', 'Back');
    final header = Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(fontWeight: FontWeight.w700, height: 1.12),
      ),
    );
    return EscapeTarget(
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
              final padding = EdgeInsets.fromLTRB(
                gap,
                gap,
                gap,
                gap + 12 + MediaQuery.paddingOf(context).bottom,
              );
              final inlineActions =
                  actions.isNotEmpty &&
                  constraints.maxWidth.clamp(0, maxWidth) >= 740;
              final actionRow = Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              );
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (onBack != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: HintTarget(
                        id: 'back',
                        title: backLabel,
                        color: hexMuted,
                        child: TextButton.icon(
                          onPressed: onBack,
                          icon: const Icon(Icons.arrow_back, size: 17),
                          label: Text(backLabel),
                          style: TextButton.styleFrom(
                            foregroundColor: workspaceSecondary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                    ),
                  if (inlineActions)
                    Row(
                      children: [
                        Expanded(flex: 2, child: header),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: actionRow,
                          ),
                        ),
                      ],
                    )
                  else
                    header,
                  if (subtitle case final description?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        description,
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(color: workspaceSecondary),
                      ),
                    ),
                  if (!inlineActions && actions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: actionRow,
                    ),
                  const SizedBox(height: 22),
                  if (scrollable) child else Expanded(child: child),
                ],
              );
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: scrollable
                      ? SingleChildScrollView(padding: padding, child: content)
                      : Padding(padding: padding, child: content),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
