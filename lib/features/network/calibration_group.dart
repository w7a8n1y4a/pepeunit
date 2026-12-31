import 'package:flutter/material.dart';

import '../workspace/workspace_page.dart';

class CalibrationGroup extends StatelessWidget {
  const CalibrationGroup({
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
    super.key,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(12),
    color: color.withValues(alpha: .4),
    child: Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(icon, color: color, size: 19),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: workspaceTableTitle.copyWith(color: color),
                ),
              ),
            ),
          ],
        ),
        ...children,
      ],
    ),
  );
}
