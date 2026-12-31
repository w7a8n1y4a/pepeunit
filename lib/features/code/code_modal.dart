import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app_scope.dart';
import '../../hive/bevel.dart';
import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../hive/marks.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_selection.dart';
import 'code_highlight.dart';
import 'code_view.dart';

/// Opens read-only text, with an optional confirmation on the modal bar.
Future<bool> showCodeText(
  BuildContext context, {
  required String title,
  required Color color,
  required String text,
  CodeLanguage language = CodeLanguage.plain,
  String? confirmLabel,
  bool destructive = false,
}) async {
  final model = AppScope.of(context);
  final confirmed = await showGeneralDialog<bool>(
    context: context,
    transitionDuration: Duration.zero,
    barrierColor: Colors.transparent,
    pageBuilder: (dialog, _, _) => AppScope(
      model: model,
      child: CodeModal(
        title: title,
        color: color,
        onClose: () => Navigator.of(dialog).pop(),
        copy: () => text,
        text: text,
        stackActions: confirmLabel != null,
        actions: confirmLabel == null
            ? null
            : (font) => [
                CodeWordButton(
                  label: confirmLabel,
                  font: font,
                  color: addColor,
                  destructive: destructive,
                  onTap: () => Navigator.of(dialog).pop(true),
                  hint: 'button-confirm',
                ),
              ],
        body: (_, layout) => CodeView(layout: layout!, language: language),
      ),
    ),
  );
  return confirmed ?? false;
}

/// The one frame for every panel that shows text or code: logs, storage,
/// values, editors, notices. Change its look here and every panel follows.
///
/// - Title at the upper left. The tools stand at the upper right in a fixed
///   order: [actions], download, copy, close.
/// - The body takes the rest and scrolls when the text is long. A panel that
///   knows its text hands it as [text] and shrinks to it; [rows] does the
///   same for a list; without either the body fills the screen.
/// - Notes stand under the body. In a workspace, an error stands above it.
/// - A tap outside closes the panel when [barrierCloses] allows.
class CodeModal extends StatelessWidget {
  const CodeModal({
    required this.title,
    required this.color,
    required this.copy,
    required this.body,
    this.onClose,
    this.text,
    this.rows,
    this.actions,
    this.intro,
    this.strip,
    this.footer,
    this.onDownload,
    this.downloading = false,
    this.note,
    this.noteColor = errorColor,
    this.noteLines = 2,
    this.noteBelowBody = false,
    this.minFont = 12,
    this.minCodeFont = 11,
    this.barrierCloses = true,
    this.stackActions = false,
    this.fullPage = false,
    this.embedded = false,
    this.fitText = false,
    this.fitBody = false,
    super.key,
  }) : assert(embedded || onClose != null),
       assert(!fitText || (embedded && text != null && !fitBody)),
       assert(!fitBody || embedded);

  final String title;
  final Color color;
  final VoidCallback? onClose;

  /// What the copy mark puts on the clipboard, read when it is tapped.
  final String Function() copy;

  /// The body. It gets the code font and, with [text], the layout of that
  /// text at the width the body has.
  final Widget Function(double codeFont, CodeLayout? layout) body;

  /// The text the body shows or edits. The panel is as tall as its wrapped
  /// rows, up to the screen.
  final String? text;

  /// Row count of a body that is not [text]. A row is one line of code.
  final int? rows;

  /// Words and chips before the marks, such as Save or a level filter.
  final List<Widget> Function(double font)? actions;

  /// An optional row between the header tools and the quick inserts.
  final Widget Function(double font)? intro;

  /// A row of its own under the bar, for quick inserts such as examples. It
  /// scrolls sideways. Hidden when null.
  final List<Widget> Function(double font)? strip;

  /// A row of its own under the body, above the note, for the one action the
  /// text asks for, such as Update. Hidden when null.
  final List<Widget> Function(double font)? footer;

  /// The download mark. Hidden when null.
  final VoidCallback? onDownload;
  final bool downloading;
  final String? note;
  final Color noteColor;

  /// Lines the note keeps in view. A longer note scrolls.
  final int noteLines;
  final bool noteBelowBody;
  final double minFont;
  final double minCodeFont;
  final bool barrierCloses;

  /// Many actions: on a narrow screen they take a row under the title, so
  /// the title keeps its place.
  final bool stackActions;

  /// Uses the work area for an editor or a longer read.
  final bool fullPage;

  /// Shows the panel inside an existing workspace with its own navigation.
  final bool embedded;

  /// Grow an embedded reader to its measured text, up to the viewport height.
  final bool fitText;

  /// Let an embedded body size itself up to the available viewport height.
  final bool fitBody;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final workspace = fullPage || embedded;
        final margin = embedded
            ? 0.0
            : fullPage
            ? (size.width < 600 ? 12.0 : 24.0)
            : min(size.width, size.height) * 0.06;
        final fitted = fitText || fitBody;
        final shown = note?.trim() ?? '';
        final errorNotice =
            embedded && shown.isNotEmpty && noteColor == errorColor;
        final noticeAbove = errorNotice && !noteBelowBody;
        final stacked = stackActions && size.width < 640;
        final noteRows = fitted && shown.isEmpty
            ? 0.0
            : 1.25 * noteLines +
                  (errorNotice || embedded && noteBelowBody ? 1 : 0);
        final barRows =
            (stacked ? 2 : 1) +
            (intro == null ? 0 : 1) +
            (strip == null ? 0 : 0.8) +
            (footer == null ? 0 : 1);
        const rowScale = 2.35;
        const gapScale = 0.35;
        const topInset = 0.6;
        final chromeScale =
            topInset + barRows * rowScale + 2 * gapScale + noteRows + 1;
        final preferredFont = max(minFont, size.shortestSide * 0.018);
        final font = fitted
            ? min(preferredFont, size.height / (chromeScale + 1))
            : preferredFont;
        final codeFont = max(minCodeFont, font * 0.72);
        final rowH = font * rowScale;
        final gap = font * gapScale;
        final noteH = font * noteRows;
        final noteStyle = TextStyle(
          color: errorNotice ? Colors.white : noteColor,
          fontFamily: uiFontOf(context),
          fontSize: font,
          decoration: TextDecoration.none,
        );
        final noteText = Text(
          shown,
          maxLines: noteLines > 2 ? null : 2,
          overflow: noteLines > 2 ? null : TextOverflow.ellipsis,
          style: noteStyle,
        );
        final noticeBody = Align(
          alignment: AlignmentDirectional.topStart,
          child: noteLines > 2
              ? SingleChildScrollView(
                  child: SizedBox(width: double.infinity, child: noteText),
                )
              : noteText,
        );
        final notice = SizedBox(
          height: noteH,
          child: errorNotice
              ? WorkspaceSurface(
                  isError: true,
                  padding: EdgeInsets.all(font / 2),
                  child: Semantics(liveRegion: true, child: noticeBody),
                )
              : noticeBody,
        );
        final introH = intro == null ? 0.0 : rowH;
        final stripH = strip == null ? 0.0 : rowH * 0.8;
        final chrome = font * chromeScale;
        final maxH = max(chrome + font * 4, size.height - margin * 2);
        final bodyWidth = size.width - margin * 2 - font * 1.4;
        final layout = text == null
            ? null
            : CodeLayout.of(
                context,
                text: text!,
                fontSize: codeFont,
                width: bodyWidth - codeBarRoom,
              );
        final wanted = layout != null
            ? max(layout.total, layout.lineHeight * 4) + 8
            : rows != null
            ? max(4, rows!) * codeTextScalerOf(context).scale(codeFont) * 1.35 +
                  font * 0.4
            : maxH - chrome;
        final bodyH = wanted.clamp(font * 4, maxH - chrome).toDouble();
        final height = fitText
            ? min(size.height, chrome + layout!.total.ceilToDouble())
            : workspace
            ? maxH
            : (chrome + bodyH).clamp(chrome + font * 4, maxH).toDouble();
        final tools = Row(
          children: [
            ...?actions?.call(font),
            if (onDownload != null)
              _DownloadMark(
                label: localized(language, 'Скачать', 'Download'),
                extent: font * 2.2,
                busy: downloading,
                onTap: onDownload!,
              ),
            _CopyMark(
              text: copy,
              label: localized(language, 'Скопировать', 'Copy'),
              extent: font * 2.2,
            ),
            if (!embedded) ...[
              SizedBox(width: font * 0.2),
              CodeCloseMark(
                label: fullPage
                    ? localized(language, 'Назад', 'Back')
                    : localized(language, 'Закрыть', 'Close'),
                extent: font * 2.2,
                onTap: onClose!,
                back: fullPage,
              ),
            ],
          ],
        );
        final padding = EdgeInsets.fromLTRB(
          font,
          font * topInset,
          font * 0.4,
          font,
        );
        final pane = Column(
          mainAxisSize: fitBody ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: rowH,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFFFFFFFF),
                        fontFamily: uiFontOf(context),
                        fontSize: font * 1.55,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  if (!stacked) _scrolling(tools),
                ],
              ),
            ),
            if (stacked)
              SizedBox(
                height: rowH,
                width: double.infinity,
                child: _scrolling(tools),
              ),
            if (noticeAbove) notice,
            if (intro != null)
              SizedBox(
                height: introH,
                width: double.infinity,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: intro!(font),
                ),
              ),
            if (strip != null)
              SizedBox(
                height: stripH,
                width: double.infinity,
                child: _scrolling(Row(children: strip!(font))),
              ),
            SizedBox(height: gap),
            Flexible(
              fit: fitBody ? FlexFit.loose : FlexFit.tight,
              child: body(codeFont, layout),
            ),
            SizedBox(height: gap),
            if (footer != null)
              SizedBox(
                height: rowH,
                width: double.infinity,
                child: _scrolling(Row(children: footer!(font))),
              ),
            if (!noticeAbove && noteH > 0) notice,
          ],
        );
        if (fitBody) {
          return WorkspaceSelection(
            WorkspaceSurface(padding: padding, child: pane),
          );
        }
        final content = Stack(
          children: [
            if (!workspace)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (barrierCloses) onClose!();
                  },
                ),
              ),
            Positioned(
              left: margin,
              top: margin,
              right: margin,
              height: height,
              child: BevelFrame(
                color: workspace ? workspaceBorder : color,
                width: workspace ? 1 : max(1.4, font * 0.12),
                radius: workspace ? 8 : font,
                child: GrainBox(
                  tile: cellGrain,
                  opacity: workspace ? 0.84 : modalFillOpacity,
                  child: Padding(padding: padding, child: pane),
                ),
              ),
            ),
          ],
        );
        final panel = WorkspaceSelection(content);
        if (fitText) return SizedBox(height: height, child: panel);
        if (!fullPage || embedded) return panel;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) onClose!();
          },
          child: panel,
        );
      },
    );
  }

  Widget _scrolling(Widget tools) =>
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: tools);
}

/// A word on a modal bar. While [busy] a spinner stands before it and the
/// label keeps its color.
class CodeWordButton extends StatelessWidget {
  /// Every word on a bar is this many times the modal font.
  static const scale = 1.4;

  const CodeWordButton({
    required this.label,
    required this.font,
    required this.onTap,
    required this.hint,
    this.color = const Color(0xFFFFFFFF),
    this.enabled = true,
    this.busy = false,
    this.destructive = false,
    super.key,
  });

  final String label;
  final double font;
  final VoidCallback onTap;
  final String hint;
  final Color color;
  final bool enabled;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final foreground = destructive && enabled
        ? sceneBackground
        : enabled || busy
        ? color
        : hexMuted;
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: font * 0.45),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            SizedBox(
              width: font * scale * 0.8,
              height: font * scale * 0.8,
              child: CircularProgressIndicator(
                strokeWidth: max(1.5, font * scale * 0.8 * 0.14),
                valueColor: AlwaysStoppedAnimation<Color>(foreground),
              ),
            ),
            SizedBox(width: font * 0.4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontFamily: uiFontOf(context),
              fontSize: font * scale,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
    return HintTarget(
      id: hint,
      title: label,
      color: destructive ? errorColor : color,
      preferHintOnText: true,
      child: HoverPop(
        enabled: enabled,
        child: Semantics(
          button: true,
          enabled: enabled,
          label: label,
          child: GestureDetector(
            onTap: enabled ? onTap : null,
            behavior: HitTestBehavior.opaque,
            child: destructive && enabled
                ? WorkspaceSurface(
                    color: errorColor,
                    grain: workspaceDangerButtonGrain,
                    opacity: .94,
                    padding: EdgeInsets.symmetric(vertical: font * 0.25),
                    child: content,
                  )
                : content,
          ),
        ),
      ),
    );
  }
}

/// A word that filters, lit while on.
class CodeChip extends StatelessWidget {
  const CodeChip({
    required this.label,
    required this.on,
    required this.font,
    required this.color,
    required this.onTap,
    required this.hint,
    super.key,
  });

  final String label;
  final bool on;
  final double font;
  final Color color;
  final VoidCallback onTap;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return HintTarget(
      id: hint,
      title: label,
      color: color,
      child: HoverPop(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: font * 0.35),
              child: Text(
                label,
                textScaler: codeTextScalerOf(context),
                style: codeTextStyle(
                  context,
                  font * 0.95,
                  color: on ? color : hexMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long a modal button keeps its spinner at least. A fast answer would
/// otherwise end it before a frame is drawn.
const _spinnerMin = Duration(milliseconds: 600);

/// Waits out what is left of the minimum spinner time since [watch] started.
Future<void> holdSpinner(Stopwatch watch) async {
  final left = _spinnerMin - watch.elapsed;
  if (left > Duration.zero) await Future<void>.delayed(left);
}

/// A square mark with the shared hover and semantics.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.label,
    required this.extent,
    required this.onTap,
    required this.hint,
    required this.child,
  });

  final String label;
  final double extent;
  final VoidCallback? onTap;
  final String hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return HintTarget(
      id: hint,
      title: label,
      color: const Color(0xFFFFFFFF),
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: HoverPop(
            child: SizedBox(width: extent, height: extent, child: child),
          ),
        ),
      ),
    );
  }
}

class CodeBackMark extends StatelessWidget {
  const CodeBackMark({
    required this.label,
    required this.extent,
    required this.onTap,
    this.iconExtent,
    this.hint = 'button-doc-back',
    super.key,
  });

  final String label;
  final double extent;
  final double? iconExtent;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Mark(
    label: label,
    extent: extent,
    onTap: onTap,
    hint: hint,
    child: Center(
      child: SvgPicture.asset(
        'assets/icons/actions/back.svg',
        width: iconExtent ?? extent,
        height: iconExtent ?? extent,
      ),
    ),
  );
}

/// The close mark of a panel bar.
class CodeCloseMark extends StatelessWidget {
  const CodeCloseMark({
    required this.label,
    required this.extent,
    required this.onTap,
    this.iconExtent,
    this.back = false,
    super.key,
  });

  final String label;
  final double extent;
  final double? iconExtent;
  final bool back;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EscapeTarget(
      kind: EscapeKind.close,
      onEscape: onTap,
      child: back
          ? CodeBackMark(
              label: label,
              extent: extent,
              onTap: onTap,
              iconExtent: iconExtent,
              hint: 'button-close',
            )
          : _Mark(
              label: label,
              extent: extent,
              onTap: onTap,
              hint: 'button-close',
              child: Center(
                child: SvgPicture.asset(
                  'assets/icons/actions/close.svg',
                  width: iconExtent ?? extent,
                  height: iconExtent ?? extent,
                ),
              ),
            ),
    );
  }
}

/// Copy mark. It turns green for a moment after the text lands on the
/// clipboard.
class _CopyMark extends StatefulWidget {
  const _CopyMark({
    required this.text,
    required this.label,
    required this.extent,
  });

  final String Function() text;
  final String label;
  final double extent;

  @override
  State<_CopyMark> createState() => _CopyMarkState();
}

class _CopyMarkState extends State<_CopyMark> {
  Timer? _reset;
  var _copied = false;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text()));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return _Mark(
      label: widget.label,
      extent: widget.extent,
      onTap: _copy,
      hint: 'button-copy',
      child: CustomPaint(
        painter: CopyMarkPainter(
          _copied ? const Color(0xFF4CAF50) : const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

/// Download mark. A spinner takes its place while the file is made.
class _DownloadMark extends StatelessWidget {
  const _DownloadMark({
    required this.label,
    required this.extent,
    required this.onTap,
    required this.busy,
  });

  final String label;
  final double extent;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return _Mark(
      label: label,
      extent: extent,
      onTap: busy ? null : onTap,
      hint: 'button-download',
      child: busy
          ? Padding(
              padding: EdgeInsets.all(extent * 0.26),
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFFFFF)),
              ),
            )
          : const CustomPaint(painter: _DownloadPainter()),
    );
  }
}

class _DownloadPainter extends CustomPainter {
  const _DownloadPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width;
    final h = size.height;
    canvas.drawLine(
      Offset(w * 0.5, h * 0.14),
      Offset(w * 0.5, h * 0.58),
      paint,
    );
    canvas.drawLine(Offset(w * 0.28, h * 0.4), Offset(w * 0.5, h * 0.6), paint);
    canvas.drawLine(Offset(w * 0.72, h * 0.4), Offset(w * 0.5, h * 0.6), paint);
    final tray = Path()
      ..moveTo(w * 0.18, h * 0.72)
      ..lineTo(w * 0.18, h * 0.88)
      ..lineTo(w * 0.82, h * 0.88)
      ..lineTo(w * 0.82, h * 0.72);
    canvas.drawPath(tray, paint);
  }

  @override
  bool shouldRepaint(covariant _DownloadPainter oldDelegate) => false;
}
