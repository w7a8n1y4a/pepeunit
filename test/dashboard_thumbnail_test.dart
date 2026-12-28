import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_canvas.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_thumbnail.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_page.dart';
import 'package:pepeunit_client/features/workspace/entity_search_page.dart';
import 'package:pepeunit_client/hive/hex_order.dart';
import 'package:pepeunit_client/instances/instance.dart';

import 'support/local_account.dart';

const _preview = [
  {'type': 'stat', 'x': -9, 'y': -4, 'w': 5, 'h': 3},
  {'type': 'bargauge', 'x': -4, 'y': -4, 'w': 6, 'h': 3},
  {'type': 'stat', 'x': 2, 'y': -4, 'w': 5, 'h': 3},
  {
    'type': 'timeseries',
    'x': -9,
    'y': -1,
    'w': 10,
    'h': 5,
    'colors': {'start': '#5ADCAD', 'end': '#93C6FF'},
  },
  {'type': 'histogram', 'x': 1, 'y': -1, 'w': 6, 'h': 5},
  {'type': 'logs', 'x': -9, 'y': 4, 'w': 10, 'h': 4},
  {'type': 'controls', 'x': 1, 'y': 4, 'w': 6, 'h': 4},
];

void main() {
  test('fits native tile proportions including negative coordinates', () {
    const size = Size(170, 105);
    final tiles = _preview
        .map(DashboardPreviewTile.fromJson)
        .whereType<DashboardPreviewTile>()
        .toList();
    final rects = dashboardThumbnailRects(tiles, size);
    final nativeRects = [
      for (final tile in tiles)
        dashboardTileRect((x: tile.x, y: tile.y, w: tile.w, h: tile.h)),
    ];
    final scale = rects.first.width / nativeRects.first.width;
    for (final (index, rect) in rects.indexed) {
      expect(rect.height, closeTo(nativeRects[index].height * scale, .001));
      expect(
        rect.left - rects.first.left,
        closeTo(
          (nativeRects[index].left - nativeRects.first.left) * scale,
          .001,
        ),
      );
      expect(
        rect.top - rects.first.top,
        closeTo((nativeRects[index].top - nativeRects.first.top) * scale, .001),
      );
    }
    final extent = rects.reduce((a, b) => a.expandToInclude(b));
    expect(extent.center.dx, closeTo(size.width / 2, .001));
    expect(extent.center.dy, closeTo(size.height / 2, .001));
    expect(extent.width, lessThan(size.width));
    expect(extent.height, lessThan(size.height));
    expect(dashboardThumbnailRects([], size), isEmpty);
  });

  testWidgets('dashboard catalog paints the layout from the list request', (
    tester,
  ) async {
    final requests = <Uri>[];
    await _show(tester, requests, const DashboardsPage(scope: searchScaleTick));

    final preview = tester.widget<DashboardThumbnail>(
      find.byType(DashboardThumbnail),
    );
    expect(
      preview.tiles.map((tile) => tile.type),
      _preview.map((tile) => tile['type']),
    );
    expect(preview.tiles[3].colors?.start, '#5ADCAD');
    expect(find.bySemanticsLabel('Lab overview'), findsOneWidget);
    expect(_pathsAfterInstanceLookup(requests), ['/api/v1/dashboards']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global dashboard search paints the same preview', (
    tester,
  ) async {
    final requests = <Uri>[];
    await _show(tester, requests, const EntitySearchPage());
    await tester.tap(find.text('Панели'));
    await tester.enterText(
      find.byKey(const ValueKey('entity-search-field')),
      'Lab',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    final preview = tester.widget<DashboardThumbnail>(
      find.byType(DashboardThumbnail),
    );
    expect(preview.tiles, hasLength(_preview.length));
    expect(find.bySemanticsLabel('Lab overview'), findsOneWidget);
    expect(_pathsAfterInstanceLookup(requests), ['/api/v1/dashboards']);
    expect(tester.takeException(), isNull);
  });
}

Iterable<String> _pathsAfterInstanceLookup(List<Uri> requests) =>
    requests.map((uri) => uri.path).where((path) => path != instancePath);

Future<void> _show(WidgetTester tester, List<Uri> requests, Widget page) async {
  final api = PepeunitApi(
    originOf(devInstanceUrl),
    client: MockClient((req) async {
      requests.add(req.url);
      if (req.url.path != '/api/v1/dashboards') return http.Response('{}', 404);
      return http.Response(
        jsonEncode({
          'count': 1,
          'dashboards': [
            {'uuid': 'lab', 'name': 'Lab overview', 'preview': _preview},
          ],
        }),
        200,
      );
    }),
  );
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  addTearDown(model.dispose);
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
    AppScope(
      model: model,
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
}
