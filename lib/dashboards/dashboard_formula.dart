import 'dart:math' as math;

typedef _Sample = ({double number, Map? fields});
typedef _Expression = double Function(_Sample sample);
typedef _Binary = double Function(double left, double right);
typedef _Function = double Function(List<double> arguments);

/// Arithmetic over a numeric sample or named fields from one object sample.
class DashboardFormula {
  const DashboardFormula._(this._expression, this.usesFields);

  static const maxLength = 256;

  static String? fieldToken(String path) {
    final token = '\$.$path';
    if (token.length > maxLength) return null;
    return _Parser._fieldPath.matchAsPrefix(token)?.end == token.length
        ? token
        : null;
  }

  factory DashboardFormula.parse(String expression) {
    if (expression.length > maxLength) {
      throw const FormatException('Formula is too long');
    }
    final parser = _Parser(expression);
    final parsed = parser.parse();
    return DashboardFormula._(parsed, parser.usesFields);
  }

  final _Expression _expression;
  final bool usesFields;

  double? evaluate(num value) {
    if (!value.isFinite) return null;
    return _evaluate((number: value.toDouble(), fields: null));
  }

  double? evaluateFields(Map fields, {num? value}) =>
      _evaluate((number: value?.toDouble() ?? double.nan, fields: fields));

  double? _evaluate(_Sample sample) {
    final result = _expression(sample);
    return result.isFinite ? result : null;
  }
}

class _Parser {
  _Parser(this.source);

  static const _maxDepth = 32;
  static final _number = RegExp(
    r'(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?',
  );
  static final _fieldPath = RegExp(
    r'(?:\$\.[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*'
    r'|[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)+)',
  );
  static final _identifier = RegExp(r'[A-Za-z][A-Za-z0-9]*');
  static final _space = RegExp(r'\s*');

  static final Map<String, (int, int, _Binary)> _operators = {
    '+': (1, 2, (left, right) => left + right),
    '-': (1, 2, (left, right) => left - right),
    '*': (2, 3, (left, right) => left * right),
    '/': (2, 3, (left, right) => left / right),
    '^': (4, 4, (left, right) => math.pow(left, right).toDouble()),
  };

  static final Map<String, (int, _Function)> _functions = {
    'abs': (1, (args) => args[0].abs()),
    'sqrt': (1, (args) => math.sqrt(args[0])),
    'exp': (1, (args) => math.exp(args[0])),
    'ln': (1, (args) => math.log(args[0])),
    'log10': (1, (args) => math.log(args[0]) / math.ln10),
    'sin': (1, (args) => math.sin(args[0])),
    'cos': (1, (args) => math.cos(args[0])),
    'round': (1, (args) => args[0].roundToDouble()),
    'min': (2, (args) => math.min(args[0], args[1])),
    'max': (2, (args) => math.max(args[0], args[1])),
  };

  final String source;
  var _offset = 0;
  var usesFields = false;

  _Expression parse() {
    final result = _expression(0, 0);
    if (_peek() != null) _invalid('Unexpected token');
    return result;
  }

  _Expression _expression(int precedence, int depth) {
    if (depth >= _maxDepth) _invalid('Formula is nested too deeply');
    var left = _operand(depth);
    while (true) {
      final operator = _operators[_peek()];
      if (operator == null || operator.$1 < precedence) break;
      final (_, rightPower, apply) = operator;
      _offset++;
      final right = _expression(rightPower, depth + 1);
      left = _binary(left, right, apply);
    }
    return left;
  }

  _Expression _operand(int depth) {
    final token = _peek();
    if (token == '+' || token == '-') {
      _offset++;
      final operand = _expression(3, depth + 1);
      return token == '-' ? (value) => -operand(value) : operand;
    }
    if (_take('(')) {
      final result = _expression(0, depth + 1);
      _expect(')');
      return result;
    }
    if (_number.matchAsPrefix(source, _offset) case final match?) {
      _offset = match.end;
      final number = double.parse(match.group(0)!);
      if (!number.isFinite) _invalid('Numeric literal is out of range');
      return (_) => number;
    }
    if (_fieldPath.matchAsPrefix(source, _offset) case final match?) {
      _offset = match.end;
      final reference = match.group(0)!;
      final path =
          (reference.startsWith(r'$.') ? reference.substring(2) : reference)
              .split('.');
      usesFields = true;
      return (sample) {
        Object? value = sample.fields;
        for (final key in path) {
          if (value is! Map) return double.nan;
          value = value[key];
        }
        return value is num && value.isFinite ? value.toDouble() : double.nan;
      };
    }
    if (_identifier.matchAsPrefix(source, _offset) case final match?) {
      final name = match.group(0)!;
      _offset = match.end;
      if (name == 'N' || name == 'n') return (sample) => sample.number;
      final function = _functions[name];
      if (function == null) _invalid('Unknown variable or function');
      final (arity, apply) = function;
      _expect('(');
      final arguments = [
        for (var index = 0; index < arity; index++) _argument(index, depth + 1),
      ];
      _expect(')');
      return (value) {
        final evaluated = [for (final argument in arguments) argument(value)];
        if (evaluated.any((argument) => !argument.isFinite)) return double.nan;
        return _finite(apply(evaluated));
      };
    }
    _invalid('Expected a value');
  }

  _Expression _argument(int index, int depth) {
    if (index > 0) _expect(',');
    return _expression(0, depth);
  }

  _Expression _binary(_Expression left, _Expression right, _Binary apply) =>
      (value) {
        final a = left(value);
        final b = right(value);
        if (!a.isFinite || !b.isFinite) return double.nan;
        return _finite(apply(a, b));
      };

  static double _finite(double value) => value.isFinite ? value : double.nan;

  String? _peek() {
    _offset = _space.matchAsPrefix(source, _offset)!.end;
    return _offset < source.length ? source[_offset] : null;
  }

  bool _take(String token) {
    if (_peek() != token) return false;
    _offset++;
    return true;
  }

  void _expect(String token) {
    if (!_take(token)) _invalid('Expected $token');
  }

  Never _invalid(String message) =>
      throw FormatException(message, source, _offset);
}
