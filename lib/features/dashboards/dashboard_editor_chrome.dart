import 'package:flutter/material.dart';

import '../workspace/workspace_page.dart';

const dashboardEditorAccent = Color(0xFFBECAD7);

ThemeData dashboardEditorTheme(BuildContext context) {
  final theme = Theme.of(context);
  final text = theme.textTheme;
  return theme.copyWith(
    colorScheme: theme.colorScheme.copyWith(
      primary: dashboardEditorAccent,
      onPrimary: const Color(0xFF222832),
    ),
    textTheme: text.copyWith(
      bodySmall: text.bodySmall?.copyWith(fontSize: 14),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 16),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 17),
      labelMedium: text.labelMedium?.copyWith(fontSize: 15),
      labelLarge: text.labelLarge?.copyWith(fontSize: 16),
      titleLarge: text.titleLarge?.copyWith(fontSize: 24),
    ),
  );
}

class DashboardEditorTabs<T extends Enum> extends StatelessWidget {
  const DashboardEditorTabs({
    required this.current,
    required this.labels,
    required this.onChanged,
    super.key,
  });

  final T current;
  final Map<T, String> labels;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (final entry in labels.entries)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                selected: entry.key == current,
                child: TextButton(
                  key: ValueKey('dashboard-editor-tab-${entry.key.name}'),
                  onPressed: () => onChanged(entry.key),
                  style: TextButton.styleFrom(
                    foregroundColor: entry.key == current
                        ? Colors.white
                        : workspaceSecondary,
                    overlayColor: dashboardEditorAccent,
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                  ),
                  child: Text(
                    entry.value,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              SizedBox(
                height: 2,
                child: ColoredBox(
                  color: entry.key == current
                      ? dashboardEditorAccent
                      : workspaceBorder,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
