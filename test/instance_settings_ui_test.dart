import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/icon_file.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/instance_settings_content.dart';
import 'package:pepeunit_client/features/network/setting_category_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

import 'support/avatar.dart';
import 'support/local_account.dart';

void main() {
  const patKey = 'pu_instance_github_token_pat';
  const nameKey = 'pu_instance_github_token_name';
  const botKey = 'pu_telegram_token';

  Future<AppModel> tokenSettings(
    WidgetTester tester,
    _SettingsApi api,
    http.Client client, {
    String language = 'ru',
  }) async {
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (_) => api,
      client: client,
    );
    await model.load();
    addTearDown(model.dispose);
    model.vault.language = language;
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 'instance-session',
        role: 'Owner',
        userUuid: 'owner',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InstanceSettingsContent(categoryId: 'github'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return model;
  }

  Finder secretField(String key) => find.descendant(
    of: find.byKey(ValueKey('setting-$key')),
    matching: find.byType(EditableText),
  );

  testWidgets(
    'owner can verify the saved and edited GitHub PAT before saving',
    (tester) async {
      tester.view.physicalSize = const Size(354, 810);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _SettingsApi()
        .._settings.addAll({nameKey: 'label', patKey: 'original-pat'});
      final sent = <http.Request>[];
      final client = MockClient((req) async {
        sent.add(req);
        if (sent.length == 1) return http.Response('original-pat', 401);
        return http.Response(
          '{"login":"octo"}',
          200,
          headers: {
            'x-ratelimit-remaining': '122',
            'x-ratelimit-limit': '5000',
          },
        );
      });
      await tokenSettings(tester, api, client);
      final field = secretField(patKey);
      final check = find.text('Проверить токен');
      expect(tester.widget<EditableText>(field).obscureText, isTrue);
      await tester.tap(find.byIcon(Icons.visibility));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).obscureText, isFalse);
      expect(
        tester.widget<EditableText>(field).controller.text,
        'original-pat',
      );
      await tester.tap(find.byIcon(Icons.visibility_off));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).obscureText, isTrue);
      expect(sent, isEmpty);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(sent.single.url.toString(), 'https://api.github.com/user');
      expect(sent.single.method, 'GET');
      expect(sent.single.followRedirects, isFalse);
      expect(sent.single.headers['authorization'], 'Bearer original-pat');
      expect(sent.single.headers.containsKey('x-auth-token'), isFalse);
      expect(find.textContaining('GitHub отклонил токен'), findsOneWidget);
      expect(find.text('Копировать'), findsNothing);
      await tester.enterText(field, '  edited-pat  ');
      await tester.pump();
      expect(find.textContaining('GitHub отклонил токен'), findsNothing);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(sent.last.headers['authorization'], 'Bearer edited-pat');
      expect(find.textContaining('@octo'), findsOneWidget);
      expect(find.textContaining('122 из 5000'), findsOneWidget);
      expect(api.lastPatch, isNull);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(api.lastPatch, {nameKey: 'label', patKey: 'edited-pat'});
      expect(tester.widget<EditableText>(field).obscureText, isTrue);
      expect(sent, hasLength(2));
    },
  );

  testWidgets(
    'empty PAT is disabled and stale checks cannot confirm a new token',
    (tester) async {
      final api = _SettingsApi().._settings.addAll({nameKey: '', patKey: ''});
      final reply = Completer<http.Response>();
      var requests = 0;
      final client = MockClient((req) async {
        requests++;
        return reply.future;
      });
      await tokenSettings(tester, api, client, language: 'en');
      final field = secretField(patKey);
      final check = find.text('Check token');
      await tester.tap(check);
      await tester.pump();
      expect(requests, 0);
      await tester.enterText(field, 'draft-one');
      await tester.pump();
      await tester.tap(check);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(check);
      await tester.pump();
      expect(requests, 1);
      await tester.enterText(field, 'draft-two');
      await tester.pump();
      reply.complete(http.Response('{"login":"previous"}', 200));
      await tester.pumpAndSettle();
      expect(find.textContaining('@previous'), findsNothing);
      expect(api.lastPatch, isNull);
    },
  );

  testWidgets('refreshing saved settings clears the previous PAT result', (
    tester,
  ) async {
    final api = _SettingsApi()
      .._settings.addAll({nameKey: 'label', patKey: 'first'});
    final model = await tokenSettings(
      tester,
      api,
      MockClient((_) async => http.Response('{"login":"first-owner"}', 200)),
    );
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Проверить токен'));
    await tester.pumpAndSettle();
    expect(find.textContaining('@first-owner'), findsOneWidget);
    api._settings[patKey] = 'replacement';
    await model.loadSettings();
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(secretField(patKey));
    expect(field.obscureText, isTrue);
    expect(field.controller.text, 'replacement');
    expect(find.textContaining('@first-owner'), findsNothing);
  });

  testWidgets('GitHub and Telegram masks reset when moving between settings', (
    tester,
  ) async {
    final api = _SettingsApi()
      .._settings.addAll({patKey: 'github-pat', botKey: '123:bot-token'});
    await tokenSettings(
      tester,
      api,
      MockClient((_) async => fail('Unexpected HTTP check')),
    );
    final model = AppScope.of(
      tester.element(find.byType(InstanceSettingsContent)),
    );
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(secretField(patKey)).obscureText,
      isFalse,
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InstanceSettingsContent(categoryId: 'telegram-link'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Проверить токен'), findsNothing);
    final bot = secretField(botKey);
    expect(tester.widget<EditableText>(bot).obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(bot).obscureText, isFalse);
    expect(tester.widget<EditableText>(bot).controller.text, '123:bot-token');
    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(bot).obscureText, isTrue);
  });

  test('a previous instance cannot refill the active settings cache', () async {
    final oldSettings = Completer<Map<String, Object?>>();
    final previous = _SettingsApi(settingsRead: oldSettings.future);
    final next = _SettingsApi();
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (origin) => origin == previous.origin ? previous : next,
    );
    await model.load();
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'Owner',
        userUuid: 'owner',
        active: true,
      ),
    );

    useLocalAccount(model.vault);
    final staleRead = model.loadSettings();
    await model.selectTarget('https://another.example');
    oldSettings.complete({'pu_instance_user_max_count': 123});
    await staleRead;
    expect(model.targetSettings, isNull);
  });

  testWidgets('owner can set and clear supported network interfaces', (
    tester,
  ) async {
    const key = 'pu_instance_network_interfaces';
    final api = _SettingsApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'Owner',
        userUuid: 'owner',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InstanceSettingsContent(categoryId: 'resource-limits'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final empty = find.byKey(const ValueKey(('setting-$key', '')));
    expect(empty, findsNothing);

    api._settings[key] = '';
    await model.loadSettings();
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
    await tester.ensureVisible(empty);
    await tester.enterText(empty, 'eth0,eth1');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.lastPatch, {key: 'eth0,eth1'});

    final configured = find.byKey(
      const ValueKey(('setting-$key', 'eth0,eth1')),
    );
    expect(configured, findsOneWidget);
    await tester.ensureVisible(configured);
    await tester.enterText(configured, '');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.lastPatch, {key: ''});
    expect(empty, findsOneWidget);
  });

  testWidgets('owner uploads an avatar directly on the instance overview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final font = FontLoader('OpenGost Type B');
    font.addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
    await font.load();
    final api = _SettingsApi();
    final files = MemoryKeyFilePort()..nextPick = base64Decode(wideJpegAvatar);
    final model = AppModel(
      store: MemoryVaultStore(),
      files: files,
      api: (_) => api,
    );
    await model.load();
    addTearDown(model.dispose);
    final target = InstanceRecord(
      url: devInstanceUrl,
      token: 't',
      role: 'Owner',
      userUuid: 'owner',
      active: true,
    );
    model.vault.instances.add(target);
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      version: '1.6.0',
      users: 12,
      datapipe: true,
      testsStatus: 'Success',
      testsPercent: 98,
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'OpenGost Type B'),
          home: const InstancePage(url: devInstanceUrl),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final avatar = find.byKey(const ValueKey('instance-avatar'));
    expect(tester.getSize(avatar), const Size(192, 192));
    expect(find.text('Обзор инстанса'), findsNothing);
    final copy = find.byKey(const ValueKey('instance-copy-address'));
    final site = find.byKey(const ValueKey('instance-site'));
    final portrait = find.byKey(const ValueKey('instance-portrait'));
    final flags = find.byKey(const ValueKey('instance-overview-flags-card'));
    expect(find.text(devInstanceUrl), findsNothing);
    expect(
      tester.getRect(site).top,
      greaterThan(tester.getRect(avatar).bottom),
    );
    expect(tester.getRect(site).right, lessThan(tester.getRect(copy).left));
    expect(
      tester.getRect(copy).right,
      closeTo(tester.getRect(portrait).right, 1),
    );
    for (final section in ['statistics', 'flags']) {
      expect(
        find.byKey(ValueKey('instance-overview-$section')),
        findsOneWidget,
      );
    }
    final healthCards = [
      for (final id in ['tests', 'ping', 'poll-successes', 'poll-status'])
        find.byKey(ValueKey('instance-overview-$id')),
    ];
    for (final card in healthCards.skip(1)) {
      expect(
        find.descendant(of: card, matching: find.text('—')),
        findsOneWidget,
      );
    }
    final desktop = healthCards.map(tester.getRect).toList();
    for (final (index, card) in desktop.indexed) {
      expect(card.top, closeTo(desktop.first.top, 1));
      if (index > 0) expect(card.left, greaterThan(desktop[index - 1].right));
    }
    final flagsBounds = tester.getRect(flags);
    expect(desktop.first.top, greaterThan(flagsBounds.bottom));
    expect(desktop[0].left, closeTo(flagsBounds.left, 1));
    expect(desktop[3].right, closeTo(flagsBounds.right, 1));
    final tab = find.byKey(const ValueKey('instance-sections'));
    final back = find.byKey(const ValueKey('workspace-back'));
    final passed = find.widgetWithText(WorkspaceStatusText, 'Пройдены');
    expect(
      tester.widget<WorkspaceStatusText>(passed).tone,
      WorkspaceStatusTone.success,
    );
    expect(
      tester.getRect(back).right,
      closeTo(tester.getRect(flags).right, 0.1),
    );

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(back).right,
      closeTo(tester.getRect(flags).right, 0.1),
    );
    expect(
      tester.getRect(tab).right,
      closeTo(tester.getRect(flags).right, 0.1),
    );
    expect(
      tester.getTopLeft(flags).dy,
      greaterThan(tester.getBottomLeft(site).dy),
    );
    expect(
      tester.getRect(copy).right,
      closeTo(tester.getRect(portrait).right, 1),
    );
    final mobile = healthCards.map(tester.getRect).toList();
    final fullWidth = tester.getRect(flags);
    expect(mobile.first.top, greaterThan(fullWidth.bottom));
    expect(mobile[2].top, greaterThan(mobile.first.bottom));
    for (final index in [0, 2]) {
      final left = mobile[index];
      final right = mobile[index + 1];
      expect(left.top, closeTo(right.top, 1));
      expect(left.left, closeTo(fullWidth.left, 1));
      expect(right.left, greaterThan(left.right));
      expect(right.right, closeTo(fullWidth.right, 1));
      expect(left.width, closeTo(right.width, 1));
    }

    await tester.tap(avatar);
    await waitForAvatarCrop(tester);
    expect(api.uploadedIcon, isNull);
    await tester.tap(avatarCropApply);
    await waitForAvatar(tester, () => api.uploadedIcon != null);
    expect(avatarCropFrame, findsNothing);
    expect(iconProblem(api.uploadedIcon!), isNull);
    expect(model.iconOf(devInstanceUrl), api.uploadedIcon);

    final cropped = api.uploadedIcon;
    files.nextPick = base64Decode(losslessWebpAvatar);
    await tester.tap(avatar);
    await waitForAvatar(tester, () => !identical(api.uploadedIcon, cropped));
    expect(avatarCropFrame, findsNothing);
    expect(iconProblem(api.uploadedIcon!), isNull);
    expect(model.iconOf(devInstanceUrl), api.uploadedIcon);
    expect(model.portraitOf(devInstanceUrl)?.iconUuid, 'instance-avatar');
    expect(find.text('Аватар сохранён'), findsOneWidget);

    target.role = 'Admin';
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(avatar, findsNothing);
    expect(site, findsOneWidget);
  });

  testWidgets('a phone opens settings groups and validates a field inline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _SettingsApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'Owner',
        userUuid: 'owner',
        active: true,
      ),
    );
    addTearDown(model.dispose);
    final router = GoRouter(
      initialLocation: '/peers/tune/settings',
      routes: [
        GoRoute(
          path: '/peers/tune/:category',
          builder: (_, state) => SettingCategoryPage(
            categoryId: state.pathParameters['category']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final field = find.byKey(
      const ValueKey(('setting-pu_instance_user_max_count', '10')),
    );
    expect(field, findsOneWidget);
    expect(find.text('Регистрация новых аккаунтов'), findsNothing);
    await tester.ensureVisible(field);
    expect(tester.widget<TextFormField>(field).initialValue, '10');

    await tester.enterText(field, '0');
    await tester.pump();
    expect(find.text('Вне диапазона 1..1000000'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.lastPatch, isNull);

    await tester.enterText(field, '24');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.lastPatch, {'pu_instance_user_max_count': 24});
    expect(find.text('Изменения сохранены'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    final sections = find.byKey(const ValueKey('instance-sections'));
    expect(
      find.descendant(of: sections, matching: find.text('Настройки')),
      findsOneWidget,
    );
    final dataPipe = find.byKey(const ValueKey('instance-setting-datapipe'));
    await tester.ensureVisible(dataPipe);
    await tester.tap(dataPipe);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sections, matching: find.text('Настройки')),
      findsOneWidget,
    );
    final basic = find.byKey(const ValueKey('instance-setting-datapipe-basic'));
    expect(basic, findsNothing);
    expect(find.text('Базовые'), findsNothing);
    expect(find.text('DataPipe Вкл ?'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(api.lastPatch, {'pu_ff_datapipe_enable': true});
    expect(basic, findsOneWidget);
    expect(find.text('Базовые'), findsWidgets);
    expect(find.byType(TextFormField), findsWidgets);
  });
}

class _SettingsApi extends PepeunitApi {
  _SettingsApi({this.settingsRead}) : super('https://devunit.pepeunit.com');

  final Future<Map<String, Object?>>? settingsRead;

  final _settings = <String, Object?>{
    'pu_ff_datapipe_enable': false,
    'pu_instance_user_max_count': 10,
    'pu_instance_user_auth_token_expiration': 600,
  };
  Map<String, Object?>? lastPatch;
  Uint8List? uploadedIcon;

  @override
  Future<String?> uploadInstanceIcon(String token, Uint8List png) async {
    uploadedIcon = png;
    return 'instance-avatar';
  }

  @override
  Future<Map<String, Object?>> settings(String token) async =>
      settingsRead ?? {..._settings};

  @override
  Future<Map<String, Object?>> patchSettings(
    String token,
    Map<String, Object?> patch,
  ) async {
    lastPatch = patch;
    _settings.addAll(patch);
    return {..._settings};
  }

  @override
  Future<InstancePortrait> portrait(String token) async =>
      InstancePortrait(url: devInstanceUrl, version: '1.6.0');

  @override
  Future<Map<String, Object?>> errorCodes(String token) async => {};

  @override
  Future<({int total, List<String> items})> peerUrls({
    required int offset,
    required int limit,
  }) async => (total: 0, items: const <String>[]);

  @override
  Future<({int total, List<PeerHead> items})> peers({
    required int offset,
    required int limit,
  }) async => (total: 0, items: const <PeerHead>[]);
}
