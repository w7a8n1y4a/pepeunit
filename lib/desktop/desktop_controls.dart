import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_model.dart';
import 'desktop_channel.dart';
import 'wayland_shortcuts_stub.dart'
    if (dart.library.io) 'wayland_shortcuts.dart';

class DesktopControls {
  DesktopControls(this.model, this.onOpen);

  final AppModel model;
  final VoidCallback onOpen;
  WaylandShortcuts? _portal;
  Map<String, String> _wanted = const {};
  Set<String> _active = const {};
  bool _ready = false;
  bool _binding = false;
  bool _closed = false;

  Future<void> start() async {
    desktopChannel.setMethodCallHandler(_event);
    try {
      final mode = await desktopChannel.invokeMethod<String>('setup');
      if (_closed) return;
      if (mode == 'wayland') _portal = WaylandShortcuts(_shortcut);
    } on PlatformException {
      // Registration reports the failed shortcut IDs in the settings.
    } on MissingPluginException {
      // A runner without desktop integration can still use the control page.
    }
    if (_closed) return;
    _ready = true;
    model.addListener(_sync);
    _sync();
  }

  void dispose() {
    _closed = true;
    if (_ready) model.removeListener(_sync);
    desktopChannel.setMethodCallHandler(null);
    unawaited(_portal?.close());
  }

  void _sync() {
    final scope = model.controlScope;
    final wanted = {
      ?model.controlShortcutId: ?model.vault.controlShortcut,
      if (scope != null && model.dataPipeEnabled)
        for (final binding in model.dashboardShortcuts)
          binding.shortcutId(scope): binding.shortcut,
    };
    if (mapEquals(wanted, _wanted)) return;
    _wanted = wanted;
    _active = _active.intersection(wanted.keys.toSet());
    if (!_binding) unawaited(_bind());
  }

  Future<void> _bind() async {
    _binding = true;
    try {
      while (!_closed) {
        final requested = _wanted;
        // The panel keeps its shortcut when another profile has reused it.
        final seen = <String>{};
        final bindings = {
          for (final entry in requested.entries)
            if (seen.add(entry.value)) entry.key: entry.value,
        };
        final Set<String> registered;
        try {
          final portal = _portal;
          if (portal != null) {
            registered = await portal.bind(bindings, model.vault.language);
          } else {
            final failures = await desktopChannel.invokeListMethod<String>(
              'bindings',
              bindings,
            );
            registered = bindings.keys.toSet().difference(
              failures?.toSet() ?? {},
            );
          }
        } on Exception {
          if (_closed) return;
          if (!identical(requested, _wanted)) continue;
          _active = const {};
          model.updateDesktopShortcuts(requested.keys.toSet());
          return;
        }
        if (_closed) return;
        if (!identical(requested, _wanted)) continue;
        _active = registered;
        model.updateDesktopShortcuts(
          requested.keys.toSet().difference(registered),
        );
        return;
      }
    } finally {
      _binding = false;
    }
  }

  Future<void> _event(MethodCall call) async {
    if (_closed) return;
    if (call.method == 'open') {
      await _open(null);
    } else if (call.method == 'shortcut' && call.arguments is String) {
      await _shortcut(call.arguments as String, null);
    }
  }

  Future<void> _open(String? activationToken) async {
    onOpen();
    await desktopChannel.invokeMethod<void>('show', activationToken);
  }

  Future<void> _shortcut(String id, String? activationToken) async {
    if (_closed || !_active.contains(id)) return;
    if (id == model.controlShortcutId) {
      await _open(activationToken);
      return;
    }
    final scope = model.controlScope;
    if (scope == null) return;
    final binding = model.dashboardShortcuts
        .where((item) => item.shortcutId(scope) == id)
        .firstOrNull;
    if (binding == null) return;
    try {
      await model.fireBoundDashboardShortcut(scope, binding);
      if (!_closed) model.reportBackgroundControlError(scope, null);
    } catch (error) {
      if (!_closed) model.reportBackgroundControlError(scope, '$error');
    }
  }
}
