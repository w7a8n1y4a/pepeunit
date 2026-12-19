import 'package:flutter/material.dart';

import '../../hive/hint.dart';
import 'detail_layout.dart';
import 'workspace_select.dart';

class DetailTab<T extends Object> {
  const DetailTab({
    required this.value,
    required this.label,
    required this.icon,
    required this.hint,
    this.leading,
    this.caption,
    this.accent,
    this.location,
    this.following,
  });

  final T value;
  final String label;
  final IconData icon;
  final String hint;
  final Widget? leading;
  final String? caption;
  final Color? accent;
  final String? location;
  final Widget? following;
}

/// Renders the same sections as sidebar links or a compact selector.
class DetailTabs<T extends Object> {
  const DetailTabs({
    required this.label,
    required this.value,
    required this.tabs,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DetailTab<T>> tabs;
  final ValueChanged<T>? onChanged;

  Widget selector({Key? key, Color? hintColor}) {
    final control = WorkspaceSelect<T>(
      key: key,
      label: label,
      value: value,
      options: [
        for (final tab in tabs)
          WorkspaceSelectOption(
            tab.value,
            [tab.label, ?tab.caption].join(' · '),
          ),
      ],
      onChanged: onChanged,
    );
    if (hintColor == null) return control;
    final current = tabs.firstWhere((tab) => tab.value == value);
    return HintTarget(
      id: current.hint,
      title: current.label,
      color: current.accent ?? hintColor,
      child: control,
    );
  }

  Widget sidebar({List<Widget> trailing = const []}) {
    final select = onChanged;
    return DetailNavigation(
      links: [
        for (final tab in tabs) ...[
          DetailLink(
            label: tab.label,
            icon: tab.icon,
            leading: tab.leading,
            hint: tab.hint,
            selected: tab.value == value,
            trailing: tab.caption,
            accent: tab.accent,
            location: tab.location,
            onPressed: select == null ? null : () => select(tab.value),
          ),
          ?tab.following,
        ],
        ...trailing,
      ],
    );
  }
}
