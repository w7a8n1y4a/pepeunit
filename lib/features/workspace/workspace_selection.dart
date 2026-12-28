import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../locale/languages.dart';
import '../code/primary_selection.dart'
    if (dart.library.js_interop) '../code/primary_selection_web.dart';

/// Non-Latin layouts can report a Cyrillic or other character in place of
/// logical C. Use the same selection action as Flutter's default shortcut.
class _PhysicalCopy extends ShortcutActivator {
  const _PhysicalCopy();

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) {
    if (event is! KeyDownEvent ||
        event.physicalKey != PhysicalKeyboardKey.keyC ||
        event.logicalKey.keyId <= 0x7f ||
        state.isAltPressed ||
        state.isShiftPressed) {
      return false;
    }
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return apple
        ? state.isMetaPressed && !state.isControlPressed
        : state.isControlPressed && !state.isMetaPressed;
  }

  @override
  String debugDescribeKeys() => 'Ctrl/Cmd + physical C';
}

/// Gives a page or a separate panel its own set of selectable text.
class WorkspaceSelection extends StatefulWidget {
  const WorkspaceSelection(this.child, {super.key});

  final Widget child;

  @override
  State<WorkspaceSelection> createState() => _WorkspaceSelectionState();
}

class _WorkspaceSelectionState extends State<WorkspaceSelection> {
  Timer? _primary;

  @override
  void dispose() {
    _primary?.cancel();
    super.dispose();
  }

  void _publish(SelectedContent? selection) {
    _primary?.cancel();
    final text = selection?.plainText;
    if (text == null || text.isEmpty) return;
    if (kIsWeb) {
      // Chromium publishes PRIMARY only as part of the selection gesture.
      publishBrowserPrimarySelection(text);
      return;
    }
    _primary = Timer(const Duration(milliseconds: 60), () async {
      try {
        await desktopChannel.invokeMethod<void>('setPrimarySelection', text);
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
    includeSemantics: false,
    shortcuts: const {_PhysicalCopy(): CopySelectionTextIntent.copy},
    child: SelectionArea(
      onSelectionChanged: defaultTargetPlatform == TargetPlatform.linux
          ? _publish
          : null,
      contextMenuBuilder: (context, region) {
        final language = context
            .dependOnInheritedWidgetOfExactType<AppScope>()
            ?.notifier
            ?.vault
            .language;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: region.contextMenuAnchors,
          buttonItems: [
            for (final item in region.contextMenuButtonItems)
              switch (item.type) {
                ContextMenuButtonType.copy => item.copyWith(
                  label: localized(language ?? 'en', 'Копировать', 'Copy'),
                ),
                ContextMenuButtonType.selectAll => item.copyWith(
                  label: localized(
                    language ?? 'en',
                    'Выбрать всё',
                    'Select all',
                  ),
                ),
                _ => item,
              },
          ],
        );
      },
      child: widget.child,
    ),
  );
}
