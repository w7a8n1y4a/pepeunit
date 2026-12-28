import 'package:flutter/material.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../../navigation/sections.dart';
import '../workspace/workspace_page.dart';

Color get dashboardsColor => sectionById('dashboards')!.color;

/// Words for the page window's order cell: `desc` is newest first.
String dashboardOrderLabel(String language, String order) {
  if (order == 'asc') return localized(language, 'Старые', 'Old');
  return localized(language, 'Новые', 'New');
}

bool dashboardNameOk(String name) {
  final value = name.trim();
  return value.isNotEmpty &&
      value.runes.length <= 120 &&
      !RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(value);
}

String dashboardNameIssue(String language) => localized(
  language,
  'Введите от 1 до 120 символов без управляющих знаков',
  'Enter 1 to 120 characters without control characters',
);

/// Menu of the section: add a dashboard, then search.
const dashboardsMenuIds = ['add', 'search'];

class DashboardMenu extends StatelessWidget {
  const DashboardMenu({
    required this.items,
    required this.builder,
    this.alignment = AlignmentDirectional.bottomStart,
    super.key,
  });

  final List<Widget> items;
  final MenuAnchorChildBuilder builder;
  final AlignmentDirectional alignment;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    consumeOutsideTap: true,
    alignmentOffset: const Offset(0, 4),
    style: MenuStyle(
      alignment: alignment,
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    ),
    menuChildren: [
      Builder(
        builder: (context) => EscapeTarget(
          kind: EscapeKind.close,
          onEscape: MenuController.maybeOf(context)?.close,
          child: WorkspaceSurface(
            opacity: 1,
            padding: const EdgeInsets.all(4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: items,
            ),
          ),
        ),
      ),
    ],
    builder: builder,
  );
}

ButtonStyle dashboardMenuItemStyle({
  bool selected = false,
  bool danger = false,
}) {
  final accent = danger ? errorColor : accessColor;
  return MenuItemButton.styleFrom(
    foregroundColor: danger
        ? Color.lerp(errorColor, Colors.white, .35)
        : Colors.white,
    disabledForegroundColor: workspaceSecondary,
    backgroundColor: selected ? accent.withValues(alpha: .18) : null,
    overlayColor: accent,
    minimumSize: const Size(116, 44),
    padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
    shape: const BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(5)),
    ),
  );
}

class DashboardTimingControls extends StatelessWidget {
  const DashboardTimingControls({
    required this.language,
    required this.range,
    required this.refreshSeconds,
    required this.onRange,
    required this.onInterval,
    required this.onRefresh,
    required this.tight,
    required this.iconOnlyRefresh,
    this.periods = _periods,
    this.spread = false,
    this.refreshHint = 'card',
    this.inlineCompact = false,
    super.key,
  });

  final String language;
  final int range;
  final int refreshSeconds;
  final ValueChanged<int>? onRange;
  final ValueChanged<int>? onInterval;
  final VoidCallback? onRefresh;
  final bool tight;
  final bool iconOnlyRefresh;
  final List<int> periods;
  final bool spread;
  final String refreshHint;
  final bool inlineCompact;

  static const _periods = [
    300,
    1200,
    3600,
    21600,
    86400,
    604800,
    2592000,
    7776000,
  ];

  String _duration(int seconds) {
    if (seconds % 86400 == 0) {
      return '${seconds ~/ 86400} ${localized(language, 'д', 'd')}';
    }
    if (seconds % 3600 == 0) {
      return '${seconds ~/ 3600} ${localized(language, 'ч', 'h')}';
    }
    if (seconds % 60 == 0) {
      return '${seconds ~/ 60} ${localized(language, 'мин', 'min')}';
    }
    return '$seconds ${localized(language, 'с', 's')}';
  }

  String _intervalLabel(int seconds) =>
      seconds == 0 ? localized(language, 'Выкл.', 'Off') : _duration(seconds);

  @override
  Widget build(BuildContext context) {
    final period = localized(language, 'Период', 'Range');
    final refresh = localized(language, 'Обновить', 'Refresh');
    final refreshes = {0, 5, 15, 30, 60, 300, refreshSeconds}.toList()..sort();
    return Wrap(
      alignment: spread ? WrapAlignment.spaceBetween : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: inlineCompact ? 4 : 6,
      runSpacing: 4,
      children: [
        WorkspaceSurface(
          child: _DashboardIntervalMenu(
            hint: 'dashboard-period',
            title: period,
            label: tight ? _duration(range) : '$period · ${_duration(range)}',
            icon: tight && !inlineCompact ? Icons.schedule_outlined : null,
            maxWidth: inlineCompact ? 56 : (tight ? 96 : 160),
            showArrow: !inlineCompact,
            value: range,
            options: periods,
            optionLabel: _duration,
            onChanged: onRange,
          ),
        ),
        WorkspaceSurface(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DashboardTimingButton(
                hint: refreshHint,
                title: refresh,
                label: iconOnlyRefresh ? null : refresh,
                icon: Icons.refresh,
                maxWidth: iconOnlyRefresh ? 44 : 115,
                onPressed: onRefresh,
              ),
              const SizedBox(
                height: 23,
                child: VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: workspaceBorder,
                ),
              ),
              _DashboardIntervalMenu(
                hint: 'dashboard-refresh-interval',
                title: localized(
                  language,
                  'Интервал обновления',
                  'Refresh interval',
                ),
                label: _intervalLabel(refreshSeconds),
                maxWidth: inlineCompact ? 56 : 84,
                showArrow: !inlineCompact,
                value: refreshSeconds,
                options: refreshes,
                optionLabel: _intervalLabel,
                onChanged: onInterval,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DashboardIntervalMenu extends StatelessWidget {
  const _DashboardIntervalMenu({
    required this.hint,
    required this.title,
    required this.label,
    required this.maxWidth,
    required this.value,
    required this.options,
    required this.optionLabel,
    required this.onChanged,
    this.icon,
    this.showArrow = true,
  });

  final String hint;
  final String title;
  final String label;
  final double maxWidth;
  final int value;
  final List<int> options;
  final String Function(int) optionLabel;
  final ValueChanged<int>? onChanged;
  final IconData? icon;
  final bool showArrow;

  @override
  Widget build(BuildContext context) => DashboardMenu(
    items: [
      for (final option in options)
        Semantics(
          selected: option == value,
          child: MenuItemButton(
            autofocus: option == value,
            style: dashboardMenuItemStyle(selected: option == value),
            trailingIcon: option == value
                ? const Icon(Icons.check, size: 18)
                : null,
            onPressed: onChanged == null ? null : () => onChanged!(option),
            child: Text(optionLabel(option)),
          ),
        ),
    ],
    builder: (_, controller, _) => _DashboardTimingButton(
      hint: hint,
      title: title,
      label: label,
      icon: icon,
      maxWidth: maxWidth,
      expanded: controller.isOpen,
      showArrow: showArrow,
      onPressed: onChanged == null
          ? null
          : () => controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

class _DashboardTimingButton extends StatelessWidget {
  const _DashboardTimingButton({
    required this.hint,
    required this.title,
    required this.label,
    required this.maxWidth,
    required this.onPressed,
    this.icon,
    this.expanded,
    this.showArrow = true,
  });

  final String hint;
  final String title;
  final String? label;
  final double maxWidth;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool? expanded;
  final bool showArrow;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: hint,
    title: title,
    color: workspaceBorder,
    preferHintOnText: true,
    child: Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: Semantics(
        label: title,
        value: expanded == null ? null : label,
        expanded: expanded,
        enabled: onPressed != null,
        button: true,
        onTap: onPressed,
        excludeSemantics: true,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: workspaceSecondary,
            minimumSize: const Size.square(44),
            maximumSize: Size.fromWidth(maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const RoundedRectangleBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              if (icon != null) Icon(icon, size: 18),
              if (label case final text?)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(text, maxLines: 1),
                  ),
                ),
              if (expanded case final open? when showArrow)
                Icon(open ? Icons.expand_less : Icons.expand_more, size: 18),
            ],
          ),
        ),
      ),
    ),
  );
}
