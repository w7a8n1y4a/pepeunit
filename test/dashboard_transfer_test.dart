import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_transfer.dart';
import 'package:pepeunit_client/locale/failure.dart';

const _origin = 'https://origin.example';
const _state = 'aaaaaaaa-0000-4000-8000-000000000001';
const _input = 'aaaaaaaa-0000-4000-8000-000000000002';
const _linked = 'aaaaaaaa-0000-4000-8000-000000000003';
const _chart = DashboardPanel(
  uuid: 'aaaaaaaa-0000-4000-8000-000000000004',
  title: 'Memory',
  type: 'timeseries',
  x: -2,
  y: -1,
  w: 3,
  h: 2,
  xTransform: DashboardValueTransform(formula: r'$.total - $.free'),
  sources: [
    DashboardSource(unitIoUuid: _state, fieldPath: 'memory', lastOnly: true),
  ],
);
const _control = DashboardPanel(
  uuid: 'aaaaaaaa-0000-4000-8000-000000000005',
  title: 'Run',
  type: 'controls',
  x: 1,
  y: -1,
  w: 3,
  h: 2,
  control: DashboardControl(
    unitIoUuid: _input,
    mode: 'buttons',
    buttons: [
      DashboardControlButton(
        label: 'Run',
        payload: '{}',
        linkedCommands: [
          DashboardControlCommand(unitIoUuid: _linked, payload: 'false'),
        ],
      ),
    ],
  ),
);
final _link = DashboardPanel(
  uuid: 'aaaaaaaa-0000-4000-8000-000000000006',
  title: 'Show memory',
  type: 'link',
  x: -2,
  y: 1,
  w: 3,
  h: 2,
  link: DashboardLink(url: '#tile=${_chart.uuid}'),
);
final _board = Dashboard(
  uuid: 'aaaaaaaa-0000-4000-8000-000000000007',
  name: 'Monitoring',
  timeRangeSeconds: 3600,
  refreshSeconds: 15,
  tiles: [_chart, _control, _link],
);

void main() {
  test(
    'dashboard transfer preserves settings and remaps unauthorized sources',
    () {
      final exported = DashboardTransfer.export(
        dashboard: _board,
        origin: _origin,
        hints: {
          _state: const DashboardBindingHint(
            key: _state,
            topic: 'State',
            direction: 'Output',
            repositoryUrl: 'https://git.example/zigbee-station',
          ),
        },
      );
      final decoded = DashboardTransfer.decode(exported.encode());
      expect(decoded.kind, DashboardTransferKind.dashboard);
      expect(decoded.fileName, 'Monitoring.json');
      expect(decoded.timeRangeSeconds, 3600);
      expect(decoded.refreshSeconds, 15);
      expect(decoded.matchesOrigin('$_origin/'), isTrue);
      expect(decoded.matchesOrigin('https://destination.example'), isFalse);

      final imported = decoded.materialize(
        resolved: {
          for (final entry in decoded.bindings.entries)
            if (entry.value.originUuid == _input)
              (key: entry.key, control: true): _input,
        },
      );
      final chart = imported[0];
      final control = imported[1];
      expect(chart.uuid, isNot(_chart.uuid));
      expect(imported[2].link?.url, '#tile=${chart.uuid}');
      final hint = chart.pendingBindings.single;
      expect(hint.topic, 'State');
      expect(hint.repositoryUrl, 'https://git.example/zigbee-station');
      expect(chart.sources.single.unitIoUuid, hint.key);
      expect(hint.key, isNot(_state));
      expect(chart.sources.single.fieldPath, 'memory');
      expect(chart.sources.single.lastOnly, isTrue);
      expect(chart.xTransform?.formula, r'$.total - $.free');
      expect(control.control?.unitIoUuid, _input);
      final linked = control.control?.buttons.single.linkedCommands.single;
      expect(linked?.payload, 'false');
      expect(linked?.unitIoUuid, control.pendingBindings.single.key);
      expect(linked?.unitIoUuid, isNot(_linked));
      final rebound = DashboardPanel.fromJson(control.toJson())
          .rebindIo(linked!.unitIoUuid, _linked);
      expect(rebound.pendingBindings, isEmpty);
      expect(
        rebound.control?.buttons.single.linkedCommands.single.unitIoUuid,
        _linked,
      );

      final reexport = DashboardTransfer.export(
        dashboard: _board.copyWith(tiles: imported),
        origin: 'https://destination.example',
      );
      final missing = reexport.bindings.values.singleWhere(
        (binding) => binding.hint.topic == 'State',
      );
      expect(missing.originUuid, isNull);
      expect(missing.hint.direction, 'Output');
    },
  );

  test(
    'appending a panel selection keeps relative geometry and existing panels',
    () {
      final exported = DashboardTransfer.export(
        dashboard: _board,
        origin: _origin,
        panels: [_chart, _control],
      );
      final decoded = DashboardTransfer.decode(exported.encode());
      expect(decoded.kind, DashboardTransferKind.panels);
      expect(decoded.fileName, 'Monitoring-panels.json');
      final result = appendDashboardPanels([
        _chart.copyWith(x: -2, y: -1),
      ], decoded.materialize());
      expect(result.first.x, -2);
      expect(result.first.y, -1);
      expect(result[2].x - result[1].x, _control.x - _chart.x);
      expect(result[2].y - result[1].y, 0);
      for (final imported in result.skip(1)) {
        final fixed = result.first;
        expect(
          imported.x >= fixed.x + fixed.w ||
              imported.x + imported.w <= fixed.x ||
              imported.y >= fixed.y + fixed.h ||
              imported.y + imported.h <= fixed.y,
          isTrue,
        );
      }
    },
  );

  test('legacy same-dashboard links follow imported targets', () {
    final url = '/dashboards/${_board.uuid}?tile=${_chart.uuid}';
    final link = _link.copyWith(
      link: DashboardLink(url: url, label: 'Go'),
    );
    final board = _board.copyWith(tiles: [_chart, link]);
    final full = DashboardTransfer.export(dashboard: board, origin: _origin);
    final imported = DashboardTransfer.decode(full.encode()).materialize();
    expect(imported.last.link?.url, '#tile=${imported.first.uuid}');
    expect(imported.last.link?.label, 'Go');

    final partial = DashboardTransfer.export(
      dashboard: board,
      origin: _origin,
      panels: [link],
    );
    expect(partial.materialize().single.link?.url, url);
  });

  test('decoding rejects broken or unsupported transfer files', () {
    final encoded = DashboardTransfer.export(
      dashboard: _board,
      origin: _origin,
    ).encode();
    final json = jsonDecode(utf8.decode(encoded)) as Map<String, Object?>;
    expect(
      () => DashboardTransfer.decode(
        utf8.encode(jsonEncode({...json, 'version': 2})),
      ),
      throwsA(isA<LocalFailure>()),
    );
    expect(
      () => DashboardTransfer.decode(
        utf8.encode(jsonEncode({...json, 'bindings': []})),
      ),
      throwsA(isA<LocalFailure>()),
    );
  });

  test(
    'transfer accepts the grid boundaries and rejects out-of-range tiles',
    () {
      final edge = _chart.copyWith(x: -1024, y: 1024, w: 24, h: 1);
      final file = DashboardTransfer.export(
        dashboard: _board.copyWith(tiles: [edge]),
        origin: _origin,
      );
      expect(DashboardTransfer.decode(file.encode()).tiles.single.geometry, (
        x: -1024,
        y: 1024,
        w: 24,
        h: 1,
      ));

      for (final tile in [
        edge.copyWith(x: -1025),
        edge.copyWith(y: 1025),
        edge.copyWith(w: 25),
        edge.copyWith(h: 0),
      ]) {
        final invalid = DashboardTransfer.export(
          dashboard: _board.copyWith(tiles: [tile]),
          origin: _origin,
        );
        expect(
          () => DashboardTransfer.decode(invalid.encode()),
          throwsA(isA<LocalFailure>()),
        );
      }
    },
  );
}
