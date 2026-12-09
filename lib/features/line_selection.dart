import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/widgets.dart';

/// Keeps line breaks when copying rows inside a selection area.
class LineSelection extends StatefulWidget {
  const LineSelection({required this.child, super.key});

  /// An empty row uses this text so Flutter registers it for selection.
  static const blankLine = '\n';

  final Widget child;

  @override
  State<LineSelection> createState() => _LineSelectionState();
}

class _LineSelectionState extends State<LineSelection> {
  final _delegate = _LineSelectionDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}

class _LineSelectionDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final lines = [
      for (final selectable in selectables)
        if (selectable.getSelectedContent() case final content?)
          selectable.contentLength == 1 &&
                  content.plainText == LineSelection.blankLine
              ? ''
              : content.plainText,
    ];
    return lines.isEmpty ? null : SelectedContent(plainText: lines.join('\n'));
  }
}
