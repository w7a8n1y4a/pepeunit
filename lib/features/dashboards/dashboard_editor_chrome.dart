import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

typedef DashboardTileEdit = ({DashboardPanel? tile, bool remove});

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

enum DashboardEditorLayout {
  compact(maxWidth: 560, padding: 20),
  chart(maxWidth: 1360, padding: 14),
  control(maxWidth: 1200, padding: 16);

  const DashboardEditorLayout({required this.maxWidth, required this.padding});
  final double maxWidth;
  final double padding;
}

/// Short forms scroll as a whole. Chart and control editors keep the actions
/// visible while their own tabs scroll.
class DashboardEditorDialog extends StatelessWidget {
  const DashboardEditorDialog({
    required this.language,
    required this.title,
    required this.editing,
    required this.onApply,
    required this.children,
    this.layout = DashboardEditorLayout.compact,
    this.titleField,
    this.hasPreview = true,
    this.busy = false,
    super.key,
  });

  final String language;
  final String title;
  final bool editing;
  final VoidCallback? onApply;
  final List<Widget> children;
  final DashboardEditorLayout layout;
  final Widget? titleField;
  final bool hasPreview;
  final bool busy;

  bool get _compact => layout == DashboardEditorLayout.compact;
  bool get _chart => layout == DashboardEditorLayout.chart;
  String _t(String ru, String en) => localized(language, ru, en);

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final content = Column(
      mainAxisSize: _compact ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _compact ? 16 : 10,
      children: [_header(context), ...children, _actions(context)],
    );
    final surface = WorkspaceSurface(
      opacity: modalFillOpacity,
      padding: EdgeInsets.all(layout.padding),
      child: _compact ? SingleChildScrollView(child: content) : content,
    );
    return Theme(
      data: dashboardEditorTheme(context),
      child: Dialog(
        insetPadding: EdgeInsets.all(_compact ? 16 : 14),
        constraints: BoxConstraints(maxWidth: layout.maxWidth),
        backgroundColor: Colors.transparent,
        child: _compact
            ? surface
            : SizedBox(
                width: _chart && !hasPreview ? 780 : layout.maxWidth,
                height: _chart
                    ? (height * .94).clamp(240, 1000)
                    : (height * .92).clamp(240, 900),
                child: surface,
              ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_compact) return Text(title, style: text.titleLarge);
    final header = Row(
      children: [
        Expanded(
          child: _chart
              ? Semantics(
                  header: true,
                  child: Text(title, style: text.headlineSmall),
                )
              : Text(title, style: const TextStyle(fontSize: 24)),
        ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: _t('Закрыть', 'Close'),
          onPressed: busy ? null : () => Navigator.pop(context),
        ),
      ],
    );
    if (titleField == null) return header;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        header,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: titleField,
          ),
        ),
      ],
    );
  }

  Widget _actions(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: 8,
    runSpacing: _compact ? 6 : 8,
    children: [
      if (editing)
        CatalogButton(
          label: _compact
              ? _t('Удалить', 'Remove')
              : _t('Удалить плитку', 'Remove tile'),
          icon: Icons.delete_outline,
          hint: _compact ? 'delete' : null,
          danger: true,
          onPressed: busy
              ? null
              : () => Navigator.pop<DashboardTileEdit>(context, (
                  tile: null,
                  remove: true,
                )),
        ),
      if (_compact)
        CatalogButton(
          label: _t('Отмена', 'Cancel'),
          icon: Icons.close,
          hint: 'button-close',
          onPressed: () => Navigator.pop(context),
        ),
      CatalogButton(
        label: _chart && !editing
            ? _t('Добавить', 'Add')
            : _t('Применить', 'Apply'),
        icon: Icons.check,
        hint: _compact ? 'save-layout' : null,
        primary: true,
        busy: busy,
        onPressed: busy ? null : onApply,
      ),
    ],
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
