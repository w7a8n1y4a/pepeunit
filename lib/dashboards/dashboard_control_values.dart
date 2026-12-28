import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../locale/languages.dart';
import '../units/code_format.dart';
import '../units/unit.dart';
import 'dashboard.dart';

const dashboardControlMaxButtons = 16;
const dashboardControlMaxPayloadBytes = 4096;

bool hasDashboardControlPreset(String topic) =>
    unitInputCommands.containsKey(topic);

bool canDashboardControlInput(
  UnitIo io,
  String? user, {
  required bool shared,
}) =>
    user != null &&
    io.input &&
    (unitOwnedBy(io.creatorUuid, user) ||
        shared &&
            io.topic != firmwareUpdateInputTopic &&
            !hasDashboardControlPreset(io.topic));

String dashboardControlCodec(UnitIoSchema? schema, String topic) {
  if (schema == null) return 'json';
  var field = _map(schema.valueType);
  try {
    final yaml = loadYaml(schema.yaml);
    final declaration = _map(yaml is Map ? yaml[topic] : null);
    final codec = declaration['codec'];
    if (codec is String) return codec;
    if (field.isEmpty) field = declaration;
  } on YamlException {
    // The value definition remains usable when raw YAML cannot be parsed.
  }
  return switch (field['type']) {
    'bytes' => 'raw',
    'string' when field['nullable'] != true => 'utf8',
    _ => 'json',
  };
}

Iterable<DashboardControlButton> dashboardControlExamples(
  UnitIoSchema? schema,
  String topic,
) sync* {
  if (schema?.examplePayloads case final payloads?) {
    for (final example in payloads.entries) {
      yield DashboardControlButton(label: example.key, payload: example.value);
    }
    return;
  }
  final examples = _map(_map(schema?.valueType)['examples']);
  if (examples.isEmpty) return;
  final codec = dashboardControlCodec(schema, topic);
  for (final example in examples.entries) {
    yield DashboardControlButton(
      label: example.key,
      payload: _encode(example.value, codec),
    );
  }
}

({List<DashboardControlButton> buttons, bool toggle, String mode})
dashboardControlDefaults(UnitIoSchema? schema, String topic, String language) {
  if (unitInputCommands[topic] case final command?) {
    return (
      buttons: [
        DashboardControlButton(
          label: unitCommandLabel(language, command),
          payload: jsonEncode({'command': command}),
        ),
      ],
      toggle: false,
      mode: 'buttons',
    );
  }
  final field = _map(schema?.valueType);
  final examples = dashboardControlExamples(schema, topic);
  if (examples.isNotEmpty) {
    final buttons = examples
        .where(
          (button) =>
              utf8.encode(button.payload).length <=
              dashboardControlMaxPayloadBytes,
        )
        .take(dashboardControlMaxButtons)
        .toList();
    return (
      buttons: buttons,
      toggle: false,
      mode: buttons.isEmpty ? 'message' : 'buttons',
    );
  }
  final codec = dashboardControlCodec(schema, topic);
  final choices = field['enum'];
  final variants = _map(field['variants']);
  String t(String ru, String en) => localized(language, ru, en);
  if (field['type'] == 'bool' && (choices is! List || choices.length == 2)) {
    return (
      buttons: [
        DashboardControlButton(
          label: t('Выключить', 'Turn off'),
          payload: 'false',
        ),
        DashboardControlButton(
          label: t('Включить', 'Turn on'),
          payload: 'true',
        ),
      ],
      toggle: true,
      mode: 'toggle',
    );
  }
  if (choices is List && choices.isNotEmpty) {
    return (
      buttons: [
        for (final value in choices.take(dashboardControlMaxButtons))
          DashboardControlButton(
            label: _label(value),
            payload: _encode(value, codec),
          ),
      ],
      toggle: false,
      mode: 'select',
    );
  }
  if (variants.isNotEmpty) {
    return (
      buttons: [
        for (final variant in variants.entries.take(dashboardControlMaxButtons))
          DashboardControlButton(
            label: _label(variant.key),
            payload: jsonEncode({
              'action': variant.key,
              ..._Template().fields(_map(variant.value)),
            }),
          ),
      ],
      toggle: false,
      mode: 'buttons',
    );
  }
  return (
    buttons: [
      DashboardControlButton(
        label: t('Отправить', 'Send'),
        payload: schema == null ? '' : _encode(_Template().value(field), codec),
      ),
    ],
    toggle: false,
    mode: dashboardControlNumber(schema, topic) == null ? 'buttons' : 'number',
  );
}

DashboardControlNumber? dashboardControlNumber(
  UnitIoSchema? schema,
  String topic,
) {
  final field = _map(schema?.valueType);
  final integer = field['type'] == 'int';
  if ((!integer && field['type'] != 'float') ||
      field['enum'] is List ||
      dashboardControlCodec(schema, topic) == 'raw') {
    return null;
  }
  final minimum = _finiteNumber(field['min']);
  final maximum = _finiteNumber(field['max']);
  if (minimum == null || maximum == null || minimum >= maximum) return null;
  final span = maximum - minimum;
  final suggestedStep = _finiteNumber(field['step']) ?? (integer ? 1.0 : .5);
  final range = DashboardControlNumber(
    minimum: minimum,
    maximum: maximum,
    step: suggestedStep.clamp(0, span).toDouble(),
    initial:
        (_finiteNumber(field['default']) ??
                _finiteNumber(field['example']) ??
                0.0)
            .clamp(minimum, maximum)
            .toDouble(),
    integer: integer,
  );
  return dashboardControlNumberValid(range) ? range : null;
}

double? _finiteNumber(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

bool dashboardControlNumberValid(DashboardControlNumber range) {
  final values = [range.minimum, range.maximum, range.step, range.initial];
  final span = range.maximum - range.minimum;
  return values.every((value) => value.isFinite) &&
      span.isFinite &&
      span > 0 &&
      range.step > 0 &&
      range.minimum + range.step > range.minimum &&
      range.step <= span &&
      (span / range.step).isFinite &&
      range.initial >= range.minimum &&
      range.initial <= range.maximum &&
      (!range.integer ||
          values.every(
            (value) =>
                value.abs() <= 9007199254740991 &&
                value == value.roundToDouble(),
          ));
}

double snapDashboardControlNumber(DashboardControlNumber range, double value) {
  if (value <= range.minimum) return range.minimum;
  if (value >= range.maximum) return range.maximum;
  final ticks = ((value - range.minimum) / range.step).roundToDouble();
  final stepped = range.minimum + ticks * range.step;
  final clean = range.integer
      ? stepped.roundToDouble()
      : double.parse(stepped.toStringAsPrecision(15));
  return clean.clamp(range.minimum, range.maximum).toDouble();
}

String dashboardControlNumberPayload(
  DashboardControlNumber range,
  double value,
) => jsonEncode(range.integer ? value.round() : value);

String dashboardControlMessagePayload(
  String text,
  String codec, {
  bool hex = false,
}) {
  final payload = unitInputMessagePayload(text, codec, hex: hex);
  if (utf8.encode(payload).length > dashboardControlMaxPayloadBytes) {
    throw const FormatException('Message is too long');
  }
  return payload;
}

String _label(Object? value) {
  final text = value is String ? value.trim() : jsonEncode(value);
  if (text.isEmpty ||
      text.runes.any((code) => code < 32 || code >= 127 && code <= 159)) {
    return String.fromCharCodes(jsonEncode(value).runes.take(120));
  }
  return String.fromCharCodes(text.runes.take(120));
}

Map<String, Object?> _map(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const {};

String _encode(Object? value, String codec) => switch (codec) {
  'utf8' || 'raw' => value is String ? value : '',
  _ => jsonEncode(value),
};

class _Template {
  int _remaining = 128;

  Map<String, Object?> fields(Map<String, Object?> fields) => {
    for (final entry in fields.entries.take(_remaining.clamp(0, 128)))
      if (_map(entry.value)['optional'] != true)
        entry.key: value(_map(entry.value)),
  };

  Object? value(Map<String, Object?> field) {
    if (_remaining <= 0) return null;
    _remaining--;
    if (field.containsKey('default')) return field['default'];
    if (field.containsKey('example')) return field['example'];
    if (field['enum'] case List choices when choices.isNotEmpty) {
      return choices.first;
    }
    switch (field['type']) {
      case 'bool':
        return false;
      case 'string':
        return 'x' * _size(field['min_length']);
      case 'bytes':
        return '';
      case 'object':
        if (_map(field['variants']).entries.firstOrNull case final variant?) {
          return {'action': variant.key, ...fields(_map(variant.value))};
        }
        return fields(_map(field['fields']));
      case 'array':
        return List.generate(
          _size(field['min_items']),
          (_) => value(_map(field['items'])),
        );
      case 'int':
      case 'float':
        final minimum = field['min'];
        final maximum = field['max'];
        final number = minimum is num && minimum > 0
            ? minimum
            : maximum is num && maximum < 0
            ? maximum
            : 0;
        return field['type'] == 'float' ? number.toDouble() : number.toInt();
      default:
        return 0;
    }
  }
}

int _size(Object? value) => value is int ? value.clamp(0, 32) : 0;
