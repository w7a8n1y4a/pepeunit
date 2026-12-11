import 'dart:io';

final _assignment = RegExp(r'^\s*(?:export[ \t]+)?INSTANCE_URL\s*=\s*(.*)$');

String? readNativeInstanceUrl() {
  if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) {
    return null;
  }
  final override = Platform.environment['INSTANCE_URL']?.trim();
  if (override != null) return override;

  var directory = File(Platform.resolvedExecutable).parent;
  if (Platform.isMacOS && directory.parent.parent.path.endsWith('.app')) {
    directory = directory.parent.parent.parent;
  }
  try {
    final lines = File.fromUri(directory.uri.resolve('.env')).readAsLinesSync();
    for (final line in lines.reversed) {
      final match = _assignment.firstMatch(line);
      if (match == null) continue;
      final value = match[1]!.trim();
      final quoted =
          value.length >= 2 &&
          (value[0] == '"' || value[0] == "'") &&
          value.endsWith(value[0]);
      return quoted ? value.substring(1, value.length - 1).trim() : value;
    }
  } on IOException {
    return null;
  } on FormatException {
    return null;
  }
  return null;
}
