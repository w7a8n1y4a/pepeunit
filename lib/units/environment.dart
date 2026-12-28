import 'dart:convert';

import '../locale/failure.dart';
import '../locale/languages.dart';
import 'json_syntax.dart';

/// Only servers that returned the old JSON template need a JSON patch.
class UnitEnvironment {
  UnitEnvironment._(this.text, this.values, this.lines, this.legacy);

  final String text;
  final Map<String, Object?> values;
  final Map<String, int> lines;
  final bool legacy;

  bool get hasEmptySettings =>
      values.values.any((value) => value == null || value == '');

  factory UnitEnvironment.read(String text) {
    if (!text.trimLeft().startsWith('{')) return UnitEnvironment.parse(text);
    final settings = (jsonDecode(text) as Map).cast<String, Object?>();
    return UnitEnvironment.parse(
      settings.entries
          .map((entry) => '${entry.key}=${_encode(entry.value)}')
          .join('\n'),
      legacyTemplate: settings,
    );
  }

  /// Keep the original text for the wire, including escaping and large integers.
  factory UnitEnvironment.parse(
    String text, {
    Map<String, Object?>? legacyTemplate,
    bool installation = false,
  }) {
    final values = <String, Object?>{};
    final lines = <String, int>{};
    final rows = text.split('\n');
    for (final (index, row) in rows.indexed) {
      final number = index + 1;
      final line = row.endsWith('\r') ? row.substring(0, row.length - 1) : row;
      if (row.isEmpty && index == rows.length - 1) continue;
      if (_control.hasMatch(line)) {
        throw EnvSyntax(
          number,
          'Недопустимый управляющий символ.',
          'Invalid control character.',
        );
      }
      if (!installation && _ignored.hasMatch(line)) continue;
      final separator = line.indexOf('=');
      final name = separator < 0
          ? ''
          : line.substring(0, separator).replaceAll(_padding, '');
      final raw = line.substring(separator + 1).replaceAll(_padding, '');
      if (!_name.hasMatch(name) || installation && line != '$name=$raw') {
        throw EnvSyntax(
          number,
          'Ожидается КЛЮЧ=значение.',
          'Expected KEY=value.',
        );
      }
      if (lines.containsKey(name)) {
        throw EnvSyntax(
          number,
          'Ключ $name уже задан в строке ${lines[name]}.',
          'Key $name is already set on line ${lines[name]}.',
        );
      }
      lines[name] = number;
      try {
        values[name] = _decode(raw, asString: legacyTemplate?[name] is String);
      } on FormatException catch (error) {
        final source = error.source;
        final issue = source is String ? jsonSyntaxIssue(source) : null;
        throw EnvSyntax(
          number,
          'Ключ $name — ${_jsonHint('ru', issue?.problem)}.',
          'Key $name — ${_jsonHint('en', issue?.problem)}.',
        );
      }
    }
    if (values.isEmpty) {
      throw EnvSyntax(
        1,
        'Добавьте хотя бы одну переменную.',
        'Enter at least one variable.',
      );
    }
    return UnitEnvironment._(text, values, lines, legacyTemplate != null);
  }

  UnitEnvironment edit(String draft) =>
      UnitEnvironment.parse(draft, legacyTemplate: legacy ? values : null);

  static final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  static final _control = RegExp(r'[\x00-\x08\x0A-\x1F\x7F]');
  static final _ignored = RegExp(r'^[ \t]*(?:#|$)');
  static final _padding = RegExp(r'^[ \t]+|[ \t]+$');
  static final _literal = RegExp(
    r'^(?:true|false|null|-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?)$',
  );
  static final _plain = RegExp(r'^[\p{L}\p{N}_@%+:,./=-]+$', unicode: true);

  static String _encode(Object? value) {
    if (value is String &&
        (value.isEmpty ||
            _plain.hasMatch(value) &&
                !_literal.hasMatch(value) &&
                !const {'NaN', 'Infinity', '-Infinity'}.contains(value))) {
      return value;
    }
    final encoded = jsonEncode(value);
    if (value is! List && value is! Map) return encoded;
    final escaped = encoded.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
    return "'$escaped'";
  }

  static Object? _decode(String raw, {required bool asString}) {
    if (raw.startsWith("'")) {
      if (raw.length < 2 || !raw.endsWith("'")) throw const FormatException();
      final inner = StringBuffer();
      for (var i = 1; i < raw.length - 1; i++) {
        if (raw[i] == "'") throw const FormatException();
        if (raw[i] == r'\') {
          i++;
          if (i >= raw.length - 1 || raw[i] != r'\' && raw[i] != "'") {
            throw const FormatException();
          }
        }
        inner.write(raw[i]);
      }
      final nested = jsonDecode(inner.toString());
      if (nested is! Map && nested is! List) throw const FormatException();
      return nested;
    }
    if (raw.startsWith('"') || raw.startsWith('{') || raw.startsWith('[')) {
      return jsonDecode(raw);
    }
    if (raw.contains('"') || raw.contains("'")) throw const FormatException();
    if (!asString && _literal.hasMatch(raw)) {
      final value = jsonDecode(raw);
      if (value is num && !value.isFinite) throw const FormatException();
      return value;
    }
    return raw;
  }
}

class EnvSyntax extends LocalFailure {
  EnvSyntax(this.line, String ru, String en)
    : super('Строка $line. $ru', 'Line $line. $en');
  final int line;
}

/// An override must be the full file exported by the target instance.
/// The source server verifies the complete manifest before queuing it.
void validateEnvironmentUpload(List<int> bytes) {
  const invalid = LocalFailure(
    'Выберите полный файл .env в UTF-8 из раздела «Установка» целевого инстанса.',
    'Choose the complete UTF-8 .env file from Installation on the target instance.',
  );
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw invalid;
  }
  final file = UnitEnvironment.parse(text, installation: true);
  for (final key in ['PU_DOMAIN', 'PU_AUTH_TOKEN', 'PU_TAG_VERSION']) {
    final value = file.values[key];
    if (value is! String || value.trim().isEmpty) throw invalid;
  }
}

/// Where an editor note points, and the note itself.
class EnvNote {
  const EnvNote({required this.text, this.line});

  final int? line;
  final String text;
}

EnvNote? envServerIssue(String language, String body, Map<String, int> lines) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (json is! Map || json['environment_issue'] is! Map) return null;
  final issue = json['environment_issue'] as Map;
  final location = issue['path'];
  final identifier = RegExp(r'^[A-Za-z0-9_]+$');
  final path = StringBuffer();
  if (location is List) {
    for (final part in location) {
      if (part is int) {
        path.write('[$part]');
      } else if (part is String) {
        if (identifier.hasMatch(part)) {
          if (path.isNotEmpty) path.write('.');
          path.write(part);
        } else {
          path.write('[${jsonEncode(part)}]');
        }
      }
    }
  }

  final actual = issue['actual'];
  final expected = issue['expected'];
  final min = issue['min'];
  final max = issue['max'];
  final fields = issue['fields'];
  final reason = issue['reason'];
  final line = issue['line'];
  if (reason == 'syntax' && line is int && line > 0) {
    return EnvNote(
      line: line,
      text: localized(
        language,
        'Строка $line. Проверьте синтаксис .env.',
        'Line $line. Check the .env syntax.',
      ),
    );
  }
  final message = switch (reason) {
    'unknown' => ('Неизвестный ключ.', 'Unknown key.'),
    'required' => ('Обязательное значение.', 'A value is required.'),
    'type' when actual is String && expected is String => (
      'Ожидается тип $expected. Получено $actual.',
      'Expected type $expected. Got $actual.',
    ),
    'number_range' when actual is num && min is num && max is num => (
      'Получено $actual. Допустимый диапазон $min–$max.',
      'Got $actual. Allowed range $min–$max.',
    ),
    'item_range' when actual is num && min is num && max is num => (
      'Элементов $actual. Допустимый диапазон $min–$max.',
      'Got $actual items. Allowed range $min–$max.',
    ),
    'number_range' when actual is num && min is num => (
      'Получено $actual. Минимум $min.',
      'Got $actual. Minimum $min.',
    ),
    'number_range' when actual is num && max is num => (
      'Получено $actual. Максимум $max.',
      'Got $actual. Maximum $max.',
    ),
    'number_range' when min is num && max is num => (
      'Допустимый диапазон $min–$max.',
      'Allowed range $min–$max.',
    ),
    'number_range' when min is num => ('Минимум $min.', 'Minimum $min.'),
    'number_range' when max is num => ('Максимум $max.', 'Maximum $max.'),
    'item_range' when actual is num && min is num => (
      'Элементов $actual. Минимум $min.',
      'Got $actual items. Minimum $min.',
    ),
    'item_range' when actual is num && max is num => (
      'Элементов $actual. Максимум $max.',
      'Got $actual items. Maximum $max.',
    ),
    'max_length' when actual is num && max is num => (
      'Длина $actual симв. Максимум $max.',
      'Got $actual characters. Maximum $max.',
    ),
    'max_bytes' when actual is num && max is num => (
      'Размер $actual байт. Максимум $max.',
      'Got $actual bytes. Maximum $max.',
    ),
    'enum' => (
      'Нет такого значения среди допустимых вариантов.',
      'This value is outside the allowed choices.',
    ),
    'variant' => (
      'Нет подходящего варианта в схеме.',
      'No schema variant matches.',
    ),
    'format' when expected is String => (
      'Ожидается формат $expected.',
      'Expected format $expected.',
    ),
    'missing_fields' when fields is List => (
      'Нет обязательных полей: ${fields.join(', ')}.',
      'Missing required fields: ${fields.join(', ')}.',
    ),
    'invalid_value' => ('Недопустимое значение.', 'Invalid value.'),
    _ => null,
  };
  if (message == null) return null;
  final text = localized(language, message.$1, message.$2);
  final key = location is List && location.isNotEmpty
      ? location.first
      : fields is List
      ? fields.where(lines.containsKey).firstOrNull
      : null;
  final number = lines[key];
  final detail = path.isEmpty ? text : '$path — $text';
  if (number == null) return EnvNote(text: detail);
  return EnvNote(
    line: number,
    text: localized(
      language,
      'Строка $number. $detail',
      'Line $number. $detail',
    ),
  );
}

String _jsonHint(String language, JsonSyntaxProblem? problem) {
  final (ru, en) = switch (problem) {
    JsonSyntaxProblem.value => ('ожидалось значение', 'expected a value'),
    JsonSyntaxProblem.string => (
      'строка не закрыта или содержит недопустимый символ',
      'the string is unclosed or contains an invalid character',
    ),
    JsonSyntaxProblem.key => (
      'ожидался ключ в кавычках',
      'expected a quoted key',
    ),
    JsonSyntaxProblem.colon => (
      'ожидалось двоеточие после ключа',
      'expected a colon after the key',
    ),
    JsonSyntaxProblem.objectSeparator => (
      'ожидалась запятая или }',
      'expected a comma or }',
    ),
    JsonSyntaxProblem.arraySeparator => (
      'ожидалась запятая или ]',
      'expected a comma or ]',
    ),
    JsonSyntaxProblem.trailingText => (
      'лишние символы после JSON',
      'unexpected text after JSON',
    ),
    null => ('проверьте кавычки и значение', 'check the quotes and value'),
  };
  return localized(language, ru, en);
}
