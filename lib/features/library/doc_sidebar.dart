import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../hive/hint.dart';
import '../../library/library.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'library_theme.dart';

// Each guide indicates whether this level continues below the row.
typedef _TreeRow = ({DocNode node, List<bool> guides});

Iterable<_TreeRow> _visibleRows(
  List<DocNode> nodes,
  Set<String> expanded, [
  List<bool>? ancestors,
]) sync* {
  for (final (index, node) in nodes.indexed) {
    final guides = ancestors == null
        ? const <bool>[]
        : [...ancestors, index < nodes.length - 1];
    yield (node: node, guides: guides);
    if (node.isGroup && expanded.contains(node.id)) {
      yield* _visibleRows(node.items, expanded, guides);
    }
  }
}

class DocSidebar extends StatefulWidget {
  DocSidebar({
    required List<DocNode> nodes,
    required this.expanded,
    required this.article,
    required this.language,
    required this.wide,
    required this.onOpen,
    required this.onToggle,
    super.key,
  }) : _rows = _visibleRows(nodes, expanded).toList();

  final List<_TreeRow> _rows;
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
      final index = widget._rows.indexWhere(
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
    ).ceilToDouble();
    if (extent != _extent) {
      _extent = extent;
      _reveal();
    }
    final indexes = {
      for (final (index, row) in widget._rows.indexed) row.node.id: index,
    };
    return ListView.builder(
      controller: _scroll,
      primary: false,
      padding: EdgeInsets.zero,
      itemExtent: extent,
      itemCount: widget._rows.length,
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? indexes[key.value] : null,
      itemBuilder: (context, index) {
        final (:node, :guides) = widget._rows[index];
        return _DocRow(
          key: ValueKey(node.id),
          node: node,
          guides: guides,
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

class _TreeGuides extends CustomPainter {
  const _TreeGuides(this.guides);

  static const indent = 24.0;
  final List<bool> guides;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF57575F)
      ..strokeWidth = 1;
    final middle = (size.height / 2).floor() + .5;
    for (final (level, continues) in guides.indexed) {
      // Align the stem with the center of the parent folder.
      final x = level * indent + 16.5;
      final elbow = level == guides.length - 1;
      if (continues || elbow) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, continues ? size.height : middle),
          paint,
        );
      }
      if (elbow) {
        canvas.drawLine(Offset(x, middle), Offset(size.width, middle), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TreeGuides oldDelegate) =>
      !listEquals(guides, oldDelegate.guides);
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.node,
    required this.guides,
    required this.language,
    required this.selected,
    required this.expanded,
    required this.onOpen,
    required this.onToggle,
    super.key,
  });

  final DocNode node;
  final List<bool> guides;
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
    final accent = Color.lerp(libraryColor, Colors.white, .34)!;
    final color = selected
        ? accent
        : branch
        ? Colors.white
        : workspaceSecondary;
    final asset = switch ((branch, expanded)) {
      (false, _) => 'file',
      (true, true) => 'folder_open',
      (true, false) => 'folder',
    };
    final iconColor = branch ? (expanded ? accent : libraryColor) : color;
    final icon = SizedBox.square(
      dimension: 20,
      child: Center(
        child: SvgPicture.asset(
          'assets/icons/objects/$asset.svg',
          width: branch ? 20 : 16,
          height: branch ? 20 : 16,
          excludeFromSemantics: true,
          colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
        ),
      ),
    );
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: color,
      backgroundColor: selected ? libraryColor.withValues(alpha: .16) : null,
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
      style: const TextStyle(
        fontSize: docNavigationFontSize,
        height: _DocSidebarState._lineHeight,
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (guides.isNotEmpty)
          CustomPaint(
            size: Size(guides.length * _TreeGuides.indent, 0),
            painter: _TreeGuides(guides),
          ),
        if (branch && link)
          HintTarget(
            id: 'doc-group',
            title: node.text,
            color: libraryColor,
            child: SizedBox(
              width: 36,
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
                  child: icon,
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
                    if (!branch || !link) icon,
                    Expanded(child: title),
                    if (branch && !link)
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_down
                            : Icons.chevron_right,
                        size: 18,
                        color: workspaceSecondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
