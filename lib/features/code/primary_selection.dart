import 'dart:ui';

void publishBrowserPrimarySelection(String text) {}

void publishBrowserEditableSelection(
  String value,
  int start,
  int end, {
  required bool backward,
}) {}

void Function() allowBrowserPrimaryPaste({
  required bool Function(Offset) isEditing,
  required void Function(String)? Function(Offset) pasteAt,
}) => () {};
