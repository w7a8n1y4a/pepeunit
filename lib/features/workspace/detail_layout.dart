import 'package:flutter/material.dart';

import '../../account/icon_file.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../navigation/browser_tab.dart';
import 'workspace_page.dart';

const detailSideMinWidth = 680.0;
const detailPortraitInset = 16.0;
const detailPortraitWidth = iconSide + 2 * detailPortraitInset;
const detailPortraitHorizontalMinWidth = 324.0;

class DetailLayout extends StatelessWidget {
  const DetailLayout({required this.side, required this.content, super.key});

  final Widget side;
  final Widget content;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < detailSideMinWidth) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [side, content],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 20,
        children: [
          SizedBox(width: detailPortraitWidth, child: side),
          Expanded(child: content),
        ],
      );
    },
  );
}

class DetailSection extends StatelessWidget {
  const DetailSection({
    required this.title,
    required this.child,
    this.fit = false,
    super.key,
  });

  final String title;
  final Widget child;
  final bool fit;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: fit ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (fit) Flexible(child: child) else child,
      ],
    ),
  );
}

class DetailPortrait extends StatelessWidget {
  const DetailPortrait({
    required this.portrait,
    required this.child,
    this.footer,
    super.key,
  });

  final Widget portrait;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final horizontal =
          constraints.maxWidth >= detailPortraitHorizontalMinWidth;
      final card = WorkspaceSurface(
        padding: const EdgeInsets.all(detailPortraitInset),
        child: horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: detailPortraitInset,
                children: [
                  SizedBox(width: iconSide.toDouble(), child: portrait),
                  Expanded(child: child),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [portrait, child],
              ),
      );
      return Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: SizedBox(
          width: horizontal ? constraints.maxWidth : detailPortraitWidth,
          child: footer == null
              ? card
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [card, footer!],
                ),
        ),
      );
    },
  );
}

class DetailLink extends StatelessWidget {
  const DetailLink({
    required this.label,
    required this.onPressed,
    required this.hint,
    this.icon,
    this.leading,
    this.selected = false,
    this.trailing,
    this.labelMaxLines,
    this.accent,
    this.location,
    super.key,
  }) : assert(icon != null || leading != null);

  final String label;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onPressed;
  final String hint;
  final bool selected;
  final String? trailing;
  final int? labelMaxLines;
  final Color? accent;
  final String? location;

  @override
  Widget build(BuildContext context) => BrowserTabTarget(
    location: onPressed == null ? null : location,
    child: HintTarget(
      id: hint,
      title: label,
      color: accent ?? hexMuted,
      child: Semantics(
        selected: selected ? true : null,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            alignment: AlignmentDirectional.centerStart,
            foregroundColor: accent ?? Colors.white,
            backgroundColor: selected
                ? accent?.withValues(alpha: .15) ?? workspaceBorder
                : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            shape: const BeveledRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(5)),
            ),
          ),
          child: Row(
            spacing: 8,
            children: [
              leading ??
                  Icon(icon, size: 22, color: accent ?? workspaceSecondary),
              Expanded(
                child: Text(
                  label,
                  maxLines: labelMaxLines,
                  overflow: labelMaxLines == null
                      ? null
                      : TextOverflow.ellipsis,
                ),
              ),
              if (trailing case final caption?)
                Text(
                  caption,
                  style: const TextStyle(color: workspaceSecondary),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
