import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/fonts.dart';
import '../../navigation/browser_tab.dart';
import '../workspace/workspace_page.dart';
import 'network_row_avatar.dart';

typedef NetworkDirectoryEntry = ({
  String key,
  String title,
  Uint8List? image,
  String? location,
  VoidCallback? open,
  String detail,
  WorkspaceStatusTone? detailTone,
  String status,
  WorkspaceStatusTone statusTone,
});

class NetworkDirectoryTable extends StatelessWidget {
  const NetworkDirectoryTable({
    required this.headings,
    required this.entries,
    required this.icon,
    required this.hint,
    this.additionalColumn,
    super.key,
  });

  final (String name, String detail, String status) headings;
  final List<NetworkDirectoryEntry> entries;
  final String icon;
  final String hint;
  final ({
    String heading,
    ({String label, Widget child}) Function(int index) cell,
  })?
  additionalColumn;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    child: Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final wide =
              bounds.maxWidth >=
              (additionalColumn == null ? 560 : 760) *
                  layoutTextScalerOf(context).scale(14) /
                  14;
          final (name, detail, status) = headings;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                DefaultTextStyle.merge(
                  style: workspaceTableHeading,
                  child: _line(
                    _heading(name),
                    _heading(detail),
                    _heading(status),
                    extra: additionalColumn == null
                        ? null
                        : _heading(additionalColumn!.heading),
                  ),
                ),
              for (final (index, entry) in entries.indexed) ...[
                if (wide || index > 0)
                  const Divider(height: 1, color: workspaceBorder),
                _entry(entry, index, wide: wide),
              ],
            ],
          );
        },
      ),
    ),
  );

  Widget _heading(String label) => Semantics(header: true, child: Text(label));

  Widget _entry(NetworkDirectoryEntry entry, int index, {required bool wide}) {
    final extra = additionalColumn?.cell(index);
    final avatar = NetworkRowAvatar(size: 48, image: entry.image, icon: icon);
    final open = entry.open;
    final title = Text(entry.title, style: workspaceTableTitle);
    final detail = entry.detailTone == null
        ? Text(entry.detail, style: const TextStyle(color: workspaceSecondary))
        : WorkspaceStatusText(
            label: entry.detail,
            tone: entry.detailTone!,
            compact: true,
          );
    final status = WorkspaceStatusText(
      label: entry.status,
      tone: entry.statusTone,
      compact: true,
    );
    return BrowserTabTarget(
      key: ValueKey(entry.key),
      location: entry.location,
      child: HintTarget(
        id: hint,
        title: entry.title,
        color: hexMuted,
        preferHintOnText: true,
        child: Semantics(
          label: entry.title,
          value: [entry.detail, entry.status, ?extra?.label].join(' · '),
          link: open != null,
          onTap: open,
          excludeSemantics: true,
          child: InkWell(
            onTap: open,
            child: wide
                ? _line(
                    Row(
                      spacing: 12,
                      children: [
                        avatar,
                        Expanded(child: title),
                      ],
                    ),
                    detail,
                    status,
                    extra: extra?.child,
                    showArrow: open != null,
                  )
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      spacing: 12,
                      children: [
                        avatar,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              title,
                              ?extra?.child,
                              WorkspaceTableDetails(
                                detail: detail,
                                status: status,
                              ),
                            ],
                          ),
                        ),
                        if (open != null) _arrow else const SizedBox(width: 18),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  static const _arrow = Icon(
    Icons.chevron_right,
    size: 18,
    color: workspaceSecondary,
  );

  Widget _line(
    Widget title,
    Widget detail,
    Widget status, {
    Widget? extra,
    bool showArrow = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      spacing: 12,
      children: [
        Expanded(flex: 4, child: title),
        if (extra != null) Expanded(flex: 4, child: extra),
        Expanded(
          flex: 2,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: detail,
          ),
        ),
        Expanded(
          flex: 2,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: status,
          ),
        ),
        if (showArrow) _arrow else const SizedBox(width: 18),
      ],
    ),
  );
}
