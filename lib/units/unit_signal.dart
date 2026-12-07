import 'dart:convert';
import 'dart:math';

import 'unit.dart';

const signalPresetCommands = {
  'update': 'Update',
  'env_update': 'EnvUpdate',
  'io_topics_update': 'IOTopicsUpdate',
  'log_sync': 'LogSync',
  'reset': 'Reset',
};

class SignalInput {
  const SignalInput(this.unitUuid, this.unitName, this.uuid, this.topic);

  SignalInput.forUnit(Unit unit, UnitIo io)
    : this(unit.uuid, unit.name, io.uuid, io.topic);

  final String unitUuid;
  final String unitName;
  final String uuid;
  final String topic;

  bool get firmware => topic == 'update';
  String get presetId => 'preset-$uuid';

  UnitSignal? preset(String language) {
    final command = signalPresetCommands[topic];
    if (command == null) return null;
    return UnitSignal(
      id: presetId,
      input: this,
      name: unitCommandLabel(language, command),
      payload: firmware ? '' : jsonEncode({'command': command}),
    );
  }
}

class UnitSignal {
  const UnitSignal({
    required this.id,
    required this.input,
    required this.name,
    required this.payload,
    this.shortcut,
  });

  static final _random = Random.secure();

  static String newId() => base64Url
      .encode(List.generate(18, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  final String id;
  final SignalInput input;
  final String name;
  final String payload;
  final String? shortcut;

  /// A delayed event from a previously registered combination must expire
  /// when that combination changes.
  String get shortcutId => 'signal:$id:$shortcut';

  Map<String, Object?> toJson() => {
    'id': id,
    'unit': input.unitUuid,
    'unitName': input.unitName,
    'input': input.uuid,
    'topic': input.topic,
    'name': name,
    'payload': payload,
    'shortcut': shortcut,
  };

  static UnitSignal? decode(Object? value) {
    if (value is! Map ||
        value['id'] is! String ||
        value['unit'] is! String ||
        value['unitName'] is! String ||
        value['input'] is! String ||
        value['topic'] is! String ||
        value['name'] is! String ||
        value['payload'] is! String) {
      return null;
    }
    final shortcut = value['shortcut'];
    return UnitSignal(
      id: value['id'] as String,
      input: SignalInput(
        value['unit'] as String,
        value['unitName'] as String,
        value['input'] as String,
        value['topic'] as String,
      ),
      name: value['name'] as String,
      payload: value['payload'] as String,
      shortcut: shortcut is String ? normalizeShortcut(shortcut) : null,
    );
  }
}

const _shortcutModifiers = ['Ctrl', 'Alt', 'Shift', 'Meta'];
final _shortcutKey = RegExp(
  r'^(?:[A-Z0-9]|F(?:[1-9]|1[0-2])|SPACE|TAB|ESC|ENTER|DELETE|LEFT|RIGHT|UP|DOWN)$',
);

String? normalizeShortcut(String raw) {
  final parts = raw.toUpperCase().split('+').map((part) => part.trim());
  final modifiers = <String>{};
  String? key;
  for (final part in parts) {
    final modifier = switch (part) {
      'CTRL' || 'CONTROL' => 'Ctrl',
      'ALT' || 'OPTION' => 'Alt',
      'SHIFT' => 'Shift',
      'META' || 'CMD' || 'COMMAND' || 'SUPER' || 'WIN' => 'Meta',
      _ => null,
    };
    if (modifier != null) {
      if (!modifiers.add(modifier)) return null;
    } else {
      if (key != null || !_shortcutKey.hasMatch(part)) return null;
      key = part;
    }
  }
  if (key == null || modifiers.isEmpty) return null;
  return [..._shortcutModifiers.where(modifiers.contains), key].join('+');
}
