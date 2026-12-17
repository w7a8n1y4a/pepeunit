import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

class DashboardUnitConversion {
  const DashboardUnitConversion._(this._scale, this._offset);

  final double _scale;
  final double _offset;

  double? evaluate(num value) {
    final converted = value * _scale + _offset;
    return converted.isFinite ? converted : null;
  }
}

/// Affine UCUM conversions over the same data as the server's routing engine.
class DashboardUnits {
  DashboardUnits._(this._dimensions, this._atomic, this._annotations);

  // Keep this snapshot in sync with the server's
  // src/interface_adapters/outbound/measurement/ucum-registry.json.
  static const asset = 'assets/measurement/ucum-registry.json';

  static Future<DashboardUnits>? _loaded;

  static Future<DashboardUnits> load() => _loaded ??= _load();

  static Future<DashboardUnits> _load() async {
    try {
      final assetData = await rootBundle.load(asset);
      final bytes = assetData.buffer.asUint8List(
        assetData.offsetInBytes,
        assetData.lengthInBytes,
      );
      final document = jsonDecode(utf8.decode(bytes)) as Map;
      Map<String, _AtomicUnit> units(String key) => {
        for (final MapEntry(key: code, value: unit)
            in (document[key] as Map).entries)
          code as String: _AtomicUnit.fromJson(unit as List),
      };
      return DashboardUnits._(
        [
          for (final dimension in document['dimensions'] as List)
            (dimension as List).cast<int>(),
        ],
        units('units'),
        units('annotations'),
      );
    } catch (_) {
      _loaded = null;
      rethrow;
    }
  }

  final List<List<int>> _dimensions;
  final Map<String, _AtomicUnit> _atomic;
  final Map<String, _AtomicUnit> _annotations;

  static const _commonTargets = [
    'K',
    'Cel',
    '[degF]',
    'Pa',
    'hPa',
    'kPa',
    'MPa',
    'GPa',
    'bar',
    'mbar',
    'atm',
    'mm[Hg]',
    '[psi]',
    'mm',
    'cm',
    'm',
    'km',
    '[in_i]',
    '[ft_i]',
    '[mi_i]',
    'mm2',
    'cm2',
    'm2',
    'km2',
    'mm3',
    'cm3',
    'm3',
    'uL',
    'mL',
    'L',
    'ms',
    's',
    'min',
    'h',
    'd',
    'Hz',
    'kHz',
    'm/s',
    'km/h',
    '[mi_i]/h',
    '[kn_i]',
    'm/s2',
    'mL/min',
    'L/min',
    'L/s',
    'm3/h',
    'mg',
    'g',
    'kg',
    'g/L',
    'mg/L',
    'kg/m3',
    'mV',
    'V',
    'mA',
    'A',
    'mW',
    'W',
    'kW',
    'Wh',
    'kWh',
    'J',
    'kJ',
    'By',
    'kBy',
    'MBy',
    'GiBy',
    '1',
    '%',
  ];

  late final Map<String, List<String>> _targets = _buildTargets();

  Map<String, List<String>> _buildTargets() {
    final targets = <String, List<String>>{};
    final codes = {..._commonTargets, ...(_atomic.keys.toList()..sort())};
    for (final code in codes) {
      if (_resolve(code) case final unit?) {
        (targets[unit.dimension] ??= []).add(code);
      }
    }
    return {
      for (final entry in targets.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }

  List<String> compatibleTargets(String source) {
    final unit = _resolve(source);
    return unit == null ? const [] : _targets[unit.dimension] ?? const [];
  }

  DashboardUnitConversion? conversion(String source, String target) {
    final from = _resolve(source);
    final to = _resolve(target);
    if (from == null || to == null || from.dimension != to.dimension) {
      return null;
    }
    final scale = from.scale / to.scale;
    final offset = (from.offset - to.offset) / to.scale;
    if (scale == 0 || !scale.isFinite || !offset.isFinite) return null;
    return DashboardUnitConversion._(scale, offset);
  }

  _Unit? _resolve(String code) {
    final input = code.trim();
    if (input.isEmpty || input.length > 128) return null;
    return _symbol(input) ?? _UnitExpression(this, input).parse();
  }

  _Unit? _symbol(String symbol, {bool annotation = false}) {
    final data = (annotation ? _annotations : _atomic)[symbol];
    return data == null
        ? null
        : _Unit(
            _dimensions[data.dimension],
            data.scale,
            data.offset,
            data.fractional,
          );
  }

  _Unit _factor(double scale, {required bool fractional}) =>
      _Unit(List.filled(_dimensions.first.length, 0), scale, 0, fractional);
}

class _AtomicUnit {
  _AtomicUnit.fromJson(List data)
    : dimension = data[0] as int,
      scale = _rational(data[1] as String),
      offset = _rational(data[2] as String),
      fractional = data[3] as bool;

  final int dimension;
  final double scale;
  final double offset;
  final bool fractional;

  static double _rational(String value) {
    final separator = value.indexOf('/');
    if (separator < 0) return double.parse(value);
    return double.parse(value.substring(0, separator)) /
        double.parse(value.substring(separator + 1));
  }
}

class _Unit {
  const _Unit(this.powers, this.scale, this.offset, this.fractional);

  final List<int> powers;
  final double scale;
  final double offset;
  final bool fractional;

  String get dimension => powers.join(',');

  _Unit? combine(_Unit other, {required bool divide}) {
    if (offset != 0 || other.offset != 0) return null;
    final result = divide ? scale / other.scale : scale * other.scale;
    if (result == 0 || !result.isFinite) return null;
    return _Unit(
      [
        for (var index = 0; index < powers.length; index++)
          powers[index] + (divide ? -other.powers[index] : other.powers[index]),
      ],
      result,
      0,
      fractional || divide || other.fractional,
    );
  }

  _Unit? raise(int exponent) {
    if (exponent == 1) return this;
    if (offset != 0 || (exponent < 0 && !fractional)) return null;
    final result = math.pow(scale, exponent).toDouble();
    if (result == 0 || !result.isFinite) return null;
    return _Unit(
      [for (final power in powers) power * exponent],
      result,
      0,
      fractional,
    );
  }
}

typedef _Operand = ({_Unit? unit, String? annotation});

class _UnitExpression {
  _UnitExpression(this.registry, this.code);

  static final _positive = RegExp(r'^[1-9][0-9]*$');
  static final _exponent = RegExp(r'^(.*?)([+-]?[1-9][0-9]*)$');
  static final _annotationText = RegExp(r'^[!-z|~]*$');

  final DashboardUnits registry;
  final String code;
  var _cursor = 0;

  _Unit? parse() {
    final result = _term(0);
    if (result == null || _cursor != code.length) return null;
    if (result.unit case final unit?) return unit;
    final annotation = result.annotation!;
    return registry._symbol(annotation, annotation: true) ??
        _positiveFactor(annotation);
  }

  _Operand? _term(int depth) {
    if (depth == 24) return null;
    final reciprocal = _take('/');
    var result = _part(depth);
    while (result != null && (_peek == '.' || _peek == '/')) {
      final divide = _peek == '/';
      _cursor++;
      final right = _part(depth);
      if (right == null ||
          (divide && result.unit == null && right.unit == null)) {
        return null;
      }
      final combined = _quantity(result)
          .combine(_quantity(right), divide: divide);
      result = combined == null ? null : (unit: combined, annotation: null);
    }
    if (result == null || !reciprocal) return result;
    final inverted = result.unit == null ? _identity : result.unit!.raise(-1);
    return inverted == null ? null : (unit: inverted, annotation: null);
  }

  _Operand? _part(int depth) {
    final _Operand? operand;
    if (_take('(')) {
      operand = _term(depth + 1);
      if (!_take(')')) return null;
    } else if (_peek == '{') {
      final annotation = _readAnnotation();
      operand = annotation == null
          ? null
          : (unit: null, annotation: annotation);
    } else {
      final token = _readAtom();
      if (_simpleUnit(token) case final direct?) {
        operand = (unit: direct, annotation: null);
      } else {
        final power = _exponent.firstMatch(token);
        if (power == null) return null;
        final exponent = int.tryParse(power.group(2)!);
        if (exponent == null || exponent.abs() > 1024) return null;
        final unit = _simpleUnit(power.group(1)!)?.raise(exponent);
        operand = unit == null ? null : (unit: unit, annotation: null);
      }
    }
    if (_peek == '{' && _readAnnotation() == null) return null;
    return operand;
  }

  _Unit? _simpleUnit(String code) =>
      registry._symbol(code) ?? _positiveFactor(code);

  _Unit? _positiveFactor(String input) {
    if (!_positive.hasMatch(input)) return null;
    final scale = double.parse(input);
    return scale.isFinite ? registry._factor(scale, fractional: true) : null;
  }

  _Unit get _identity => registry._factor(1, fractional: false);

  _Unit _quantity(_Operand operand) => operand.unit ?? _identity;

  String _readAtom() {
    final start = _cursor;
    var bracket = false;
    while (_cursor < code.length) {
      final token = code[_cursor];
      if (!bracket && './(){'.contains(token)) break;
      if (token == '[') bracket = true;
      if (token == ']') bracket = false;
      _cursor++;
    }
    return code.substring(start, _cursor);
  }

  String? _readAnnotation() {
    _cursor++;
    final end = code.indexOf('}', _cursor);
    if (end < 0) return null;
    final text = code.substring(_cursor, end);
    _cursor = end + 1;
    return _annotationText.hasMatch(text) ? text : null;
  }

  String? get _peek => _cursor < code.length ? code[_cursor] : null;

  bool _take(String token) {
    if (_peek != token) return false;
    _cursor++;
    return true;
  }
}
