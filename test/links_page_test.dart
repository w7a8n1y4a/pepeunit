import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/federation/links_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_dialog.dart';
import 'package:pepeunit_client/main.dart';

import 'federation_fixture.dart';

const _row = {
  ...internalLink,
  'output_unit_name': 'Термометр',
  'input_unit_name': 'Контроллер',
  'output_topic_name': 'temperature',
  'input_topic_name': 'set_temperature',
};

Future<void> _display(WidgetTester tester, FederationFixture fixture) async {
  final font = FontLoader('OpenGost Type B')
    ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
  await font.load();
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final platform = tester.binding.platformDispatcher;
  platform.defaultRouteNameTestValue = '/links';
  addTearDown(platform.clearDefaultRouteNameTestValue);
  fixture.model.vault.language = 'ru';
  await tester.pumpWidget(
    AppScope(model: fixture.model, child: const PepeunitApp(background: false)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a dense link row and its actions fit desktop and phone layouts',
    (tester) async {
      final fixture = FederationFixture();
      fixture.replies['GET /federation/links'] = (_) => {
        'count': 14,
        'links': [
          for (var i = 0; i < 13; i++) {..._row, 'uuid': 'row-$i'},
          {
            ...proposal(),
            'output_unit_name': 'Теплица',
            'output_topic_name': 'humidity',
          },
        ],
      };
      await _display(tester, fixture);
      expect(find.text('Термометр'), findsNWidgets(13));
      expect(find.text('temperature'), findsNWidgets(13));
      expect(find.text('Внешняя'), findsOneWidget);
      expect(find.text('Ожидает подписи'), findsOneWidget);
      final first = find.byKey(const ValueKey('connection:row-0'));
      final remove = find.byKey(const ValueKey('link-remove:row-0'));
      expect(tester.getSize(first).height, lessThan(65));
      expect(tester.getCenter(remove).dy, tester.getCenter(first).dy);
      expect(
        tester.getCenter(find.text('Все')).dy,
        tester.getCenter(find.byTooltip('Следующие')).dy,
      );
      expect(
        tester.getBottomLeft(find.byKey(const ValueKey('connection:row-9'))).dy,
        lessThan(900),
      );
      for (final width in [1100.0, 1026.0, 860.0, 600.0, 390.0, 320.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getTopRight(remove).dx, lessThan(width));
      }
      await tester.click(remove);
      expect(find.text('Удалить связь?'), findsOneWidget);
      expect(find.text('Выход · Термометр · temperature'), findsOneWidget);
      await tester.click(find.text('Закрыть'));
      expect(fixture.requests, hasLength(1));
    },
  );

  testWidgets(
    'external endpoint names are fetched on demand and checked against the contract',
    (tester) async {
      final fixture = FederationFixture();
      fixture.replies['GET /federation/links'] = (_) => {
        'count': 1,
        'links': [
          {
            ...proposal(),
            'output_unit_name': 'Weather station',
            'output_topic_name': 'temperature',
          },
        ],
      };
      fixture.replies['POST /peers/$peerId/search-units'] = (_) => {
        'count': 1,
        'units': [
          {'uuid': inputUnit, 'name': 'Remote panel'},
        ],
      };
      fixture.replies['POST /peers/$peerId/list-unit-io'] = (_) => {
        'owner_key_hash': destination.owner,
        'unit_ios': [
          {'uuid': inputIo, 'name': 'ambient', 'type': 'Input'},
        ],
      };
      await tester.pumpWidget(fixture.screen(const LinksPage()));
      await tester.pumpAndSettle();
      expect(fixture.requests, hasLength(1));
      await tester.click(find.byKey(const ValueKey('resolve:$inputIo')));
      expect(find.text('Remote panel'), findsOneWidget);
      expect(find.text('ambient · other.example'), findsOneWidget);
    },
  );

  testWidgets(
    'name search is debounced, keeps the filter and resets the page',
    (tester) async {
      final fixture = FederationFixture(limit: 1);
      fixture.replies['GET /federation/links'] = (_) => {
        'count': 3,
        'links': [_row],
      };
      await tester.pumpWidget(fixture.screen(const LinksPage(topic: outputIo)));
      await tester.pumpAndSettle();
      await tester.click(find.byKey(const ValueKey('links-filter-internal')));
      await tester.click(find.byTooltip('Next'));
      expect(fixture.requests.last.url.queryParameters['offset'], '1');
      final field = find.byKey(const ValueKey('links-search'));
      await tester.enterText(field, 'sensor');
      await tester.enterText(field, '  Термометр  ');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(fixture.requests, hasLength(4));
      expect(fixture.requests.last.url.queryParameters, {
        'offset': '0',
        'limit': '1',
        'type': 'Internal',
        'search_string': 'Термометр',
        'unit_io_uuid': outputIo,
      });
      await tester.click(find.text('Proposals'));
      expect(fixture.requests.last.url.queryParameters['status'], 'Pending');
      expect(
        fixture.requests.last.url.queryParameters['search_string'],
        'Термометр',
      );
    },
  );

  testWidgets('the two endpoint searches work independently on the page', (
    tester,
  ) async {
    final fixture = FederationFixture();
    fixture.replies['GET /federation/links'] = (_) => {'count': 0, 'links': []};
    fixture.replies['GET /units'] = (request) {
      final direction = request.url.queryParameters['unit_io_type'];
      final output = direction == 'Output';
      return {
        'count': 1,
        'units': [
          {
            'uuid': output ? outputUnit : inputUnit,
            'name': output ? 'Термометр' : 'Контроллер',
            'creator_uuid': 'me',
            'unit_ios': [
              {
                'uuid': output ? outputIo : inputIo,
                'topic_name': output ? 'temperature' : 'set_temperature',
                'type': direction,
              },
              {'uuid': 'second', 'topic_name': 'humidity', 'type': direction},
            ],
          },
        ],
      };
    };
    await _display(tester, fixture);
    await tester.click(find.byKey(const ValueKey('links-create')));
    expect(find.byType(WorkspaceDialog), findsNothing);
    final outputPanel = find.byKey(const ValueKey('link-output'));
    final inputPanel = find.byKey(const ValueKey('link-input'));
    expect(tester.getTopLeft(outputPanel).dy, tester.getTopLeft(inputPanel).dy);
    await tester.enterText(
      find.byKey(const ValueKey('link-output-device-search')),
      'Терм',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(fixture.requests.last.url.queryParameters['search_string'], 'Терм');
    expect(fixture.requests.last.url.queryParameters['unit_io_type'], 'Output');
    expect(fixture.requests.last.url.queryParameters['creator_uuid'], 'me');
    await tester.click(find.text('Термометр'));
    await tester.enterText(
      find.byKey(const ValueKey('link-output-topic-search')),
      'TemP',
    );
    await tester.pumpAndSettle();
    expect(find.text('humidity'), findsNothing);
    await tester.click(find.text('temperature'));
    await tester.click(find.byKey(const ValueKey('link-input-all')));
    expect(fixture.requests.last.url.queryParameters['creator_uuid'], isNull);
    await tester.click(find.text('Контроллер'));
    await tester.click(find.text('set_temperature'));
    expect(find.byKey(const ValueKey('link-submit')), findsOneWidget);
    await tester.click(find.text('Внешняя'));
    expect(find.text('temperature'), findsOneWidget);
    expect(find.text('set_temperature'), findsNothing);
    expect(find.byKey(const ValueKey('link-submit')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('link-instance-search')),
      'missing',
    );
    await tester.pumpAndSettle();
    expect(find.text('Инстансы не найдены.'), findsOneWidget);
    tester.view.physicalSize = const Size(340, 800);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(inputPanel).dy,
      greaterThan(tester.getTopLeft(outputPanel).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
