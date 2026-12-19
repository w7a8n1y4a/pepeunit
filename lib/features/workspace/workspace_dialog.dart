import 'package:flutter/material.dart';

import 'workspace_page.dart';

/// A form dialog with a scrollable body and reachable actions.
class WorkspaceDialog extends StatelessWidget {
  const WorkspaceDialog({
    required this.title,
    required this.content,
    required this.actions,
    required this.width,
    this.opacity,
    super.key,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final double width;
  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(14),
      child: WorkspaceSurface(
        opacity: opacity ?? workspaceFillOpacity,
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Semantics(header: true, child: Text(title, style: style)),
              Flexible(
                child: SingleChildScrollView(primary: false, child: content),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
