import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_transfer.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_control_editor.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_image.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_link.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_chrome.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_menu_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_page.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/file_drop.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/hive/hex_order.dart';
import 'package:pepeunit_client/hive/hex_scene.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/main.dart' show pepeunitTooltipTheme;
import 'package:pepeunit_client/units/unit.dart';

const _dashboard = Dashboard(uuid: 'd1', name: 'Теплица', revision: 3);

void main() {
  testWidgets('hover hints have a dark beveled surface', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(tooltipTheme: pepeunitTooltipTheme),
        home: const Center(
          child: Tooltip(
            message: 'Hint',
            child: SizedBox.square(dimension: 44),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    await mouse.moveTo(tester.getCenter(find.byTooltip('Hint')));
    await tester.pumpAndSettle();

    expect(find.text('Hint'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => switch (widget) {
          DecoratedBox(
            decoration: ShapeDecoration(
              color: hexFill,
              shape: BeveledRectangleBorder(),
            ),
          ) =>
            true,
          _ => false,
        },
      ),
      findsOneWidget,
    );
    await mouse.removePointer();
  });

  test('dashboard names and supported tile types', () {
    expect(panelTypes.map((type) => type.value).toSet(), hasLength(18));
    expect(panelTypeLabel('timeseries'), 'Time series');
    expect(dashboardNameOk('Температура воды'), isTrue);
    expect(dashboardNameOk('  '), isFalse);
    expect(dashboardNameOk('x' * 121), isFalse);
  });

  test('dashboard previews decode as read-only tile geometry', () {
    final board = Dashboard.fromJson({
      'uuid': 'board',
      'name': 'Room monitoring',
      'preview': [
        {
          'type': 'timeseries',
          'x': -2,
          'y': 3,
          'w': 6,
          'h': 4,
          'colors': {'start': '#2288aa', 'end': '#cc8844'},
        },
        {'type': 'note', 'x': 0, 'y': 0, 'w': 0, 'h': 2},
        {'type': 'logs', 'x': '0', 'y': 0, 'w': 2, 'h': 2},
      ],
    });
    final tile = board.preview.single;
    expect(
      (tile.type, tile.x, tile.y, tile.w, tile.h),
      ('timeseries', -2, 3, 6, 4),
    );
    expect(tile.colors?.start, '#2288aa');
    expect(tile.colors?.end, '#cc8844');
    expect(board.copyWith(name: 'Room').preview, board.preview);
    expect(board.toJson(), isNot(contains('preview')));
    expect(
      Dashboard.fromJson({'uuid': 'older', 'name': 'Older board'}).preview,
      isEmpty,
    );
  });

  test('action tiles round-trip encoded commands and static links', () {
    final panel = DashboardPanel(
      uuid: newDashboardTileId(),
      title: 'Power',
      type: 'controls',
      x: 0,
      y: 0,
      w: 5,
      h: 4,
      control: const DashboardControl(
        unitIoUuid: 'input',
        mode: 'toggle',
        buttons: [
          DashboardControlButton(label: 'Off', payload: '{"action":"reset"}'),
          DashboardControlButton(
            label: 'On',
            payload: '{"action":"set","value":8}',
          ),
        ],
      ),
    );
    final saved = DashboardPanel.fromJson(panel.toJson()).copyWith(x: -4);
    expect(saved.control?.buttons.last.payload, '{"action":"set","value":8}');
    expect(saved.sources, isEmpty);
    final address = '#tile=${panel.uuid}';
    final link = saved.copyWith(
      type: 'link',
      control: null,
      link: DashboardLink(url: address),
    );
    final restored = DashboardPanel.fromJson(link.toJson());
    expect(
      dashboardFragmentTile(dashboardLinkUri(restored.link!.url)!),
      panel.uuid,
    );
    expect(restored.control, isNull);
    expect(dashboardLinkUri('/dashboards/board?tile=${panel.uuid}'), isNotNull);
    expect(dashboardLinkUri('https://example.com/reference'), isNotNull);
    expect(dashboardLinkUri('//example.com'), isNull);
    expect(dashboardLinkUri('javascript:alert(1)'), isNull);
    expect(dashboardLinkUri('http://user@example.com'), isNull);
  });

  test('image tiles default to PNG and persist JPEG selection', () {
    const tile = DashboardPanel(
      uuid: 'image',
      title: 'Camera',
      type: 'image',
      x: 0,
      y: 0,
      w: 5,
      h: 4,
    );
    expect(panelTypeLabel(tile.type, language: 'ru'), 'Изображение');
    expect(tile.toJson(), isNot(contains('image_format')));
    expect(
      DashboardPanel.fromJson(tile.toJson()).imageFormat,
      DashboardImageFormat.png,
    );
    expect(
      DashboardPanel.fromJson(tile.toJson()..['image_format'] = 'png')
          .imageFormat,
      DashboardImageFormat.png,
    );

    final jpeg = tile.copyWith(imageFormat: DashboardImageFormat.jpeg);
    final restored = DashboardPanel.fromJson(jpeg.toJson()).copyWith(x: -4);
    expect(jpeg.toJson()['image_format'], 'jpeg');
    expect(restored.imageFormat, DashboardImageFormat.jpeg);
    expect(
      restored.copyWith(type: 'text').toJson(),
      isNot(contains('image_format')),
    );
  });

  test('PNG tiles verify type and image dimensions before passing bytes to Flutter', () {
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNg+F8OAAJ5AXc4DvUaAAAAAElFTkSuQmCC';
    expect(decodeDashboardImage(png), base64Decode(png));
    expect(
      decodeDashboardImage({'image': 'data:image/png;base64,$png'}),
      isNotNull,
    );
    expect(decodeDashboardImage(base64Encode(utf8.encode('<svg/>'))), isNull);
    final large = base64Decode(png);
    ByteData.sublistView(large)
      ..setUint32(16, 0xffffffff)
      ..setUint32(20, 0xffffffff);
    expect(decodeDashboardImage(base64Encode(large)), isNull);
  });

  test('JPEG tiles verify format, byte count and image dimensions', () {
    const jpeg =
        '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRof'
        'Hh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAADAAQBAREA/8QAFAAB'
        'AAAAAAAAAAAAAAAAAAAAB//EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8ALH//2Q==';
    Uint8List? decode(Object value) =>
        decodeDashboardImage(value, format: DashboardImageFormat.jpeg);

    final bytes = base64Decode(jpeg);
    expect(decode(jpeg), bytes);
    expect(
      decode(jsonEncode({'image': 'data:image/jpeg;base64,$jpeg'})),
      bytes,
    );
    expect(decodeDashboardImage(jpeg), isNull);
    expect(decode('data:image/png;base64,$jpeg'), isNull);
    expect(decode(base64Encode(bytes.sublist(0, bytes.length - 2))), isNull);
    final oversized = Uint8List(65537)..setAll(0, bytes);
    oversized.setAll(oversized.length - 2, [0xff, 0xd9]);
    expect(decode(base64Encode(oversized)), isNull);

    final frame = bytes.indexOf(0xc0);
    ByteData.sublistView(bytes)
      ..setUint16(frame + 4, 4096)
      ..setUint16(frame + 6, 4096);
    expect(decode(base64Encode(bytes)), isNull);
  });

  test('source names default to hidden and explicit display settings survive a save', () {
    const table = DashboardPanel(
      uuid: 'table',
      title: 'Readings',
      type: 'table',
      x: 0,
      y: 0,
      w: 5,
      h: 3,
    );
    final inherited = DashboardPanel.fromJson(
      table.toJson()..remove('show_source'),
    );
    expect(inherited.showTime, isTrue);
    expect(inherited.showSource, isFalse);
    expect(inherited.toJson(), isNot(contains('show_time')));
    expect(inherited.toJson()['show_source'], isFalse);

    final changed = table.copyWith(showTime: false, showSource: true);
    final restored = DashboardPanel.fromJson(changed.toJson());
    expect(restored.showTime, isFalse);
    expect(restored.showSource, isTrue);
  });

  test(
    'a layout saves signed grid positions through the regular session',
    () async {
      final tile = DashboardPanel(
        uuid: newDashboardTileId(),
        title: 'Показания',
        type: 'stat',
        x: -4,
        y: 1,
        w: 4,
        h: 2,
        statistic: 'count',
        colors: const DashboardColors(start: '#63C7FF', end: '#FC6C82'),
        sources: const [
          DashboardSource(unitIoUuid: 'io1', fieldPath: 'reading'),
        ],
      );
      final board = _dashboard.copyWith(tiles: [tile]);
      final client = MockClient((req) async {
        expect(req.method, 'PUT');
        expect(req.url.path, '/api/v1/dashboards/d1');
        expect(req.headers['x-auth-token'], 'token');
        expect(jsonDecode(req.body), board.toJson());
        return http.Response(
          jsonEncode({...board.toJson(), 'uuid': board.uuid, 'revision': 4}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final updated = await PepeunitApi(
        'https://unit.example',
        client: client,
      ).saveDashboard('token', board);
      expect(updated.revision, 4);
      expect(updated.tiles.single.x, -4);
      expect(updated.tiles.single.statistic, 'count');
      expect(updated.tiles.single.sources.single.fieldPath, 'reading');
      final moved = updated.tiles.single.copyWith(x: 0);
      expect(moved.colors?.start, '#63C7FF');
      expect(moved.colors?.end, '#FC6C82');
      expect(moved.copyWith(colors: null).toJson(), isNot(contains('colors')));
    },
  );

  test('automatic and fixed colors have a sparse JSON representation', () {
    expect(DashboardColors.fromJson(null), isNull);
    expect(DashboardColors.fromJson({'start': '#F06'}), isNull);
    expect(DashboardColors.fromJson({'start': '#FF0066\n'}), isNull);
    expect(
      DashboardColors.fromJson({'start': '#ff0066', 'end': 'red'}),
      isNull,
    );
    final colors = DashboardColors.fromJson({'start': '#ff0066'});
    expect(colors?.toJson(), {'start': '#ff0066'});
  });

  test(
    'a range request keeps typed points and selected Unit YAML metadata',
    () async {
      final from = DateTime.utc(2026, 12, 10);
      final to = from.add(const Duration(hours: 1));
      final client = MockClient((req) async {
        expect(req.url.path, '/api/v1/dashboards/d1/data');
        expect(
          req.url.queryParameters['from'],
          '${from.millisecondsSinceEpoch}',
        );
        expect(req.url.queryParameters['to'], '${to.millisecondsSinceEpoch}');
        return http.Response(
          jsonEncode({
            'tiles': [
              {
                'uuid': 'p1',
                'series': [
                  {
                    'unit_io_uuid': 'io1',
                    'name': 'Температура',
                    'data_type': 'number',
                    'sample_count': 17,
                    'points': [
                      {'time': from.millisecondsSinceEpoch, 'value': 23.5},
                    ],
                  },
                ],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final data = await PepeunitApi(
        'https://unit.example',
        client: client,
      ).dashboardData('token', 'd1', from: from, to: to);
      final schema = DashboardSourceSchema.fromDefinition({
        'type': 'object',
        'fields': {
          'sensor': {
            'type': 'object',
            'fields': {
              'temperature': {
                'type': 'float',
                'unit': '°C',
                'min': -20,
                'max': 100,
              },
            },
          },
        },
      });
      final series = data['p1']!.single.withSchema(
        schema,
        fieldPath: 'sensor.temperature',
      );
      expect(series.unit, '°C');
      expect(series.min, -20);
      expect(series.max, 100);
      expect(series.sampleCount, 17);
      expect(series.points.single.time, from);
      expect(series.points.single.value, 23.5);
    },
  );

  test(
    'structured values follow the declared schema and text stays literal',
    () {
      final series = DashboardSeries(
        unitIoUuid: 'io1',
        name: 'state',
        points: [DashboardPoint(time: DateTime.utc(2026), value: 'true')],
      );
      expect(
        series
            .withSchema(const DashboardSourceSchema(dataType: 'string'))
            .points
            .single
            .value,
        'true',
      );
      expect(
        series
            .withSchema(const DashboardSourceSchema(dataType: 'bool'))
            .points
            .single
            .value,
        isTrue,
      );
    },
  );

  test('a draft reads unsaved tile data with timestamps using POST', () async {
    final tile = DashboardPanel(
      uuid: newDashboardTileId(),
      title: 'Температура',
      type: 'histogram',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
      sources: const [
        DashboardSource(unitIoUuid: 'io1', fieldPath: 'readings'),
      ],
    );
    final to = DateTime.utc(2026, 12, 10, 4);
    final api = PepeunitApi(
      'https://unit.example',
      client: MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/api/v1/dashboards/d1/data');
        expect(req.url.queryParameters['to'], '${to.millisecondsSinceEpoch}');
        expect(req.headers['x-auth-token'], 'token');
        expect(jsonDecode(req.body), {
          'time_range_seconds': 3600,
          'tiles': [tile.toJson()],
        });
        return http.Response(
          jsonEncode({
            'tiles': [
              {
                'uuid': tile.uuid,
                'series': [
                  {
                    'unit_io_uuid': 'io1',
                    'name': 'Теплица · readings',
                    'data_type': 'array',
                    'points': [
                      {
                        'time': to.millisecondsSinceEpoch,
                        'value': [22.2, 23.8],
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final data = await api.previewDashboardData(
      'token',
      'd1',
      tiles: [tile],
      timeRangeSeconds: 3600,
      to: to,
    );
    expect(data[tile.uuid]!.single.points.single.time, to);
    expect(data[tile.uuid]!.single.points.single.value, [22.2, 23.8]);
  });

  test('a missing preview method asks for an updated server build', () async {
    final methods = <String>[];
    final preview = PepeunitApi(
      'https://unit.example',
      client: MockClient((req) async {
        methods.add(req.method);
        return http.Response('', 405, headers: {'allow': 'GET,HEAD'});
      }),
    ).previewDashboardData('token', 'd1', tiles: [], timeRangeSeconds: 3600);

    await expectLater(
      preview,
      throwsA(
        isA<LocalFailure>()
            .having(
              (error) => error.ru,
              'Russian',
              contains('Обновите серверную сборку'),
            )
            .having(
              (error) => error.en,
              'English',
              contains('Update the server build'),
            ),
      ),
    );
    expect(methods, ['POST']);
  });

  test(
    'preview preserves structured feature, permission and validation errors',
    () async {
      for (final (status, body) in [
        (405, '{"error_code":342100,"detail":"Feature disabled"}'),
        (
          403,
          '{"error_code":100110,"detail":"Dashboard belongs to another user"}',
        ),
        (422, '{"detail":[{"type":"invalid_dashboard","loc":["body"]}]}'),
      ]) {
        final preview =
            PepeunitApi(
              'https://unit.example',
              client: MockClient((_) async => http.Response(body, status)),
            ).previewDashboardData(
              'token',
              'd1',
              tiles: [],
              timeRangeSeconds: 3600,
            );

        await expectLater(
          preview,
          throwsA(
            isA<ApiException>()
                .having((error) => error.status, 'status', status)
                .having((error) => error.body, 'response body', body),
          ),
        );
      }
    },
  );

  testWidgets('a signed-in user can open panels', (tester) async {
    final api = _DashApi();
    await _show(tester, api, const DashboardsPage(scope: searchScaleTick));
    expect(api.order, 'desc');
    expect(api.iconRequests, isEmpty);
    expect(find.bySemanticsLabel('Теплица'), findsOneWidget);
    expect(find.text('Добавить панель'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    final title = find.text('Панели');
    final importAction = find.bySemanticsLabel('Импорт');
    final add = find.bySemanticsLabel('Добавить панель');
    expect(tester.getCenter(importAction).dy, tester.getCenter(title).dy);
    expect(tester.getCenter(add).dy, tester.getCenter(title).dy);
    expect(tester.getSize(importAction).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(add).width, greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
  });

  test('dashboard binding checks retry a throttled request', () async {
    var requests = 0;
    final api = PepeunitApi(
      'https://unit.example',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/dashboards/bindings/input');
        if (++requests == 1) {
          return http.Response('', 429, headers: {'retry-after': '0'});
        }
        return http.Response('{"key":"input","topic":"control"}', 200);
      }),
    );
    final hint = await api.dashboardBinding(
      't',
      'input',
      control: true,
      command: {
        'mode': 'buttons',
        'payloads': ['60'],
      },
    );
    expect(hint.topic, 'control');
    expect(requests, 2);
  });

  testWidgets('the section menu holds back, add and search', (tester) async {
    await _show(tester, _DashApi(), const DashboardsMenuPage());
    expect(find.bySemanticsLabel('Назад'), findsOneWidget);
    expect(find.bySemanticsLabel('Добавить панель'), findsOneWidget);
    expect(find.bySemanticsLabel('Поиск'), findsOneWidget);
  });

  testWidgets('dropped control panels can be connected before use', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const originalInput = '470eae8d-5598-4a7e-b2ec-ace10bc9f053';
    final tile = DashboardPanel(
      uuid: newDashboardTileId(),
      title: 'Join network',
      type: 'controls',
      x: -3,
      y: -2,
      w: 6,
      h: 4,
      control: const DashboardControl(
        unitIoUuid: originalInput,
        mode: 'buttons',
        buttons: [DashboardControlButton(label: 'Permit join', payload: '1')],
      ),
    );
    final file = DashboardTransfer.export(
      dashboard: _dashboard.copyWith(tiles: [tile]),
      origin: 'https://another.example',
      panels: [tile],
      hints: const {
        originalInput: DashboardBindingHint(
          key: originalInput,
          topic: 'control',
          direction: 'Input',
          repositoryName: 'Zigbee Station',
        ),
      },
    );
    final api = _DashboardControlApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: DashboardPage(uuid: 'd1')),
      ),
    );
    await tester.pumpAndSettle();
    tester
        .widget<FileDrop>(find.byType(FileDrop))
        .onDrop(
          DropDoneDetails(
            files: [
              DropItemFile.fromData(
                file.encode(),
                name: 'controls.json',
                path: 'controls.json',
              ),
            ],
            localPosition: Offset.zero,
            globalPosition: Offset.zero,
          ),
        );
    await tester.pumpAndSettle();

    final imported = api.saved!.tiles.single;
    expect(imported.uuid, isNot(tile.uuid));
    expect(imported.pendingBindings.single.topic, 'control');
    expect(find.text('Permit join'), findsNothing);
    expect(api.bindingChecks, isEmpty);
    expect(api.sent, isEmpty);

    await tester.tap(find.text('Привязать I/O'));
    await tester.pumpAndSettle();
    expect(find.text('Zigbee Station'), findsWidgets);
    await tester.tap(find.text('Вход · control'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo device'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'control'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await tester.pumpAndSettle();
    expect(api.saved!.tiles.single.pendingBindings, isEmpty);
    expect(api.saved!.tiles.single.control?.unitIoUuid, 'input');
    expect(api.bindingChecks.single?.value, ['1']);
    expect(api.sent, isEmpty);

    await tester.tap(find.text('Permit join'));
    await tester.pumpAndSettle();
    expect(api.sent, [('t', 'input', '1')]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('whole dashboard round trip checks and reuses local inputs', (
    tester,
  ) async {
    const input = 'fe429433-09f6-42a6-8e4f-570e2786eafa';
    final template = _dashboard.copyWith(
      timeRangeSeconds: 7200,
      refreshSeconds: 15,
      tiles: [
        DashboardPanel(
          uuid: newDashboardTileId(),
          title: 'Permit join',
          type: 'controls',
          x: 2,
          y: 3,
          w: 5,
          h: 4,
          control: const DashboardControl(
            unitIoUuid: input,
            mode: 'buttons',
            buttons: [DashboardControlButton(label: 'Join', payload: '60')],
          ),
        ),
      ],
    );
    final files = MemoryKeyFilePort();
    final api = _DashboardControlApi()..saved = template;
    final model = AppModel(
      store: MemoryVaultStore(),
      files: files,
      api: (_) => api,
    );
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        userUuid: 'me',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: DashboardPage(uuid: 'd1')),
      ),
    );
    await tester.pumpAndSettle();
    final settings = find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == 'dashboard-actions',
    );
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Экспорт'));
    await tester.pumpAndSettle();
    expect(files.savedName, '${template.name}.json');
    final file = DashboardTransfer.decode(files.saved!);
    expect(file.bindings.values.single.originUuid, input);
    expect(file.bindings.values.single.hint.topic, 'control');
    expect(api.bindingChecks, [null]);

    files.nextPick = files.saved;
    api.bindingChecks.clear();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Импорт'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Импорт'));
    await tester.pumpAndSettle();

    final imported = api.imported!;
    expect(imported.name, '${template.name} (копия)');
    expect((imported.timeRangeSeconds, imported.refreshSeconds), (7200, 15));
    final tile = imported.tiles.single;
    expect((tile.x, tile.y, tile.w, tile.h), (2, 3, 5, 4));
    expect(tile.uuid, isNot(template.tiles.single.uuid));
    expect(tile.pendingBindings, isEmpty);
    expect(tile.control?.unitIoUuid, input);
    expect(api.bindingChecks.single?.value, ['60']);
    expect(api.sent, isEmpty);
    expect(find.byKey(const ValueKey('dashboard-import-name')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a signed-in user can add and save dashboard buttons',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _DashboardControlApi();
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          userUuid: 'me',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: DashboardPage(uuid: 'd1')),
        ),
      );
      await tester.pumpAndSettle();
      Finder toolbarButton(String hint) => find.byWidgetPredicate(
        (widget) => widget is CatalogButton && widget.hint == hint,
      );
      final add = toolbarButton('add-tile');
      final controls = find.widgetWithText(MenuItemButton, 'Управление');
      final editor = find.byType(DashboardControlEditor);
      final supportsShortcuts =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;
      expect(find.text('Добавить'), findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(controls);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DashboardControlEditor>(editor).dashboardUuid,
        supportsShortcuts ? _dashboard.uuid : null,
      );
      expect(tester.widget<DashboardControlEditor>(editor).panel, isNull);

      await tester.tap(find.text('Demo device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('control'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Добавить кнопку'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Удалить кнопку'), findsNWidgets(2));
      expect(
        find.text('Горячая клавиша'),
        supportsShortcuts ? findsNWidgets(2) : findsNothing,
      );

      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.label is Text &&
            (widget.decoration!.label! as Text).data == label,
      );
      await tester.enterText(field('JSON').first, '0');
      await tester.enterText(field('Подпись кнопки').last, 'Run command');
      await tester.enterText(field('JSON').last, '1');
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      final tile = api.saved!.tiles.single;
      expect(tile.type, 'controls');
      expect(tile.control?.buttons.map((button) => button.payload), ['0', '1']);
      expect(editor, findsNothing);
      await tester.tap(find.text('Run command'));
      await tester.pumpAndSettle();
      expect(api.sent, [('t', 'input', '1')]);

      await tester.binding.setSurfaceSize(const Size(320, 680));
      await tester.pumpAndSettle();
      final actions = toolbarButton('dashboard-actions');
      expect(tester.widget<CatalogButton>(actions).iconOnly, isTrue);
      await tester.tap(actions);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Изменить'));
      await tester.pumpAndSettle();
      await tester.tap(actions);
      await tester.pumpAndSettle();
      expect(tester.widget<MenuItemButton>(controls).onPressed, isNotNull);
      await tester.tap(controls);
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.linux,
    }),
  );

  testWidgets('a hidden dashboard stops polling until it becomes visible', (
    tester,
  ) async {
    final api = _DashboardRefreshApi();
    const interval = Duration(seconds: 5);
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.resumed);
    addTearDown(() => lifecycle(AppLifecycleState.resumed));

    await _show(tester, api, const DashboardPage(uuid: 'd1'));
    expect(api.dataReads, 1);

    await tester.pump(interval);
    expect(api.dataReads, 2);

    lifecycle(AppLifecycleState.inactive);
    await tester.pump(interval);
    expect(api.dataReads, 3);

    lifecycle(AppLifecycleState.hidden);
    await tester.pump(interval * 3);
    expect(api.dataReads, 3);

    lifecycle(AppLifecycleState.inactive);
    await tester.pump();
    expect(api.dataReads, 4);
    lifecycle(AppLifecycleState.resumed);
    await tester.pump();
    expect(api.dataReads, 4);

    await tester.pump(interval);
    expect(api.dataReads, 5);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a scheduled refresh keeps the chart and its controls steady', (
    tester,
  ) async {
    final api = _DashboardRefreshApi();
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.resumed);
    await _show(tester, api, const DashboardPage(uuid: 'd1'));

    final controls = find.byType(DashboardTimingControls);
    final chart = find.byType(PanelVisualization);
    final controlsBefore = tester.widget<DashboardTimingControls>(controls);
    final chartBefore = tester.widget<PanelVisualization>(chart);
    expect(api.dataReads, 1);

    final pending = api.pending = Completer<void>();
    await tester.pump(const Duration(seconds: 5));
    expect(api.dataReads, 2);
    expect(
      tester.widget<DashboardTimingControls>(controls),
      same(controlsBefore),
    );
    expect(tester.widget<PanelVisualization>(chart), same(chartBefore));
    final refresh = controlsBefore.onRefresh;
    expect(refresh, isNotNull);
    refresh!();
    expect(api.dataReads, 2);

    pending.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<DashboardTimingControls>(controls).onRefresh, refresh);
    expect(
      tester
          .widget<PanelVisualization>(chart)
          .series
          .single
          .points
          .single
          .value,
      2,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unchanged samples keep a stat still until new data arrives', (
    tester,
  ) async {
    final api = _DashboardRefreshApi()..fixedValue = 15;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _show(tester, api, const DashboardPage(uuid: 'd1'));

    final controls = find.byType(DashboardTimingControls);
    final chart = find.byType(PanelVisualization);
    final originalControls = tester.widget<DashboardTimingControls>(controls);
    final originalChart = tester.widget<PanelVisualization>(chart);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(api.dataReads, 2);
    expect(
      tester.widget<DashboardTimingControls>(controls),
      same(originalControls),
    );
    expect(tester.widget<PanelVisualization>(chart), same(originalChart));

    api.fixedValue = 16;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(api.dataReads, 3);
    final updated = tester.widget<PanelVisualization>(chart);
    expect(updated, isNot(same(originalChart)));
    expect(updated.series.single.points.single.value, 16);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('dashboard decoding reuses overlapping, unchanged samples', () {
    Map<String, Object?> response(List<Map<String, Object?>> points) => {
      'tiles': [
        {
          'uuid': 'chart',
          'series': [
            {'unit_io_uuid': 'sensor', 'name': 'Room', 'points': points},
          ],
        },
      ],
    };
    Map<String, Object?> sample(int time, Object? value) => {
      'time': time,
      'value': value,
    };
    final first = DashboardSeries.tiles(
      response([
        sample(10, -1),
        sample(20, {
          'nested': [1, true],
        }),
        sample(30, '{"value":5}'),
      ]),
    );
    final before = first['chart']!.single;
    final second = DashboardSeries.tiles(
      response([
        sample(20, {
          'nested': [1, true],
        }),
        sample(30, '{"value":6}'),
        sample(40, null),
      ]),
      previous: first,
    );
    expect(second['chart']!.single.points.first, same(before.points[1]));
    expect(second['chart']!.single.points[1].value, '{"value":6}');
    expect(second['chart']!.single.points.last.value, isNull);
    final unchanged = DashboardSeries.tiles(
      response([
        sample(20, {
          'nested': [1, true],
        }),
        sample(30, '{"value":6}'),
        sample(40, null),
      ]),
      previous: second,
    );
    expect(unchanged, same(second));
  });
}

Future<void> _show(WidgetTester tester, _DashApi api, Widget page) async {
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
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}

class _DashApi extends PepeunitApi {
  _DashApi() : super('https://devunit.pepeunit.com');

  String? order;
  final iconRequests = <String>[];

  @override
  Future<Uint8List> icon(String token, String uuid) async {
    iconRequests.add(uuid);
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNg+F8OAAJ5AXc4DvUaAAAAAElFTkSuQmCC',
    );
  }

  @override
  Future<({int count, List<Dashboard> dashboards})> dashboards({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    this.order = order;
    return (count: 1, dashboards: [_dashboard]);
  }
}

class _DashboardRefreshApi extends _DashApi {
  var dataReads = 0;
  int? fixedValue;
  Completer<void>? pending;

  @override
  Future<Dashboard> readDashboard(String token, String uuid) async =>
      _dashboard.copyWith(
        refreshSeconds: 5,
        tiles: const [
          DashboardPanel(
            uuid: 'chart',
            title: 'Temperature',
            type: 'stat',
            x: -3,
            y: -2,
            w: 6,
            h: 4,
            sources: [DashboardSource(unitIoUuid: 'sensor')],
          ),
        ],
      );

  @override
  Future<UnitIoSchema?> readUnitIoSchema(String token, String uuid) async =>
      null;

  @override
  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) async {
    dataReads++;
    final value = fixedValue ?? dataReads;
    await pending?.future;
    return DashboardSeries.tiles({
      'tiles': [
        {
          'uuid': 'chart',
          'series': [
            {
              'unit_io_uuid': 'sensor',
              'name': 'Temperature',
              'points': [
                {
                  'time': DateTime.utc(2025).millisecondsSinceEpoch,
                  'value': value,
                },
              ],
            },
          ],
        },
      ],
    }, previous: previous);
  }
}

class _DashboardControlApi extends _DashboardRefreshApi {
  final sent = <(String, String, String)>[];
  final bindingChecks = <MapEntry<String, Object?>?>[];
  Dashboard? saved;
  Dashboard? imported;

  static const _input = UnitIo(
    uuid: 'input',
    type: 'Input',
    visibility: 'Private',
    rewritable: true,
    topic: 'control',
    updated: '',
    pipeActive: false,
    created: '',
    unitUuid: 'unit',
    creatorUuid: 'me',
  );

  static const _unit = Unit(
    uuid: 'unit',
    iconUuid: '',
    visibility: 'Private',
    name: 'Demo device',
    created: '',
    auto: false,
    branch: '',
    updated: '',
    creatorUuid: 'me',
    repoUuid: 'repo',
  );

  @override
  Future<Dashboard> readDashboard(String token, String uuid) async =>
      saved ?? _dashboard.copyWith(refreshSeconds: 0);

  @override
  Future<Dashboard> saveDashboard(String token, Dashboard board) async =>
      saved = board;

  @override
  Future<Dashboard> importDashboard(String token, Dashboard board) async =>
      imported = board;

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
  }) async => (count: 1, units: const [_unit]);

  @override
  Future<({int count, List<UnitIo> ios})> unitIos({
    required String token,
    required int offset,
    required int limit,
    String? unitUuid,
    String search = '',
    List<String>? types,
    String? outputUuid,
    String order = 'asc',
  }) async => (count: 1, ios: const [_input]);

  @override
  Future<void> checkInputState(String token, String uuid, String state) async {}

  @override
  Future<DashboardBindingHint> dashboardBinding(
    String token,
    String uuid, {
    required bool control,
    Map<String, Object?>? command,
  }) async {
    bindingChecks.add(
      command?.entries.singleWhere((entry) => entry.key == 'payloads'),
    );
    return DashboardBindingHint(
      key: uuid,
      topic: 'control',
      direction: 'Input',
    );
  }

  @override
  Future<void> publishInputMessage(
    String token,
    String uuid,
    String state,
  ) async {
    sent.add((token, uuid, state));
  }
}
