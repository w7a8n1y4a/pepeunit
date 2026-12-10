import 'dart:math' as math;

typedef _UnitLabels = ({String en, String ru});

const _prefixes = <int, _UnitLabels>{
  -4: (en: 'p', ru: 'п'),
  -3: (en: 'n', ru: 'н'),
  -2: (en: 'µ', ru: 'мк'),
  -1: (en: 'm', ru: 'м'),
  0: (en: '', ru: ''),
  1: (en: 'k', ru: 'к'),
  2: (en: 'M', ru: 'М'),
  3: (en: 'G', ru: 'Г'),
  4: (en: 'T', ru: 'Т'),
  5: (en: 'P', ru: 'П'),
  6: (en: 'E', ru: 'Э'),
};

class _MetricUnit {
  const _MetricUnit(this.en, this.ru, {this.min = -4, this.max = 6});

  final String en;
  final String ru;
  final int min;
  final int max;
}

const _metricUnits = <String, _MetricUnit>{
  'By': _MetricUnit('B', 'Б', min: 0),
  'B': _MetricUnit('B', 'Б', min: 0),
  'bit': _MetricUnit('bit', 'бит', min: 0),
  's': _MetricUnit('s', 'с', max: 0),
  'Hz': _MetricUnit('Hz', 'Гц'),
  'V': _MetricUnit('V', 'В'),
  'A': _MetricUnit('A', 'А'),
  'W': _MetricUnit('W', 'Вт'),
  'W.h': _MetricUnit('Wh', 'Вт·ч'),
  'J': _MetricUnit('J', 'Дж'),
  'Pa': _MetricUnit('Pa', 'Па'),
  'N': _MetricUnit('N', 'Н'),
  'Ohm': _MetricUnit('Ω', 'Ом'),
  'F': _MetricUnit('F', 'Ф'),
  'H': _MetricUnit('H', 'Гн'),
  'm': _MetricUnit('m', 'м'),
  'm2': _MetricUnit('m²', 'м²', min: 0, max: 0),
  'm3': _MetricUnit('m³', 'м³', min: 0, max: 0),
  'g': _MetricUnit('g', 'г'),
  'L': _MetricUnit('L', 'л'),
  'l': _MetricUnit('L', 'л'),
  'mol': _MetricUnit('mol', 'моль'),
};

const _plainUnits = <String, _UnitLabels>{
  '1': (en: '', ru: ''),
  'Cel': (en: '°C', ru: '°C'),
  '[degF]': (en: '°F', ru: '°F'),
  'K': (en: 'K', ru: 'К'),
  'deg': (en: '°', ru: '°'),
  'rad': (en: 'rad', ru: 'рад'),
  'min': (en: 'min', ru: 'мин'),
  'h': (en: 'h', ru: 'ч'),
  'd': (en: 'd', ru: 'сут'),
  'wk': (en: 'wk', ru: 'нед'),
  'a': (en: 'yr', ru: 'г'),
  'bar': (en: 'bar', ru: 'бар'),
  '[mmHg]': (en: 'mmHg', ru: 'мм рт. ст.'),
};

class _DisplayUnit {
  const _DisplayUnit(this.label, this.ru, {this.metric, this.scale = 0});

  factory _DisplayUnit.parse(String? unit, String language) {
    final ru = language == 'ru';
    final source = unit?.trim() ?? '';
    final slash = source.indexOf('/');
    final numerator = slash < 0 ? source : source.substring(0, slash);
    final suffix = slash < 0
        ? ''
        : '/${dashboardUnitLabel(source.substring(slash + 1), language: language)}';

    _DisplayUnit metricUnit(_MetricUnit metric, int scale) => _DisplayUnit(
      '${ru ? metric.ru : metric.en}$suffix',
      ru,
      metric: metric,
      scale: scale,
    );

    final direct = _metricUnits[numerator];
    if (direct != null) return metricUnit(direct, 0);
    for (final (scale, prefix)
        in _prefixes.entries
            .where((entry) => entry.key != 0)
            .map(
              (entry) => (entry.key, entry.key == -2 ? 'u' : entry.value.en),
            )) {
      if (!numerator.startsWith(prefix)) continue;
      final metric = _metricUnits[numerator.substring(prefix.length)];
      if (metric != null && scale >= metric.min && scale <= metric.max) {
        return metricUnit(metric, scale);
      }
    }
    final plain = _plainUnits[numerator];
    return _DisplayUnit(
      '${(ru ? plain?.ru : plain?.en) ?? numerator}$suffix',
      ru,
    );
  }

  final String label;
  final bool ru;
  final _MetricUnit? metric;
  final int scale;

  String labelAt(int scale) {
    final prefix = _prefixes[scale]!;
    return '${ru ? prefix.ru : prefix.en}$label';
  }
}

String dashboardUnitLabel(String? unit, {required String language}) {
  final display = _DisplayUnit.parse(unit, language);
  return display.labelAt(display.scale);
}

String dashboardNumberLabel(
  num value, {
  required String language,
  String? unit,
  double? step,
}) {
  if (!value.isFinite) return '—';
  final display = _DisplayUnit.parse(unit, language);
  final number = value.toDouble();
  if (step == null && display.label.isEmpty) {
    if (value is int) return value.toString();
    if (number == number.truncateToDouble()) return _decimal(number, 17);
  }

  final metric = display.metric;
  var scale = display.scale;
  var scaled = number;
  if (metric != null && scaled != 0) {
    while (scaled.abs() >= 1000 && scale < metric.max) {
      scaled /= 1000;
      scale++;
    }
    while (scaled.abs() < 1 && scale > metric.min) {
      scaled *= 1000;
      scale--;
    }
  }

  var precision = 3;
  if (step != null && step.isFinite && step > 0 && scaled != 0) {
    final distance =
        math.log(scaled.abs()) -
        math.log(step) +
        (scale - display.scale) * math.log(1000);
    precision = ((distance / math.ln10).ceil() + 1).clamp(3, 16);
  }
  final raw = _decimal(scaled, precision);
  final text = display.ru ? raw.replaceFirst('.', ',') : raw;
  final label = display.labelAt(scale);
  return label.isEmpty ? text : '$text $label';
}

final _trailingFractionZeros = RegExp(r'\.?0+$');

String _decimal(double value, int precision) {
  if (value == 0) return '0';
  final [mantissa, exponent] = value.toStringAsExponential().split('e');
  final sign = mantissa.startsWith('-') ? '-' : '';
  final significant = mantissa.substring(sign.length).replaceFirst('.', '');
  final digits = significant.substring(
    0,
    math.min(precision, significant.length),
  );
  final position = 1 + int.parse(exponent);
  final expanded = switch (position) {
    <= 0 => '0.${'0' * -position}$digits',
    _ when position >= digits.length => digits.padRight(position, '0'),
    _ => '${digits.substring(0, position)}.${digits.substring(position)}',
  };
  final trimmed = expanded.contains('.')
      ? expanded.replaceFirst(_trailingFractionZeros, '')
      : expanded;
  return '$sign$trimmed';
}
