import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

void main() {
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
    final bytes = File('web/icons/Icon-192.png').readAsBytesSync();
    final files = MemoryKeyFilePort()..nextPick = bytes;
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
    final address = find.byKey(const ValueKey('instance-overview-address'));
    final details = find.byKey(const ValueKey('instance-overview-details'));
    final flags = find.byKey(const ValueKey('instance-overview-flags-card'));
    final addressCard = find.byKey(
      const ValueKey('instance-overview-address-card'),
    );
    expect(
      tester.getCenter(address).dy,
      closeTo(tester.getCenter(flags).dy, 1),
    );
    expect(
      tester.getRect(addressCard).left,
      greaterThan(tester.getRect(flags).right),
    );
    expect(tester.getSize(flags), tester.getSize(addressCard));
    expect(
      tester.getRect(address).left,
      closeTo(tester.getRect(addressCard).left + 16, 1),
    );
    expect(
      tester.getRect(copy).right,
      closeTo(tester.getRect(addressCard).right - 16, 1),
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
    final addressBounds = tester.getRect(addressCard);
    expect(desktop.first.top, greaterThan(flagsBounds.bottom));
    expect(desktop[0].left, closeTo(flagsBounds.left, 1));
    expect(desktop[1].right, closeTo(flagsBounds.right, 1));
    expect(desktop[2].left, closeTo(addressBounds.left, 1));
    expect(desktop[3].right, closeTo(addressBounds.right, 1));
    final tab = find.byKey(const ValueKey('instance-sections'));
    final back = find.byKey(const ValueKey('workspace-back'));
    final passed = find.widgetWithText(WorkspaceStatus, 'Пройдены');
    expect(
      tester.widget<WorkspaceStatus>(passed).tone,
      WorkspaceStatusTone.success,
    );
    expect(
      tester.getRect(back).right,
      closeTo(tester.getRect(details).right, 0.1),
    );

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(back).right,
      closeTo(tester.getRect(details).right, 0.1),
    );
    expect(
      tester.getRect(tab).right,
      closeTo(tester.getRect(details).right, 0.1),
    );
    expect(
      tester.getTopLeft(addressCard).dy,
      greaterThan(tester.getBottomLeft(flags).dy),
    );
    expect(
      tester.getRect(copy).right,
      closeTo(tester.getRect(addressCard).right - 16, 1),
    );
    final mobile = healthCards.map(tester.getRect).toList();
    final fullWidth = tester.getRect(details);
    expect(mobile.first.top, greaterThan(tester.getRect(addressCard).bottom));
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
    await tester.pumpAndSettle();
    expect(api.uploadedIcon, bytes);
    expect(find.text('Аватар сохранён'), findsOneWidget);

    target.role = 'Admin';
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(avatar, findsNothing);
    expect(details, findsOneWidget);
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
    expect(find.text('Базовые'), findsOneWidget);
    expect(find.text('DataPipe Вкл ?'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(api.lastPatch, {'pu_ff_datapipe_enable': true});
    expect(basic, findsOneWidget);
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
  Future<InstancePortrait> portrait() async =>
      InstancePortrait(url: devInstanceUrl, version: '1.6.0');

  @override
  Future<Map<String, Object?>> errorCodes() async => {};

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
