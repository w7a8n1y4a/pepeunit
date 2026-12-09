import 'dart:math';

import 'package:flutter/material.dart';

import '../../hive/hint.dart';
import '../../library/library.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'library_theme.dart';

class DocSidebar extends StatefulWidget {
  const DocSidebar({
    required this.rows,
    required this.expanded,
    required this.article,
    required this.language,
    required this.wide,
    required this.onOpen,
    required this.onToggle,
    super.key,
  });

  final List<({DocNode node, int depth})> rows;
  final Set<String> expanded;
  final String? article;
  final String language;
  final bool wide;
  final ValueChanged<DocNode> onOpen;
  final ValueChanged<DocNode> onToggle;

  @override
  State<DocSidebar> createState() => _DocSidebarState();
}

class _DocSidebarState extends State<DocSidebar> {
  final _scroll = ScrollController();
  static const _lineHeight = 1.05;
  var _extent = 0.0;

  @override
  void didUpdateWidget(DocSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.article != oldWidget.article) _reveal();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || widget.article == null) return;
      final index = widget.rows.indexWhere(
        (row) => row.node.path == widget.article,
      );
      if (index < 0) return;
      final position = _scroll.position;
      final top = _extent * index;
      final viewport = position.viewportDimension;
      if (top >= position.pixels &&
          top + _extent <= position.pixels + viewport) {
        return;
      }
      _scroll.jumpTo(
        (top - (viewport - _extent) / 2).clamp(0.0, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final extent = max(
      widget.wide ? 34.0 : 42.0,
      MediaQuery.textScalerOf(context).scale(docNavigationFontSize) *
              _lineHeight *
              2 +
          4,
    );
    if (extent != _extent) {
      _extent = extent;
      _reveal();
    }
    final indexes = {
      for (final (index, row) in widget.rows.indexed) row.node.id: index,
    };
    return ListView.builder(
      controller: _scroll,
      primary: false,
      padding: EdgeInsets.zero,
      itemExtent: extent,
      itemCount: widget.rows.length,
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? indexes[key.value] : null,
      itemBuilder: (context, index) {
        final (node: node, :depth) = widget.rows[index];
        return _DocRow(
          key: ValueKey(node.id),
          node: node,
          depth: depth,
          language: widget.language,
          selected: node.path != null && node.path == widget.article,
          expanded: widget.expanded.contains(node.id),
          onOpen: () => widget.onOpen(node),
          onToggle: () => widget.onToggle(node),
        );
      },
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.node,
    required this.depth,
    required this.language,
    required this.selected,
    required this.expanded,
    required this.onOpen,
    required this.onToggle,
    super.key,
  });

  final DocNode node;
  final int depth;
  final String language;
  final bool selected;
  final bool expanded;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  static const _shape = BeveledRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
  );

  @override
  Widget build(BuildContext context) {
    final branch = node.isGroup;
    final link = node.path != null;
    final color = selected
        ? libraryColor
        : branch && depth == 0
        ? Colors.white
        : workspaceSecondary;
    final arrow = Icon(
      expanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
      size: 18,
      color: branch && depth == 0 ? libraryColor : workspaceSecondary,
    );
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      shape: _shape,
    );
    final title = Text(
      node.text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: docNavigationFontSize,
        height: _DocSidebarState._lineHeight,
        fontWeight: branch || selected ? FontWeight.w700 : FontWeight.w400,
      ),
    );

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(min(depth, 4) * 12.0, 1, 0, 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (branch && link)
            HintTarget(
              id: 'doc-group',
              title: node.text,
              color: libraryColor,
              child: SizedBox(
                width: 30,
                child: TextButton(
                  style: buttonStyle,
                  onPressed: onToggle,
                  child: Semantics(
                    expanded: expanded,
                    label: expanded
                        ? localized(
                            language,
                            'Свернуть раздел ${node.text}',
                            'Collapse section ${node.text}',
                          )
                        : localized(
                            language,
                            'Раскрыть раздел ${node.text}',
                            'Expand section ${node.text}',
                          ),
                    child: arrow,
                  ),
                ),
              ),
            ),
          Expanded(
            child: HintTarget(
              id: link ? 'doc-article' : 'doc-group',
              title: node.text,
              color: libraryColor,
              child: TextButton(
                onPressed: link ? onOpen : onToggle,
                style: buttonStyle,
                child: Semantics(
                  selected: selected ? true : null,
                  expanded: branch && !link ? expanded : null,
                  child: Row(
                    spacing: 6,
                    children: [
                      if (branch && !link) arrow,
                      if (!branch)
                        Icon(
                          Icons.description_outlined,
                          size: 14,
                          color: color,
                        ),
                      Expanded(child: title),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
