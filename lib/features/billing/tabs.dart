import 'package:flutter/material.dart';

import '../../hive/hex_scene.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/workspace_page.dart';

class BillingTabs<T extends Object> extends StatelessWidget {
  const BillingTabs({
    required this.label,
    required this.tabs,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final List<DetailTab<T>> tabs;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final select = onChanged;
      final available = bounds.maxWidth / workspaceLabelScale(context);
      if (available < 460 || available < 90 * tabs.length) {
        return DetailTabs<T>(
          label: label,
          tabs: tabs,
          value: value,
          onChanged: select,
        ).selector(hintColor: accessColor);
      }
      final compact = available < 140 * tabs.length;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tab in tabs)
            CatalogButton(
              key: ValueKey(tab.value),
              label: tab.label,
              hint: tab.hint,
              icon: compact ? null : tab.icon,
              selected: value == tab.value,
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
                  : null,
              onPressed: select == null ? null : () => select(tab.value),
            ),
        ],
      );
    },
  );
}
