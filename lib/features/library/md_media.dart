part of 'md_view.dart';

/// Where a rendered diagram comes from. The service gets the diagram text in
/// the address and answers with a picture. Point this at your own server to
/// keep the text inside.
const mermaidRenderer = 'https://mermaid.ink/img/';

String mermaidUrl(String code) {
  final encoded = base64Url.encode(utf8.encode(code)).replaceAll('=', '');
  return '$mermaidRenderer$encoded?type=png&theme=dark&bgColor=14161B';
}

ImageProvider<Object>? markdownNetworkImage(String url) =>
    url.startsWith('http://') || url.startsWith('https://')
    ? NetworkImage(url)
    : null;

/// A picture that opens full screen on a tap.
class _Picture extends StatelessWidget {
  const _Picture({
    required this.image,
    required this.alt,
    required this.font,
    required this.bevel,
  });

  final ImageProvider<Object> image;
  final String alt;
  final double font;
  final bool bevel;

  @override
  Widget build(BuildContext context) {
    return _Zoomable(
      image: image,
      alt: alt,
      font: font,
      child: Image(
        image: image,
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        frameBuilder: bevel
            ? (context, child, frame, loaded) => frame == null
                  ? child
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: ClipPath.shape(
                        shape: const BeveledRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: child,
                      ),
                    )
            : null,
        errorBuilder: (context, error, stack) =>
            _Missing(label: alt, font: font),
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : SizedBox(
                height: font * 4,
                child: Center(
                  child: SizedBox(
                    width: font * 1.6,
                    height: font * 1.6,
                    child: const CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Missing extends StatelessWidget {
  const _Missing({required this.label, required this.font});

  final String label;
  final double font;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: font * 3,
      alignment: Alignment.centerLeft,
      padding: EdgeInsets.symmetric(horizontal: font),
      decoration: BoxDecoration(
        border: Border.all(color: hexMuted.withValues(alpha: 0.5)),
      ),
      child: Text(
        label.isEmpty
            ? phrase(AppScope.of(context).vault.language, {
                'ru': 'Изображение недоступно',
                'en': 'The image is not available',
              })
            : label,
        style: TextStyle(
          color: hexMuted,
          fontFamily: _bodyFamily,
          fontSize: font * 0.9,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// Opens the image over the whole screen, where it can be pinched and dragged.
class _Zoomable extends StatelessWidget {
  const _Zoomable({
    required this.image,
    required this.alt,
    required this.font,
    required this.child,
  });

  final ImageProvider<Object> image;
  final String alt;
  final double font;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return HintTarget(
      id: 'doc-image',
      title: alt,
      color: hexMuted,
      child: MouseRegion(
        cursor: SystemMouseCursors.zoomIn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showGeneralDialog<void>(
            context: context,
            barrierDismissible: true,
            barrierLabel: phrase(AppScope.of(context).vault.language, {
              'ru': 'Закрыть',
              'en': 'Close',
            }),
            barrierColor: const Color(0xE6000000),
            pageBuilder: (dialog, _, _) => Material(
              type: MaterialType.transparency,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(dialog).pop(),
                child: InteractiveViewer(
                  maxScale: 8,
                  child: Center(
                    child: Image(
                      image: image,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stack) =>
                          _Missing(label: alt, font: font),
                    ),
                  ),
                ),
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// A diagram drawn by the [mermaidRenderer]. When the picture does not come,
/// the diagram text is shown as code.
class _Diagram extends StatelessWidget {
  const _Diagram(this.block, this.font, this.accent);

  final MdCodeBlock block;
  final double font;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final fallback = _CodeBlock(block: block, font: font, accent: accent);
    final url = mermaidUrl(block.code);
    return _Zoomable(
      image: NetworkImage(url),
      alt: 'mermaid',
      font: font,
      child: Container(
        color: const Color(0xFF14161B),
        padding: EdgeInsets.all(font * 0.6),
        child: Image.network(
          url,
          fit: BoxFit.scaleDown,
          errorBuilder: (context, error, stack) => fallback,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : SizedBox(
                  height: font * 6,
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A YouTube preview. A tap opens the video in the browser or the app.
class _Video extends StatelessWidget {
  const _Video({required this.video, required this.font, required this.accent});

  final MdVideo video;
  final double font;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final watch = phrase(AppScope.of(context).vault.language, {
      'ru': 'Смотреть видео',
      'en': 'Watch the video',
    });
    return HintTarget(
      id: 'doc-video',
      title: watch,
      color: accent,
      child: Semantics(
        button: true,
        label: watch,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openVideo(video),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: max(240, font * 36)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      video.preview,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) =>
                          const ColoredBox(color: Color(0xFF14161B)),
                    ),
                    const ColoredBox(color: Color(0x55000000)),
                    Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: accent, width: 3),
                          color: const Color(0x99000000),
                        ),
                        child: SizedBox(
                          width: font * 3.6,
                          height: font * 3.6,
                          child: CustomPaint(painter: _PlayPainter(accent)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef VideoOpener = void Function(MdVideo video);

/// What a video preview does on a tap. Tests replace it.
VideoOpener videoOpener = (video) => launchExternal(Uri.parse(video.url));

void _openVideo(MdVideo video) => videoOpener(video);

class _PlayPainter extends CustomPainter {
  const _PlayPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.40, h * 0.30)
      ..lineTo(w * 0.72, h * 0.50)
      ..lineTo(w * 0.40, h * 0.70)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PlayPainter oldDelegate) =>
      oldDelegate.color != color;
}
