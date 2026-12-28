part of 'md_view.dart';

class _MdRow extends StatefulWidget {
  const _MdRow({
    required this.block,
    required this.font,
    required this.accent,
    required this.canOpen,
    required this.onOpen,
    required this.resolveImage,
    required this.remoteDiagrams,
    required this.bevelImages,
    required this.keys,
    required this.linkOf,
    required this.ranges,
    required this.first,
    required this.current,
    required this.matchKey,
  });

  final MdBlock block;
  final double font;
  final Color accent;
  final bool Function(String url) canOpen;
  final void Function(String url) onOpen;
  final MdImageResolver? resolveImage;
  final bool remoteDiagrams;
  final bool bevelImages;
  final Map<String, GlobalKey> keys;
  final String Function(String slug)? linkOf;
  final Map<String, List<ArticleRange>>? ranges;
  final int first;
  final int current;
  final GlobalKey? matchKey;

  @override
  State<_MdRow> createState() => _MdRowState();
}

class _MdRowState extends State<_MdRow> {
  final _recognizers = <GestureRecognizer>[];
  late Widget _content;

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void didUpdateWidget(_MdRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block != widget.block ||
        oldWidget.font != widget.font ||
        oldWidget.accent != widget.accent ||
        oldWidget.canOpen != widget.canOpen ||
        oldWidget.resolveImage != widget.resolveImage ||
        oldWidget.remoteDiagrams != widget.remoteDiagrams ||
        oldWidget.bevelImages != widget.bevelImages ||
        oldWidget.keys != widget.keys ||
        oldWidget.linkOf != widget.linkOf ||
        oldWidget.ranges != widget.ranges ||
        oldWidget.first != widget.first ||
        oldWidget.current != widget.current ||
        oldWidget.matchKey != widget.matchKey) {
      _render();
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _render() {
    _disposeRecognizers();
    _content = _Blocks(
      font: widget.font,
      accent: widget.accent,
      canOpen: widget.canOpen,
      onOpen: (url) => widget.onOpen(url),
      resolveImage: widget.resolveImage,
      remoteDiagrams: widget.remoteDiagrams,
      bevelImages: widget.bevelImages,
      keys: widget.keys,
      recognizers: _recognizers,
      linkOf: widget.linkOf,
      ranges: widget.ranges,
      first: widget.first,
      current: widget.current,
      matchKey: widget.matchKey,
    ).row(widget.block);
  }

  @override
  Widget build(BuildContext context) => _content;
}

/// How far under the baseline a link's underline stands, in font sizes. The
/// descenders of OpenGost end at 0.18.
const _underlineDrop = 0.2;

/// Turns blocks into widgets. One builder serves one build of a document;
/// the links it makes are kept in [recognizers] for the view to release.
class _Blocks {
  _Blocks({
    required this.font,
    required this.accent,
    required this.canOpen,
    required this.onOpen,
    required this.resolveImage,
    required this.remoteDiagrams,
    required this.bevelImages,
    required this.keys,
    required this.recognizers,
    this.linkOf,
    required this.ranges,
    required int first,
    required this.current,
    this.matchKey,
  }) : _nextMatch = first;

  final double font;
  final Color accent;
  final bool Function(String url) canOpen;
  final void Function(String url) onOpen;
  final MdImageResolver? resolveImage;
  final bool remoteDiagrams;
  final bool bevelImages;
  final Map<String, GlobalKey> keys;
  final List<GestureRecognizer> recognizers;
  final String Function(String slug)? linkOf;
  final Map<String, List<ArticleRange>>? ranges;
  final int current;
  final GlobalKey? matchKey;

  int _nextMatch;
  late final _activePaint = Paint()..color = accent.withValues(alpha: 0.75);
  late final _passivePaint = Paint()..color = accent.withValues(alpha: 0.3);

  /// True once the current match has been drawn into the spans being built:
  /// the text that holds it takes [matchKey].
  var _hit = false;

  /// The spans for a piece of text: the text itself, or pieces of it with
  /// the matches marked. The current match is stronger than the others.
  List<InlineSpan> _lit(String text, [TextStyle? style]) {
    final hits = ranges?[text];
    if (hits == null || hits.isEmpty) {
      return [TextSpan(text: text, style: style)];
    }
    final out = <InlineSpan>[];
    var from = 0;
    for (final range in hits) {
      if (range.start > from) {
        out.add(
          TextSpan(text: text.substring(from, range.start), style: style),
        );
      }
      final mine = _nextMatch++ == current;
      if (mine) _hit = true;
      out.add(
        TextSpan(
          text: text.substring(range.start, range.end),
          style: (style ?? const TextStyle()).merge(
            TextStyle(
              background: mine ? _activePaint : _passivePaint,
              color: mine ? const Color(0xFF000000) : null,
            ),
          ),
        ),
      );
      from = range.end;
    }
    if (from < text.length) {
      out.add(TextSpan(text: text.substring(from), style: style));
    }
    return out;
  }

  /// [text] with the key of the current match, when the spans just built
  /// hold it.
  Widget _found(Widget text) {
    if (!_hit) return text;
    _hit = false;
    return KeyedSubtree(key: matchKey, child: text);
  }

  double get code => font * 0.82;

  double get gutter => linkOf == null ? 0 : font * mdGutter;

  /// A block of the document's own list. Under a heading with a copy mark
  /// the mark stands in the gutter; every other block leaves the gutter empty,
  /// so the text lines up.
  Widget row(MdBlock block) {
    final built = this.block(block, top: true);
    if (gutter == 0 || _marked(block)) return built;
    return Padding(
      padding: EdgeInsets.only(left: gutter),
      child: built,
    );
  }

  bool _marked(MdBlock block) =>
      linkOf != null &&
      block is MdHeading &&
      block.level >= 2 &&
      block.level <= 4;

  /// True while the spans of a link are built.
  var _inLink = false;

  /// The color of the block being built when it has its own, a `:::` block.
  Color? _tint;

  /// The color a code span is marked with: the block's, or the section's.
  Color get tint => _tint ?? accent;

  TextStyle get body => TextStyle(
    color: _bodyInk,
    fontFamily: _bodyFamily,
    fontSize: font,
    height: 1.55,
    decoration: TextDecoration.none,
  );

  Widget block(MdBlock block, {TextStyle? style, bool top = false}) {
    final base = style ?? body;
    switch (block) {
      case MdHeading():
        return _heading(block, marked: top && _marked(block));
      case MdParagraph():
        return _found(
          Text.rich(
            TextSpan(children: spans(block.inlines, base)),
            style: base,
          ),
        );
      case MdListBlock():
        return _list(block, base);
      case MdCodeBlock():
        if (remoteDiagrams && block.language == 'mermaid') {
          return _Diagram(block, code, accent);
        }
        return _CodeBlock(block: block, font: code, accent: accent);
      case MdQuote():
        return _Quote(
          font: font,
          children: [
            for (final inner in block.blocks)
              this.block(inner, style: base.copyWith(color: _quoteInk)),
          ],
        );
      case MdAdmonition():
        final outer = _tint;
        final color = admonitionColor(block.kind);
        _tint = color;
        final built = [for (final child in block.blocks) this.block(child)];
        _tint = outer;
        return _Admonition(
          font: font,
          color: color,
          kind: block.kind,
          title: block.title,
          folded: block.kind == MdAdmonitionKind.details,
          children: built,
        );
      case MdTable():
        return _table(block);
      case MdImage():
        final image = (resolveImage ?? markdownNetworkImage)(block.url);
        return image == null
            ? const SizedBox.shrink()
            : _Picture(
                image: image,
                alt: block.alt,
                font: font,
                bevel: bevelImages,
              );
      case MdVideo():
        return _Video(video: block, font: font, accent: accent);
      case MdRule():
        return _Fade(color: accent, height: 1);
    }
  }

  Widget _heading(MdHeading heading, {required bool marked}) {
    const scale = [2.0, 1.55, 1.25, 1.1, 1.0, 0.95];
    final key = keys.putIfAbsent(heading.slug, GlobalKey.new);
    final level = heading.level;
    final size = font * scale[level - 1];
    final style = body.copyWith(
      fontSize: size,
      height: 1.25,
      color: level == 1 || level == 3 ? accent : _ink,
    );
    final text = _found(
      Text.rich(
        TextSpan(children: spans(heading.inlines, style)),
        style: style,
      ),
    );
    Widget content;
    switch (level) {
      case 1:
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            text,
            SizedBox(height: font * 0.55),
            _Fade(color: accent, height: 2),
          ],
        );
      case 2:
        content = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SelectionContainer.disabled(
              child: Padding(
                padding: EdgeInsets.only(right: font * 0.6),
                child: _HexMark(color: accent, size: size * 0.52),
              ),
            ),
            Expanded(child: text),
          ],
        );
      default:
        content = text;
    }
    final link = linkOf;
    if (marked && link != null) {
      // The mark stands in the gutter, level with the first line.
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CopyLinkMark(
            link: () => link(heading.slug),
            width: gutter,
            height: size * 1.25,
          ),
          Expanded(child: content),
        ],
      );
    }
    return KeyedSubtree(key: key, child: content);
  }

  Widget _list(MdListBlock list, TextStyle base) {
    final marker = font * (list.ordered ? 1.9 : 1.1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < list.items.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == list.items.length - 1 ? 0 : font * 0.45,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: marker,
                  child: SelectionContainer.disabled(
                    child: list.ordered
                        ? Text(
                            '${list.start + i}.',
                            textAlign: TextAlign.right,
                            style: base.copyWith(color: accent),
                          )
                        : Padding(
                            // The hex sits on the middle of the first line.
                            padding: EdgeInsets.only(
                              top: font * 0.75 - font * 0.2,
                              right: font * 0.2,
                            ),
                            child: Align(
                              alignment: Alignment.centerRight,
                              heightFactor: 1,
                              child: _HexMark(color: accent, size: font * 0.4),
                            ),
                          ),
                  ),
                ),
                SizedBox(width: font * 0.55),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var b = 0; b < list.items[i].length; b++) ...[
                        if (b > 0) SizedBox(height: font * 0.5),
                        block(list.items[i][b], style: base),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _table(MdTable table) {
    final cellStyle = body.copyWith(fontSize: font * 0.92, height: 1.35);
    Widget cell(List<MdInline> inlines, MdAlign align, {bool head = false}) {
      final style = head ? cellStyle.copyWith(color: accent) : cellStyle;
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: font * 24),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: font * 0.8,
            vertical: font * 0.55,
          ),
          child: _found(
            Text.rich(
              TextSpan(children: spans(inlines, style)),
              style: style,
              textAlign: switch (align) {
                MdAlign.left => TextAlign.left,
                MdAlign.center => TextAlign.center,
                MdAlign.right => TextAlign.right,
              },
            ),
          ),
        ),
      );
    }

    return _WideTable(
      accent: accent,
      font: font,
      table: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(
          horizontalInside: BorderSide(color: accent.withValues(alpha: 0.18)),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.16)),
            children: [
              for (var c = 0; c < table.header.length; c++)
                cell(table.header[c], table.aligns[c], head: true),
            ],
          ),
          for (var r = 0; r < table.rows.length; r++)
            TableRow(
              decoration: r.isOdd
                  ? const BoxDecoration(color: Color(0x0AFFFFFF))
                  : null,
              children: [
                for (var c = 0; c < table.rows[r].length; c++)
                  cell(table.rows[r][c], table.aligns[c]),
              ],
            ),
        ],
      ),
    );
  }

  /// [spans] with [recognizer] on every span that holds words.
  List<InlineSpan> _tappable(
    List<InlineSpan> spans,
    GestureRecognizer recognizer,
  ) {
    return [
      for (final span in spans)
        if (span is TextSpan)
          TextSpan(
            text: span.text,
            style: span.style,
            recognizer: span.recognizer ?? recognizer,
            mouseCursor: SystemMouseCursors.click,
            children: span.children == null
                ? null
                : _tappable(span.children!, recognizer),
          )
        else
          span,
    ];
  }

  /// Inline spans over [style]. A live link keeps its recognizer in
  /// [recognizers].
  List<InlineSpan> spans(List<MdInline> inlines, TextStyle style) {
    final out = <InlineSpan>[];
    for (final inline in inlines) {
      switch (inline) {
        case MdText():
          out.addAll(_lit(inline.text));
        case MdBreak():
          out.add(const TextSpan(text: '\n'));
        case MdCodeSpan():
          // The words keep the font and the size of the text around them.
          final size = style.fontSize ?? font;
          // The pad is a no-break space of the same font (0.353 of the size
          // in OpenGost), narrowed to a fifth of a letter, so the mark reaches
          // past the first and the last letter and has the same height as the
          // words.
          final pad = TextSpan(
            text: '\u00A0',
            style: TextStyle(letterSpacing: -size * 0.153),
          );
          out.add(
            TextSpan(
              style: TextStyle(
                color: _inLink ? _ink : Color.lerp(_ink, tint, 0.22),
                // A flat box has sharp corners and stops on the last pixel.
                // A blurred one is soft at the edge and round at the corners.
                background: Paint()
                  ..color = tint.withValues(alpha: 0.15)
                  ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.1),
                // In a link the words are drawn by the shadow of the link,
                // which a code span does not take.
                shadows: _inLink ? const [] : null,
                decoration: _inLink ? TextDecoration.none : null,
              ),
              children: [pad, ..._lit(inline.code), pad],
            ),
          );
        case MdMarked():
          final inner = spans(inline.children, style);
          switch (inline.mark) {
            case MdMark.bold:
              out.add(
                TextSpan(
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _inLink ? null : _ink,
                  ),
                  children: inner,
                ),
              );
            case MdMark.italic:
              out.add(
                TextSpan(
                  style: const TextStyle(fontStyle: FontStyle.italic),
                  children: inner,
                ),
              );
            case MdMark.strike:
              out.add(
                TextSpan(
                  style: const TextStyle(
                    decoration: TextDecoration.lineThrough,
                  ),
                  children: inner,
                ),
              );
          }
        case MdInlineImage():
          out.add(
            TextSpan(
              style: _inLink ? null : TextStyle(color: accent),
              children: _lit(inline.label),
            ),
          );
        case MdLink():
          final wasInLink = _inLink;
          _inLink = true;
          final inner = spans(inline.children, style);
          _inLink = wasInLink;
          if (!canOpen(inline.url)) {
            // A term the client has no page for is plain text, not a dead link.
            out.add(TextSpan(children: inner));
            break;
          }
          final recognizer = TapGestureRecognizer()
            ..onTap = () => onOpen(inline.url);
          recognizers.add(recognizer);
          out.add(
            TextSpan(
              // OpenGost puts its underline on the baseline, through the
              // letters. The words are drawn as their own shadow, lifted by
              // the drop, and the line stays where the font puts it: under
              // the descenders.
              style: TextStyle(
                color: const Color(0x00000000),
                shadows: [
                  Shadow(
                    color: accent,
                    offset: Offset(
                      0,
                      -(style.fontSize ?? font) * _underlineDrop,
                    ),
                  ),
                ],
                decoration: TextDecoration.underline,
                decorationColor: accent,
              ),
              // A tap is read by the innermost span under the finger, so the
              // recognizer sits on the words, not on the wrapper.
              children: _tappable(inner, recognizer),
            ),
          );
      }
    }
    return out;
  }
}
