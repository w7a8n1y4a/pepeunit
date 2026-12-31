import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ViewportOffset;
import 'package:flutter/services.dart' show TextInputFormatter;

import '../../hive/hex_scene.dart';
import '../../locale/fonts.dart';
import '../line_selection.dart';
import '../workspace/workspace_selection.dart';
import 'code_highlight.dart';
import 'editor_text_field.dart';

TextStyle codeTextStyle(
  BuildContext context,
  double fontSize, {
  Color color = const Color(0xFFFFFFFF),
}) {
  return TextStyle(
    color: color,
    fontFamily: codeFontOf(context),
    fontSize: fontSize,
    letterSpacing: 0,
    height: 1.35,
    decoration: TextDecoration.none,
  );
}

/// The field keeps room for the caret: gap 1 plus cursor width 2. The view
/// keeps it too, so a text wraps the same way in both.
const _caretRoom = 3.0;

/// Right edge a code body leaves free for the scroll bar, so the bar never
/// covers text. [CodeLayout] measures without it.
const codeBarRoom = 14.0;

/// Wrapped row heights of a text at a width. The panel measures once and
/// hands the result to its view or editor, so a keystroke lays the text out
/// one time, not once for the frame and once for the body.
class CodeLayout {
  CodeLayout._({
    required this.text,
    required this.style,
    required this.strut,
    required this.width,
    required this.scaler,
    required this.lines,
    required this.heights,
    required this.lineHeight,
    required this.gutterWidth,
  });

  static CodeLayout? _last;

  /// The layout of [text] at [width]. The last one is reused while its
  /// inputs stay the same.
  static CodeLayout of(
    BuildContext context, {
    required String text,
    required double fontSize,
    required double width,
  }) {
    final scaler = codeTextScalerOf(context);
    final style = codeTextStyle(context, fontSize);
    final last = _last;
    if (last != null &&
        last.style == style &&
        last.width == width &&
        last.scaler == scaler &&
        last.text == text) {
      return last;
    }
    return _last = _measure(text, style, width, scaler);
  }

  static CodeLayout _measure(
    String text,
    TextStyle style,
    double width,
    TextScaler scaler,
  ) {
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final mono =
        style.fontFamily == 'JetBrains Mono' || style.fontFamily == 'Fira Code';
    // Reserve enough room for the widest digit in a proportional face.
    final painter = TextPainter(
      text: TextSpan(
        text: mono ? '0' : '0\n1\n2\n3\n4\n5\n6\n7\n8\n9',
        style: style,
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      strutStyle: strut,
    )..layout();
    final lineHeight = painter.preferredLineHeight;
    final cell = painter.width;
    final lines = text.split('\n');
    final gutterWidth = cell * lines.length.toString().length + style.fontSize!;
    final available = max(1.0, width - gutterWidth - _caretRoom);
    final columns = mono ? (available / cell).floor() : 0;
    final heights = <double>[];
    for (final line in lines) {
      // Plain ASCII in a monospace face wraps by count. Anything else is
      // measured, because a fallback glyph has its own width.
      if (line.isEmpty || (line.length <= columns && _plain(line))) {
        heights.add(lineHeight);
        continue;
      }
      painter.text = TextSpan(text: line, style: style);
      painter.layout(maxWidth: available);
      heights.add(max(lineHeight, painter.height));
    }
    painter.dispose();
    return CodeLayout._(
      text: text,
      style: style,
      strut: strut,
      width: width,
      scaler: scaler,
      lines: lines,
      heights: heights,
      lineHeight: lineHeight,
      gutterWidth: gutterWidth,
    );
  }

  static bool _plain(String line) {
    for (final unit in line.codeUnits) {
      if (unit < 0x20 || unit > 0x7E) return false;
    }
    return true;
  }

  final String text;
  final TextStyle style;
  final StrutStyle strut;
  double get fontSize => style.fontSize!;
  final double width;
  final TextScaler scaler;
  final List<String> lines;
  final List<double> heights;
  final double lineHeight;
  final double gutterWidth;

  double get total => heights.fold(0.0, (sum, h) => sum + h);
}

/// Thin visible bars, one look for every code body.
class CodeScrollbar extends StatelessWidget {
  const CodeScrollbar({
    required this.controller,
    required this.child,
    super.key,
  });

  final ScrollController controller;
  final Widget child;

  static final _theme = ScrollbarThemeData(
    thumbVisibility: const WidgetStatePropertyAll(true),
    trackVisibility: const WidgetStatePropertyAll(true),
    thickness: const WidgetStatePropertyAll(8),
    radius: const Radius.circular(4),
    thumbColor: const WidgetStatePropertyAll(Color(0xFF8A8A92)),
    trackColor: const WidgetStatePropertyAll(Color(0xFF2C2C32)),
    trackBorderColor: const WidgetStatePropertyAll(Color(0x00000000)),
  );

  @override
  Widget build(BuildContext context) {
    return ScrollbarTheme(
      data: _theme,
      child: Scrollbar(controller: controller, child: child),
    );
  }
}

class _CodeLineList extends ListView {
  _CodeLineList({
    required super.controller,
    required super.padding,
    required super.itemCount,
    required super.itemBuilder,
    super.itemExtentBuilder,
    super.reverse,
    super.shrinkWrap,
  }) : super.builder();

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset offset,
    AxisDirection axisDirection,
    List<Widget> slivers,
  ) {
    // Inside the scrollable, the delegate sees each row separately.
    return LineSelection(
      child: super.buildViewport(context, offset, axisDirection, slivers),
    );
  }
}

/// Line number column cell of one row.
Widget _number(int line, CodeLayout layout, {Color ink = hexMuted}) {
  return SizedBox(
    width: layout.gutterWidth,
    child: SelectionContainer.disabled(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: EdgeInsets.only(right: layout.fontSize * 0.7),
          child: Text(
            '$line',
            textScaler: layout.scaler,
            softWrap: false,
            strutStyle: layout.strut,
            style: layout.style.copyWith(color: ink),
          ),
        ),
      ),
    ),
  );
}

/// Read-only code: line numbers, syntax color, long lines wrap. A text that
/// does not fit scrolls. Selecting skips the numbers.
class CodeView extends StatefulWidget {
  const CodeView({
    required this.layout,
    this.language = CodeLanguage.auto,
    super.key,
  });

  final CodeLayout layout;
  final CodeLanguage language;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  final _scroll = ScrollController();
  late List<List<CodeToken>> _tokens = _tokenize();

  List<List<CodeToken>> _tokenize() =>
      codeTokens(widget.layout.text, widget.language);

  @override
  void didUpdateWidget(CodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout.text != widget.layout.text ||
        oldWidget.language != widget.language) {
      _tokens = _tokenize();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final style = layout.style;
    return CodeScrollbar(
      controller: _scroll,
      child: WorkspaceSelection(
        _CodeLineList(
          controller: _scroll,
          padding: const EdgeInsets.only(right: codeBarRoom),
          itemCount: layout.lines.length,
          itemExtentBuilder: (index, _) => layout.heights[index],
          itemBuilder: (context, index) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _number(index + 1, layout),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: _caretRoom),
                  child: Text.rich(
                    TextSpan(
                      style: style,
                      children:
                          layout.lines.length > 1 && layout.lines[index].isEmpty
                          ? const [TextSpan(text: LineSelection.blankLine)]
                          : codeLineSpans(_tokens[index], style),
                    ),
                    textScaler: layout.scaler,
                    strutStyle: layout.strut,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editable code with the same numbers and wrap as [CodeView].
class CodeEditor extends StatefulWidget {
  const CodeEditor({
    required this.controller,
    required this.layout,
    required this.onChanged,
    this.errorLine,
    this.lineMessages = const {},
    this.fieldKey,
    this.onKeyEvent,
    this.inputFormatters,
    this.readOnly = false,
    super.key,
  });

  final TextEditingController controller;

  /// Layout of the controller's current text.
  final CodeLayout layout;
  final int? errorLine;
  final Map<int, String> lineMessages;
  final GlobalKey<EditorTextFieldState>? fieldKey;
  final FocusOnKeyEventCallback? onKeyEvent;
  final List<TextInputFormatter>? inputFormatters;
  final bool readOnly;
  final VoidCallback onChanged;

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final _scroll = ScrollController();

  Widget _line(int line) {
    final message = widget.lineMessages[line];
    final number = _number(
      line,
      widget.layout,
      ink: message != null || line == widget.errorLine ? errorColor : hexMuted,
    );
    return message == null ? number : Tooltip(message: message, child: number);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) => CodeScrollbar(
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(right: codeBarRoom),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    for (var i = 0; i < layout.heights.length; i++)
                      SizedBox(height: layout.heights[i], child: _line(i + 1)),
                  ],
                ),
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: layout.scaler),
                      child: EditorTextField(
                        key: widget.fieldKey,
                        onKeyEvent: widget.onKeyEvent,
                        inputFormatters: widget.inputFormatters,
                        controller: widget.controller,
                        maxLines: null,
                        readOnly: widget.readOnly,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: layout.style,
                        strutStyle: layout.strut,
                        textAlignVertical: TextAlignVertical.top,
                        cursorColor: const Color(0xFFFFFFFF),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (_) => widget.onChanged(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A console: the newest row at the bottom, no line numbers. The list is
/// turned over, so the newest row stays in place by itself and an older page
/// added at the far end moves nothing. Reaching the top asks for that page.
class LogView extends StatefulWidget {
  const LogView({
    required this.count,
    required this.itemBuilder,
    required this.fontSize,
    required this.canLoadOlder,
    required this.onOlder,
    this.shrinkWrap = false,
    super.key,
  });

  /// Rows, newest first: index 0 is the bottom row.
  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final double fontSize;
  final bool shrinkWrap;

  /// An older page exists and none is on its way.
  final bool canLoadOlder;
  final VoidCallback onOlder;

  @override
  State<LogView> createState() => _LogViewState();
}

class _LogViewState extends State<LogView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_check);
    _checkAfterFrame();
  }

  @override
  void didUpdateWidget(LogView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.count != widget.count ||
        oldWidget.canLoadOlder != widget.canLoadOlder) {
      _checkAfterFrame();
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_check);
    _scroll.dispose();
    super.dispose();
  }

  void _checkAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check();
    });
  }

  /// The top is near, or the rows do not fill the panel yet.
  void _check() {
    if (!widget.canLoadOlder || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 48) widget.onOlder();
  }

  @override
  Widget build(BuildContext context) {
    return CodeScrollbar(
      controller: _scroll,
      child: WorkspaceSelection(
        _CodeLineList(
          controller: _scroll,
          reverse: true,
          shrinkWrap: widget.shrinkWrap,
          padding: EdgeInsets.only(
            right: widget.fontSize * 1.4,
            bottom: widget.shrinkWrap ? 0 : widget.fontSize,
          ),
          itemCount: widget.count,
          itemBuilder: widget.itemBuilder,
        ),
      ),
    );
  }
}
