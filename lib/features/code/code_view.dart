import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderEditable, ViewportOffset;
import 'package:flutter/services.dart';

import '../../desktop/desktop_channel.dart';
import '../../hive/hex_scene.dart';
import '../line_selection.dart';
import 'code_highlight.dart';
import 'primary_selection.dart'
    if (dart.library.js_interop) 'primary_selection_web.dart';

/// Monospace for code and logs. OpenGost has no mono face.
const codeMonoFamily = 'JetBrains Mono';

TextStyle codeMono(double fontSize, {Color color = const Color(0xFFFFFFFF)}) {
  return TextStyle(
    color: color,
    fontFamily: codeMonoFamily,
    fontSize: fontSize,
    height: 1.35,
    decoration: TextDecoration.none,
  );
}

/// Every row of code takes the same height, wrapped or not, so the line
/// numbers stay level with the text.
StrutStyle codeStrut(double fontSize) {
  return StrutStyle(
    fontFamily: codeMonoFamily,
    fontSize: fontSize,
    height: 1.35,
    forceStrutHeight: true,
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
    required this.fontSize,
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
    final scaler = MediaQuery.textScalerOf(context);
    final last = _last;
    if (last != null &&
        last.fontSize == fontSize &&
        last.width == width &&
        last.scaler == scaler &&
        last.text == text) {
      return last;
    }
    return _last = _measure(text, fontSize, width, scaler);
  }

  static CodeLayout _measure(
    String text,
    double fontSize,
    double width,
    TextScaler scaler,
  ) {
    final style = codeMono(fontSize);
    final strut = codeStrut(fontSize);
    TextPainter painter(String line) => TextPainter(
      text: TextSpan(text: line, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      strutStyle: strut,
    );
    final sample = painter('0')..layout();
    final lineHeight = sample.preferredLineHeight;
    final cell = sample.width;
    sample.dispose();
    final lines = text.split('\n');
    final gutterWidth = cell * lines.length.toString().length + fontSize;
    final available = max(1.0, width - gutterWidth - _caretRoom);
    final columns = max(1, (available / cell).floor());
    final heights = <double>[];
    for (final line in lines) {
      // Plain ASCII in a monospace face wraps by count. Anything else is
      // measured, because a fallback glyph has its own width.
      if (line.length <= columns && _plain(line)) {
        heights.add(lineHeight);
        continue;
      }
      final probe = painter(line.isEmpty ? ' ' : line)
        ..layout(maxWidth: available);
      heights.add(max(lineHeight, probe.height));
      probe.dispose();
    }
    return CodeLayout._(
      text: text,
      fontSize: fontSize,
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
  final double fontSize;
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
            strutStyle: codeStrut(layout.fontSize),
            style: codeMono(layout.fontSize, color: ink),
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
    final style = codeMono(layout.fontSize);
    final strut = codeStrut(layout.fontSize);
    return CodeScrollbar(
      controller: _scroll,
      child: SelectionArea(
        child: _CodeLineList(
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
                    strutStyle: strut,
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

/// Editable code with the same numbers and wrap as [CodeView]. [errorLine]
/// colors one number.
class CodeEditor extends StatefulWidget {
  const CodeEditor({
    required this.controller,
    required this.layout,
    required this.onChanged,
    this.errorLine,
    this.readOnly = false,
    super.key,
  });

  final TextEditingController controller;

  /// Layout of the controller's current text.
  final CodeLayout layout;
  final int? errorLine;
  final bool readOnly;
  final VoidCallback onChanged;

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final _scroll = ScrollController();
  final _field = GlobalKey();
  final _viewport = GlobalKey();
  final _focus = FocusNode();
  VoidCallback? _stopBrowserPrimaryPaste;
  String? _selection;

  bool get _primarySelection =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_publishSelection);
    if (kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      _stopBrowserPrimaryPaste = allowBrowserPrimaryPaste(
        isEditing: (position) => _focus.hasFocus && _containsEditor(position),
        pasteAt: _browserPasteAt,
      );
    }
  }

  @override
  void didUpdateWidget(CodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_publishSelection);
    widget.controller.addListener(_publishSelection);
    _selection = null;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_publishSelection);
    _stopBrowserPrimaryPaste?.call();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _publishSelection() async {
    if (!_primarySelection) return;
    final value = widget.controller.value;
    final selection = value.selection;
    final text = selection.isValid && !selection.isCollapsed
        ? selection.textInside(value.text)
        : null;
    if (text == _selection) return;
    _selection = text;
    if (text != null) {
      try {
        await desktopChannel.invokeMethod<void>('setPrimarySelection', text);
      } on MissingPluginException {
        return;
      }
    }
  }

  RenderEditable? get _editable {
    RenderEditable? editable;
    void findEditable(RenderObject child) {
      if (child is RenderEditable) {
        editable = child;
      } else if (editable == null) {
        child.visitChildren(findEditable);
      }
    }

    _field.currentContext?.findRenderObject()?.visitChildren(findEditable);
    return editable;
  }

  bool _containsEditor(Offset position) {
    if (widget.readOnly || ModalRoute.isCurrentOf(context) == false) {
      return false;
    }
    final field = _field.currentContext?.findRenderObject();
    final viewport = _viewport.currentContext?.findRenderObject();
    return field is RenderBox &&
        field.hasSize &&
        viewport is RenderBox &&
        viewport.hasSize &&
        (Offset.zero & field.size).contains(field.globalToLocal(position)) &&
        (Offset.zero & viewport.size).contains(
          viewport.globalToLocal(position),
        );
  }

  void Function(String)? _browserPasteAt(Offset position) {
    if (!_containsEditor(position)) return null;
    final target = _editable;
    if (target == null) return null;
    final controller = widget.controller;
    final before = controller.text;
    final offset = target.getPositionForPoint(position).offset;
    return (text) {
      if (!mounted ||
          !target.attached ||
          widget.readOnly ||
          widget.controller != controller ||
          controller.text != before ||
          text.isEmpty) {
        return;
      }
      _focus.requestFocus();
      _insertAt(target, controller.value, offset, text);
    };
  }

  Future<void> _pastePrimary(PointerDownEvent event) async {
    if (widget.readOnly ||
        !_primarySelection ||
        event.kind != PointerDeviceKind.mouse ||
        event.buttons != kMiddleMouseButton) {
      return;
    }
    final target = _editable;
    if (target == null) return;
    final controller = widget.controller;
    final before = controller.value;
    final offset = target.getPositionForPoint(event.position).offset;
    final String? text;
    try {
      text = await desktopChannel.invokeMethod<String>('getPrimarySelection');
    } on MissingPluginException {
      return;
    }
    if (!mounted ||
        !target.attached ||
        widget.readOnly ||
        widget.controller != controller ||
        controller.value != before ||
        text == null ||
        text.isEmpty) {
      return;
    }
    _insertAt(target, before, offset, text);
  }

  void _insertAt(
    RenderEditable target,
    TextEditingValue value,
    int offset,
    String text,
  ) {
    target.textSelectionDelegate.userUpdateTextEditingValue(
      value
          .replaced(TextRange.collapsed(offset), text)
          .copyWith(
            selection: TextSelection.collapsed(offset: offset + text.length),
            composing: TextRange.empty,
          ),
      SelectionChangedCause.tap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final style = codeMono(layout.fontSize);
    final strut = codeStrut(layout.fontSize);
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        key: _viewport,
        builder: (context, constraints) => CodeScrollbar(
          controller: _scroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(right: codeBarRoom),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IgnorePointer(
                  child: Column(
                    children: [
                      for (var i = 0; i < layout.heights.length; i++)
                        SizedBox(
                          height: layout.heights[i],
                          child: _number(
                            i + 1,
                            layout,
                            ink: i + 1 == widget.errorLine
                                ? errorColor
                                : hexMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: SelectionContainer.disabled(
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _pastePrimary,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: TextField(
                          key: _field,
                          controller: widget.controller,
                          focusNode: _focus,
                          maxLines: null,
                          readOnly: widget.readOnly,
                          autocorrect: false,
                          enableSuggestions: false,
                          smartDashesType: SmartDashesType.disabled,
                          smartQuotesType: SmartQuotesType.disabled,
                          style: style,
                          strutStyle: strut,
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
    super.key,
  });

  /// Rows, newest first: index 0 is the bottom row.
  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final double fontSize;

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
      child: SelectionArea(
        child: _CodeLineList(
          controller: _scroll,
          reverse: true,
          padding: EdgeInsets.only(
            right: widget.fontSize * 1.4,
            bottom: widget.fontSize,
          ),
          itemCount: widget.count,
          itemBuilder: widget.itemBuilder,
        ),
      ),
    );
  }
}
