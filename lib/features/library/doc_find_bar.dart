import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'search_panel.dart';

/// Find in the open article: a small bar over the text with a field, the
/// place of the current match among all of them, a step to the previous and
/// the next one, and a close mark. The browser cannot do it for the page:
/// the web build draws the text on a canvas, so it has nothing to search.
///
/// - Typing marks the matches at once ([onChanged]). Enter steps to the next
///   one, Shift+Enter to the previous one ([onStep]), Escape closes.
/// - The matches are counted by the text, so the bar only shows [count] and
///   [current].
class DocFindBar extends StatelessWidget {
  const DocFindBar({
    required this.controller,
    required this.focusNode,
    required this.language,
    required this.font,
    required this.count,
    required this.current,
    required this.onChanged,
    required this.onStep,
    required this.onClose,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String language;
  final double font;

  /// How many matches the text has.
  final int count;

  /// The match the text shows, from zero.
  final int current;
  final ValueChanged<String> onChanged;
  final void Function(int step) onStep;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final asked = controller.text.isNotEmpty;
    final none = asked && count == 0;
    return Focus(
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        // Enter alone is the field's own submit, which steps forward.
        if ((key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.numpadEnter) &&
            HardwareKeyboard.instance.isShiftPressed) {
          onStep(-1);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: WorkspaceSurface(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
        child: Row(
          spacing: 4,
          children: [
            Expanded(
              child: Semantics(
                textField: true,
                label: localized(
                  language,
                  'Найти в статье',
                  'Find in the article',
                ),
                child: QuietField(
                  controller: controller,
                  focusNode: focusNode,
                  hint: localized(
                    language,
                    'Найти в статье',
                    'Find in the article',
                  ),
                  size: font,
                  onEditingComplete: () {},
                  onChanged: onChanged,
                  onSubmitted: (_) => onStep(1),
                ),
              ),
            ),
            if (asked)
              Text(
                none ? '0/0' : '${current + 1}/$count',
                style: searchStyle(
                  font * .95,
                  none ? WorkspaceStatusTone.error.color : workspaceSecondary,
                ),
              ),
            CatalogButton(
              label: localized(language, 'Предыдущее', 'Previous'),
              icon: Icons.keyboard_arrow_up,
              iconOnly: true,
              hint: 'find-previous',
              onPressed: count > 0 ? () => onStep(-1) : null,
            ),
            CatalogButton(
              label: localized(language, 'Следующее', 'Next'),
              icon: Icons.keyboard_arrow_down,
              iconOnly: true,
              hint: 'find-next',
              onPressed: count > 0 ? () => onStep(1) : null,
            ),
            EscapeTarget(
              kind: EscapeKind.close,
              onEscape: onClose,
              child: CatalogButton(
                label: localized(
                  language,
                  'Закрыть поиск по статье',
                  'Close find',
                ),
                icon: Icons.close,
                iconOnly: true,
                hint: 'button-close',
                onPressed: onClose,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
