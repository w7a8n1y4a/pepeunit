import 'dart:convert';

import '../locale/languages.dart';
import 'code_format.dart';
import 'json_syntax.dart';
import 'unit.dart';

String byteText(num? value, String language) {
  if (value == null) return '—';
  var n = value.toDouble();
  if (n < 0) n = 0;
  const ru = ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ', 'ПБ', 'ЭБ'];
  const en = ['B', 'KB', 'MB', 'GB', 'TB', 'PB', 'EB'];
  var step = 0;
  while (n >= 1024 && step < en.length - 1) {
    n /= 1024;
    step++;
  }
  final unit = localized(language, ru[step], en[step]);
  if (step == 0) return '${n.round()} $unit';
  final shown = n.toStringAsFixed(n >= 10 ? 0 : 1);
  final trimmed = shown.endsWith('.0')
      ? shown.substring(0, shown.length - 2)
      : shown;
  return '$trimmed $unit';
}

String freqText(num? freq, String language) {
  if (freq == null) return '—';
  final hz = freq.toDouble();
  if (hz >= 1000000) {
    return '${_compact(hz / 1000000)} ${localized(language, 'МГц', 'MHz')}';
  }
  if (hz >= 1000) {
    return '${_compact(hz / 1000)} ${localized(language, 'кГц', 'kHz')}';
  }
  return '${hz.round()} ${localized(language, 'Гц', 'Hz')}';
}

String _compact(double value) {
  final shown = value.toStringAsFixed(value >= 10 ? 0 : 1);
  if (shown.endsWith('.0')) return shown.substring(0, shown.length - 2);
  return shown;
}

String? deviceTimeEdge(UnitLive? live, String language) {
  final clock = live?.currentDatetime;
  final uptime = live?.uptimeMs;
  if (clock != null) return '${_clock(clock)} UTC';
  return uptime == null ? null : _uptime(uptime, language, compact: true);
}

List<String> deviceTimeLines(UnitLive? live, String language) {
  final clock = live?.currentDatetime;
  final uptime = live?.uptimeMs;
  return [
    if (clock == null && uptime == null) '—',
    if (clock != null)
      '${clock.year}.${_twoDigits(clock.month)}.${_twoDigits(clock.day)} '
          '${_clock(clock)}:${_twoDigits(clock.second)} UTC',
    if (uptime != null) ...[
      _uptime(uptime, language, compact: false),
      localized(language, 'с запуска', 'since start'),
    ],
  ];
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _clock(DateTime clock) =>
    '${_twoDigits(clock.hour)}:${_twoDigits(clock.minute)}';

String _uptime(num millis, String language, {required bool compact}) {
  final total = millis ~/ 1000;
  final days = total ~/ 86400;
  final hours = (total % 86400) ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String mark(String ru, String en) => localized(language, ru, en);
  final d = '$days${mark('д', 'd')}';
  final h = '$hours${mark('ч', 'h')}';
  final m = '$minutes${mark('м', 'm')}';
  final s = '$seconds${mark('с', 's')}';
  if (!compact) return '$d $h $m $s';
  if (days > 0) return '$d $h';
  if (hours > 0) return '$h $m';
  if (minutes > 0) return '$m $s';
  return s;
}

/// Free RAM, free flash (or used RAM when flash is absent) and CPU frequency.
List<String> unitGlance(Unit unit, String language) {
  final live = unit.state;
  final flashFree = live?.flashFree;
  final second = flashFree == null
      ? '${localized(language, 'Занято', 'Used')} '
            '${byteText(_usedBytes(live?.ramSize, live?.ramFree), language)}'
      : 'Flash ${byteText(flashFree, language)}';
  return [
    'RAM ${byteText(live?.ramFree, language)}',
    second,
    freqText(live?.frequency, language),
  ];
}

String deviceTag(Unit unit) {
  final tag = unit.currentTag?.trim() ?? '';
  if (tag.isNotEmpty) return tag;
  return unit.state?.tagName?.trim() ?? '';
}

List<String> networkLines(Unit unit, String language) {
  final live = unit.state;
  final entries = {
    'IP': live?.ip,
    localized(language, 'Маска', 'Mask'): live?.netmask,
    localized(language, 'Шлюз', 'Gateway'): live?.gateway,
  };
  final lines = [
    for (final entry in entries.entries)
      if (entry.value != null) '${entry.key} ${entry.value}',
  ];
  return lines.isEmpty ? const ['—'] : lines;
}

List<String> ramLines(Unit unit, String language) =>
    _memoryLines(unit.state?.ramSize, unit.state?.ramFree, language);

List<String> flashLines(Unit unit, String language) =>
    _memoryLines(unit.state?.flashSize, unit.state?.flashFree, language);

num? _usedBytes(num? size, num? free) =>
    size == null || free == null || free > size ? null : size - free;

List<String> _memoryLines(num? size, num? free, String language) {
  if (size == null && free == null) return const ['—'];
  final used = _usedBytes(size, free);
  final percent = used != null && size != null && size > 0
      ? ' (${(used / size * 100).round()}%)'
      : '';
  return [
    if (free != null)
      '${localized(language, 'Свободно', 'Free')} ${byteText(free, language)}',
    if (used != null)
      '${localized(language, 'Занято', 'Used')} ${byteText(used, language)}$percent',
    if (size != null)
      '${localized(language, 'Всего', 'Total')} ${byteText(size, language)}',
  ];
}

List<String> cpuLines(UnitLive? live, String language) {
  final frequency = live?.frequency;
  final cores = live?.cores;
  return [
    if (frequency == null && cores == null) '—',
    if (frequency != null) freqText(frequency, language),
    if (cores != null) '${localized(language, 'Ядра', 'Cores')} $cores',
  ];
}

/// Pretty text for the unit storage. JSON is indented by 4. Base64 is
/// decoded first, and decoded JSON is indented the same way. Only the storage
/// does this: a node value stays as the backend sent it.
String presentStorage(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  final direct = prettyJson(text);
  if (direct != null) return direct;
  final decoded = decodeBase64Text(text);
  if (decoded == null) return text;
  return prettyJson(decoded) ?? decoded;
}

/// Where a JSON note points, and the note itself.
class EnvNote {
  const EnvNote({required this.text, this.line});

  final int? line;
  final String text;
}

/// A short JSON syntax note. Null when [raw] is an object.
EnvNote? envIssue(String language, String raw) {
  if (raw.trim().isEmpty) {
    return EnvNote(
      line: 1,
      text: localized(language, 'Строка 1: пусто', 'Line 1: empty'),
    );
  }
  try {
    final value = jsonDecode(raw);
    if (value is! Map) {
      final actual = value == null
          ? 'null'
          : value is List
          ? 'array'
          : value is num
          ? 'number'
          : value is bool
          ? 'bool'
          : 'string';
      return EnvNote(
        text: localized(
          language,
          'Ожидается JSON-объект. Получено $actual.',
          'Expected a JSON object. Got $actual.',
        ),
      );
    }
    return null;
  } on FormatException catch (error) {
    final syntax = jsonSyntaxIssue(raw);
    final hint = _jsonHint(language, syntax?.problem);
    final offset = syntax?.offset ?? error.offset;
    if (offset == null) {
      return EnvNote(
        text: localized(language, 'Ошибка JSON: $hint.', 'JSON error: $hint.'),
      );
    }
    final line = _causeLine(raw, offset);
    final key = _keyAt(raw, line);
    final where = key == null
        ? localized(language, 'Строка $line', 'Line $line')
        : localized(
            language,
            'Строка $line, ключ $key',
            'Line $line, key $key',
          );
    return EnvNote(line: line, text: '$where: $hint');
  }
}

EnvNote? envServerIssue(String language, String body) {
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
        'Строка $line: ошибка синтаксиса JSON.',
        'Line $line: JSON syntax error.',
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
  return EnvNote(text: path.isEmpty ? text : '$path — $text');
}

Map<String, Object?>? envObject(String raw) {
  try {
    final value = jsonDecode(raw);
    if (value is! Map) return null;
    return {for (final entry in value.entries) '${entry.key}': entry.value};
  } catch (_) {
    return null;
  }
}

String envText(Map<String, Object?> env) => encodeIndented(env);

int _lineAt(String text, int offset) {
  var line = 1;
  final end = offset < text.length ? offset : text.length;
  for (var i = 0; i < end; i++) {
    if (text.codeUnitAt(i) == 10) line++;
  }
  return line;
}

int _causeLine(String text, int offset) {
  final line = _lineAt(text, offset);
  final lines = text.split('\n');
  if (line < 1 || line > lines.length) return line;
  final trimmed = lines[line - 1].trim();
  if (trimmed != '}' && trimmed != ']' && trimmed.isNotEmpty) {
    return line;
  }
  for (var i = line - 1; i >= 1; i--) {
    final previous = lines[i - 1].trimRight();
    if (previous.isEmpty) continue;
    if (trimmed.isEmpty || previous.endsWith(':') || previous.endsWith(',')) {
      return i;
    }
    break;
  }
  return line;
}

String? _keyAt(String text, int line) {
  final lines = text.split('\n');
  final pattern = RegExp(r'^\s*"((?:\\.|[^"\\])*)"\s*:');
  if (line < 1 || line > lines.length) return null;
  final key = pattern.firstMatch(lines[line - 1])?.group(1);
  return key == null || key.isEmpty ? null : key;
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
    null => ('ошибка синтаксиса', 'syntax error'),
  };
  return localized(language, ru, en);
}

/// The value of a node as the modal shows it. Text stays exactly as the
/// backend sent it, base64 included. Only a JSON object or array is
/// re-indented, because it is unreadable on one line.
String ioValueShown(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  return prettyJson(raw) ?? raw;
}
