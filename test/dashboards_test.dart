import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_chrome.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_menu_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_page.dart';
import 'package:pepeunit_client/hive/hex_order.dart';
import 'package:pepeunit_client/hive/hex_scene.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/main.dart' show pepeunitTooltipTheme;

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
    expect(panelTypes.map((type) => type.value).toSet(), hasLength(17));
    expect(panelTypeLabel('timeseries'), 'Time series');
    expect(dashboardNameOk('Температура воды'), isTrue);
    expect(dashboardNameOk('  '), isFalse);
    expect(dashboardNameOk('x' * 121), isFalse);
  });

  test(
    'table columns default to visible and hidden columns survive a save',
    () {
      const table = DashboardPanel(
        uuid: 'table',
        title: 'Readings',
        type: 'table',
        x: 0,
        y: 0,
        w: 5,
        h: 3,
      );
      final inherited = DashboardPanel.fromJson(table.toJson());
      expect(inherited.showTime, isTrue);
      expect(inherited.showSource, isTrue);
      expect(inherited.toJson(), isNot(contains('show_time')));
      expect(inherited.toJson(), isNot(contains('show_source')));

      final changed = table.copyWith(showTime: false, showSource: false);
      final restored = DashboardPanel.fromJson(changed.toJson());
      expect(restored.showTime, isFalse);
      expect(restored.showSource, isFalse);
    },
  );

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

  testWidgets('a signed-in user can open panels with admin Grafana disabled', (
    tester,
  ) async {
    final api = _DashApi();
    await _show(tester, api, const DashboardsPage(scope: searchScaleTick));
    expect(api.order, 'desc');
    expect(find.bySemanticsLabel('Теплица'), findsOneWidget);
    expect(find.text('Добавить панель'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the section menu holds back, add and search', (tester) async {
    await _show(tester, _DashApi(), const DashboardsMenuPage());
    expect(find.bySemanticsLabel('Назад'), findsOneWidget);
    expect(find.bySemanticsLabel('Добавить панель'), findsOneWidget);
    expect(find.bySemanticsLabel('Поиск'), findsOneWidget);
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
      grafana: false,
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
