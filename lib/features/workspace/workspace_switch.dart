import 'package:flutter/material.dart';

/// A compact switch, optionally with a tappable title and subtitle.
class WorkspaceSwitch extends StatelessWidget {
  const WorkspaceSwitch({
    required this.value,
    required this.onChanged,
    this.title,
    this.subtitle,
    this.dense,
    this.contentPadding,
    this.activeThumbColor,
    this.inactiveThumbColor,
    this.activeTrackColor,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? title;
  final Widget? subtitle;
  final bool? dense;
  final EdgeInsetsGeometry? contentPadding;
  final Color? activeThumbColor;
  final Color? inactiveThumbColor;
  final Color? activeTrackColor;

  @override
  Widget build(BuildContext context) {
    final control = Transform.scale(
      scale: .75,
      transformHitTests: false,
      child: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: activeThumbColor,
        inactiveThumbColor: inactiveThumbColor,
        activeTrackColor: activeTrackColor,
        materialTapTargetSize: title == null
            ? null
            : MaterialTapTargetSize.shrinkWrap,
      ),
    );
    if (title == null) return control;
    final change = onChanged;
    return MergeSemantics(
      child: ListTile(
        title: title,
        subtitle: subtitle,
        dense: dense,
        contentPadding: contentPadding,
        enabled: change != null,
        onTap: change == null ? null : () => change(!value),
        internalAddSemanticForOnTap: false,
        trailing: ExcludeFocus(child: control),
      ),
    );
  }
}
