import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_chart_data.dart';
import 'package:pepeunit_client/dashboards/dashboard_chart_inputs.dart';

const _first = DashboardSource(unitIoUuid: 'one');
const _second = DashboardSource(unitIoUuid: 'two');
const _tile = DashboardPanel(
  uuid: 'chart',
  title: 'Chart',
  type: 'timeseries',
  sources: [_first, _second],
  x: 0,
  y: 0,
  w: 1,
  h: 1,
);

void main() {
  test('suggestions follow the selection while definitions arrive', () {
    final selected = <String, DashboardSource>{};
    final schemas = <String, DashboardSourceSchema>{};
    final inputs = DashboardChartInputs(selected.values, schemas);
    String? suggest() => inputs.suggest((id) => id, fieldFormula: false);
    expect(suggest(), isNull);
    selected['one'] = const DashboardSource(unitIoUuid: 'one', lastOnly: true);
    expect(suggest(), 'stat');
    expect(inputs.suggest((_) => 'log', fieldFormula: false), 'logs');
    schemas['one'] = const DashboardSourceSchema(dataType: 'string');
    expect(suggest(), 'text');
    expect(inputs.supports('image'), isTrue);
    schemas['one'] = const DashboardSourceSchema(
      dataType: 'array',
      itemDataType: 'float',
      unit: 'm',
    );
    expect(suggest(), 'histogram');
    expect(inputs.supports('gauge'), isFalse);
    expect(inputs.sourceUnits('timeseries', DashboardAxis.x), ['m']);
    expect(inputs.sharedUnit, 'm');
    selected['two'] = _second;
    expect(inputs.supports('image'), isFalse);
    expect(inputs.sourceUnits('timeseries', DashboardAxis.x), isEmpty);
    expect(suggest(), 'timeseries');
    schemas['two'] = const DashboardSourceSchema(dataType: 'bool');
    expect(suggest(), 'table');
  });

  test(
    'nested XY coordinates and object formulas keep distinct requirements',
    () {
      const schema = DashboardSourceSchema(
        dataType: 'object',
        fields: [
          DashboardField(path: 'pair', dataType: 'object'),
          DashboardField(path: 'pair.x', dataType: 'float', unit: 'm'),
          DashboardField(path: 'pair.y', dataType: 'int', unit: 's'),
        ],
      );
      const inputs = DashboardChartInputs(
        [DashboardSource(unitIoUuid: 'one', fieldPath: 'pair')],
        {'one': schema},
      );
      expect(schema.defaultChartField, isNull);
      expect(inputs.supports('xychart'), isTrue);
      expect(inputs.requiresFieldFormula('xychart'), isFalse);
      expect(inputs.sourceUnits('xychart', DashboardAxis.x), ['m']);
      expect(inputs.sourceUnits('xychart', DashboardAxis.y), ['s']);
      expect(inputs.requiresFieldFormula('timeseries'), isTrue);
      expect(inputs.requiresFieldFormula('piechart'), isFalse);
      expect(inputs.suggest((id) => id, fieldFormula: false), 'table');
      expect(inputs.suggest((id) => id, fieldFormula: true), 'timeseries');
      const single = DashboardSourceSchema(
        dataType: 'object',
        fields: [
          DashboardField(path: 'x', dataType: 'int'),
          DashboardField(path: 'label', dataType: 'text'),
        ],
      );
      expect(single.defaultChartField, 'x');
      expect(
        const DashboardChartInputs(
          [_first],
          {'one': single},
        ).supports('xychart'),
        isFalse,
      );
    },
  );

  test('ordered axes retain saved conversions only for matching sources', () {
    const inputs = DashboardChartInputs(
      [_first, _second],
      {
        'one': DashboardSourceSchema(dataType: 'float', unit: 'm'),
        'two': DashboardSourceSchema(dataType: 'int', unit: 's'),
      },
    );
    expect(inputs.sharedUnit, isNull);
    expect(inputs.sourceUnits('xychart', DashboardAxis.x), ['m']);
    expect(inputs.sourceUnits('xychart', DashboardAxis.y), ['s']);
    final saved = _tile.copyWith(
      type: 'xychart',
      xTransform: const DashboardValueTransform(unit: 'cm'),
    );
    bool keeps(DashboardPanel tile) =>
        inputs.keepsSavedUnit(tile, 'xychart', DashboardAxis.x, 'cm');
    expect(keeps(saved), isTrue);
    final latest = saved.copyWith(
      sources: [
        const DashboardSource(unitIoUuid: 'one', lastOnly: true),
        _second,
      ],
    );
    expect(keeps(latest), isTrue);
    expect(saved.readsSameData(latest), isFalse);
    expect(keeps(saved.copyWith(sources: [_second, _first])), isFalse);
    expect(keeps(saved.copyWith(type: 'stat')), isFalse);
  });

  final at = DateTime.utc(2026, 12, 1);
  final series = {
    _tile.uuid: [
      DashboardSeries(
        unitIoUuid: 'one',
        name: 'First',
        points: [DashboardPoint(time: at, value: 42)],
      ),
    ],
  };
  DashboardChartData read(
    DashboardPanel tile, {
    int shift = 0,
    bool empty = false,
  }) {
    final to = at.add(Duration(seconds: shift));
    return DashboardChartData(
      tiles: [tile],
      series: empty ? const {} : series,
      timeRangeSeconds: 60,
      from: to.subtract(const Duration(minutes: 1)),
      to: to,
    );
  }

  test('moving the window only redraws populated plots with a time axis', () {
    final previous = read(_tile);
    final next = read(_tile, shift: 5);
    expect(next.canSkipRefresh(previous), isFalse);
    expect(next.invalidates(previous, _tile.uuid), isTrue);
    expect(next.invalidates(previous, 'note'), isFalse);
    expect(next.forTile(_tile, 60)?.end, at.add(const Duration(seconds: 5)));
    final stat = _tile.copyWith(type: 'stat');
    final updated = read(stat, shift: 5);
    expect(updated.canSkipRefresh(read(stat)), isTrue);
    expect(updated.forTile(stat, 60)?.end, isNull);
    expect(
      read(
        _tile,
        shift: 5,
        empty: true,
      ).canSkipRefresh(read(_tile, empty: true)),
      isTrue,
    );
  });

  test('changing a range, statistic, field, order or sample policy discards stale data', () {
    final data = read(_tile);
    expect(
      data.forTile(_tile.copyWith(title: 'New'), 60)?.series,
      same(series[_tile.uuid]),
    );
    expect(data.forTile(_tile, 120), isNull);
    for (final changed in [
      _tile.copyWith(statistic: 'count'),
      _tile.copyWith(sources: [_second, _first]),
      _tile.copyWith(
        sources: [
          const DashboardSource(unitIoUuid: 'one', lastOnly: true),
          _second,
        ],
      ),
      _tile.copyWith(
        sources: [
          const DashboardSource(unitIoUuid: 'one', fieldPath: 'x'),
          _second,
        ],
      ),
    ]) {
      expect(data.forTile(changed, 60), isNull);
      expect(read(changed).invalidates(data, _tile.uuid), isTrue);
    }
    expect(
      _tile
          .copyWith(pendingBindings: [const DashboardBindingHint(key: 'one')])
          .readsData,
      isFalse,
    );
  });
}
