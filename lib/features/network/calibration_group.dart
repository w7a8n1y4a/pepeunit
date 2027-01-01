import 'package:flutter/material.dart';

import '../workspace/workspace_page.dart';

class CalibrationGroup extends StatelessWidget {
  const CalibrationGroup({required this.title, required this.lines, super.key});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 4,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(title, style: workspaceTableTitle)),
      for (final line in lines)
        Text(line, style: const TextStyle(color: workspaceSecondary)),
    ],
  );
}
