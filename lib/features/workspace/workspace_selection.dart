import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';

/// Gives a page or a separate panel its own set of selectable text.
class WorkspaceSelection extends StatelessWidget {
  const WorkspaceSelection(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => SelectionArea(
    contextMenuBuilder: (context, region) {
      final language = context
          .dependOnInheritedWidgetOfExactType<AppScope>()
          ?.notifier
          ?.vault
          .language;
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: region.contextMenuAnchors,
        buttonItems: [
          for (final item in region.contextMenuButtonItems)
            switch (item.type) {
              ContextMenuButtonType.copy => item.copyWith(
                label: localized(language ?? 'en', 'Копировать', 'Copy'),
              ),
              ContextMenuButtonType.selectAll => item.copyWith(
                label: localized(language ?? 'en', 'Выбрать всё', 'Select all'),
              ),
              _ => item,
            },
        ],
      );
    },
    child: child,
  );
}
