import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/units/pipe.dart';
import 'package:pepeunit_client/units/pipe_language.dart';
import 'package:pepeunit_client/units/unit.dart';

const _en = PipeLanguage(language: 'en');
const _limited = PipeLanguage(
  language: 'ru',
  options: {
    'value_type': 'int',
    'modes': {
      'Text': {
        'policy_types': ['LastValue', 'NRecords'],
      },
      'Number': {
        'policy_types': ['LastValue', 'Aggregation'],
        'aggregation_functions': ['Avg', 'Max'],
        'threshold_types': ['Min', 'Max'],
        'transformation_fields': ['round_decimal_point'],
      },
    },
    'numeric_filter_range': {'min': 0, 'max': 10},
    'time_window_sizes': [60, 120],
  },
);

List<PipeCompletion> _at(String text, [PipeLanguage service = _en]) =>
    service.complete(text.replaceFirst('^', ''), text.indexOf('^'));

List<String> _labels(String text, [PipeLanguage service = _en]) =>
    _at(text, service).map((c) => c.label).toList();

String _accept(String text, String label) {
  final c = _at(text).singleWhere((c) => c.label == label);
  return text.replaceFirst('^', '').replaceRange(c.start, c.end, c.insert);
}

void main() {
  test('explicit suggestions can replace a complete policy value', () {
    const text = 'processing_policy:\n  policy_type: LastValue';
    expect(_en.complete(text, text.length), isEmpty);
    final other = _en
        .complete(text, text.length, manual: true)
        .singleWhere((c) => c.label == 'NRecords');
    expect(
      text.replaceRange(other.start, other.end, other.insert),
      endsWith('policy_type: NRecords'),
    );
  });

  test(
    'required keys first, existing keys above and below the cursor excluded',
    () {
      final root = _at('^\nfilters:\n  type_input_value: Text');
      expect(root.where((c) => c.isRequired).map((c) => c.label), [
        'active_period',
        'processing_policy',
      ]);
      expect(root.last.isRequired, isFalse);
      expect(_accept('fil^', 'filters'), 'filters:\n  ');
      const filters = 'filters:\n    max_rate: 0\n    ^\n    max_size: 10';
      final children = _at(filters);
      expect(children.first.label, 'type_input_value');
      expect(children.first.insert, '    type_input_value: ');
      expect(children.where((c) => c.isRequired), hasLength(1));
      expect(_labels(filters), isNot(contains('max_size')));
      expect(_labels(filters), isNot(contains('max_rate')));
      expect(_accept('filters:\nma^', 'max_size'), 'filters:\n  max_size: ');
      expect(
        _accept('filters:\n  max_s^: 77', 'max_size'),
        'filters:\n  max_size: 77',
      );
    },
  );

  test(
    'value completion preserves quotes, CRLF, comments and UTF-16 offsets',
    () {
      expect(
        _accept(
          "# 🌡️\r\nprocessing_policy:\r\n  policy_type: 'Ti^me' # kept\r\n",
          'TimeWindow',
        ),
        "# 🌡️\r\nprocessing_policy:\r\n  policy_type: 'TimeWindow' # kept\r\n",
      );
      expect(
        _accept('alerts:\n  is_enabled:^', 'true'),
        'alerts:\n  is_enabled: true',
      );
      expect(
        _accept('active_period:\n  type: "Fr^', 'FromDate'),
        'active_period:\n  type: "FromDate"',
      );
      for (final text in [
        '# pro^',
        'filters:\n  type_input_value: Text # a^',
        'filters:\n  - item^',
        'filters:\n  note: |\n    ma^',
        'filters:\n  filtering_values: [x,^',
      ]) {
        expect(_at(text), isEmpty, reason: text);
      }
      expect(_en.complete('', -1), isEmpty);
    },
  );

  test('mode, policy, window and transformation choices come from options', () {
    const number = 'filters:\n  type_input_value: "Number"\n';
    const text = 'filters:\n  type_input_value: Text\n';
    const policy = 'processing_policy:\n  policy_type: ^';
    expect(_labels(number + policy, _limited), ['LastValue', 'Aggregation']);
    expect(_labels(text + policy, _limited), ['LastValue', 'NRecords']);
    expect(_labels('${number}transformations:\n  ^', _limited), [
      'round_decimal_point',
    ]);
    expect(_labels('${number}alerts:\n  type_value_threshold: ^', _limited), [
      'Min',
      'Max',
    ]);
    expect(_labels('${text}filters2:\n  ^'), isEmpty);
    expect(_labels('$text  ^'), isNot(contains('type_value_threshold')));
    expect(
      _labels('${number}processing_policy:\n  time_window_size: ^', _limited),
      ['60', '120'],
    );
    expect(
      _labels(
        '${number}processing_policy:\n  aggregation_functions: ^',
        _limited,
      ),
      ['Avg', 'Max'],
    );
    expect(
      _labels('processing_policy:\n  time_window_size: ^'),
      contains('86400'),
    );
    expect(_at('fi^', _limited).single.detail, isNot(_at('fi^').single.detail));
  });

  test('conditional keys are required only for their controlling values', () {
    expect(_labels('active_period:\n  type: FromDate\n  ^'), ['start']);
    expect(_labels('processing_policy:\n  policy_type: Aggregation\n  ^'), [
      'time_window_size',
      'aggregation_functions',
    ]);
    expect(
      _labels('processing_policy:\n  policy_type: LastValue\n  ^'),
      isEmpty,
    );
    final items = _at(
      'filters:\n  type_input_value: Number\nalerts:\n  type_value_threshold: Range\n  type_value_filtering: WhiteList\n  ^',
    );
    expect(items.where((c) => c.isRequired).map((c) => c.label), [
      'filtering_values',
      'threshold_min',
      'threshold_max',
    ]);
  });

  test('all bundled examples and server defaults are accepted', () {
    for (final example in pipeExamples.values) {
      expect(
        _en.diagnose(example).map((e) => e.message),
        isEmpty,
        reason: example,
      );
    }
    final minimal = pipeConfigTemplate.replaceFirst(
      '  last_unique_check: false\n',
      '',
    );
    expect(_en.diagnose('${minimal}alerts: {}\n'), isEmpty);
    expect(_en.diagnose('filters: [\n'), isEmpty);
    expect(_en.diagnose('[]'), isEmpty);
    expect(_en.diagnose(''), isEmpty);
  });

  test('diagnostics locate required and optional fields without inventing requirements', () {
    const text = '''active_period:
  type: DateRange
  start: 2025-01-01
filters:
  type_input_value: Text
  max_rate: -1
  type_value_filtering: WhiteList
processing_policy:
  policy_type: NRecords
  n_records_count: 1025
alerts:
  type_value_filtering: BlackList
  max_frequency: 9
''';
    expect(_en.diagnose(text).map((i) => (i.field, i.line)), [
      ('end', 2),
      ('max_size', 4),
      ('max_rate', 6),
      ('n_records_count', 10),
      ('filtering_values', 12),
      ('max_frequency', 13),
    ]);
    final bad = pipeConfigTemplate.replaceFirst(
      'Permanent',
      'DateRange\n  start: 2023-02-01\n  end: 2023-01-01',
    );
    expect(_en.diagnose(bad).single.field, 'end');
  });

  test('UnitIO bounds apply to filters and chosen configuration', () {
    const text = '''active_period: {type: Permanent}
filters:
  type_input_value: Number
  type_value_threshold: Max
  threshold_max: 11
  type_value_filtering: WhiteList
  filtering_values: [2, -1]
  max_rate: 86400
  max_size: 0
transformations: {slice_end: 1}
processing_policy:
  policy_type: Aggregation
  time_window_size: 600
  aggregation_functions: Sum
''';
    expect(_limited.diagnose(text).map((i) => i.field), [
      'threshold_max',
      'filtering_values',
      'slice_end',
      'time_window_size',
      'aggregation_functions',
    ]);
  });

  test('server stages distinguish duplicate rule names and list items', () {
    const text = '''filters:
  threshold_min: 0
  filtering_values:
    - 4
    - 9
alerts:
  threshold_min: 17
processing_policy:
  policy_type: LastValue
''';
    int line(String stage, String message) =>
        _en.issueLine(text, PipeIssue(stage: stage, message: message, code: 0));
    expect(line('Filters', 'threshold_min must be less than threshold_max'), 2);
    expect(line('Alerts', 'threshold_min must be less than threshold_max'), 7);
    expect(
      line('Filters', 'filtering_values[1] must be within the UnitIO range'),
      5,
    );
    expect(line('ProcessingPolicy', 'Field required'), 8);
    expect(line('processing_policy', 'Invalid policy_type'), 9);
  });

  test('localized slicing errors point to the same transformation', () {
    const text = '''transformations:
  round_decimal_point: 2
  slice_start: 3
''';
    for (final message in [
      'Slicing requires Text mode',
      'Для среза нужен режим Text',
    ]) {
      final issue = PipeIssue(
        stage: 'Transformations',
        message: message,
        code: 316138,
      );
      expect(_en.issueLine(text, issue), 3);
    }
  });
}
