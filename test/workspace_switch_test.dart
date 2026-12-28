import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/workspace/workspace_switch.dart';

void main() {
  for (final inRow in [false, true]) {
    final mode = inRow ? 'labelled' : 'standalone';
    testWidgets('$mode switch keeps its layout, tap area and keyboard action', (
      tester,
    ) async {
      final changes = <bool>[];
      const title = Text('Daily summaries');
      Widget screen(Widget control) => MaterialApp(
        home: Scaffold(body: Center(child: control)),
      );
      await tester.pumpWidget(
        screen(
          inRow
              ? SwitchListTile(
                  title: title,
                  dense: true,
                  value: false,
                  onChanged: changes.add,
                )
              : Switch(value: false, onChanged: changes.add),
        ),
      );
      final control = find.byType(Switch);
      final original = tester.getRect(control);
      final bounds = tester.getRect(
        inRow ? find.byType(SwitchListTile) : control,
      );
      final label = inRow ? tester.getRect(find.byWidget(title)) : null;

      Widget compact({required bool value, required bool enabled}) {
        final child = WorkspaceSwitch(
          title: inRow ? title : null,
          dense: inRow,
          value: value,
          onChanged: enabled ? changes.add : null,
        );
        return screen(
          inRow ? child : Semantics(label: title.data, child: child),
        );
      }

      await tester.pumpWidget(compact(value: false, enabled: true));
      final widget = find.byType(WorkspaceSwitch);
      final scaled = tester.getRect(control);
      expect(tester.getRect(widget), bounds);
      expect(scaled.size, original.size * .75);
      expect(scaled.center, original.center);
      if (inRow) expect(tester.getRect(find.byWidget(title)), label);

      final semantics = tester.getSemantics(widget).getSemanticsData();
      expect(semantics.rect.size, bounds.size);
      expect(semantics.flagsCollection.isEnabled, Tristate.isTrue);
      expect(semantics.flagsCollection.isToggled, Tristate.isFalse);
      expect(semantics.label, title.data);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(changes, [true]);
      await tester.tapAt(original.centerRight - const Offset(1, 0));
      expect(changes, [true, true]);
      if (inRow) {
        await tester.tap(find.byWidget(title));
        expect(changes, [true, true, true]);
      }

      changes.clear();
      await tester.pumpWidget(compact(value: true, enabled: false));
      await tester.tapAt(original.center);
      expect(changes, isEmpty);
      final disabled = tester.getSemantics(widget).getSemanticsData();
      expect(disabled.flagsCollection.isEnabled, Tristate.isFalse);
      expect(disabled.flagsCollection.isToggled, Tristate.isTrue);
    });
  }
}
