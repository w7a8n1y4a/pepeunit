import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../desktop/shortcut.dart';
import 'dashboard.dart';

String dashboardControlButtonFingerprint(
  DashboardControl control,
  DashboardControlButton button,
) => _digest([
  control.mode,
  control.unitIoUuid,
  {'label': button.label, 'payload': button.payload},
]);

DashboardShortcutTarget? dashboardShortcutTarget(
  String dashboardUuid,
  DashboardPanel tile,
  int buttonIndex,
) {
  final control = tile.control;
  if (tile.type != 'controls' ||
      tile.pendingBindings.isNotEmpty ||
      control == null ||
      !_buttonModes.contains(control.mode) ||
      buttonIndex < 0 ||
      buttonIndex >= control.buttons.length) {
    return null;
  }
  final button = control.buttons[buttonIndex];
  final fingerprint = dashboardControlButtonFingerprint(control, button);
  if (_matchingButtons(control, fingerprint).length != 1) return null;
  return DashboardShortcutTarget._(
    dashboardUuid,
    tile.uuid,
    fingerprint,
    button.label,
  );
}

const _buttonModes = {'buttons', 'toggle', 'select'};

Iterable<DashboardControlButton> _matchingButtons(
  DashboardControl control,
  String fingerprint,
) => control.buttons.where(
  (button) => dashboardControlButtonFingerprint(control, button) == fingerprint,
);

String _digest(Object value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();

class DashboardShortcutTarget {
  const DashboardShortcutTarget._(
    this.dashboardUuid,
    this.tileUuid,
    this.fingerprint,
    this.label,
  );

  final String dashboardUuid;
  final String tileUuid;
  final String fingerprint;
  final String label;

  ({String unitIoUuid, String payload})? resolve(Dashboard board) {
    if (board.uuid != dashboardUuid) return null;
    final tiles = board.tiles
        .where((tile) => tile.uuid == tileUuid)
        .take(2)
        .toList();
    if (tiles.length != 1) return null;
    final tile = tiles.single;
    final control = tile.control;
    if (tile.type != 'controls' ||
        tile.pendingBindings.isNotEmpty ||
        control == null ||
        !_buttonModes.contains(control.mode)) {
      return null;
    }
    final matching = _matchingButtons(control, fingerprint).take(2).toList();
    if (matching.length != 1) return null;
    final button = matching.single;
    return (unitIoUuid: control.unitIoUuid, payload: button.payload);
  }

  @override
  bool operator ==(Object other) =>
      other is DashboardShortcutTarget &&
      other.dashboardUuid == dashboardUuid &&
      other.tileUuid == tileUuid &&
      other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(dashboardUuid, tileUuid, fingerprint);
}

class DashboardShortcutBinding {
  const DashboardShortcutBinding(this.target, this.shortcut);

  final DashboardShortcutTarget target;
  final String shortcut;

  String shortcutId(String scope) =>
      'dashboard:${_digest([scope, target.dashboardUuid, target.tileUuid, target.fingerprint, shortcut])}';

  Map<String, Object?> toJson() => {
    'dashboard': target.dashboardUuid,
    'tile': target.tileUuid,
    'fingerprint': target.fingerprint,
    'label': target.label,
    'shortcut': shortcut,
  };

  static final _fingerprint = RegExp(r'^[0-9a-f]{64}$');

  static DashboardShortcutBinding? decode(Object? value) {
    if (value is! Map ||
        value['dashboard'] is! String ||
        value['tile'] is! String ||
        value['fingerprint'] is! String ||
        value['label'] is! String ||
        value['shortcut'] is! String) {
      return null;
    }
    final dashboard = value['dashboard'] as String;
    final tile = value['tile'] as String;
    final fingerprint = value['fingerprint'] as String;
    final shortcut = normalizeShortcut(value['shortcut'] as String);
    if (dashboard.isEmpty ||
        tile.isEmpty ||
        !_fingerprint.hasMatch(fingerprint) ||
        shortcut == null) {
      return null;
    }
    return DashboardShortcutBinding(
      DashboardShortcutTarget._(
        dashboard,
        tile,
        fingerprint,
        value['label'] as String,
      ),
      shortcut,
    );
  }
}
