import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/home/home_page.dart';
import 'package:pepeunit_client/features/library/docs_page.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/entity_search_page.dart';
import 'package:pepeunit_client/hive/background.dart';
import 'package:pepeunit_client/hive/hex_scene.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

void main() {
  testWidgets('workspace text copies with mouse and touch selection', (
    tester,
  ) async {
    _size(tester, const Size(1440, 900));
    final model = _SearchModel();
    addTearDown(model.dispose);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final home = find.byType(HomePage);
    RenderParagraph paragraph(String text) => tester.renderObject(
      find.descendant(
        of: find.descendant(of: home, matching: find.text(text)),
        matching: find.byType(RichText),
      ),
    );
    const heading = 'Главная';
    final title = paragraph(heading);
    final bounds = title
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: heading.length),
        )
        .single
        .toRect();
    final mouse = await tester.startGesture(
      title.localToGlobal(bounds.centerLeft + const Offset(1, 0)),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(title.localToGlobal(bounds.centerRight));
    await mouse.up();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(copied, heading);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    final brandText = paragraph('Pepeunit');
    final word = brandText
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 8),
        )
        .first
        .toRect();
    await tester.longPressAt(brandText.localToGlobal(word.center));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Копировать'));
    await tester.pumpAndSettle();
    expect(copied, 'Pepeunit');
    expect(tester.takeException(), isNull);
  });

  testWidgets('documentation shows the background without running its timer', (
    tester,
  ) async {
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/library/docs';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    final model = _SearchModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(AppScope(model: model, child: const PepeunitApp()));
    await tester.pump();
    final mosaic = find.byType(HiveBackground);
    expect(tester.widget<HiveBackground>(mosaic).animated, isFalse);

    final router = GoRouter.of(tester.element(find.byType(DocsPage)));
    router.go('/');
    await tester.pump();
    await tester.pump();
    expect(tester.widget<HiveBackground>(mosaic).animated, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets(
    'home opens the bundled guide and adapts to the active instance',
    (tester) async {
      _size(tester, const Size(390, 844));
      final api = PepeunitApi(
        'https://devunit.pepeunit.com',
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/instance/dashboard/public');
          expect(request.headers['x-auth-token'], isNull);
          return http.Response(
            jsonEncode({
              'generated_at': '2026-12-11T08:30:00Z',
              'totals': {'user_count': 3, 'unit_count': 7, 'repo_count': 2},
              'instance_load': [],
              'device_activity': [],
              'instances': [
                {
                  'url': devInstanceUrl,
                  'version': '1.6.1',
                  'user_count': 3,
                  'unit_count': 7,
                },
              ],
              'versions': [
                {'version': '1.6.1', 'count': 1},
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(HomePage)));
      const units = ValueKey('home-units');
      const dashboards = ValueKey('home-dashboards');
      const alerts = ValueKey('home-alerts');
      expect(find.text('Инстанс не выбран'), findsOneWidget);
      expect(find.byKey(units), findsNothing);
      final start = find.byKey(const ValueKey('home-quick-start'));
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/library/docs');
      expect(router.state.uri.queryParameters['doc'], 'user/start');

      router.go('/');
      final active = InstanceRecord(url: devInstanceUrl, active: true);
      model.vault.instances.add(active);
      model.portraits[devInstanceUrl] = const InstancePortrait(
        url: devInstanceUrl,
        name: 'Лаборатория',
        version: '1.6.1',
        description: 'Стенд для проверки датчиков',
        units: 7,
      );
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Лаборатория'), findsOneWidget);
      expect(find.text('Стенд для проверки датчиков'), findsOneWidget);
      expect(find.text('Гостевой доступ'), findsOneWidget);
      expect(find.text('Войти'), findsOneWidget);
      expect(find.text('Инстансы по версиям'), findsOneWidget);
      expect(find.byKey(units), findsNothing);

      active
        ..token = 'session'
        ..role = 'Owner'
        ..notifications = false;
      model.notifyListeners();
      tester.view.physicalSize = const Size(320, 844);
      await tester.pumpAndSettle();
      expect(find.text('Войти'), findsNothing);
      expect(find.text('Настройки инстанса'), findsOneWidget);
      expect(find.byKey(units), findsOneWidget);
      expect(find.byKey(dashboards), findsOneWidget);
      expect(find.byKey(alerts), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a phone opens search and selects an instance from the header', (
    tester,
  ) async {
    _size(tester, const Size(360, 800));
    final model = _SearchModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shell-search')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('entity-search-field'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'devunit');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('devunit.pepeunit.com'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final shortcut = find.byKey(const ValueKey('shell-instance'));
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    expect(find.byType(EntitySearchPage), findsNothing);
    await tester.tap(find.byKey(const ValueKey('open:$devInstanceUrl')));
    await tester.pumpAndSettle();
    final favorite = find.bySemanticsLabel('Сделать избранным');
    await tester.ensureVisible(favorite);
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(model.target?.url, devInstanceUrl);

    await tester.tap(find.byKey(const ValueKey('shell-account')));
    await tester.pumpAndSettle();
    expect(find.byType(InstancePage), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shell-navigation')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shell-version')).hitTestable(),
      findsOneWidget,
    );
    final drawerFavorite = shortcut.hitTestable();
    expect(drawerFavorite, findsOneWidget);
    expect(tester.getRect(drawerFavorite).bottom, greaterThan(650));
    await tester.tap(drawerFavorite);
    await tester.pumpAndSettle();
    expect(find.byType(InstancePage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('shell-instance')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the navigation marks unread alerts with a red circle', (
    tester,
  ) async {
    _size(tester, const Size(760, 844));
    final model = _SearchModel();
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(url: devInstanceUrl, active: true, token: 'session'),
    );
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final alerts = find.widgetWithText(TextButton, 'Уведомления');
    final badge = find.descendant(
      of: alerts,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration ==
                const BoxDecoration(color: errorColor, shape: BoxShape.circle),
      ),
    );
    expect(alerts, findsOneWidget);
    expect(badge, findsNothing);

    Future<void> unread(int count) async {
      model.unreadCount = count;
      model.notifyListeners();
      await tester.pumpAndSettle();
    }

    await unread(3);
    expect(
      find.descendant(of: badge, matching: find.text('3')),
      findsOneWidget,
    );
    final desktopBadge = tester.getSize(badge);
    expect(desktopBadge.width, desktopBadge.height);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-navigation')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: badge, matching: find.text('3')),
      findsOneWidget,
    );
    await unread(172);
    expect(
      find.descendant(of: badge, matching: find.text('172')),
      findsOneWidget,
    );
    expect(tester.getSize(badge), desktopBadge);

    await unread(0);
    expect(badge, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sidebar opens search or the favorite above the account', (
    tester,
  ) async {
    _size(tester, const Size(1440, 900));
    final model = _SearchModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final shortcut = find.byKey(const ValueKey('shell-instance'));
    final account = find.text('Аккаунт');
    final network = find.widgetWithText(TextButton, 'Сеть');
    expect(
      tester.getRect(shortcut).top,
      greaterThan(tester.getRect(network).bottom),
    );
    expect(
      tester.getRect(shortcut).bottom,
      lessThan(tester.getRect(account).top),
    );
    await tester.tap(shortcut);
    await tester.pumpAndSettle();

    final page = find.byType(NetworkSearchPage);
    expect(page, findsOneWidget);
    final router = GoRouter.of(tester.element(page));
    final add = find.widgetWithText(TextButton, 'Добавить инстанс');
    final settings = find.widgetWithText(TextButton, 'Настройки поиска');
    final addRect = tester.getRect(add);
    final settingsRect = tester.getRect(settings);
    expect(addRect.right, 1440 - 28);
    expect(
      settingsRect.right < addRect.left || settingsRect.bottom < addRect.top,
      isTrue,
    );

    await model.selectTarget(devInstanceUrl);
    await tester.pumpAndSettle();
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/peers/instance');
    expect(router.state.uri.queryParameters['url'], devInstanceUrl);
    expect(find.byType(InstancePage), findsOneWidget);
    expect(network, findsOneWidget);
    expect(model.target?.url, devInstanceUrl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global search discards replies from a previous query', (
    tester,
  ) async {
    _size(tester, const Size(1366, 850));
    final model = _SearchModel();
    model.vault.instances.add(
      InstanceRecord(
        url: mainInstanceUrl,
        userUuid: 'member',
        token: 'test-token',
        active: true,
      ),
    );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final search = find.byType(EntitySearchPage);
    final field = find.byKey(const ValueKey('entity-search-field'));
    await tester.tap(
      find.descendant(of: search, matching: find.text('Аппараты')),
    );
    await tester.enterText(field, 'old');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(field, 'latest');
    await tester.pump(const Duration(milliseconds: 350));

    model.complete('latest');
    await tester.pumpAndSettle();
    model.complete('old');
    await tester.pumpAndSettle();

    expect(find.text('latest'), findsWidgets);
    expect(find.text('old'), findsNothing);
    expect(
      tester.widget<CatalogGrid>(find.byType(CatalogGrid)).compact,
      isTrue,
    );
    expect(model.requests.keys, ['old', 'latest']);
    expect(model.unitQuery.text, isEmpty);
    expect(model.unitQuery.owner, 'mine');
    expect(GoRouter.of(tester.element(search)).state.uri.path, '/search');
  });

  testWidgets('global search groups compact cards and opens them by keyboard', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    final model = _SearchModel()
      ..discovered.addAll([
        for (var index = 0; index < 8; index++)
          'https://test-$index.pepeunit.test$instancePath',
      ]);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shell-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('entity-search-field')),
      'pepeunit',
    );
    await tester.pumpAndSettle();

    final grid = find.byType(CatalogGrid);
    final cards = find.descendant(of: grid, matching: find.byType(CatalogCard));
    expect(tester.widget<CatalogGrid>(grid).compact, isTrue);
    expect(cards, findsNWidgets(4));
    expect(tester.getRect(cards.at(0)).top, tester.getRect(cards.at(1)).top);
    expect(
      tester.getSize(cards.first).height,
      greaterThan(tester.getSize(cards.first).width),
    );

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(8));
    expect(tester.getRect(cards.first).top, tester.getRect(cards.last).top);

    final title = find.descendant(
      of: grid,
      matching: find.text('devunit.pepeunit.com'),
    );
    await tester.ensureVisible(title);
    Focus.of(tester.element(title)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final instance = find.byType(InstancePage);
    expect(tester.widget<InstancePage>(instance).url, devInstanceUrl);
  });
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _SearchModel extends AppModel {
  _SearchModel() : super(store: MemoryVaultStore());

  final requests = <String, Completer<({int count, List<Unit> units})>>{};

  @override
  Future<void> refreshTarget() async {}

  @override
  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) {
    expect(query!.owner, 'all');
    final request = Completer<({int count, List<Unit> units})>();
    requests[query.text] = request;
    return request.future;
  }

  void complete(String name) => requests[name]!.complete((
    count: 1,
    units: [
      Unit(
        uuid: name,
        name: name,
        iconUuid: '',
        visibility: 'Public',
        created: '',
        auto: false,
        branch: '',
        updated: '',
        creatorUuid: 'member',
        repoUuid: 'repo',
      ),
    ],
  ));
}
