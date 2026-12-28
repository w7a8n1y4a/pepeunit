import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/alerts.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/secret_key_file.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/backend_version.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/client_version.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pqcrypto/pqcrypto.dart';

void main() {
  test('backend window is 1.6', () {
    expect(backendCompatible('1.6.0'), isTrue);
    expect(backendCompatible('1.6.9'), isTrue);
    expect(backendCompatible('1.5.9'), isFalse);
    expect(backendCompatible('1.7.0'), isTrue);
    expect(backendCompatible('1.8.0'), isFalse);
  });

  test('fresh vault has no target until one is chosen', () {
    final vault = Vault.fresh();
    final restored = Vault.decode(vault.encode());
    expect(restored.instances, isEmpty);
    expect(restored.target, isNull);
    expect(restored.language, 'ru');
  });

  test('the origin and full public profile link identify an instance', () {
    const origin = 'https://devunit.pepeunit.com';
    expect(canonicalInstanceUrl(origin), devInstanceUrl);
    expect(canonicalInstanceUrl(devInstanceUrl), devInstanceUrl);
    expect(
      () => canonicalInstanceUrl('$origin/docs'),
      throwsA(isA<LocalFailure>()),
    );
    expect(
      () => canonicalInstanceUrl('$origin/custom$instancePath'),
      throwsA(isA<LocalFailure>()),
    );
  });

  testWidgets('sidebar gates working sections and opens About', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = AppModel(store: MemoryVaultStore());
    await model.load();
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(NetworkSearchPage)));
    expect(router.state.uri.path, '/peers/search');
    expect(find.text('Главная'), findsNothing);
    final sectionOrder = [
      'Федерация',
      'Аппараты',
      'Связи',
      'Репозитории',
      'Панели',
      'Уведомления',
      'Инструменты',
      'Документация',
      'О приложении',
    ];
    Finder sectionButton(String label) =>
        find.widgetWithText(TextButton, label);
    for (final (index, label) in sectionOrder.indexed.skip(1)) {
      expect(
        tester.getCenter(sectionButton(sectionOrder[index - 1])).dy,
        lessThan(tester.getCenter(sectionButton(label)).dy),
      );
    }

    for (final section in [
      'Аппараты',
      'Репозитории',
      'Уведомления',
      'Панели',
      'Инструменты',
    ]) {
      final button = tester.widget<TextButton>(
        find.ancestor(
          of: find.text(section),
          matching: find.byType(TextButton),
        ),
      );
      expect(button.onPressed, isNull);
    }

    expect(find.text('Библиотека'), findsNothing);
    final docs = find.text('Документация');
    final tools = find.text('Инструменты');
    expect(tester.getCenter(tools).dy, lessThan(tester.getCenter(docs).dy));
    final version = find.byKey(const ValueKey('shell-version'));
    expect(
      find.descendant(of: version, matching: find.text(clientVersion)),
      findsOneWidget,
    );
    expect(
      tester.getRect(version).right,
      tester.getRect(find.byKey(const ValueKey('shell-instance'))).right,
    );
    await tester.tap(version);
    await tester.pumpAndSettle();
    expect(find.text('О приложении'), findsAtLeastNWidgets(2));
    router.go('/library/tools');
    await tester.pumpAndSettle();
    expect(find.byType(NetworkSearchPage), findsOneWidget);

    await tester.tap(find.text('Аккаунт'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Вход'), findsOneWidget);
    expect(find.bySemanticsLabel('Регистрация'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    expect(tester.takeException(), isNull);

    await model.adoptIdentity(
      Identity(
        publicKey: Uint8List.fromList([1]),
        secretKey: Uint8List.fromList([2]),
      ),
    );
    await tester.pumpAndSettle();
    expect(model.vault.hasKey, isTrue);
    expect(
      tester.widget<TextButton>(sectionButton('Инструменты')).onPressed,
      isNull,
    );
  });

  test('secret key file round-trips and the public key is derived', () {
    final identity = Identity.generate();
    final derived = deriveMlDsa87Public(identity.secretKey);
    expect(derived, isNotNull);
    expect(derived!.$1, identity.publicKey);
    final signature = identity.signChallenge('pepeunit');
    expect(
      MlDsa.verify(
        derived.$1,
        Uint8List.fromList(utf8.encode('pepeunit')),
        signature,
        DilithiumParams.mlDsa87,
      ),
      isTrue,
    );
    final broken = Uint8List.fromList(identity.secretKey);
    broken[200] ^= 0xff;
    expect(deriveMlDsa87Public(broken), isNull);
    expect(deriveMlDsa87Public(Uint8List(8)), isNull);

    final file = Uint8List.fromList(
      utf8.encode(encodeSecretKeyFile(identity.secretKey)),
    );
    expect(decodeSecretKeyFile(file), identity.secretKey);
    expect(
      decodeSecretKeyFile(Uint8List.fromList(utf8.encode('nope'))),
      isNull,
    );
    expect(decodeSecretKeyFile(Uint8List(0)), isNull);
  });

  test('sign out clears keys, profile and instance sessions', () async {
    final store = MemoryVaultStore();
    final model = AppModel(store: store, files: MemoryKeyFilePort());
    await model.load();
    model.vault.login = 'pepe';
    model.vault.iconPng = 'png';
    model.vault.language = 'en';
    model.vault.alerts = const AlertPrefs(scheduled: false, time: '01:02');
    model.vault.profileSentAt = 5;
    model.vault.registeredAt = 5;
    await model.adoptIdentity(
      Identity(
        publicKey: Uint8List.fromList([1]),
        secretKey: Uint8List.fromList([2]),
      ),
    );
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        active: true,
        token: 'token',
        userUuid: 'user',
      ),
    );
    await model.signOut();
    expect(model.vault.hasKey, isFalse);
    expect(model.vault.login, isEmpty);
    expect(model.vault.iconPng, isNull);
    expect(model.vault.alerts.scheduled, isTrue);
    expect(model.vault.alerts.time, AlertPrefs.defaultTime);
    expect(model.vault.profileSentAt, isNull);
    expect(model.vault.registeredAt, 5);
    expect(model.vault.language, 'en');
    expect(model.vault.instances.single.token, isNull);
    expect(model.vault.instances.single.userUuid, isNull);
    expect(model.vault.instances.single.url, devInstanceUrl);
    expect((await store.read()).hasKey, isFalse);
    expect((await store.read()).registeredAt, 5);
  });

  test('registration wait is two minutes and survives sign out', () async {
    final model = AppModel(
      store: MemoryVaultStore(),
      files: MemoryKeyFilePort(),
    );
    await model.load();
    await model.holdRegistration();
    expect(
      model.registrationCooldownLeft.inSeconds,
      inInclusiveRange(110, 120),
    );
    await model.adoptIdentity(
      Identity(
        publicKey: Uint8List.fromList(const [1]),
        secretKey: Uint8List.fromList(const [2]),
      ),
    );
    expect(model.vault.hasKey, isTrue);
    expect(model.registrationCooldownLeft, greaterThan(Duration.zero));
    await model.signOut();
    expect(model.vault.hasKey, isFalse);
    expect(model.registrationCooldownLeft, greaterThan(Duration.zero));
    model.vault.registeredAt =
        DateTime.now().millisecondsSinceEpoch -
        const Duration(minutes: 2).inMilliseconds;
    expect(model.registrationCooldownLeft, Duration.zero);
  });

  testWidgets('account actions fill two columns or stack on a phone', (
    tester,
  ) async {
    final font = FontLoader('OpenGost Type B')
      ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
    await font.load();
    final model = AppModel(
      store: MemoryVaultStore(),
      hostedUrl: () async => null,
    );
    addTearDown(model.dispose);
    await model.load();
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/people';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final login = find.bySemanticsLabel('Вход');
    final registration = find.bySemanticsLabel('Регистрация');
    final wideLogin = tester.getRect(login);
    final wideRegistration = tester.getRect(registration);
    expect(wideLogin.width, greaterThan(300));
    expect(wideLogin.size, wideRegistration.size);
    expect(wideLogin.top, wideRegistration.top);
    expect(wideLogin.right, lessThan(wideRegistration.left));

    tester.view.physicalSize = const Size(1050, 780);
    await tester.pumpAndSettle();
    double iconCenter(Finder card) => tester
        .getCenter(find.descendant(of: card, matching: find.byType(SvgPicture)))
        .dy;
    expect(iconCenter(registration), iconCenter(login));

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    final narrowLogin = tester.getRect(login);
    final narrowRegistration = tester.getRect(registration);
    expect(narrowLogin.width, greaterThan(320));
    expect(narrowLogin.width, narrowRegistration.width);
    expect(narrowLogin.left, narrowRegistration.left);
    expect(narrowLogin.bottom, lessThan(narrowRegistration.top));
    await tester.tapAt(narrowLogin.topLeft + const Offset(14, 14));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Загрузка ключа'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration and key login stay on the client', (tester) async {
    final files = MemoryKeyFilePort();
    final model = AppModel(store: MemoryVaultStore(), files: files);
    await model.load();
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Аккаунт'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Регистрация'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Генерация ключа'));
    await _waitFor(tester, 'Профиль');

    expect(model.vault.hasKey, isTrue);
    expect(find.bySemanticsLabel('Вход'), findsNothing);
    expect(find.byKey(const ValueKey('profile-overview')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-copy-hash')), findsOneWidget);
    expect(find.bySemanticsLabel('Скачать ключ'), findsOneWidget);
    expect(find.bySemanticsLabel('Выход'), findsOneWidget);
    expect(find.bySemanticsLabel('Регистрация'), findsNothing);
    final secret = base64.decode(model.vault.secretKey!);
    final publicKey = model.vault.publicKey;

    final download = find.bySemanticsLabel('Скачать ключ');
    await tester.ensureVisible(download);
    await tester.tap(download);
    await _until(tester, () => files.saved != null);
    expect(files.savedName, secretKeyFileName);
    expect(decodeSecretKeyFile(files.saved!), secret);

    final signOut = find.bySemanticsLabel('Выход');
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await _waitFor(tester, 'Вход');
    expect(model.vault.hasKey, isFalse);
    final locked = tester.getSemantics(find.bySemanticsLabel('Регистрация'));
    expect(locked.flagsCollection.isEnabled, Tristate.isFalse);
    expect(locked.value, matches(RegExp(r'^\d+:\d{2}$')));
    expect(find.bySemanticsLabel('Профиль'), findsNothing);

    files.nextPick = files.saved;
    await tester.tap(find.bySemanticsLabel('Вход'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Загрузка ключа'));
    await _waitFor(tester, 'Профиль');
    expect(model.vault.publicKey, publicKey);
    expect(base64.decode(model.vault.secretKey!), secret);

    await tester.tap(find.bySemanticsLabel('Выход'));
    await _waitFor(tester, 'Вход');
    files.nextPick = Uint8List.fromList(const [1, 2, 3]);
    await tester.tap(find.bySemanticsLabel('Вход'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Загрузка ключа'));
    await _until(
      tester,
      () => find.text('Это не приватный ключ ML-DSA-87').evaluate().isNotEmpty,
    );
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Это не приватный ключ ML-DSA-87'), findsOneWidget);
    expect(find.bySemanticsLabel('Загрузка ключа'), findsOneWidget);
    expect(find.bySemanticsLabel('Назад'), findsOneWidget);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.tap(find.widgetWithIcon(IconButton, Icons.copy_outlined));
    await tester.pump();
    expect(copied, 'Это не приватный ключ ML-DSA-87');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );

    files.nextPick = Uint8List(0);
    await tester.tap(find.bySemanticsLabel('Загрузка ключа'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Это не приватный ключ ML-DSA-87'), findsNothing);
    expect(find.text('Файл пустой'), findsOneWidget);
    expect(find.bySemanticsLabel('Загрузка ключа'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 3)));
}

Future<void> _waitFor(WidgetTester tester, String label) {
  return _until(
    tester,
    () => find.bySemanticsLabel(label).evaluate().isNotEmpty,
  );
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 400; i++) {
    if (ready()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  fail('timed out');
}
