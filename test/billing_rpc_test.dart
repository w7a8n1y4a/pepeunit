import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/billing/rpc_endpoints.dart';
import 'package:pepeunit_client/features/secret_visibility.dart';

const _first = 'https://node.example/path?key=test';
const _second = 'https://second.example';

Future<void> _toggle(WidgetTester tester) async {
  await tester.tap(find.byType(IconButton));
  await tester.pumpAndSettle();
}

void main() {
  late AppModel model;
  late List<List<String>> edits;
  setUp(() {
    model = AppModel(store: MemoryVaultStore());
    model.vault.language = 'en';
    edits = [];
  });
  tearDown(() => model.dispose());

  Future<void> open(
    WidgetTester tester, {
    List<String> initial = const [_first, _second],
    bool enabled = true,
    int version = 1,
  }) async {
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: RpcEndpoints(
                key: ValueKey(version),
                initial: initial,
                enabled: enabled,
                onChanged: edits.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'URLs stay hidden until revealed and hide again on disable or replacement',
    (tester) async {
      await open(tester);
      expect(find.byType(SecretVisibility), findsOneWidget);
      expect(find.text('Ethereum RPC nodes'), findsOneWidget);
      expect(find.text('2 / 32'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await _toggle(tester);
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.controller!.text, '$_first\n$_second');
      expect(input.enableIMEPersonalizedLearning, isFalse);
      expect(input.enableSuggestions, isFalse);
      expect(input.autocorrect, isFalse);
      expect(find.text('One URL per line'), findsOneWidget);
      await open(tester, enabled: false);
      expect(find.byType(TextField), findsNothing);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
      await open(tester);
      expect(find.byType(TextField), findsNothing);
      await _toggle(tester);
      await open(tester, initial: const [_second], version: 2);
      expect(find.text('1 / 32'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await _toggle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        _second,
      );
      expect(edits, isEmpty);
    },
  );

  testWidgets('add, paste and remove lines without splitting embedded spaces', (
    tester,
  ) async {
    model.vault.language = 'ru';
    await open(tester, initial: const []);
    expect(find.text('RPC-ноды Ethereum'), findsOneWidget);
    expect(find.text('0 / 32'), findsOneWidget);
    await _toggle(tester);
    expect(find.text('По одному URL на строку'), findsOneWidget);
    final field = find.byType(TextField);
    const paste = ' $_first  \r\n \n$_second \r\n $_first $_second  \n';
    await tester.enterText(field, paste);
    await tester.pumpAndSettle();
    expect(edits.last, [_first, _second, '$_first $_second']);
    expect(find.text('3 / 32'), findsOneWidget);
    await _toggle(tester);
    expect(field, findsNothing);
    await _toggle(tester);
    expect(tester.widget<TextField>(field).controller!.text, paste);
    await tester.enterText(field, _second);
    expect(edits.last, [_second]);
    await tester.enterText(field, '  \n \n');
    await tester.pumpAndSettle();
    expect(edits.last, isEmpty);
    expect(find.text('0 / 32'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'warn above 32 nodes and keep the complete draft for validation',
    (tester) async {
      await open(tester);
      await _toggle(tester);
      final nodes = List.generate(33, (i) => 'https://node-$i.example');
      final field = find.byType(TextField);
      await tester.enterText(field, nodes.join('\n'));
      await tester.pumpAndSettle();
      expect(find.text('33 / 32'), findsOneWidget);
      expect(find.text('Enter up to 32 URLs.'), findsOneWidget);
      expect(edits.last, nodes);
      await tester.enterText(field, nodes.take(32).join('\n'));
      await tester.pumpAndSettle();
      expect(find.text('32 / 32'), findsOneWidget);
      expect(find.text('Enter up to 32 URLs.'), findsNothing);
      expect(edits.last, nodes.take(32).toList());
      expect(tester.takeException(), isNull);
    },
  );
}
