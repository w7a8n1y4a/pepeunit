import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../locale/languages.dart';
import 'unit.dart';

const signalPresetCommands = {
  'update': 'Update',
  'env_update': 'EnvUpdate',
  'io_topics_update': 'IOTopicsUpdate',
  'log_sync': 'LogSync',
  'reset': 'Reset',
};

bool canSignalInput(UnitIo io, String? user) =>
    user != null &&
    io.input &&
    (!signalPresetCommands.containsKey(io.topic) || io.creatorUuid == user);

class SignalInput {
  const SignalInput(this.unitUuid, this.unitName, this.uuid, this.topic);

  SignalInput.forUnit(Unit unit, UnitIo io)
    : this(unit.uuid, unit.name, io.uuid, io.topic);

  final String unitUuid;
  final String unitName;
  final String uuid;
  final String topic;

  bool get firmware => topic == 'update';
  bool get fixed => !firmware && signalPresetCommands.containsKey(topic);
  String get presetId => 'preset-$uuid';

  UnitSignal? preset(String language) {
    final command = signalPresetCommands[topic];
    if (command == null) return null;
    return UnitSignal(
      id: presetId,
      input: this,
      name: firmware
          ? localized(
              language,
              'Обновить до последнего тега',
              'Update to latest tag',
            )
          : unitCommandLabel(language, command),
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
    this.stored = false,
  });

  static final _random = Random.secure();

  static final _id = RegExp(r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

  static String newId() =>
      _uuid(List.generate(16, (_) => _random.nextInt(256)));

  static String _uuid(List<int> bytes) {
    bytes[6] = 0x40 | (bytes[6] & 0x0f);
    bytes[8] = 0x80 | (bytes[8] & 0x3f);
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  final String id;
  final SignalInput input;
  final String name;
  final String payload;
  final String? shortcut;
  final bool stored;

  bool get isPreset => id == input.presetId;
  bool get firmware => isPreset && input.firmware;

  String storageId(String scope) => _id.hasMatch(id)
      ? id
      : _uuid(
          sha256
              .convert(utf8.encode(jsonEncode([scope, input.uuid, id])))
              .bytes
              .take(16)
              .toList(),
        );

  UnitSignal withShortcut(String? value, {bool binding = false}) => UnitSignal(
    id: id,
    input: input,
    name: name,
    payload: binding ? '' : payload,
    shortcut: value,
    stored: stored,
  );

  factory UnitSignal.fromApi(SignalInput input, Map<String, Object?> row) =>
      UnitSignal(
        id: row['uuid'] as String,
        input: input,
        name: row['name'] as String,
        payload: row['payload'] as String,
        stored: true,
      );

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
    if (stored) 'stored': true,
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
      stored: value['stored'] == true,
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
