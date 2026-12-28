import 'markdown.dart';

/// A find in the open text: the words typed and the match that is current.
/// The view marks every match and scrolls to the current one.
class MdFind {
  const MdFind(this.query, this.current);

  final String query;

  /// Place of the current match among all of them, from zero.
  final int current;

  @override
  bool operator ==(Object other) =>
      other is MdFind && other.query == query && other.current == current;

  @override
  int get hashCode => Object.hash(query, current);
}

/// Lower case, with `й` and `ё` taken for `и` and `е`, so a query and a text
/// that spell a word differently still meet. The result is as long as
/// [text], so a place in one is a place in the other.
String foldText(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final lower = text[i].toLowerCase();
    out.write(switch (lower) {
      'й' => 'и',
      'ё' => 'е',
      _ => lower.length == 1 ? lower : text[i],
    });
  }
  return out.toString();
}

/// Where [query] stands in [text], for the find in an open article: the
/// same letters, case and `й`/`ё` aside, anywhere inside a word, one after
/// the other and never overlapping. [query] is as [foldText] makes it. Set
/// [folded] when [text] already went through the same normalization.
List<({int start, int end})> findRanges(
  String text,
  String query, {
  bool folded = false,
}) {
  if (query.isEmpty) return const [];
  final haystack = folded ? text : foldText(text);
  var at = haystack.indexOf(query);
  if (at < 0) return const [];
  final out = <({int start, int end})>[];
  while (at >= 0) {
    out.add((start: at, end: at + query.length));
    at = haystack.indexOf(query, at + query.length);
  }
  return out;
}

Iterable<String> _inlineTexts(List<MdInline> inlines) sync* {
  for (final inline in inlines) {
    switch (inline) {
      case MdText():
        yield inline.text;
      case MdCodeSpan():
        yield inline.code;
      case MdInlineImage():
        yield inline.label;
      case MdMarked(:final children) || MdLink(:final children):
        yield* _inlineTexts(children);
      case MdBreak():
        break;
    }
  }
}

Iterable<String> _blockTexts(MdBlock block) sync* {
  switch (block) {
    case MdHeading(:final inlines) || MdParagraph(:final inlines):
      yield* _inlineTexts(inlines);
    case MdTable():
      for (final cell in block.cells) {
        yield* _inlineTexts(cell);
      }
    default:
      break;
  }
}

typedef ArticleRange = ({int start, int end});

class ArticleMatches {
  const ArticleMatches._(this._at, this.firstIn, this.ranges);

  final List<int> _at;
  int get count => _at.length;
  final Map<int, int> firstIn;
  final Map<String, List<ArticleRange>> ranges;

  int? blockOf(int match) =>
      match >= 0 && match < _at.length ? _at[match] : null;
}

/// Visits the same text fragments in the same order as the renderer, without
/// laying out any blocks or creating spans and tap recognizers to count them.
class ArticleFindIndex {
  ArticleFindIndex(MdDoc doc) {
    final folded = <String, String>{};
    _rows = [
      for (final block in doc.blocks)
        [
          for (final nested in block.subtree)
            for (final text in _blockTexts(nested))
              (text, folded.putIfAbsent(text, () => foldText(text))),
        ],
    ];
  }

  late final List<List<(String, String)>> _rows;

  ArticleMatches find(String textQuery) {
    final query = foldText(textQuery);
    final at = <int>[];
    final firstIn = <int, int>{};
    final ranges = <String, List<ArticleRange>>{};
    for (final (index, row) in _rows.indexed) {
      final first = at.length;
      for (final (text, folded) in row) {
        final count = ranges
            .putIfAbsent(text, () => findRanges(folded, query, folded: true))
            .length;
        for (var i = 0; i < count; i++) {
          at.add(index);
        }
      }
      if (first < at.length) firstIn[index] = first;
    }
    return ArticleMatches._(at, firstIn, ranges);
  }
}
