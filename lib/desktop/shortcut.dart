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
