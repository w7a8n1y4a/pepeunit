import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard_formula.dart';
import 'package:pepeunit_client/dashboards/dashboard_units.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('formulas apply arithmetic precedence and bounded math functions', () {
    expect(DashboardFormula.parse('(N - 1) / (N + 1)').evaluate(3), .5);
    expect(DashboardFormula.parse('-N^2 + 2^-2 + 1E1').evaluate(3), 1.25);
    expect(DashboardFormula.parse('2 ^ 3 ^ 2').evaluate(0), 512);
    expect(DashboardFormula.parse('max(abs(N), sqrt(9))').evaluate(-2), 3);
    expect(
      DashboardFormula.parse('log10(1e3) + .5').evaluate(0),
      closeTo(3.5, 1e-14),
    );
  });

  test(
    'formula parser rejects unsupported syntax and excessive complexity',
    () {
      for (final expression in [
        '',
        'X = N',
        'N + M',
        'N += 1',
        '2 N',
        'sqrt(N, 2)',
        'min(N)',
        '1e309',
        'process(N)',
        '[N]',
        "${'(' * 32}N${')' * 32}",
        ' ' * DashboardFormula.maxLength + 'N',
      ]) {
        expect(
          () => DashboardFormula.parse(expression),
          throwsFormatException,
          reason: expression,
        );
      }
    },
  );

  test('invalid sample calculations return a gap', () {
    expect(DashboardFormula.parse('2 * N / N').evaluate(0), isNull);
    expect(DashboardFormula.parse('1 / (1 / N)').evaluate(0), isNull);
    expect(DashboardFormula.parse('sqrt(N)').evaluate(-1), isNull);
    expect(DashboardFormula.parse('exp(N)').evaluate(1e9), isNull);
    expect(DashboardFormula.parse('N^0').evaluate(double.infinity), isNull);
  });

  test('field paths read numeric values from the same object sample', () {
    final formula = DashboardFormula.parse(
      r'100 * (memory.ram_size - memory.ram_free) / $.memory.ram_size',
    );
    final sample = {
      'memory': {'ram_free': 50, 'ram_size': 200},
    };
    expect(formula.usesFields, isTrue);
    expect(formula.evaluateFields(sample), 75);
    expect(formula.evaluateFields({}), isNull);
    expect(
      formula.evaluateFields({
        'memory': {'ram_free': '50', 'ram_size': 200},
      }),
      isNull,
    );
    expect(
      formula.evaluateFields({
        'memory': {'ram_free': 0, 'ram_size': 0},
      }),
      isNull,
    );
    expect(DashboardFormula.parse('n + 1').evaluate(2), 3);
    expect(
      DashboardFormula.parse(r'N + $.gain')
          .evaluateFields({'gain': 2}, value: 4),
      6,
    );
  });

  test(
    'bundled UCUM conversions respect magnitude and temperature offsets',
    () async {
      final loading = DashboardUnits.load();
      expect(DashboardUnits.load(), same(loading));
      final units = await loading;
      expect(
        units.conversion('Pa', 'mm[Hg]')!.evaluate(101325),
        closeTo(760, 0.001),
      );
      expect(
        units.conversion('kPa', 'mm[Hg]')!.evaluate(101.325),
        closeTo(760, 0.001),
      );
      expect(units.conversion('K', 'Cel')!.evaluate(273.15), closeTo(0, 1e-10));
      expect(
        units.conversion('Cel', '[degF]')!.evaluate(0),
        closeTo(32, 1e-10),
      );
      expect(units.conversion('mm', 'm')!.evaluate(1200), closeTo(1.2, 1e-12));
      expect(units.conversion('m/s', 'km/h')!.evaluate(10), closeTo(36, 1e-12));
      expect(
        units.conversion('mL/min', 'L/s')!.evaluate(60000),
        closeTo(1, 1e-12),
      );
      expect(units.conversion('m2', 'cm2')!.evaluate(1), closeTo(1e4, 1e-12));
    },
  );

  test(
    'unit choices exclude incompatible and unavailable conversions',
    () async {
      final units = await DashboardUnits.load();
      final pressure = units.compatibleTargets('Pa');
      expect(pressure, containsAll(['kPa', 'mm[Hg]', 'bar']));
      expect(pressure, isNot(contains('Cel')));
      expect(units.compatibleTargets('km/h'), contains('m/s'));
      expect(units.compatibleTargets('K'), contains('Cel'));
      expect(units.compatibleTargets('unknown'), isEmpty);
      expect(units.conversion('s', 'm'), isNull);
      expect(units.conversion('Cel/s', 'K/s'), isNull);
      expect(units.conversion('B[SPL]', 'Pa'), isNull);
      expect(units.conversion('m', 'cm')!.evaluate(double.nan), isNull);
    },
  );

  test('the bundled UCUM registry matches the neighbouring server', () async {
    if (kIsWeb) return;
    final server = File(
      '../pepeunit_server/src/interface_adapters/outbound/measurement/ucum-registry.json',
    );
    if (!await server.exists()) return;
    expect(
      await rootBundle.loadString(DashboardUnits.asset),
      await server.readAsString(),
    );
  });
}
