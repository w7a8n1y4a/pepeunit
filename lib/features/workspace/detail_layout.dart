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
      return _DetailColumns(side: side, content: content);
    },
  );
}

/// Gives detail cards a fixed sidebar and a bounded content viewport.
class DetailViewport extends StatelessWidget {
  const DetailViewport({
    required this.content,
    this.side,
    this.compactNavigation,
    this.controller,
    this.scrollContent = true,
    this.scrollSidebar = true,
    this.minimumWidth = detailSideMinWidth,
    this.gap = 20,
    this.contentPadding,
    super.key,
  });

  final Widget Function(BuildContext, BoxConstraints, bool compact) content;
  final Widget? side;
  final Widget? compactNavigation;
  final ScrollController? controller;
  final bool scrollContent;
  final bool scrollSidebar;
  final double minimumWidth;
  final double gap;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) {
      final sidebar = side;
      final short = viewport.maxHeight < 70;
      final compact =
          sidebar == null || short || viewport.maxWidth < minimumWidth;
      final body = LayoutBuilder(
        builder: (context, bounds) {
          final child = content(context, bounds, compact);
          return scrollContent
              ? SingleChildScrollView(
                  primary: false,
                  controller: controller,
                  padding: contentPadding,
                  child: child,
                )
              : child;
        },
      );
      if (!compact) {
        return _DetailColumns(
          gap: gap,
          side: scrollSidebar
              ? SingleChildScrollView(primary: false, child: sidebar)
              : sidebar,
          content: body,
        );
      }
      final navigation = compactNavigation;
      if (navigation == null || short) return body;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          navigation,
          Expanded(child: body),
        ],
      );
    },
  );
}

class _DetailColumns extends StatelessWidget {
  const _DetailColumns({
    required this.side,
    required this.content,
    this.gap = 20,
  });

  final Widget side;
  final Widget content;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: gap,
    children: [
      SizedBox(width: detailPortraitWidth, child: side),
      Expanded(child: content),
    ],
  );
}

class DetailNavigation extends StatelessWidget {
  const DetailNavigation({required this.links, super.key});

  final List<Widget> links;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: links,
    ),
  );
}

class DetailSection extends StatelessWidget {
  const DetailSection({
    required this.title,
    required this.child,
    this.fit = false,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget child;
  final bool fit;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleLarge),
    );
    return WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: fit ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (trailing == null)
            heading
          else
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 12,
              overflowSpacing: 4,
              children: [heading, trailing!],
            ),
          if (fit) Flexible(child: child) else child,
        ],
      ),
    );
  }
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
