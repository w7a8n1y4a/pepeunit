import 'package:flutter/material.dart';

import '../../account/icon_file.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import 'workspace_page.dart';

const detailSideMinWidth = 680.0;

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
          SizedBox(width: 236, child: side),
          Expanded(child: content),
        ],
      );
    },
  );
}

class DetailSection extends StatelessWidget {
  const DetailSection({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        child,
      ],
    ),
  );
}

class DetailPortrait extends StatelessWidget {
  const DetailPortrait({
    required this.portrait,
    required this.child,
    super.key,
  });

  final Widget portrait;
  final Widget child;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final portraitColumn = SizedBox(
          width: iconSide.toDouble(),
          child: portrait,
        );
        if (constraints.maxWidth >= 290) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              portraitColumn,
              Expanded(child: child),
            ],
          );
        }
        return Center(
          heightFactor: 1,
          child: SizedBox(
            width: iconSide.toDouble(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [portrait, child],
            ),
          ),
        );
      },
    ),
  );
}

class DetailLink extends StatelessWidget {
  const DetailLink({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.hint,
    this.selected = false,
    this.trailing,
    this.labelMaxLines,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String hint;
  final bool selected;
  final String? trailing;
  final int? labelMaxLines;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: hint,
    title: label,
    color: hexMuted,
    child: Semantics(
      selected: selected ? true : null,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
          foregroundColor: Colors.white,
          backgroundColor: selected ? workspaceBorder : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: const BeveledRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(5)),
          ),
        ),
        child: Row(
          spacing: 8,
          children: [
            Icon(icon, size: 22, color: workspaceSecondary),
            Expanded(
              child: Text(
                label,
                maxLines: labelMaxLines,
                overflow: labelMaxLines == null ? null : TextOverflow.ellipsis,
              ),
            ),
            if (trailing case final caption?)
              Text(caption, style: const TextStyle(color: workspaceSecondary)),
          ],
        ),
      ),
    ),
  );
}
