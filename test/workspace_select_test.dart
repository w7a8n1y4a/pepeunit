import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';

void main() {
  testWidgets('a phone menu fits all choices when the viewport has room', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacePage(
          title: 'Topic',
          child: WorkspaceSelect<int>(
            label: 'Topic section',
            value: 1,
            options: [
              for (var index = 1; index <= 9; index++)
                WorkspaceSelectOption(index, 'Section $index'),
            ],
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(WorkspaceSelect<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Section 9'));
    await tester.pumpAndSettle();

    expect(selected, 9);
    expect(find.byType(MenuItemButton), findsNothing);
  });

  testWidgets('enum choices support the keyboard and dismiss before Back', (
    tester,
  ) async {
    var exited = 0;
    var value = 'INFO';
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacePage(
          title: 'Logs',
          onBack: () => exited++,
          child: StatefulBuilder(
            builder: (_, setState) => WorkspaceSelect<String>(
              label: 'Log level',
              value: value,
              options: const [
                WorkspaceSelectOption('DEBUG', 'DEBUG'),
                WorkspaceSelectOption('INFO', 'INFO'),
                WorkspaceSelectOption('WARNING', 'WARNING'),
              ],
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      ),
    );

    final control = find.byType(WorkspaceSelect<String>);
    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNWidgets(3));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing);
    expect(exited, 0);

    await tester.tap(control);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(value, 'WARNING');
    expect(find.byType(MenuItemButton), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(exited, 1);
  });
}
