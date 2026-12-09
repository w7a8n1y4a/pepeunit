import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import 'workspace_page.dart';

class DetailLayout extends StatelessWidget {
  const DetailLayout({required this.side, required this.content, super.key});

  final Widget side;
  final Widget content;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 740) {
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
    required this.image,
    required this.icon,
    required this.child,
    this.extent = 156,
    super.key,
  });

  final Uint8List? image;
  final String icon;
  final Widget child;
  final double extent;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final bytes = image;
        final horizontal = constraints.maxWidth >= 270;
        final side = horizontal ? 92.0 : extent;
        final mark = SvgPicture.asset(icon, width: side * 0.48);
        final art = SizedBox.square(
          dimension: side,
          child: Center(
            child: bytes == null
                ? mark
                : Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => mark,
                  ),
          ),
        );
        if (horizontal) {
          return Row(
            children: [
              art,
              const SizedBox(width: 16),
              Expanded(child: child),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Center(child: art),
            child,
          ],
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
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final String hint;
  final bool selected;
  final String? trailing;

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
            Icon(icon, size: 18, color: workspaceSecondary),
            Expanded(child: Text(label)),
            if (trailing case final caption?)
              Text(caption, style: const TextStyle(color: workspaceSecondary)),
          ],
        ),
      ),
    ),
  );
}
