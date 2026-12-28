import 'package:yaml/yaml.dart';

import '../locale/languages.dart';
import 'pipe.dart';
import 'unit.dart';

class PipeCompletion {
  const PipeCompletion({
    required this.label,
    required this.detail,
    required this.isRequired,
    required this.start,
    required this.end,
    required this.insert,
  });

  final String label;
  final String detail;
  final bool isRequired;
  final int start;
  final int end;
  final String insert;
}

class PipeDiagnostic {
  const PipeDiagnostic(this.line, this.message, [this.field]);

  final int line;
  final String message;
  final String? field;
}

const _rules = [
  'type_value_filtering',
  'filtering_values',
  'type_value_threshold',
  'threshold_min',
  'threshold_max',
];
const _textFields = ['slice_start', 'slice_end'];
const _numberFields = ['multiplication_ratio', 'round_decimal_point'];
const _fields = {
  '': [
    'active_period',
    'filters',
    'processing_policy',
    'transformations',
    'alerts',
  ],
  'active_period': ['type', 'start', 'end'],
  'filters': [
    'type_input_value',
    'max_rate',
    'max_size',
    'last_unique_check',
    'max_chars',
    ..._rules,
  ],
  'transformations': [..._numberFields, ..._textFields],
  'processing_policy': [
    'policy_type',
    'n_records_count',
    'time_window_size',
    'aggregation_functions',
  ],
  'alerts': ['is_enabled', ..._rules, 'consecutive_count', 'max_frequency'],
};

const _hints = {
  'active_period': ('Период работы', 'Active period'),
  'filters': ('Отбор сообщений', 'Message filters'),
  'transformations': ('Преобразование значений', 'Value transformations'),
  'processing_policy': ('Хранение данных', 'Storage policy'),
  'alerts': ('Условия уведомлений', 'Alert conditions'),
  'type': ('Режим работы по датам', 'Date limits'),
  'start': ('Начало, дата ISO 8601', 'Start date, ISO 8601'),
  'end': ('Окончание, дата ISO 8601', 'End date, ISO 8601'),
  'type_input_value': ('Тип входного значения', 'Input value type'),
  'max_rate': ('Интервал, 0–86400 с', 'Interval, 0–86400 s'),
  'last_unique_check': (
    'Пропускать повторы подряд',
    'Skip consecutive duplicates',
  ),
  'max_size': ('Размер в байтах, 0 без ограничения', 'Bytes, 0 for no limit'),
  'max_chars': ('Длина в символах', 'Length in characters'),
  'type_value_filtering': ('Правило отбора по списку', 'List mode'),
  'filtering_values': ('Список значений', 'List of values'),
  'type_value_threshold': ('Правило сравнения с порогом', 'Threshold mode'),
  'threshold_min': ('Нижняя граница, целое число', 'Lower bound, integer'),
  'threshold_max': ('Верхняя граница, целое число', 'Upper bound, integer'),
  'multiplication_ratio': ('Множитель', 'Multiplier'),
  'round_decimal_point': ('Знаков после запятой, 0–7', 'Decimal places, 0–7'),
  'slice_start': ('Начало среза', 'Slice start'),
  'slice_end': ('Конец среза', 'Slice end'),
  'policy_type': ('Способ хранения', 'Storage policy'),
  'n_records_count': ('Число записей, 1–1024', 'Records, 1–1024'),
  'time_window_size': ('Окно в секундах', 'Window in seconds'),
  'aggregation_functions': ('Функция агрегации', 'Aggregation function'),
  'is_enabled': ('Включить уведомления', 'Enable alerts'),
  'consecutive_count': (
    'Совпадений подряд, 1–1024',
    'Consecutive matches, 1–1024',
  ),
  'max_frequency': (
    'Интервал уведомлений, 10–86400 с',
    'Alert interval, 10–86400 s',
  ),
  'Permanent': ('Без ограничения по времени', 'Always active'),
  'FromDate': ('Начиная со start', 'From start'),
  'ToDate': ('До end', 'Until end'),
  'DateRange': ('Между start и end', 'Between start and end'),
  'Text': ('Строка', 'Text value'),
  'Number': ('Число', 'Numeric value'),
  'WhiteList': ('Значения из списка', 'Listed values'),
  'BlackList': ('Значения вне списка', 'Unlisted values'),
  'Min': ('Минимум', 'Minimum'),
  'Max': ('Максимум', 'Maximum'),
  'Range': ('Обе границы', 'Both bounds'),
  'Avg': ('Среднее', 'Average'),
  'Sum': ('Сумма', 'Sum'),
  'true': ('Да', 'Yes'),
  'false': ('Нет', 'No'),
};

Set<String> _required(String stage, Map group, Object? input) {
  final period = group['type'];
  final policy = group['policy_type'];
  final threshold = group['type_value_threshold'];
  return {
    if (stage == '') ...['active_period', 'filters', 'processing_policy'],
    if (stage == 'active_period') ...[
      'type',
      if (period == 'FromDate' || period == 'DateRange') 'start',
      if (period == 'ToDate' || period == 'DateRange') 'end',
    ],
    if (stage == 'processing_policy') ...[
      'policy_type',
      if (policy == 'NRecords') 'n_records_count',
      if (policy == 'TimeWindow' || policy == 'Aggregation') 'time_window_size',
      if (policy == 'Aggregation') 'aggregation_functions',
    ],
    if (stage == 'filters') ...['type_input_value', 'max_rate', 'max_size'],
    if (stage == 'alerts' && group['type_value_filtering'] != null)
      'filtering_values',
    if (input == 'Number' && (stage == 'filters' || stage == 'alerts')) ...[
      if (threshold == 'Min' || threshold == 'Range') 'threshold_min',
      if (threshold == 'Max' || threshold == 'Range') 'threshold_max',
    ],
  };
}

class PipeLanguage {
  const PipeLanguage({required this.language, this.options});

  final String language;
  final Map<String, Object?>? options;

  String _t(String ru, String en) => localized(language, ru, en);

  String _hint(String name) {
    final hint = _hints[name];
    if (hint != null) return _t(hint.$1, hint.$2);
    if (pipePolicies.contains(name)) return pipePolicyLabel(language, name);
    return _t('Окно в секундах', 'Window in seconds');
  }

  Map get _modes {
    final modes = options?['modes'];
    if (modes is Map && modes['Text'] is Map) {
      return {
        'Text': modes['Text'],
        if (modes['Number'] is Map) 'Number': modes['Number'],
      };
    }
    final type = options?['value_type'];
    return {
      'Text': {},
      if (type == null || type == 'int' || type == 'float') 'Number': {},
    };
  }

  List<String> _available(Object? input, String name) {
    final modes = _modes;
    final keys = modes.containsKey(input) ? [input] : modes.keys;
    final values = <String>{};
    for (final key in keys) {
      final mode = modes[key];
      if (mode is! Map) continue;
      final numeric = key == 'Number';
      final defaults = switch (name) {
        'policy_types' => numeric ? pipePolicies : pipePolicies.take(3),
        'threshold_types' =>
          numeric ? const ['Min', 'Max', 'Range'] : const <String>[],
        'aggregation_functions' =>
          numeric ? const ['Avg', 'Min', 'Max', 'Sum'] : const <String>[],
        _ => numeric ? _numberFields : _textFields,
      };
      final offered = mode[name];
      final valid = offered is List && offered.every((item) => item is String);
      values.addAll(valid ? defaults.where(offered.contains) : defaults);
    }
    return values.toList();
  }

  List<String> _choices(String key, Object? input) {
    switch (key) {
      case 'type':
        return const ['Permanent', 'FromDate', 'ToDate', 'DateRange'];
      case 'type_input_value':
        return _modes.keys.whereType<String>().toList();
      case 'type_value_filtering':
        return const ['WhiteList', 'BlackList'];
      case 'type_value_threshold':
        return _available(input, 'threshold_types');
      case 'policy_type':
        return _available(input, 'policy_types');
      case 'aggregation_functions':
        return _available(input, key);
      case 'last_unique_check':
      case 'is_enabled':
        return const ['true', 'false'];
      case 'time_window_size':
        final values = options?['time_window_sizes'];
        if (values is List) {
          final sizes = values.whereType<int>().where((s) => s > 0);
          if (sizes.isNotEmpty) return sizes.map((s) => '$s').toList();
        }
        return const [
          '60',
          '300',
          '600',
          '900',
          '1200',
          '1800',
          '3600',
          '7200',
          '10800',
          '14400',
          '21600',
          '28800',
          '43200',
          '86400',
        ];
      default:
        return const [];
    }
  }

  bool _offer(String key, Set<String> required, Object? input) {
    if (required.contains(key)) return true;
    return switch (key) {
      'start' ||
      'end' ||
      'threshold_min' ||
      'threshold_max' ||
      'time_window_size' ||
      'n_records_count' ||
      'aggregation_functions' => false,
      'type_value_threshold' => _choices(key, input).isNotEmpty,
      'slice_start' ||
      'slice_end' ||
      'multiplication_ratio' ||
      'round_decimal_point' => _available(
        input,
        'transformation_fields',
      ).contains(key),
      _ => true,
    };
  }

  /// Scan block keys even while the line being completed is not valid YAML.
  List<PipeCompletion> complete(
    String text,
    int offset, {
    bool manual = false,
  }) {
    if (offset < 0 || offset > text.length) return [];
    final start = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    final next = text.indexOf('\n', offset);
    final raw = text.substring(start, next == -1 ? text.length : next);
    final comment = raw.indexOf(RegExp(r'(^|\s)#'));
    final col = offset - start;
    if (comment >= 0 && col > comment) return [];
    final line = (comment < 0 ? raw : raw.substring(0, comment)).trimRight();
    final indent = raw.length - raw.trimLeft().length;
    final colon = line.indexOf(':');
    final value = colon >= 0 && col > colon;
    final key = (colon < 0 ? line : line.substring(0, colon)).trim();
    if (!RegExp(r'^\w*$').hasMatch(key)) return [];
    final prefix = raw.substring(0, col).trimLeft().toLowerCase();
    final groups = <String, Map<String, String>>{};
    final indents = <String, int>{};
    final mapping = RegExp(r'''^( *)['"]?(\w+)['"]? *: *([^#]*)''');
    String? current;
    String? parent;
    int? literal;
    var at = 0;
    for (final row in text.split('\n')) {
      final here = start == at;
      at += row.length + 1;
      final depth = row.length - row.trimLeft().length;
      if (literal != null) {
        if (depth > literal || row.trim().isEmpty) {
          if (here && depth > literal) return [];
          continue;
        }
        literal = null;
      }
      if (here) {
        parent = current;
        continue;
      }
      final match = mapping.firstMatch(row);
      if (match == null) continue;
      final name = match[2]!;
      final scalar = match[3]!.trim();
      if (scalar.startsWith('|') || scalar.startsWith('>')) literal = depth;
      if (depth == 0) {
        groups[name] = {};
        current = scalar.isEmpty ? name : null;
      } else if (current != null) {
        indents.putIfAbsent(current, () => depth);
        if (depth == indents[current]) {
          groups[current]![name] = scalar.replaceAll(
            RegExp(r'''^['"]|['"]$'''),
            '',
          );
        }
      }
    }
    final root = _fields['']!;
    final nested =
        parent != null &&
        (indent > 0 ||
            (prefix.isEmpty
                ? groups[parent]!.isEmpty
                : !root.any((s) => s.startsWith(prefix))));
    final stage = nested ? parent : '';
    final fields = _fields[stage];
    if (fields == null) return [];
    final group = nested ? groups[stage]! : groups;
    final input = groups['filters']?['type_input_value'];
    final needed = _required(stage, group, input);

    if (value) {
      if (!fields.contains(key)) return [];
      final body = line.substring(colon + 1).trimLeft();
      final match = RegExp(r'''^(['"]?)(\w*)\1?$''').firstMatch(body);
      if (match == null || (!manual && body.isNotEmpty && col > line.length)) {
        return [];
      }
      final quote = match[1]!;
      final token = match[2]!;
      final pos = body.isEmpty ? col : line.length - body.length;
      final typed = manual
          ? ''
          : token.substring(
              0,
              (col - pos - quote.length).clamp(0, token.length),
            );
      final space = pos == colon + 1 ? ' ' : '';
      return [
        for (final choice in _choices(key, input))
          if (choice.toLowerCase().startsWith(typed.toLowerCase()) &&
              '$quote$choice$quote' != body)
            PipeCompletion(
              label: choice,
              detail: _hint(choice),
              isRequired: needed.contains(key),
              start: start + pos,
              end: start + pos + body.length,
              insert: '$space$quote$choice$quote',
            ),
      ];
    }

    final padding = nested
        ? ' ' * (indents[stage] ?? (indent > 1 ? indent : 2))
        : '';
    final end =
        start +
        (colon >= 0
            ? colon
            : line.length > col
            ? line.length
            : col);
    final suffix = colon >= 0
        ? ''
        : nested || comment >= 0
        ? ': '
        : text.contains('\r\n')
        ? ':\r\n  '
        : ':\n  ';
    return [
      for (final required in [true, false])
        for (final field in fields)
          if (needed.contains(field) == required &&
              !group.containsKey(field) &&
              field.startsWith(prefix) &&
              !(key == field && colon >= 0) &&
              _offer(field, needed, input))
            PipeCompletion(
              label: field,
              detail: _hint(field),
              isRequired: required,
              start: start,
              end: end,
              insert: '$padding$field$suffix',
            ),
    ];
  }

  List<PipeDiagnostic> diagnose(String text) {
    final root = _document(text);
    if (root == null) return [];
    final issues = <PipeDiagnostic>[];
    final filters = root['filters'];
    final input = filters is YamlMap ? filters['type_input_value'] : null;
    void check(String stage, YamlMap group, int line) {
      final needed = _required(stage, group, input);
      for (final name in needed) {
        if (group[name] != null) continue;
        final anchor = switch (name) {
          'threshold_min' || 'threshold_max' => 'type_value_threshold',
          'start' || 'end' => 'type',
          'filtering_values' => 'type_value_filtering',
          'time_window_size' ||
          'aggregation_functions' ||
          'n_records_count' => 'policy_type',
          _ => '',
        };
        issues.add(
          PipeDiagnostic(
            _line(group, name) ?? _line(group, anchor) ?? line,
            _t('Укажите $name', 'Specify $name'),
            name,
          ),
        );
      }
      for (final node in group.nodes.keys.cast<YamlNode>()) {
        final name = node.value.toString();
        final row = node.span.start.line + 1;
        final value = group[node.value];
        if (!_fields[stage]!.contains(name)) {
          issues.add(
            PipeDiagnostic(
              row,
              _t('Неизвестный ключ $name', 'Unknown key $name'),
              name,
            ),
          );
        } else if (value == null && needed.contains(name)) {
          continue;
        } else if (stage.isEmpty) {
          if (value is YamlMap) {
            check(name, value, row);
          } else if (value != null) {
            issues.add(
              PipeDiagnostic(
                row,
                _t('В $name нужны поля', '$name requires a mapping'),
                name,
              ),
            );
          }
        } else if (value != null || _defaults.contains(name)) {
          final message = _invalid(stage, name, group, input);
          if (message != null) issues.add(PipeDiagnostic(row, message, name));
        }
      }
    }

    check('', root, 1);
    issues.sort((a, b) => a.line.compareTo(b.line));
    return issues;
  }

  static const _defaults = {
    'last_unique_check',
    'is_enabled',
    'consecutive_count',
    'max_frequency',
  };

  String? _invalid(String stage, String key, YamlMap group, Object? input) {
    final value = group[key];
    final policy = group['policy_type'];
    final threshold = group['type_value_threshold'];
    final filtered = group['type_value_filtering'] != null;
    String? rangeIssue(num n) {
      final range = options?['numeric_filter_range'];
      if (stage != 'filters' || input != 'Number' || range is! Map) return null;
      final min = range['min'], max = range['max'];
      if (min is num && max is num && (n < min || n > max)) {
        return _t(
          '$key вне диапазона UnitIO [$min, $max]',
          '$key outside UnitIO range [$min, $max]',
        );
      }
      return null;
    }

    if (stage == 'transformations' && !_offer(key, {}, input)) {
      final mode = _textFields.contains(key) ? 'Text' : 'Number';
      return _t('Для $key нужен режим $mode', '$key requires $mode mode');
    }
    switch (key) {
      case 'start':
      case 'end':
        final date = _date(value);
        if (date == null) {
          return _t(
            'Укажите дату ISO 8601 в $key',
            'Enter an ISO 8601 date for $key',
          );
        }
        if (key == 'end' && group['type'] == 'DateRange') {
          final start = _date(group['start']);
          if (start != null && !start.isBefore(date)) {
            return _t(
              'Дата end должна быть позже start',
              'end must be after start',
            );
          }
        }
        return null;
      case 'last_unique_check':
      case 'is_enabled':
        if (value is num && (value == 0 || value == 1)) return null;
        if (const {
          'true',
          'false',
          'on',
          'off',
          '1',
          '0',
          't',
          'f',
          'y',
          'n',
          'yes',
          'no',
        }.contains('$value'.toLowerCase())) {
          return null;
        }
        return _t(
          'В $key укажите true или false',
          'Use true or false for $key',
        );
      case 'filtering_values':
        if (value is! YamlList ||
            (stage == 'alerts' && filtered && value.isEmpty)) {
          return _t(
            'В $key нужен список значений',
            '$key requires a list of values',
          );
        }
        for (final item in value) {
          final number = item is bool ? (item ? 1 : 0) : item;
          if (filtered && input == 'Number' && number is! num) {
            return _t(
              'В $key допустимы только числа',
              '$key must contain numbers',
            );
          }
          if (filtered && input == 'Text' && item is! String) {
            return _t(
              'В $key допустимы только строки',
              '$key must contain strings',
            );
          }
          if (item is! String && number is! num) {
            return _t(
              'В $key нужны строки или числа',
              '$key requires strings or numbers',
            );
          }
          if (filtered && number is num) {
            final issue = rangeIssue(number);
            if (issue != null) return issue;
          }
        }
        return null;
      case 'multiplication_ratio':
        if (value is bool || num.tryParse('$value')?.isFinite == true) {
          return null;
        }
        return _t('В $key нужно число', '$key must be a number');
      case 'type':
      case 'type_input_value':
      case 'type_value_filtering':
      case 'type_value_threshold':
      case 'policy_type':
      case 'aggregation_functions':
        final choices = _choices(key, input);
        if (choices.contains(value)) return null;
        if (choices.isEmpty) {
          return _t(
            'Поле $key недоступно для этого входа',
            '$key is not available for this input',
          );
        }
        final values = choices.join(', ');
        return _t(
          'Для $key выберите одно из значений $values',
          'Choose one of $values for $key',
        );
    }

    final n = _integer(value);
    if (n == null) {
      return _t('В $key нужно целое число', '$key must be an integer');
    }
    final bounds = switch (key) {
      'max_rate' => (0, 86400),
      'consecutive_count' => (1, 1024),
      'n_records_count' when policy == 'NRecords' => (1, 1024),
      'max_frequency' => (10, 86400),
      'round_decimal_point' => (0, 7),
      _ => null,
    };
    if (bounds != null && (n < bounds.$1 || n > bounds.$2)) {
      final (low, high) = bounds;
      return _t(
        'Укажите $key от $low до $high',
        'Set $key between $low and $high',
      );
    }
    if ((key == 'max_size' || key == 'max_chars') && n < 0) {
      return _t('$key должен быть не меньше 0', '$key must be at least 0');
    }
    if (key == 'time_window_size' &&
        (policy == 'TimeWindow' || policy == 'Aggregation')) {
      final sizes = _choices(key, input);
      if (!sizes.contains('$n')) {
        final values = sizes.join(', ');
        return _t(
          'Допустимые окна в секундах — $values',
          'Allowed windows in seconds are $values',
        );
      }
    }
    if (key == 'threshold_max' && threshold == 'Range') {
      final min = _integer(group['threshold_min']);
      if (min != null && min >= n) {
        return _t(
          'threshold_max должен быть больше threshold_min',
          'threshold_max must exceed threshold_min',
        );
      }
    }
    if ((key == 'threshold_min' &&
            (threshold == 'Min' || threshold == 'Range')) ||
        (key == 'threshold_max' &&
            (threshold == 'Max' || threshold == 'Range'))) {
      return rangeIssue(n);
    }
    return null;
  }

  int issueLine(String text, PipeIssue issue) {
    final root = _document(text);
    if (root == null) return 1;
    final id = issue.stage.replaceAll('_', '').toLowerCase();
    final stage = _fields['']!
        .where((name) => name.replaceAll('_', '') == id)
        .firstOrNull;
    if (stage == null) return 1;
    final line = _line(root, stage) ?? 1;
    final group = root[stage];
    if (group is! YamlMap) return line;
    final index = RegExp(r'filtering_values\[(\d+)\]')
        .firstMatch(issue.message);
    final items = group['filtering_values'];
    if (index != null && items is YamlList) {
      final item = int.tryParse(index[1]!);
      if (item != null && item < items.length) {
        return items.nodes[item].span.start.line + 1;
      }
    }
    for (final field in _fields[stage]!) {
      if (RegExp('\\b$field\\b').hasMatch(issue.message)) {
        final row = _line(group, field);
        if (row != null) return row;
      }
    }
    if (issue.code == 316138) {
      if (stage == 'processing_policy') {
        return _line(group, 'policy_type') ?? line;
      }
      if (stage == 'filters') return _line(group, 'type_input_value') ?? line;
      final slicing =
          issue.message.startsWith('Slicing') ||
          issue.message.startsWith('Для среза');
      final fields = slicing ? _textFields : _numberFields;
      for (final field in fields) {
        final row = _line(group, field);
        if (row != null) return row;
      }
    }
    return line;
  }
}

YamlMap? _document(String text) {
  try {
    final root = loadYamlNode(text);
    return root is YamlMap ? root : null;
  } catch (_) {
    return null;
  }
}

int? _line(YamlMap map, String field) {
  for (final key in map.nodes.keys.cast<YamlNode>()) {
    if (key.value == field) return key.span.start.line + 1;
  }
  return null;
}

int? _integer(Object? value) {
  if (value is bool) return value ? 1 : 0;
  if (value is num && value.isFinite && value % 1 == 0) return value.toInt();
  if (value is String) {
    return int.tryParse(
      value.trim().replaceFirst(RegExp(r'\.0+$'), ''),
      radix: 10,
    );
  }
  return null;
}

DateTime? _date(Object? value) {
  final raw = '$value';
  final seconds = num.tryParse(raw);
  if (seconds != null &&
      seconds.isFinite &&
      seconds.abs() <= 8640000000000000) {
    final millis = seconds.abs() > 20000000000 ? seconds : seconds * 1000;
    return DateTime.fromMillisecondsSinceEpoch(millis.round(), isUtc: true);
  }
  final day = RegExp(r'^(\d{4})-(\d\d)-(\d\d)').firstMatch(raw);
  if (day == null) return null;
  final date = DateTime.utc(
    int.parse(day[1]!),
    int.parse(day[2]!),
    int.parse(day[3]!),
  );
  if (date.day != int.parse(day[3]!) || date.month != int.parse(day[2]!)) {
    return null;
  }
  if (raw.length == 10) return date;
  final stamp = DateTime.tryParse(raw);
  return stamp != null && !stamp.isUtc ? DateTime.tryParse('${raw}Z') : stamp;
}
