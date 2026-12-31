part of 'md_view.dart';

/// A fenced block: language and copy on top, numbered colored lines under
/// them. Lines do not wrap; a wide block scrolls sideways.
class _CodeBlock extends StatefulWidget {
  const _CodeBlock({
    required this.block,
    required this.font,
    required this.accent,
  });

  final MdCodeBlock block;
  final double font;
  final Color accent;

  @override
  State<_CodeBlock> createState() => _CodeBlockState();
}

final _codeBlockTokens = Expando<List<List<CodeToken>>>();

class _CodeBlockState extends State<_CodeBlock> {
  final _scroll = ScrollController();
  var _copied = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.block.code));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final font = widget.font;
    final copyWord = phrase(AppScope.of(context).vault.language, {
      'ru': 'Скопировать',
      'en': 'Copy',
    });
    final block = widget.block;
    final tokens = _codeBlockTokens[block] ??= codeTokens(
      block.code,
      codeLanguageOfFence(block.language),
    );
    final style = codeTextStyle(context, font);
    final scaler = codeTextScalerOf(context);
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final extent = font * 1.8;
    return _Plate(
      border: widget.accent.withValues(alpha: 0.55),
      fill: const Color(0x80000000),
      font: font,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: extent,
            padding: EdgeInsets.only(left: font * 0.8),
            color: widget.accent.withValues(alpha: 0.16),
            child: Row(
              children: [
                Expanded(
                  child: SelectionContainer.disabled(
                    child: Text(
                      block.language.isEmpty ? 'text' : block.language,
                      textScaler: scaler,
                      style: style.copyWith(
                        fontSize: font * 0.9,
                        color: widget.accent,
                      ),
                    ),
                  ),
                ),
                HintTarget(
                  id: 'button-copy',
                  title: copyWord,
                  color: widget.accent,
                  child: Semantics(
                    button: true,
                    label: copyWord,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _copy,
                      child: HoverPop(
                        child: SizedBox(
                          width: extent,
                          height: extent,
                          child: Padding(
                            padding: EdgeInsets.all(extent * 0.2),
                            child: CustomPaint(
                              painter: CopyMarkPainter(
                                _copied ? addColor : _ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(
                top: font * 0.5,
                bottom: font * 0.5 + 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The numbers and the lines are one text each, not one
                  // widget per line: every row has the height of the strut,
                  // so they stay level.
                  SelectionContainer.disabled(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: font * 0.5,
                        right: font * 0.7,
                      ),
                      child: Text(
                        [for (var i = 0; i < tokens.length; i++) '${i + 1}']
                            .join('\n'),
                        textAlign: TextAlign.right,
                        textScaler: scaler,
                        softWrap: false,
                        strutStyle: strut,
                        style: style.copyWith(color: hexMuted),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(right: font),
                    child: Text.rich(
                      TextSpan(
                        style: style,
                        children: [
                          for (var i = 0; i < tokens.length; i++) ...[
                            ...codeLineSpans(tokens[i], style),
                            if (i < tokens.length - 1)
                              const TextSpan(text: '\n'),
                          ],
                        ],
                      ),
                      strutStyle: strut,
                      textScaler: scaler,
                      softWrap: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
