import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/features/account/account_transfer_panel.dart';
import 'package:pepeunit_client/features/code/primary_text_selection.dart';
import 'package:pepeunit_client/features/line_input.dart';
import 'package:pepeunit_client/features/registry/credentials_page.dart';
import 'package:pepeunit_client/features/secret_visibility.dart';
import 'package:pepeunit_client/hive/hint.dart';
import 'package:pepeunit_client/registry/repo.dart';

void main() {
  testWidgets('a revealed token stays out of Linux PRIMARY', (tester) async {
    final model = AppModel(store: MemoryVaultStore());
    final controller = TextEditingController(text: 'example');
    addTearDown(model.dispose);
    addTearDown(controller.dispose);
    final messenger = tester.binding.defaultBinaryMessenger;
    final published = <Object?>[];
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'setPrimarySelection') published.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: Scaffold(
            body: PrimaryTextSelection(
              child: LineInput(
                controller: controller,
                color: Colors.white,
                obscureText: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isFalse,
    );
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    await tester.pump();
    expect(published, isEmpty);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets(
    'visibility is local to a field and disabled fields stay hidden',
    (tester) async {
      final model = AppModel(store: MemoryVaultStore());
      addTearDown(model.dispose);
      String? hint;
      Future<void> render({bool enabled = true}) => tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(
              body: HintHost(
                has: (_, id) => id == 'secret-visibility',
                open: (_, id, _, _) => hint = id,
                child: Column(
                  children: [
                    for (var i = 0; i < 2; i++)
                      SecretVisibility(
                        enabled: enabled,
                        builder: (obscure, toggle) => TextField(
                          enabled: enabled,
                          obscureText: obscure,
                          decoration: InputDecoration(suffixIcon: toggle),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await render();
      final show = find.byTooltip('Показать значение');
      final fields = find.byType(TextField);
      await tester.longPress(show.first);
      await tester.pumpAndSettle();
      expect(hint, 'secret-visibility');
      expect(show, findsNWidgets(2));
      await tester.tap(show.first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.first).obscureText, isFalse);
      expect(tester.widget<TextField>(fields.last).obscureText, isTrue);
      final active = tester.getSemantics(find.byTooltip('Скрыть значение'));
      expect(active.flagsCollection.isButton, isTrue);
      expect(active.flagsCollection.isToggled, Tristate.isTrue);
      expect(
        tester.getSemantics(show).flagsCollection.isToggled,
        Tristate.isFalse,
      );
      await render(enabled: false);
      expect(tester.widget<TextField>(fields.first).obscureText, isTrue);
      expect(
        tester.widget<IconButton>(find.byType(IconButton).first).onPressed,
        isNull,
      );
      await render();
      expect(show, findsNWidgets(2));
    },
  );

  testWidgets('an archive key keeps its selection and resets for a new file', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final files = MemoryKeyFilePort()..nextPick = Uint8List.fromList([1]);
    final model = AppModel(store: MemoryVaultStore(), files: files);
    addTearDown(model.dispose);
    model.vault.language = 'en';
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AccountTransferPanel()),
          ),
        ),
      ),
    );
    final pick = find.text('Choose archive');
    final field = find.byType(TextField);
    expect(field, findsNothing);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'a' * 64);
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection.collapsed(offset: 17);
    final original = controller.value;
    await tester.pumpAndSettle();
    for (final label in ['Show value', 'Hide value', 'Show value']) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).obscureText,
        label == 'Hide value',
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(controller.value, original);
    }
    files.nextPick = Uint8List.fromList([2]);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching repositories hides the newly loaded token', (
    tester,
  ) async {
    final model = _CredentialsModel();
    addTearDown(model.dispose);
    Future<void> open(String uuid) async {
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(body: CredentialsPage(uuid: uuid, embedded: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final field = find.byKey(const ValueKey('repo-token'));
    await open('first');
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).obscureText, isFalse);
    expect(tester.widget<TextField>(field).controller!.text, 'first');
    await open('second');
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, 'second');
  });
}

class _CredentialsModel extends AppModel {
  _CredentialsModel() : super(store: MemoryVaultStore());

  @override
  Future<RepoCredentials> readRepoCredentials(String uuid) async =>
      RepoCredentials(username: 'user', token: uuid, status: 'Valid');
}
