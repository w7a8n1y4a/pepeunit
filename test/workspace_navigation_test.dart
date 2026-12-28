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
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/account/account_profile_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_tile_editor.dart';
import 'package:pepeunit_client/features/home/network_device_history.dart';
import 'package:pepeunit_client/features/library/docs_page.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/network_row_avatar.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/network/network_version_history.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/entity_search_page.dart';
import 'package:pepeunit_client/hive/background.dart';
import 'package:pepeunit_client/hive/hex_scene.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

import 'support/local_account.dart';

void main() {
  final avatar = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGNgAAIAAAUAAQ'
    'ottjwAAAAASUVORK5CYII=',
  );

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

    final network = find.byType(NetworkSearchPage);
    RenderParagraph paragraph(String text) => tester.renderObject(
      find.descendant(
        of: find.descendant(of: network, matching: find.text(text)),
        matching: find.byType(RichText),
      ),
    );
    const heading = 'Инстансы';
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
    copied = null;
    final mobileTitle = paragraph(heading);
    final word = mobileTitle
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: heading.length),
        )
        .first
        .toRect();
    await tester.longPressAt(mobileTitle.localToGlobal(word.center));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Копировать'));
    await tester.pumpAndSettle();
    expect(copied, heading);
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
    'Network opens first with sortable public counts above version history',
    (tester) async {
      _size(tester, const Size(390, 844));
      tester.view.padding = const FakeViewPadding(bottom: 28);
      addTearDown(tester.view.resetPadding);
      const neighborOrigin = 'http://neighbor.example:8080';
      const neighborUrl = '$neighborOrigin$instancePath';
      var dashboardReads = 0;
      var deviceReads = 0;
      var versionReads = 0;
      final versions = Completer<http.Response>();
      final api = PepeunitApi(
        'https://devunit.pepeunit.com',
        client: MockClient((request) async {
          final asset =
              request.url.path == instancePath ||
              request.url.path == '/api/v1/icons/network-avatar';
          expect(request.headers['x-auth-token'], asset ? 'session' : null);
          if (request.url.path == '/api/v1/instance/dashboard/public/devices') {
            deviceReads++;
            return http.Response(
              jsonEncode({
                'device_history': [
                  {'timestamp': '2026-12-11T08:00:00Z', 'count': 8},
                  {'timestamp': '2026-12-11T09:00:00Z', 'count': 9},
                ],
              }),
              200,
            );
          }
          if (request.url.path ==
              '/api/v1/instance/dashboard/public/versions') {
            versionReads++;
            return versions.future;
          }
          if (request.url.path == instancePath) {
            return http.Response(
              '{"version":"1.6.1","icon_uuid":"network-avatar"}',
              200,
            );
          }
          if (request.url.path == '/api/v1/icons/network-avatar') {
            return http.Response.bytes(avatar, 200);
          }
          if (request.url.path == '/api/v1/error-codes') {
            return http.Response('{}', 200);
          }
          if (request.url.path.startsWith('/api/v1/peers')) {
            return http.Response('{"count":0,"peers":[],"urls":[]}', 200);
          }
          expect(request.url.path, '/api/v1/instance/dashboard/public');
          dashboardReads++;
          return http.Response(
            jsonEncode({
              'statistics': {
                'active_instances': 2,
                'repositories': 2,
                'devices': 8,
                'connections_percent': 40.0,
                'users': 12,
              },
              'instances': [
                {
                  'url': devInstanceUrl,
                  'version': '1.6.1',
                  'user_count': 3,
                  'unit_count': 7,
                  'repo_count': 2,
                  'is_up': true,
                  'last_scraped_at': '2026-12-11T08:30:00Z',
                  'first_seen_at': '2026-11-30T08:30:00Z',
                  'flags': {
                    'pu_ff_datapipe_enable': true,
                    'pu_ff_federation_enable': false,
                  },
                },
                {
                  'url': neighborUrl,
                  'version': '1.6.2',
                  'user_count': 9,
                  'unit_count': 1,
                  'is_up': false,
                },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      final visited = <Uri>[];
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        openLink: (uri) async => visited.add(uri),
      );
      addTearDown(model.dispose);
      useLocalAccount(model.vault);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      expect(dashboardReads, 0);
      expect(deviceReads, 0);
      expect(versionReads, 0);
      final table = find.byKey(const ValueKey('network-instances-table'));
      expect(table, findsOneWidget);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      expect(router.state.uri.path, '/peers/search');
      final active = InstanceRecord(
        url: devInstanceUrl,
        token: 'session',
        userUuid: 'user',
        active: true,
      );
      model.vault.instances.add(active);
      model.notifyListeners();
      await tester.pump();
      await tester.pump();
      expect(dashboardReads, 1);
      expect(deviceReads, 0);
      expect(versionReads, 1);
      expect(table, findsOneWidget);
      versions.complete(
        http.Response(
          jsonEncode({
            'version_history': [
              {
                'date': '2026-12-11',
                'counts': {'1.6.1': 1, '1.6.2': 1},
              },
            ],
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NetworkDeviceHistory), findsNothing);
      final history = find.byType(NetworkVersionHistory);
      expect(history, findsOneWidget);
      expect(
        tester.getTopLeft(history).dy,
        greaterThan(tester.getBottomLeft(table).dy),
      );
      final statistics = find.byKey(
        const ValueKey('network-overview-statistics'),
      );
      expect(
        tester.getTopLeft(statistics).dy,
        lessThan(tester.getTopLeft(table).dy),
      );
      final statValues = {
        'active-instances': '2 шт.',
        'repositories': '2 шт.',
        'devices': '8 шт.',
        'connections': '40 %',
        'users': '12 шт.',
      };
      final tileBounds = <Rect>[];
      final colors = <Color>{};
      for (final MapEntry(key: name, value: value) in statValues.entries) {
        final tile = find.byKey(ValueKey('network-overview-stat-$name'));
        tileBounds.add(tester.getRect(tile));
        final number = find.descendant(of: tile, matching: find.text(value));
        expect(number, findsOneWidget);
        colors.add(tester.widget<Text>(number).style!.color!);
      }
      expect(colors, hasLength(5));
      expect(tileBounds[1].top, tileBounds[0].top);
      expect(tileBounds[1].left, greaterThan(tileBounds[0].left));
      expect(tileBounds[2].top, greaterThan(tileBounds[0].bottom));
      expect(tileBounds[3].top, tileBounds[2].top);
      expect(tileBounds[4].top, greaterThan(tileBounds[2].bottom));
      expect(
        find.descendant(of: statistics, matching: find.byType(Scrollable)),
        findsNothing,
      );
      final headings = [
        for (final column in [
          'domain',
          'up',
          'flags',
          'users',
          'version',
          'repositories',
          'devices',
          'lastChecked',
          'firstSeen',
        ])
          find.descendant(
            of: find.byKey(ValueKey('network-column:$column')),
            matching: find.byType(Text),
          ),
      ];
      Iterable<String?> headingLabels() =>
          headings.map((heading) => tester.widget<Text>(heading).data);
      TextStyle effectiveStyle(Finder text) =>
          DefaultTextStyle.of(tester.element(text)).style
              .merge(tester.widget<Text>(text).style);

      final horizontalPan = find.descendant(
        of: table,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.horizontal,
        ),
      );
      expect(horizontalPan, findsOneWidget);
      final horizontalScrollbar = find.byKey(
        const ValueKey('network-horizontal-scrollbar'),
      );
      final scrollbarPaint = find.descendant(
        of: horizontalScrollbar,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.foregroundPainter is ScrollbarPainter,
        ),
      );
      final painter =
          tester.widget<CustomPaint>(scrollbarPaint).foregroundPainter!
              as ScrollbarPainter;
      final tableViewport = tester.widget<SingleChildScrollView>(horizontalPan);
      expect(painter.padding.resolve(TextDirection.ltr).bottom, 0);
      expect(
        tableViewport.padding!.resolve(TextDirection.ltr).bottom,
        greaterThan(painter.thickness + painter.crossAxisMargin),
      );
      expect(
        find.byKey(const ValueKey('network-vertical-scrollbar')),
        findsNothing,
      );
      expect(headingLabels(), [
        'Домен',
        'Онлайн',
        'Флаги',
        'Люди',
        'Версия',
        'Репо',
        'Публ. апп.',
        'Проверка',
        'Добавлен',
      ]);
      for (final heading in headings) {
        expect(tester.widget<Text>(heading).textAlign, TextAlign.start);
        expect(effectiveStyle(heading).fontSize, 16);
      }
      final currentRow = find.byKey(
        const ValueKey('network-row:$devInstanceUrl'),
      );
      final neighborRow = find.byKey(
        const ValueKey('network-row:$neighborUrl'),
      );
      expect(
        tester.getTopLeft(neighborRow).dy,
        lessThan(tester.getTopLeft(currentRow).dy),
      );
      expect(tester.getSize(currentRow).height, inInclusiveRange(43, 47));
      for (final row in [currentRow, neighborRow]) {
        expect(
          find.descendant(of: row, matching: find.byType(TextButton)),
          findsNothing,
        );
        expect(
          find.descendant(of: row, matching: find.byType(InkWell)),
          findsOneWidget,
        );
        final rowAvatar = tester.widget<NetworkRowAvatar>(
          find.descendant(of: row, matching: find.byType(NetworkRowAvatar)),
        );
        expect(rowAvatar.image, row == currentRow ? avatar : null);
      }
      final currentDomain = find.descendant(
        of: currentRow,
        matching: find.text(Uri.parse(devInstanceUrl).authority),
      );
      final neighborDomain = find.descendant(
        of: neighborRow,
        matching: find.text('neighbor.example:8080'),
      );
      expect(effectiveStyle(currentDomain).color, addColor);
      expect(effectiveStyle(neighborDomain).color, isNot(addColor));
      final currentValues = find.descendant(
        of: currentRow,
        matching: find.byWidgetPredicate(
          (widget) => widget is Text && widget.data?.contains('.2026') == true,
        ),
      );
      expect(currentValues, findsNWidgets(2));
      for (final cell in [currentValues.first, currentValues.last]) {
        final text = tester.widget<Text>(cell);
        final style = effectiveStyle(cell);
        expect(style.fontWeight, anyOf(isNull, FontWeight.w400));
        expect(style.fontSize, 16);
        expect(style.height, 1.2);
        expect(text.textAlign, TextAlign.start);
      }
      expect(
        tester.widget<Text>(currentValues.first).data,
        matches(r'^\d{2}\.\d{2}\.\d{4} \d{2}:\d{2}$'),
      );
      expect(tester.widget<Text>(currentValues.first).maxLines, 2);
      expect(
        tester.widget<Text>(currentValues.last).data,
        matches(r'^\d{2}\.\d{2}\.\d{4}$'),
      );
      final flags = tester.widget<Tooltip>(
        find.descendant(
          of: currentRow,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                widget.message?.startsWith('DataPipe · ') == true,
          ),
        ),
      );
      expect(flags.message, contains('DataPipe · включён'));
      expect(flags.message, contains('Федерация · выключен'));
      expect(flags.message, contains('Телеграм бот · нет данных'));
      expect(flags.message!.split('\n'), hasLength(3));
      expect(find.text('T'), findsOneWidget);
      expect(find.text('F'), findsOneWidget);
      expect(find.text('История версий инстансов'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-quick-start')), findsNothing);
      expect(find.text('Нагрузка инстанса за 7 дней'), findsNothing);

      final neighborOnline = find.descendant(
        of: neighborRow,
        matching: find.text('Нет'),
      );
      await tester.tap(neighborOnline);
      await tester.pumpAndSettle();
      expect(visited, isEmpty);
      expect(find.byType(InstancePage), findsOneWidget);
      expect(
        tester.widget<InstancePage>(find.byType(InstancePage)).url,
        neighborUrl,
      );
      await tester.tap(find.byKey(const ValueKey('instance-site')));
      await tester.pumpAndSettle();
      expect(visited, [Uri.parse(neighborOrigin)]);
      router.pop();
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1120, 844);
      await tester.pumpAndSettle();
      expect(horizontalPan, findsNothing);
      expect(tester.getRect(table).right, lessThan(1120));
      final wideRow = [
        for (final name in statValues.keys)
          tester.getTopLeft(
            find.byKey(ValueKey('network-overview-stat-$name')),
          ),
      ];
      expect(wideRow.map((position) => position.dy).toSet(), hasLength(1));

      tester.view.physicalSize = const Size(1440, 844);
      await tester.pumpAndSettle();
      expect(headingLabels(), [
        'Домен',
        'Доступен',
        'Флаги',
        'Пользователи',
        'Версия',
        'Репозитории',
        'Публичные аппараты',
        'Последняя проверка',
        'Добавлен',
      ]);
      expect(tester.getSize(neighborRow).height, closeTo(44, 1));
      expect(tester.getSize(currentRow).height, closeTo(44, 1));

      active.role = 'Owner';
      model.notifyListeners();
      tester.view.physicalSize = const Size(320, 844);
      await tester.pumpAndSettle();
      expect(dashboardReads, 1);
      expect(find.bySemanticsLabel('Модерация'), findsOneWidget);
      expect(table, findsOneWidget);
      expect(horizontalPan, findsOneWidget);
      final title = find.text('Инстансы');
      expect(find.bySemanticsLabel('Настройки поиска'), findsNothing);
      for (final label in [
        'Обновить сводку',
        'Модерация',
        'Добавить инстанс',
      ]) {
        expect(
          tester.getCenter(find.bySemanticsLabel(label)).dy,
          closeTo(tester.getCenter(title).dy, 1),
        );
      }
      expect(
        tester.getCenter(find.byKey(const ValueKey('network-search'))).dy,
        closeTo(tester.getCenter(find.bySemanticsLabel('Фильтры')).dy, 1),
      );
      active.active = false;
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(statistics, findsNothing);
      expect(table, findsOneWidget);
      expect(history, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a hosted guest cannot open a pinned address or request its avatar',
    (tester) async {
      _size(tester, const Size(390, 844));
      const pinned = 'https://pinned.example$instancePath';
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = '/peers/instance?url=$pinned';
      addTearDown(platform.clearDefaultRouteNameTestValue);
      final store = MemoryVaultStore()..vault.pinned.add(pinned);
      final calls = <http.Request>[];
      final model = AppModel(
        store: store,
        hostedUrl: () async => devInstanceUrl,
        iconDisk: () async => null,
        client: MockClient((request) async {
          calls.add(request);
          return http.Response('{}', 200);
        }),
      );
      addTearDown(model.dispose);
      await model.load(waitForNetwork: false);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      expect(model.target, isNull);
      expect(model.targetProfilePending, isFalse);
      expect(find.bySemanticsLabel('Вход'), findsOneWidget);
      expect(find.bySemanticsLabel('Регистрация'), findsOneWidget);
      expect(find.byType(InstancePage), findsNothing);
      expect(find.byType(NetworkSearchPage), findsNothing);
      final chooser = find.widgetWithText(TextButton, 'Выбрать инстанс');
      final search = find.byKey(const ValueKey('shell-search'));
      expect(tester.widget<TextButton>(chooser).enabled, isFalse);
      expect(tester.widget<IconButton>(search).onPressed, isNull);
      await tester.tap(chooser);
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Вход'), findsOneWidget);
      expect(model.target, isNull);
      expect(calls, isEmpty);
    },
  );

  testWidgets(
    'refreshing Network retries missing avatars and keeps cached ones',
    (tester) async {
      _size(tester, const Size(1440, 900));
      final avatarReads = <String, int>{};
      var missing = true;
      var dashboardReads = 0;
      final model = AppModel(
        store: MemoryVaultStore(),
        iconDisk: () async => null,
        client: MockClient((request) async {
          final url = request.url;
          if (url.path == instancePath ||
              url.path == '$apiV1Path/icons/network-avatar') {
            expect(request.headers['x-auth-token'], url.host);
          }
          if (url.path == '$apiV1Path/icons/network-avatar') {
            avatarReads.update(
              url.origin,
              (value) => value + 1,
              ifAbsent: () => 1,
            );
            if (url.origin == originOf(devInstanceUrl) && missing) {
              return http.Response('', 502);
            }
            return http.Response.bytes(avatar, 200);
          }
          final body = switch (url.path) {
            '$apiV1Path/instance/dashboard/public' => {
              'statistics': {
                'active_instances': 2,
                'repositories': 0,
                'devices': 0,
                'connections_percent': null,
                'users': 0,
              },
              'instances': [
                {'url': mainInstanceUrl},
                {'url': devInstanceUrl},
              ],
            },
            '$apiV1Path/instance/dashboard/public/versions' => {
              'version_history': [],
            },
            instancePath => {'version': '1.6.1', 'icon_uuid': 'network-avatar'},
            '$apiV1Path/users/user' => {'uuid': 'user', 'role': 'User'},
            '$apiV1Path/error-codes' => <String, Object?>{},
            '$apiV1Path/peers' => {'count': 0, 'peers': []},
            '$apiV1Path/peers/addresses' => {'count': 0, 'urls': []},
            '$apiV1Path/dashboards' => {'count': 0, 'dashboards': []},
            '$apiV1Path/notifications' => {'count': 0, 'notifications': []},
            _ => throw StateError('Unexpected request to ${url.path}'),
          };
          if (url.path == '$apiV1Path/instance/dashboard/public') {
            dashboardReads++;
          }
          return http.Response(jsonEncode(body), 200);
        }),
      );
      addTearDown(model.dispose);
      useLocalAccount(model.vault);
      for (final url in defaultInstanceUrls) {
        model.vault.instances.add(
          InstanceRecord(
            url: url,
            active: url == mainInstanceUrl,
            token: instanceHost(url),
            userUuid: 'user',
          ),
        );
      }
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      Uint8List? rowAvatar(String url) => tester
          .widget<NetworkRowAvatar>(
            find.descendant(
              of: find.byKey(ValueKey('network-row:$url')),
              matching: find.byType(NetworkRowAvatar),
            ),
          )
          .image;
      expect(dashboardReads, 1);
      expect(rowAvatar(mainInstanceUrl), avatar);
      expect(rowAvatar(devInstanceUrl), isNull);
      final attempts = avatarReads[originOf(devInstanceUrl)]!;
      expect(attempts, isPositive);
      missing = false;

      await tester.tap(find.bySemanticsLabel('Обновить сводку'));
      await tester.pumpAndSettle();
      expect(dashboardReads, 2);
      expect(rowAvatar(devInstanceUrl), avatar);
      expect(avatarReads, {
        originOf(mainInstanceUrl): 1,
        originOf(devInstanceUrl): attempts + 1,
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the Network table scrolls all instances and sorts the full list',
    (tester) async {
      _size(tester, const Size(1440, 1080));
      const count = 25;
      String url(int index) => 'https://peer-$index.example$instancePath';
      final model = AppModel(
        store: MemoryVaultStore(),
        client: MockClient((request) async {
          final response = switch (request.url.path) {
            '/api/v1/instance/dashboard/public' => {
              'statistics': {
                'active_instances': 25,
                'repositories': 0,
                'devices': 0,
                'connections_percent': null,
                'users': 300,
              },
              'instances': [
                for (var index = 0; index < count; index++)
                  {
                    'url': url(index),
                    'user_count': index,
                    'repo_count': index == 1 ? 100 : index,
                  },
              ],
            },
            '/api/v1/instance/dashboard/public/versions' => {
              'version_history': [],
            },
            instancePath => {'version': '1.6.1'},
            '/api/v1/users/user' => {'uuid': 'user', 'role': 'User'},
            '/api/v1/dashboards' => {'count': 0, 'dashboards': []},
            '/api/v1/notifications' => {'count': 0, 'notifications': []},
            '/api/v1/error-codes' => <String, Object?>{},
            '/api/v1/peers' => {'count': 0, 'peers': []},
            '/api/v1/peers/addresses' => {'count': 0, 'urls': []},
            _ => throw StateError('Unexpected request to ${request.url.path}'),
          };
          return http.Response(jsonEncode(response), 200);
        }),
      );
      addTearDown(model.dispose);
      useLocalAccount(model.vault);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          active: true,
          token: 'session',
          userUuid: 'user',
        ),
      );
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();

      final table = find.byKey(const ValueKey('network-instances-table'));
      Finder domain(int index) => find.byKey(ValueKey('open:${url(index)}'));
      final scrollbar = find.byKey(
        const ValueKey('network-vertical-scrollbar'),
      );
      expect(scrollbar, findsOneWidget);
      final bar = tester.widget<RawScrollbar>(scrollbar);
      expect(bar.thumbVisibility, isTrue);
      expect(bar.interactive, isTrue);
      final scroll = bar.controller!;
      expect(scroll.position.axis, Axis.vertical);
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      final firstRow = find.byKey(ValueKey('network-row:${url(count - 1)}'));
      expect(
        scroll.position.viewportDimension,
        closeTo(15 * tester.getSize(firstRow).height, 1),
      );
      expect(domain(count - 1).hitTestable(), findsOneWidget);
      expect(domain(0).hitTestable(), findsNothing);

      final repositories = find.byKey(
        const ValueKey('network-column:repositories'),
      );
      final headingPosition = tester.getTopLeft(repositories);
      await tester.dragFrom(
        tester.getTopRight(scrollbar) + const Offset(-5, 80),
        const Offset(0, 100),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      expect(tester.getTopLeft(repositories), headingPosition);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();

      final list = find.descendant(
        of: find.byKey(const ValueKey('network-instance-rows')),
        matching: find.byType(Scrollable),
      );
      expect(list, findsOneWidget);
      await tester.drag(list, const Offset(0, -68));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      for (var index = count - 1; index >= 0; index--) {
        await tester.scrollUntilVisible(domain(index), 54, scrollable: list);
        expect(domain(index).hitTestable(), findsOneWidget, reason: url(index));
      }
      expect(scroll.position.pixels, greaterThan(0));

      await tester.tap(repositories);
      await tester.pumpAndSettle();
      expect(domain(0).hitTestable(), findsOneWidget);
      expect(domain(1).hitTestable(), findsNothing);
      await tester.tap(repositories);
      await tester.pumpAndSettle();
      expect(domain(1).hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(domain(1)).dy,
        lessThan(tester.getTopLeft(domain(count - 1)).dy),
      );
      expect(
        find.descendant(of: table, matching: find.byType(CatalogPagination)),
        findsNothing,
      );

      final horizontalPan = find.descendant(
        of: table,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.horizontal,
        ),
      );
      tester.view.physicalSize = const Size(1120, 960);
      await tester.pumpAndSettle();
      expect(horizontalPan, findsNothing);

      tester.view.physicalSize = const Size(390, 960);
      await tester.pumpAndSettle();
      expect(horizontalPan, findsOneWidget);
      expect(tester.getRect(scrollbar).right, lessThanOrEqualTo(390));
      expect(domain(1).hitTestable(), findsOneWidget);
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

  testWidgets(
    'a phone keeps navigation visible but disables protected actions on sign-out',
    (tester) async {
      _size(tester, const Size(393, 852));
      final store = MemoryVaultStore()
        ..vault = Vault(publicKey: 'dGVzdA==', secretKey: 'dGVzdA==');
      final model = AppModel(
        store: store,
        client: MockClient((_) async => http.Response('', 503)),
        hostedUrl: () async => null,
        iconDisk: () async => null,
      );
      addTearDown(model.dispose);
      await model.load(waitForNetwork: false);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      expect(model.target, isNull);
      expect(find.byType(NetworkSearchPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shell-account')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountProfilePage), findsOneWidget);
      await tester.tap(find.byIcon(Icons.logout).hitTestable());
      await tester.pumpAndSettle();
      expect(model.vault.hasKey, isFalse);
      expect(find.bySemanticsLabel('Вход'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shell-navigation')));
      await tester.pumpAndSettle();
      for (final label in [
        'Федерация',
        'Аппараты',
        'Инструменты',
        'Поиск по приложению',
        'Выбрать инстанс',
      ]) {
        final button = find.widgetWithText(TextButton, label).hitTestable();
        expect(
          tester.widget<TextButton>(button).enabled,
          isFalse,
          reason: label,
        );
      }
      expect(find.text('Вход и регистрация'), findsOneWidget);
      expect(find.text('О приложении'), findsOneWidget);
      await tester.tap(find.text('Документация').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(DocsPage), findsOneWidget);
      expect(find.byType(NetworkSearchPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.linux,
      TargetPlatform.windows,
    }),
  );

  for (final (label, result, message) in [
    (
      'an HTML response',
      http.Response(
        '<!DOCTYPE html><title>Pepeunit</title>',
        200,
        headers: {'content-type': 'text/html'},
      ),
      'вместо данных пришла веб-страница',
    ),
    (
      'an unsupported version',
      http.Response('{"version":"1.5.0"}', 200),
      'На инстансе установлена версия 1.5.0',
    ),
    (
      'a missing version',
      http.Response('{}', 200),
      'Инстанс не сообщил версию сервера',
    ),
    (
      'a failed connection',
      http.ClientException('Connection refused'),
      'Нет связи с сервером',
    ),
  ]) {
    testWidgets('a configured instance with $label can be replaced', (
      tester,
    ) async {
      _size(tester, const Size(393, 852));
      final store = MemoryVaultStore();
      useLocalAccount(store.vault);
      for (final url in defaultInstanceUrls) {
        store.vault.instances.add(
          InstanceRecord(url: url, token: instanceHost(url), userUuid: 'user'),
        );
      }
      final profile = Completer<http.Response>();
      final mainRequests = <String>[];
      final model = AppModel(
        store: store,
        hostedUrl: () async => mainInstanceUrl,
        iconDisk: () async => null,
        client: MockClient((request) async {
          if (request.url.path == '$apiV1Path/users/user') {
            expect(request.headers['x-auth-token'], request.url.host);
            return http.Response('{"uuid":"user","role":"User"}', 200);
          }
          if (request.url.path == '$apiV1Path/notifications' ||
              request.url.path == '$apiV1Path/dashboards') {
            expect(request.headers['x-auth-token'], request.url.host);
            return http.Response(
              '{"count":0,"notifications":[],"dashboards":[]}',
              200,
            );
          }
          if (request.url.host == instanceHost(mainInstanceUrl)) {
            mainRequests.add(request.url.path);
            return profile.future;
          }
          return http.Response(
            request.url.path == instancePath ? '{"version":"1.6.0"}' : '{}',
            200,
          );
        }),
      );
      addTearDown(model.dispose);
      await model.load(waitForNetwork: false);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pump();

      final chooser = find.byKey(const ValueKey('shell-instance'));
      final devRow = find.byKey(const ValueKey('open:$devInstanceUrl'));
      expect(model.target?.url, mainInstanceUrl);
      expect(devRow, findsOneWidget);
      expect(mainRequests, isNotEmpty);
      expect(mainRequests, everyElement(instancePath));

      if (result is http.Response) {
        profile.complete(result);
      } else {
        profile.completeError(result);
      }
      await tester.pumpAndSettle();
      final warning = find.byKey(const ValueKey('network-profile-error'));
      expect(
        find.descendant(of: warning, matching: find.textContaining(message)),
        findsOneWidget,
      );
      expect(mainRequests, everyElement(instancePath));

      final mainRow = find.byKey(const ValueKey('open:$mainInstanceUrl'));
      await tester.ensureVisible(mainRow);
      await tester.tapAt(tester.getTopLeft(mainRow) + const Offset(45, 25));
      await tester.pumpAndSettle();
      expect(find.byType(InstancePage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('instance-profile-error')),
        findsOneWidget,
      );
      await tester.tap(chooser);
      await tester.pumpAndSettle();
      expect(find.byType(NetworkSearchPage), findsOneWidget);

      await tester.ensureVisible(devRow);
      await tester.tapAt(tester.getTopLeft(devRow) + const Offset(45, 25));
      await tester.pumpAndSettle();
      final favorite = find
          .byKey(const ValueKey('instance-favorite'))
          .hitTestable();
      await tester.ensureVisible(favorite);
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(model.target?.url, devInstanceUrl);
      expect(store.vault.target?.url, devInstanceUrl);
      expect(model.targetProfileFailure, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a legacy vault keeps alerts available with the unread badge', (
    tester,
  ) async {
    _size(tester, const Size(760, 844));
    final model = _SearchModel();
    addTearDown(model.dispose);
    model.vault = Vault.fromJson({
      'instances': [
        {
          'url': devInstanceUrl,
          'active': true,
          'token': 'session',
          'notifications': false,
          'telegram': true,
        },
      ],
    });
    useLocalAccount(model.vault);
    final saved = model.vault.copy().target!.toJson();
    expect(saved.containsKey('notifications'), isFalse);
    expect(saved['telegram'], isTrue);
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
    expect(tester.widget<TextButton>(alerts).onPressed, isNotNull);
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
    final network = find.widgetWithText(TextButton, 'Федерация');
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
    expect(find.text('Настройки поиска'), findsNothing);
    expect(tester.getRect(add).right, 1440 - 28);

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

  testWidgets(
    'disabling DataPipe closes dashboards and removes their entries',
    (tester) async {
      _size(tester, const Size(1366, 850));
      final dashboardRequests = <String>[];
      final model = AppModel(
        store: MemoryVaultStore(),
        client: MockClient((request) async {
          final path = request.url.path;
          if (path.startsWith('/api/v1/dashboards')) {
            dashboardRequests.add(path);
          }
          return http.Response(switch (path) {
            '/api/v1/dashboards/greenhouse' =>
              '{"uuid":"greenhouse","name":"Greenhouse"}',
            _ => '{}',
          }, 200);
        }),
      );
      useLocalAccount(model.vault);
      model.vault.instances.add(
        InstanceRecord(url: devInstanceUrl, token: 'session', active: true),
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();

      final sidebarEntry = find.widgetWithText(TextButton, 'Панели');
      expect(sidebarEntry, findsOneWidget);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      unawaited(router.push('/dashboards/greenhouse'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(dashboardRequests, contains('/api/v1/dashboards/greenhouse'));
      expect(find.text('Greenhouse'), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is CatalogButton && widget.hint == 'add-tile',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'График'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardTileEditor), findsOneWidget);

      model.portraits[devInstanceUrl] = const InstancePortrait(
        url: devInstanceUrl,
        datapipe: false,
      );
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(sidebarEntry, findsNothing);
      expect(find.byType(DashboardPage, skipOffstage: false), findsNothing);
      expect(find.byType(DashboardTileEditor), findsNothing);

      dashboardRequests.clear();
      for (final path in [
        '/dashboards',
        '/dashboards/search',
        '/dashboards/new',
        '/dashboards/greenhouse?tile=chart',
        '/dashboards/greenhouse/delete',
      ]) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/peers/search');
        expect(find.byType(NetworkSearchPage), findsOneWidget);
      }

      router.go('/search');
      await tester.pumpAndSettle();
      final search = find.byType(EntitySearchPage);
      expect(
        find.descendant(of: search, matching: find.text('Панели')),
        findsNothing,
      );
      expect(
        find.descendant(of: search, matching: find.text('Аппараты')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('entity-search-field')),
        'Greenhouse',
      );
      await tester.pumpAndSettle();
      expect(dashboardRequests, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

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
    final middle = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await middle.down(tester.getCenter(title));
    await middle.up();
    await tester.pumpAndSettle();
    expect(model.opened.single.path, '/peers/instance');
    expect(model.opened.single.queryParameters['url'], devInstanceUrl);
    expect(find.byType(EntitySearchPage), findsOneWidget);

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
  _SearchModel() : super(store: MemoryVaultStore()) {
    useLocalAccount(vault);
  }

  final requests = <String, Completer<({int count, List<Unit> units})>>{};
  final opened = <Uri>[];

  @override
  Future<void> openExternal(Uri uri) async => opened.add(uri);

  @override
  Future<void> refreshTarget() async {}

  @override
  bool get targetProfilePending => false;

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
