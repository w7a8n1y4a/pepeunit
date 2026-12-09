import 'dart:convert';

import '../locale/languages.dart';
import 'code_format.dart';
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

String _deviceTag(Unit unit) {
  final tag = unit.currentTag?.trim() ?? '';
  if (tag.isNotEmpty) return tag;
  return unit.state?.tagName?.trim() ?? '';
}

List<String> updateLines(Unit unit, String language) {
  final device = _deviceTag(unit);
  final target = unit.tag?.trim() ?? '';
  final branch = unit.branch.trim();
  final asset = unit.asset?.trim() ?? '';
  return [
    if (device.isNotEmpty)
      '${localized(language, 'Устройство', 'Device')} $device',
    if (target.isNotEmpty)
      '${localized(language, 'Выбрано', 'Selected')} $target',
    if (branch.isNotEmpty) '${localized(language, 'Ветка', 'Branch')} $branch',
    if (asset.isNotEmpty) asset,
  ];
}

String updateCopy(Unit unit) {
  final device = _deviceTag(unit);
  final target = unit.tag?.trim() ?? '';
  return [
    if (device.isNotEmpty) device,
    if (target.isNotEmpty) target,
    if ((unit.firmwareError ?? '').trim().isNotEmpty)
      unit.firmwareError!.trim(),
  ].join('\n');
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
    if (size != null)
      '${localized(language, 'Всего', 'Total')} ${byteText(size, language)}',
    if (free != null)
      '${localized(language, 'Свободно', 'Free')} ${byteText(free, language)}',
    if (used != null)
      '${localized(language, 'Занято', 'Used')} ${byteText(used, language)}$percent',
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
  const EnvNote({required this.line, required this.text});

  final int line;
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
      final line = _lineAt(raw, raw.indexOf(RegExp(r'\S')));
      return EnvNote(
        line: line,
        text: localized(
          language,
          'Строка $line: нужен объект',
          'Line $line: an object is required',
        ),
      );
    }
    for (final key in value.keys) {
      if ('$key'.isEmpty) {
        return EnvNote(
          line: 1,
          text: localized(language, 'Пустой ключ', 'Empty key'),
        );
      }
    }
    return null;
  } on FormatException catch (error) {
    final line = _causeLine(raw, error.offset);
    final key = _keyAt(raw, line);
    final hint = _jsonHint(language, error.message);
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

int _lineAt(String text, int? offset) {
  if (offset == null || offset < 0) return 1;
  var line = 1;
  final end = offset < text.length ? offset : text.length;
  for (var i = 0; i < end; i++) {
    if (text.codeUnitAt(i) == 10) line++;
  }
  return line;
}

/// The parser stops on the next brace. The broken line is the one before it.
int _causeLine(String text, int? offset) {
  final line = _lineAt(text, offset);
  final lines = text.split('\n');
  if (line < 1 || line > lines.length) return line;
  final trimmed = lines[line - 1].trim();
  if (trimmed != '}' && trimmed != ']' && trimmed != '{' && trimmed != '[') {
    return line;
  }
  for (var i = line - 1; i >= 1; i--) {
    if (lines[i - 1].trim().isNotEmpty) return i;
  }
  return line;
}

String? _keyAt(String text, int line) {
  final lines = text.split('\n');
  final pattern = RegExp(r'"((?:\\.|[^"\\])*)"');
  for (var i = line; i >= 1 && i > line - 3; i--) {
    if (i > lines.length) continue;
    final key = pattern.firstMatch(lines[i - 1])?.group(1);
    if (key != null && key.isNotEmpty) return key;
  }
  return null;
}

String _jsonHint(String language, String message) {
  final lower = message.toLowerCase();
  if (lower.contains('unterminated')) {
    return localized(language, 'строка не закрыта', 'unterminated string');
  }
  if (lower.contains('unexpected') || lower.contains('character')) {
    return localized(language, 'неожиданный символ', 'unexpected character');
  }
  if (lower.contains('expected')) {
    return localized(language, 'ожидалось значение', 'a value was expected');
  }
  return localized(language, 'ошибка синтаксиса', 'syntax error');
}

/// The value of a node as the modal shows it. Text stays exactly as the
/// backend sent it, base64 included. Only a JSON object or array is
/// re-indented, because it is unreadable on one line.
String ioValueShown(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  return prettyJson(raw) ?? raw;
}

/// Longest value the node cell writes in its middle.
const ioValueGlanceMax = 48;

/// One short line for the node cell. `-` stands for no value.
String ioValueGlance(String? raw) {
  final flat = (raw ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (flat.isEmpty) return '-';
  final runes = flat.runes.toList();
  if (runes.length <= ioValueGlanceMax) return flat;
  return '${String.fromCharCodes(runes.take(ioValueGlanceMax))}…';
}
