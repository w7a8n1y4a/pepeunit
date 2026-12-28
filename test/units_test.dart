import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/features/units/repository_tags_page.dart';
import 'package:pepeunit_client/features/units/unit_create_page.dart';
import 'package:pepeunit_client/features/units/unit_panels.dart';
import 'package:pepeunit_client/features/units/units_menu_page.dart';
import 'package:pepeunit_client/features/units/units_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_switch.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/environment.dart';
import 'package:pepeunit_client/units/json_syntax.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_overview.dart';
import 'package:pepeunit_client/units/unit_read.dart';
import 'package:pepeunit_client/instances/network_view.dart';
import 'package:pepeunit_client/units/unit_view.dart';

import 'support/local_account.dart';

void main() {
  test('own units stay on and all types can be cleared', () {
    final query = UnitQuery();
    expect(query.owner, 'mine');
    expect(query.visibilityFilter, isNull);
    expect(query.autoOnly, isNull);
    expect(query.setOwner('mine'), isFalse);
    expect(query.setOwner('all'), isTrue);
    expect(query.owner, 'all');
    expect(query.toggleVisibility('Public'), isTrue);
    expect(query.toggleVisibility('Internal'), isTrue);
    expect(query.toggleVisibility('Private'), isTrue);
    expect(query.visibilityFilter, isEmpty);
    expect(query.toggleAuto('on'), isTrue);
    expect(query.autoOnly, isFalse);
    expect(query.toggleAuto('off'), isTrue);
    expect(query.autos, isEmpty);
    expect(unitNameOk('ab'), isFalse);
    expect(unitNameOk('room.1'), isTrue);
    expect(unitNameOk('bad name'), isFalse);
    expect(headPageLimit(searchScaleTick, head: unitsHead), 9);
    expect(unitMenuIds(owned: true), [
      'card',
      'info',
      'settings',
      'operate',
      'nodes',
      'env',
      'repo',
    ]);
    expect(unitMenuIds(owned: false), ['card', 'info', 'nodes', 'repo']);
    expect(unitMenuIds(owned: true), isNot(contains('access')));
    expect(unitMenuIds(owned: true, private: true).last, 'access');
    expect(unitMenuIds(owned: false, private: true), isNot(contains('access')));
    expect(
      ioMenuIds(owned: true, input: true, private: true, datapipe: false),
      isNot(contains('pipe')),
    );
    expect(
      ioMenuIds(owned: false, input: true, private: false, datapipe: true),
      ['card', 'value', 'links'],
    );
  });

  test('the node menu has a value for both directions', () {
    expect(
      ioMenuIds(owned: true, input: false, private: true, datapipe: true),
      ['card', 'value', 'settings', 'pipe', 'access'],
    );
    expect(
      ioMenuIds(owned: true, input: true, private: false, datapipe: true),
      ['card', 'value', 'settings', 'pipe', 'links'],
    );
    expect(
      ioMenuIds(owned: false, input: false, private: true, datapipe: true),
      ['card', 'value'],
    );
  });

  test('the node value keeps text and indents only JSON', () {
    expect(ioValueShown(null), '');
    expect(ioValueShown('SGVsbG8gd29ybGQ='), 'SGVsbG8gd29ybGQ=');
    expect(ioValueShown('1e3'), '1e3');
    expect(
      ioValueShown('{"a":1,"b":[2]}'),
      '{\n    "a": 1,\n    "b": [\n        2\n    ]\n}',
    );
    expect(ioValueShown('{broken'), '{broken');
  });

  test('the units menu is Back in the center with add and search', () {
    final board = unitsMenuBoard();
    expect(
      [for (final slot in board.slots) slot.id],
      ['back', 'add', 'search'],
    );
    expect((board.slots.first.q, board.slots.first.r), (0, 0));
    expect(board.canZoomIn, isFalse);
  });

  testWidgets('search opens on own units and asks for the creator', (
    tester,
  ) async {
    final api = _UnitsApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: UnitsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Свои'), findsNothing);
    await tester.tap(find.text('Фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('Свои'), findsOneWidget);
    final updateFailed = find.text('Ошибка обновления');
    await tester.ensureVisible(updateFailed);
    await tester.tap(updateFailed);
    await tester.pumpAndSettle();
    expect(api.statusLast, 'update_failed');
    expect(api.requests.last.offset, 0);
    expect(api.requests.last.limit, 15);
    final offline = find.text('Офлайн').last;
    await tester.ensureVisible(offline);
    await tester.tap(offline);
    await tester.pumpAndSettle();
    expect(api.statusLast, 'offline');
    expect(api.creator, 'me');
    expect(find.bySemanticsLabel('pump'), findsOneWidget);
  });

  testWidgets('the unit overview and table fit narrow and wide windows', (
    tester,
  ) async {
    final font = FontLoader('OpenGost Type B')
      ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
    await font.load();
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/units/search';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _UnitsApi(unitCount: 6, offlineUpdating: true);
    final png = (await rootBundle.load('web/icons/Icon-192.png')).buffer
        .asUint8List();
    final model = _CatalogUnitsModel(api, png);
    await model.load();
    useLocalAccount(model.vault);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    final card = find.byKey(const ValueKey('unit:u1'));
    for (final (width, density) in [
      (320.0, 1.0),
      (390.0, 2.0),
      (760.0, 1.0),
      (960.0, 1.0),
      (1440.0, 1.0),
    ]) {
      tester.view.devicePixelRatio = density;
      tester.view.physicalSize = Size(width * density, 820 * density);
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);
      final rect = tester.getRect(card);
      final artwork = tester.getRect(
        find.descendant(of: card, matching: find.byType(Image)),
      );
      expect(rect.width, greaterThan(rect.height));
      expect(artwork.width, closeTo(artwork.height, .1));
      final image = tester.widget<Image>(
        find.descendant(of: card, matching: find.byType(Image)),
      );
      final scale = (image.image as MemoryImage).scale;
      final painted = applyBoxFit(
        image.fit!,
        Size.square(192 / scale),
        artwork.size,
      );
      expect(painted.destination.width * density, lessThanOrEqualTo(192));
      expect(tester.takeException(), isNull);
      expect(find.text('Всего 6'), findsNothing);
      expect(find.text('Мои аппараты'), findsNothing);
      expect(find.text('Требуют внимания'), findsOneWidget);
      expect(find.text('Мало памяти'), findsNothing);
      expect(find.text('Офлайн'), findsNWidgets(2));
      expect(find.text('Обновляется'), findsNothing);
      expect(find.bySemanticsLabel('Связать топики'), findsNothing);
      const labels = ['Обновить сводку', 'Создать аппарат'];
      final buttons = [
        for (final label in labels)
          find.byWidgetPredicate(
            (widget) => widget is CatalogButton && widget.label == label,
          ),
      ];
      final actions = [for (final button in buttons) tester.getTopLeft(button)];
      for (var index = 1; index < actions.length; index++) {
        final previous = actions[index - 1];
        final current = actions[index];
        expect(
          current.dy > previous.dy ||
              (current.dy == previous.dy && current.dx > previous.dx),
          isTrue,
          reason: 'Header actions follow reading order at width $width',
        );
      }
      if (width <= 390) {
        final title = find.descendant(
          of: find.byType(WorkspacePage),
          matching: find.text('Аппараты'),
        );
        final paragraph = find.descendant(
          of: title,
          matching: find.byType(RichText),
        );
        expect(
          tester.renderObject<RenderParagraph>(paragraph).didExceedMaxLines,
          isFalse,
        );
        for (final (index, button) in buttons.indexed) {
          expect(tester.widget<CatalogButton>(button).iconOnly, isTrue);
          expect(find.bySemanticsLabel(labels[index]), findsOneWidget);
          expect(
            tester.getCenter(button).dy,
            closeTo(tester.getCenter(title).dy, .1),
          );
        }
      } else if (width == 1440) {
        for (final (index, button) in buttons.indexed) {
          expect(tester.widget<CatalogButton>(button).iconOnly, isFalse);
          expect(find.text(labels[index]), findsOneWidget);
        }
      }
      expect(
        tester.getBottomLeft(find.byType(CatalogPagination)).dy,
        lessThan(tester.getTopLeft(card).dy),
      );
    }
    expect(api.requests, [(offset: 0, limit: 15)]);
    expect(api.overviewRequests, 1);
  });

  for (final page in [
    (path: '/units/search?scope=1', count: 16, limit: 15),
    (path: '/units/search', count: 17, limit: 15),
  ]) {
    testWidgets('unit search pages the results at ${page.path}', (
      tester,
    ) async {
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = page.path;
      addTearDown(platform.clearDefaultRouteNameTestValue);
      final api = _UnitsApi(unitCount: page.count);
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      await model.load();
      useLocalAccount(model.vault);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          role: 'User',
          userUuid: 'me',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      final next = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Следующие',
      );
      final previous = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Предыдущие',
      );
      final firstRange = find.bySemanticsLabel(
        '1-${page.limit} из ${page.count}',
      );
      expect(firstRange, findsOneWidget);
      expect(tester.widget<IconButton>(next).onPressed, isNotNull);
      expect(tester.widget<IconButton>(previous).onPressed, isNull);

      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          '${page.limit + 1}-${page.count} из ${page.count}',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('pump ${page.limit + 1}'), findsOneWidget);
      expect(tester.widget<IconButton>(next).onPressed, isNull);

      await tester.ensureVisible(previous);
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(firstRange, findsOneWidget);
      expect(find.bySemanticsLabel('pump'), findsOneWidget);
      expect(api.requests, [
        (offset: 0, limit: page.limit),
        (offset: page.limit, limit: page.limit),
        (offset: 0, limit: page.limit),
      ]);
      expect(api.creator, 'me');
    });
  }

  test('storage, env syntax and the info glance', () {
    expect(presentStorage('{"a":1}'), '{\n    "a": 1\n}');
    final encoded = base64Encode(utf8.encode('{"alpha":1}'));
    expect(presentStorage(encoded), '{\n    "alpha": 1\n}');
    final note = base64Encode(utf8.encode('hello from pepeunit'));
    expect(presentStorage(note), 'hello from pepeunit');
    expect(presentStorage('plain text'), 'plain text');

    expect(UnitEnvironment.parse('DELAY=1').values, {'DELAY': 1});
    expect(
      () => UnitEnvironment.parse('{"DELAY":1}'),
      throwsA(isA<EnvSyntax>()),
    );

    expect(unitCommandLabel('ru', 'EnvUpdate'), 'Обновить окружение');
    expect(unitCommandLabel('ru', 'LogSync'), 'Синхронизировать логи');
    final state = UnitLive.fromJson({
      'time': {'uptime': 595925249},
    });
    expect(deviceTimeEdge(state, 'ru'), '6д 21ч');
    final epoch = UnitLive.fromJson({
      'time': {'current_datetime': 0},
    });
    expect(deviceTimeEdge(epoch, 'ru'), '00:00 UTC');

    const unit = Unit(
      uuid: 'u',
      iconUuid: '',
      visibility: 'Private',
      name: 'pump',
      created: '',
      auto: true,
      branch: 'main',
      updated: '',
      creatorUuid: 'me',
      repoUuid: 'r',
      state: UnitLive(
        uptimeMs: 595925249,
        ramFree: 12368,
        ramSize: 38016,
        flashFree: 2932736,
        flashSize: 3125248,
        frequency: 80000000,
      ),
    );
    expect(unitGlance(unit, 'ru'), ['RAM 12 КБ', 'Flash 2.8 МБ', '80 МГц']);
  });

  test('nested JSON locates a missing separator or value', () {
    const missingComma = '{\n  "LABEL": "🌡",\n  "PORT": 42\n  "PERIOD": 15\n}';
    expect(
      jsonSyntaxIssue(missingComma)?.offset,
      missingComma.indexOf('42') + 1,
    );
    const missingValue = '{\n  "PORT": 42,\n  "PERIOD":\n}';
    expect(jsonSyntaxIssue(missingValue)?.offset, missingValue.indexOf('}'));
    const nested = '{"items": [1,\n  {"name": "x",\n   "value": -2.1e-4}\n]}';
    expect(jsonSyntaxIssue(nested), isNull);
  });

  testWidgets('environment line numbers cover the last assignment', (
    tester,
  ) async {
    final font = FontLoader('JetBrains Mono')
      ..addFont(rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'));
    await font.load();
    tester.view.physicalSize = const Size(720, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _UnitsApi()
      ..env = {
        for (var i = 0; i < 30; i++) 'KEY_$i': i == 4 ? 'x' * 180 : 'v$i',
      };
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: UnitEnvPanel(uuid: 'u1', onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byType(TextField),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable);
    if (position.position.maxScrollExtent > 0) {
      position.position.jumpTo(position.position.maxScrollExtent);
      await tester.pump();
    }
    final field = tester.widget<TextField>(find.byType(TextField));
    final text = field.controller!.text;
    final lines = text.split('\n');
    RenderEditable? editable;
    void seek(RenderObject object) {
      if (object is RenderEditable) editable = object;
      object.visitChildren(seek);
    }

    seek(tester.renderObject(find.byType(TextField)));
    final origin = editable!.localToGlobal(Offset.zero);
    final caret = editable!.getLocalRectForCaret(
      TextPosition(offset: text.length),
    );
    final number = tester.renderObject<RenderBox>(find.text('${lines.length}'));
    final top = number.localToGlobal(Offset.zero);
    final editorBottom = origin.dy + editable!.size.height;
    expect(top.dy + number.size.height, lessThanOrEqualTo(editorBottom + 0.5));
    expect(
      (top.dy - (origin.dy + caret.top)).abs(),
      lessThan(number.size.height / 2),
    );
  });

  testWidgets('environment template keeps empty, null and saved values', (
    tester,
  ) async {
    final template = <String, Object?>{
      'DELAY_PUB_MSG': 1,
      'PUC_WIFI_SSID': '',
      'PUC_WIFI_PASS': 'saved password',
      'PUC_TLS_CA': null,
    };
    final api = _UnitsApi()..env = template;
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: UnitEnvPanel(uuid: 'u1', onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final editor = find.byType(TextField);
    expect(editor, findsOneWidget);
    expect(
      UnitEnvironment.parse(tester.widget<TextField>(editor).controller!.text)
          .values,
      template,
    );
    expect(find.textContaining('Заполните обязательные поля'), findsOneWidget);
    expect(
      find.textContaining('Максимум 2048 симв. в окружении'),
      findsOneWidget,
    );
    expect(find.text('unit.yml · env'), findsNothing);

    expect(
      tester.widget<TextField>(editor).controller!.text,
      'DELAY_PUB_MSG=1\nPUC_WIFI_SSID=\nPUC_WIFI_PASS="saved password"\nPUC_TLS_CA=null',
    );
    const broken = 'DELAY_PUB_MSG=1\nPUC_WIFI_PASS="unclosed';
    await tester.enterText(editor, broken);
    await tester.pump(const Duration(milliseconds: 800));
    expect(api.envWrites, 0);
    expect(find.textContaining('Строка 2'), findsNothing);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(api.envWrites, 0);
    expect(find.textContaining('Строка 2'), findsOneWidget);

    final rejected = '# comment\n\nDELAY_PUB_MSG=80\nPUC_WIFI_SSID=Office';
    await tester.enterText(editor, rejected);
    await tester.pump();
    expect(find.textContaining('Строка 2'), findsNothing);
    api.envError = ApiException(
      422,
      '{"error_code":385118,"environment_issue":{"path":["DELAY_PUB_MSG"],'
      '"reason":"number_range","actual":80,"min":1,"max":60}}',
    );
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(api.envWrites, 1);
    expect(find.textContaining('DELAY_PUB_MSG — Получено 80'), findsOneWidget);
    expect(find.textContaining('1–60'), findsOneWidget);
    expect(find.textContaining('Строка 3'), findsOneWidget);
    expect(tester.widget<TextField>(editor).controller!.text, rejected);

    final settings = {...template, 'PUC_WIFI_SSID': 'Office Wi-Fi'};
    api.envError = null;
    await tester.enterText(
      editor,
      UnitEnvironment.read(jsonEncode(settings)).text,
    );
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(api.savedEnv, settings);
    expect(api.envWrites, 2);
    expect(
      UnitEnvironment.parse(tester.widget<TextField>(editor).controller!.text)
          .values,
      settings,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('native Linux editor uses the X11 primary selection', (
    tester,
  ) async {
    final api = _UnitsApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        userUuid: 'me',
        active: true,
      ),
    );
    String? selected;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'getPrimarySelection') return 'primary';
      if (call.method == 'setPrimarySelection') {
        selected = call.arguments as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: UnitEnvPanel(uuid: 'u1', onClose: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final editor = find.byType(TextField);
    final controller = tester.widget<TextField>(editor).controller!;
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 1);
    await tester.pump();
    expect(selected, 'D');
    final start = tester.getTopLeft(editor) + const Offset(4, 5);
    await tester.tapAt(
      start,
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pump();
    expect(controller.text, startsWith('DprimaryELAY_PUB_MSG='));
    expect(api.envWrites, 0);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('push writes the open screen into the location', (tester) async {
    final previous = GoRouter.optionURLReflectsImperativeAPIs;
    GoRouter.optionURLReflectsImperativeAPIs = true;
    addTearDown(() => GoRouter.optionURLReflectsImperativeAPIs = previous);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Text('home')),
        GoRoute(
          path: '/units/:uuid',
          builder: (context, state) => Text(state.pathParameters['uuid']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    router.push('/units/abc');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/units/abc');
    expect(find.text('abc'), findsOneWidget);
  });

  testWidgets('create unit opens the form and waits for a repository', (
    tester,
  ) async {
    final model = AppModel(store: MemoryVaultStore(), api: (_) => _UnitsApi());
    await model.load();
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: UnitsMenuPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Создать аппарат'), findsOneWidget);
    expect(find.bySemanticsLabel('Добавить'), findsNothing);

    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: UnitCreatePage()),
      ),
    );
    await tester.pumpAndSettle();
    TextButton button(String title) =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, title));

    expect(find.text('Имя'), findsOneWidget);
    expect(find.text('Видимость'), findsOneWidget);
    expect(find.text('Обновления'), findsNothing);
    expect(find.text('Прошивка'), findsNothing);
    expect(button('Выбрать репозиторий').onPressed, isNotNull);
    expect(button('Создать').onPressed, isNull);
    expect(
      find.byKey(const ValueKey('workspace-back')).hitTestable(),
      findsOneWidget,
    );
    final input = find.byKey(const ValueKey('unit-name'));
    await tester.enterText(input, 'Stream 1');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, 'Stream 1');
    expect(find.textContaining('Допустимы латинские'), findsOneWidget);
    await tester.enterText(input, 'Stream');
    await tester.pump();
    expect(find.textContaining('Допустимы латинские'), findsNothing);
    expect(button('Создать').onPressed, isNull);
    for (final visibility in ['Публичный', 'Внутренний', 'Приватный']) {
      final control = find.widgetWithText(CatalogButton, visibility);
      expect(
        tester.widget<CatalogButton>(control).selected,
        visibility == 'Внутренний',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'back stays visible on unit creation before and after scrolling',
    (tester) async {
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => _UnitsApi(),
      );
      addTearDown(model.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('Units')),
          GoRoute(
            path: '/units/new',
            builder: (_, _) => const UnitCreatePage(
              repoUuid: 'r1',
              repo: RegistryRepo(
                uuid: 'r1',
                iconUuid: '',
                platform: 'gitlab',
                repositoryUrl: 'https://example.com/firmware/streaming',
                public: true,
                branches: ['main'],
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      for (final width in [1440.0, 360.0]) {
        tester.view.physicalSize = Size(width, 540);
        router.push('/units/new');
        await tester.pumpAndSettle();
        final back = find.byKey(const ValueKey('workspace-back'));
        expect(back.hitTestable(), findsOneWidget);
        final create = find.byWidgetPredicate(
          (widget) => widget is CatalogButton && widget.hint == 'create',
        );
        expect(tester.widget<CatalogButton>(create).iconOnly, width == 360);
        if (width == 360) {
          expect(tester.getCenter(create).dy, tester.getCenter(back).dy);
        }
        final before = tester.getTopLeft(back);
        await tester.ensureVisible(find.text('Выбрать файл релиза'));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(back), before);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('Units'), findsOneWidget);
      }
    },
  );

  testWidgets('a new unit selects a release file for auto-update by default', (
    tester,
  ) async {
    final model = AppModel(store: MemoryVaultStore(), api: (_) => _UnitsApi());
    await model.load();
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: UnitCreatePage(
            repoUuid: 'r1',
            repo: RegistryRepo(
              uuid: 'r1',
              iconUuid: '',
              platform: 'gitlab',
              repositoryUrl: 'https://example.com/relay',
              public: true,
              branches: ['main'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final autoUpdate = find.widgetWithText(WorkspaceSwitch, 'Автообновление');
    final asset = find.widgetWithText(TextButton, 'Выбрать файл релиза');
    expect(tester.widget<WorkspaceSwitch>(autoUpdate).value, isTrue);
    expect(tester.widget<TextButton>(asset).onPressed, isNotNull);
    expect(find.text('Выбрать версию'), findsNothing);
    expect(
      tester.getTopLeft(asset).dy,
      greaterThan(tester.getTopLeft(autoUpdate).dy),
    );

    await tester.ensureVisible(autoUpdate);
    await tester.tap(autoUpdate);
    await tester.pumpAndSettle();
    expect(tester.widget<WorkspaceSwitch>(autoUpdate).value, isFalse);
    expect(find.text('Выбрать версию'), findsOneWidget);
    expect(tester.widget<TextButton>(asset).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the update menu selects a tag for manual updates', (
    tester,
  ) async {
    final model = AppModel(store: MemoryVaultStore(), api: (_) => _UnitsApi());
    await model.load();
    Future<void> show(UnitUpdatesPage page) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(home: page),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(
      const UnitUpdatesPage(repoUuid: 'r1', branch: 'main', auto: true),
    );
    expect(find.bySemanticsLabel('Автообновление'), findsOneWidget);
    expect(find.bySemanticsLabel('Файл релиза'), findsOneWidget);
    expect(find.bySemanticsLabel('Версии'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Автообновление'));
    await tester.pump();
    expect(find.bySemanticsLabel('Руками'), findsOneWidget);
    expect(find.bySemanticsLabel('Версии'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Файл релиза'))
          .flagsCollection
          .isEnabled,
      Tristate.isFalse,
    );

    await show(
      const UnitUpdatesPage(
        repoUuid: 'r1',
        branch: 'main',
        auto: false,
        tag: 'test/v1',
        tagUuid: 'tag-v1',
        asset: 'linux.zip',
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Версии')).value,
      'test/v1',
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Файл релиза')).value,
      'linux.zip',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('version picker searches a branch and can filter to releases', (
    tester,
  ) async {
    final api = _TagsApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: RepositoryTagsPage(
            pick: true,
            path: '/units/new/versions?repo=r1&branch=main',
            repoUuid: 'r1',
            branch: 'main',
            scope: searchScaleTick,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.releasesOnly, isFalse);
    expect(api.branch, 'main');
    expect(find.bySemanticsLabel('v1'), findsOneWidget);
    final filter = find.bySemanticsLabel('Только релизы');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(api.releasesOnly, isTrue);
    await tester.enterText(find.byKey(const ValueKey('tag-search')), 'abc');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.search, 'abc');

    expect(tester.takeException(), isNull);
  });
}

class _CatalogUnitsModel extends AppModel {
  _CatalogUnitsModel(_UnitsApi api, this.png)
    : super(store: MemoryVaultStore(), api: (_) => api);

  final Uint8List png;

  @override
  Uint8List? cachedIcon(String? uuid) => png;
}

class _UnitsApi extends PepeunitApi {
  _UnitsApi({this.unitCount = 1, this.offlineUpdating = false})
    : super('https://devunit.pepeunit.com');

  final int unitCount;
  final bool offlineUpdating;
  final requests = <({int offset, int limit})>[];
  String? creator;
  Map<String, Object?>? env;
  Map<String, Object?>? savedEnv;
  ApiException? envError;
  int envWrites = 0;
  int overviewRequests = 0;
  String? statusLast;

  @override
  Future<UnitOverview> unitOverview(String token) async {
    overviewRequests++;
    return UnitOverview(
      total: unitCount,
      updatesAvailable: 1,
      updateFailed: 1,
      offline: 0,
      statusNeedsAttention: 1,
    );
  }

  @override
  Future<num> unitEnvMaxChars(String token, String uuid) async => 2048;

  @override
  Future<UnitEnvironment> unitEnv(String token, String uuid) async {
    return UnitEnvironment.read(
      jsonEncode(savedEnv ?? env ?? {'DELAY_PUB_MSG': 1}),
    );
  }

  @override
  Future<void> setUnitEnv(
    String token,
    String uuid,
    UnitEnvironment env,
  ) async {
    envWrites++;
    if (envError case final error?) throw error;
    savedEnv = env.values;
  }

  @override
  Future<({int count, List<Unit> units})> units({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'asc',
    String? creatorUuid,
    List<String>? visibility,
    bool? auto,
    String? status,
    String? repoUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async {
    creator = creatorUuid;
    statusLast = status;
    requests.add((offset: offset, limit: limit));
    return (
      count: unitCount,
      units: [
        for (var i = offset; i < unitCount && i < offset + limit; i++)
          Unit(
            uuid: 'u${i + 1}',
            iconUuid: '',
            visibility: 'Private',
            name: i == 0 ? 'pump' : 'pump ${i + 1}',
            created: '',
            auto: true,
            branch: 'main',
            updated: '',
            creatorUuid: 'me',
            repoUuid: 'r1',
            isOffline: i == 0 && offlineUpdating,
            firmwareStatus: i == 0 && offlineUpdating ? 'RequestSent' : null,
          ),
      ],
    );
  }
}

class _TagsApi extends PepeunitApi {
  _TagsApi() : super('https://devunit.pepeunit.com');

  bool releasesOnly = false;
  String? branch;
  String search = '';

  @override
  Future<({int count, List<RepoTag> tags})> repositoryTags(
    String token,
    String uuid, {
    String? branch,
    bool releasesOnly = false,
    String search = '',
    int offset = 0,
    int limit = 100,
  }) async {
    this.releasesOnly = releasesOnly;
    this.branch = branch;
    this.search = search;
    return (
      count: 1,
      tags: const [
        RepoTag(
          uuid: 'tag-v1',
          tag: 'v1',
          branches: ['main'],
          hasRelease: false,
          assetCount: 0,
        ),
      ],
    );
  }
}
