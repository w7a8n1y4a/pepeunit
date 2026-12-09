import 'package:flutter/material.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../library/doc_search.dart';
import '../../library/library.dart';
import '../../locale/languages.dart';
import 'library_theme.dart';
import 'search_panel.dart';

/// The search of the documentation, the way the local search of VitePress
/// looks: a panel over the page with a field on top and the places found
/// under it. A hit is the article and the heading, with the words of the
/// query marked in both and in a piece of the text.
///
/// - Typing searches at once. Up and Down move along the hits, Enter opens
///   the one that is lit, Escape closes the panel. A pointer lights the hit
///   it moves over.
/// - A tap on a hit, or Enter, calls [onOpen] with its section; the panel
///   does not close itself, the owner does.
/// - A tap outside the panel calls [onClose].
class DocSearchPanel extends StatefulWidget {
  const DocSearchPanel({
    required this.tree,
    required this.language,
    required this.font,
    required this.onOpen,
    required this.onClose,
    super.key,
  });

  final DocsTree tree;
  final String language;

  /// Size of the text of a hit. The rest follows it.
  final double font;
  final void Function(DocSection section) onOpen;
  final VoidCallback onClose;

  @override
  State<DocSearchPanel> createState() => _DocSearchPanelState();
}

class _DocSearchPanelState extends State<DocSearchPanel> {
  late var _index = DocSearchIndex.prepare(widget.tree);
  var _terms = const <String>[];
  final _rowText = <DocHit, ({String title, String label, Widget text})>{};

  @override
  void didUpdateWidget(DocSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tree != widget.tree) {
      _index = DocSearchIndex.prepare(widget.tree);
    }
    if (oldWidget.tree != widget.tree || oldWidget.font != widget.font) {
      _rowText.clear();
    }
  }

  List<DocHit> _search(DocSearchIndex? index, String text) {
    _terms = queryTerms(text);
    _rowText.clear();
    return index?.searchTerms(_terms) ?? const [];
  }

  Widget _row(DocHit hit, bool lit, VoidCallback onHover, VoidCallback onTap) {
    final font = widget.font;
    final row = _rowText.putIfAbsent(hit, () {
      final section = hit.section;
      final parts = [section.article.title, ...section.trail, ?section.heading];
      return (
        title: parts.join(' › '),
        label: parts.join(', '),
        text: _HitText(
          section: section,
          parts: parts,
          terms: _terms,
          font: font,
        ),
      );
    });
    return HintTarget(
      id: 'doc-result',
      title: row.title,
      color: libraryColor,
      child: SearchRowFrame(
        font: font,
        lit: lit,
        label: row.label,
        verticalPad: 0.35,
        onHover: onHover,
        onTap: onTap,
        child: row.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    return FutureBuilder<DocSearchIndex>(
      future: _index,
      builder: (context, snapshot) => SearchPanel<DocHit>(
        font: widget.font,
        rowExtent: 5.4,
        fieldLabel: localized(
          language,
          'Поиск по документации',
          'Search the documentation',
        ),
        closeLabel: localized(language, 'Закрыть поиск', 'Close search'),
        loadingLabel: snapshot.connectionState == ConnectionState.done
            ? null
            : localized(language, 'Подготовка поиска', 'Preparing search'),
        search: (text) => _search(snapshot.data, text),
        emptyText: (asked) => snapshot.hasError
            ? localized(
                language,
                'Не удалось подготовить поиск',
                'Could not prepare search',
              )
            : asked.isEmpty
            ? localized(
                language,
                'Введите слова из статьи',
                'Type words from an article',
              )
            : localized(
                language,
                'Ничего не найдено по запросу «$asked»',
                'No results for “$asked”',
              ),
        rowBuilder: (_, hit, lit, onHover, onTap) =>
            _row(hit, lit, onHover, onTap),
        onPick: (hit) => widget.onOpen(hit.section),
        onClose: widget.onClose,
      ),
    );
  }
}

/// The text of [text] with the [ranges] marked.
List<TextSpan> _marked(
  String text,
  List<String> terms,
  TextStyle base,
  Color mark,
) {
  final ranges = markRanges(text, terms);
  if (ranges.isEmpty) return [TextSpan(text: text, style: base)];
  final marked = base.copyWith(
    color: mark,
    backgroundColor: mark.withValues(alpha: 0.16),
  );
  final spans = <TextSpan>[];
  var at = 0;
  for (final range in ranges) {
    if (range.start > at) {
      spans.add(TextSpan(text: text.substring(at, range.start), style: base));
    }
    spans.add(
      TextSpan(text: text.substring(range.start, range.end), style: marked),
    );
    at = range.end;
  }
  if (at < text.length) {
    spans.add(TextSpan(text: text.substring(at), style: base));
  }
  return spans;
}

/// One hit: the article and the headings over the place on the first line,
/// a piece of the text on the second.
class _HitText extends StatelessWidget {
  const _HitText({
    required this.section,
    required this.parts,
    required this.terms,
    required this.font,
  });

  final DocSection section;
  final List<String> parts;
  final List<String> terms;
  final double font;

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    for (var i = 0; i < parts.length; i++) {
      final last = i == parts.length - 1;
      if (i > 0) {
        spans.add(TextSpan(text: '  ›  ', style: searchStyle(font, hexMuted)));
      }
      spans.addAll(
        _marked(
          parts[i],
          terms,
          searchStyle(
            font * 1.05,
            last ? const Color(0xFFFFFFFF) : hexMuted,
            height: 1.25,
          ),
          libraryColor,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(children: spans),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (section.text.isNotEmpty) ...[
          SizedBox(height: font * 0.25),
          Text.rich(
            TextSpan(
              children: _marked(
                section.excerpt(terms),
                terms,
                searchStyle(font * 0.88, hexMuted, height: 1.25),
                libraryColor,
              ),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}
