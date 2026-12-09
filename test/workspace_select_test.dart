import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';

void main() {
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
