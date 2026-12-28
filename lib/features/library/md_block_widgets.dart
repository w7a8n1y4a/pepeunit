part of 'md_view.dart';

/// A table wider than the view scrolls sideways under its own bar.
class _WideTable extends StatefulWidget {
  const _WideTable({
    required this.table,
    required this.accent,
    required this.font,
  });

  final Table table;
  final Color accent;
  final double font;

  @override
  State<_WideTable> createState() => _WideTableState();
}

class _WideTableState extends State<_WideTable> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Plate(
      border: widget.accent.withValues(alpha: 0.55),
      fill: const Color(0x55000000),
      font: widget.font,
      child: LayoutBuilder(
        builder: (context, constraints) => Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 14),
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: widget.table,
            ),
          ),
        ),
      ),
    );
  }
}

/// A panel of a text: a [BevelFrame] with a fill under its content.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.border,
    required this.fill,
    required this.font,
    required this.child,
  });

  final Color border;
  final Color fill;
  final double font;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BevelFrame(
      color: border,
      radius: font * 0.75,
      fill: fill,
      child: child,
    );
  }
}

/// A line that fades out to the right.
class _Fade extends StatelessWidget {
  const _Fade({required this.color, required this.height});

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

/// The mark that copies an address: two links of a chain. A tap puts [link]
/// on the clipboard and the mark turns green for a moment. It is not part of
/// a selection.
class CopyLinkMark extends StatefulWidget {
  const CopyLinkMark({
    required this.link,
    required this.width,
    required this.height,
    this.label = '',
    this.hint = 'button-copy-link',
    super.key,
  });

  final String Function() link;
  final double width;
  final double height;
  final String label;
  final String hint;

  @override
  State<CopyLinkMark> createState() => _CopyLinkMarkState();
}

class _CopyLinkMarkState extends State<CopyLinkMark> {
  var _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.link()));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final extent = min(24.0, min(widget.width, widget.height) * 0.8);
    final tint = Color.lerp(_ink, libraryColor, .62)!;
    final label = widget.label.isEmpty
        ? phrase(AppScope.of(context).vault.language, {
            'ru': 'Скопировать ссылку',
            'en': 'Copy link',
          })
        : widget.label;
    return HintTarget(
      id: widget.hint,
      title: label,
      color: libraryColor,
      child: SelectionContainer.disabled(
        child: Semantics(
          button: true,
          label: label,
          onTap: _copy,
          excludeSemantics: true,
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: TextButton(
              onPressed: _copy,
              style: TextButton.styleFrom(
                foregroundColor: tint,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              child: CustomPaint(
                size: Size.square(extent),
                painter: LinkMarkPainter(_copied ? addColor : tint),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pointy-top hexagon, the mark of the cells, used as a bullet and a
/// heading sign.
class _HexMark extends StatelessWidget {
  const _HexMark({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HexMarkPainter(color),
    );
  }
}

class _HexMarkPainter extends CustomPainter {
  const _HexMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final path = Path();
    for (var k = 0; k < 6; k++) {
      final angle = (-90 + 60 * k) * pi / 180;
      final x = r + r * cos(angle);
      final y = r + r * sin(angle);
      if (k == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _HexMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Quote extends StatelessWidget {
  const _Quote({required this.font, required this.children});

  final double font;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(left: font * 0.9),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: hexMuted, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: font * 0.5),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// `:::info`, `:::tip`, `:::warning`, `:::danger`, and a folded `:::details`.
class _Admonition extends StatefulWidget {
  const _Admonition({
    required this.font,
    required this.color,
    required this.kind,
    required this.title,
    required this.folded,
    required this.children,
  });

  final double font;
  final Color color;
  final MdAdmonitionKind kind;
  final String title;
  final bool folded;
  final List<Widget> children;

  @override
  State<_Admonition> createState() => _AdmonitionState();
}

class _AdmonitionState extends State<_Admonition> {
  late var _open = !widget.folded;

  @override
  Widget build(BuildContext context) {
    final font = widget.font;
    final language = AppScope.of(context).vault.language;
    // A title the text did not write is the Russian name of the kind.
    final name = widget.title == admonitionTitle(widget.kind, 'ru')
        ? admonitionTitle(widget.kind, language)
        : widget.title;
    final title = Text(
      name,
      style: TextStyle(
        color: widget.color,
        fontFamily: _bodyFamily,
        fontSize: font * 0.95,
        decoration: TextDecoration.none,
      ),
    );
    return _Plate(
      border: widget.color,
      // The tint over the scene color, 85% opaque: the mosaic shows faintly
      // through, the text stays readable.
      fill: Color.alphaBlend(
        widget.color.withValues(alpha: 0.16),
        sceneBackground,
      ).withValues(alpha: 0.85),
      font: font,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          font * 1.1,
          font * 0.75,
          font * 1.1,
          font * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.folded)
              HintTarget(
                id: 'doc-details',
                title: name,
                color: widget.color,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _open = !_open),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Row(
                      children: [
                        Text(
                          _open ? '▾ ' : '▸ ',
                          style: TextStyle(color: widget.color, fontSize: font),
                        ),
                        Expanded(child: title),
                      ],
                    ),
                  ),
                ),
              )
            else
              Row(
                children: [
                  SelectionContainer.disabled(
                    child: Padding(
                      padding: EdgeInsets.only(right: font * 0.5),
                      child: _HexMark(color: widget.color, size: font * 0.55),
                    ),
                  ),
                  Expanded(child: title),
                ],
              ),
            if (_open)
              for (final child in widget.children) ...[
                SizedBox(height: font * 0.55),
                child,
              ],
          ],
        ),
      ),
    );
  }
}
