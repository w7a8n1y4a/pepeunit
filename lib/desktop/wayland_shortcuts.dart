import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dbus/dbus.dart';

import '../locale/languages.dart';

class WaylandShortcuts {
  WaylandShortcuts(this.onShortcut);

  final Future<void> Function(String id, String? activationToken) onShortcut;
  static const _service = 'org.freedesktop.portal.Desktop';
  static const _interface = 'org.freedesktop.portal.GlobalShortcuts';
  static const _appId = 'com.pepeunit.pepeunit_client';
  final _bus = DBusClient.session();
  static const _portalPath = '/org/freedesktop/portal/desktop';
  late final _portal = _object(_portalPath);
  final _random = Random.secure();
  String? _portalOwner;
  DBusObjectPath? _session;
  StreamSubscription<DBusSignal>? _events;
  Map<String, String> _ids = const {};
  bool _initialized = false;
  bool _closed = false;

  Future<Set<String>> bind(
    Map<String, String> shortcuts,
    String language,
  ) async {
    await _endSession();
    if (_closed || (shortcuts.isEmpty && !_initialized)) return {};
    if (!_initialized) await _initialize();
    final created = await _request('CreateSession', [], {
      'session_handle_token': DBusString(_token()),
    });
    // Older portals encode the session handle as a string.
    final sessionHandle = created['session_handle'];
    if (sessionHandle == null || _closed) return {};
    final session = sessionHandle is DBusObjectPath
        ? sessionHandle
        : DBusObjectPath(sessionHandle.asString());
    _session = session;
    try {
      final ids = {
        for (final id in shortcuts.keys)
          sha256.convert(utf8.encode(id)).toString().substring(0, 32): id,
      };
      final definitions = DBusArray(DBusSignature('(sa{sv})'), [
        for (final entry in ids.entries)
          DBusStruct([
            DBusString(entry.key),
            DBusDict.stringVariant({
              'description': DBusString(
                '${entry.value.startsWith('open:') ? localized(language, 'Открыть аппараты', 'Open units') : localized(language, 'Отправить команду панели', 'Send dashboard command')} · ${shortcuts[entry.value]}',
              ),
              'preferred_trigger': DBusString(
                _trigger(shortcuts[entry.value]!),
              ),
            }),
          ]),
      ]);
      final result = await _request('BindShortcuts', [
        session,
        definitions,
        const DBusString(''),
      ], {});
      final bound = result['shortcuts'] as DBusArray?;
      _ids = {
        if (bound != null)
          for (final item in bound.children)
            (item as DBusStruct).children.first.asString():
                ?ids[item.children.first.asString()],
      };
      if (_ids.isEmpty) await _endSession();
      return _ids.values.toSet();
    } catch (_) {
      await _endSession();
      rethrow;
    }
  }

  Future<void> _initialize() async {
    try {
      await _desktopEntry();
      await _portal
          .callMethod('org.freedesktop.host.portal.Registry', 'Register', [
            const DBusString(_appId),
            DBusDict.stringVariant({}),
          ])
          .timeout(const Duration(seconds: 5));
    } on Exception {
      // A packaged app may already have an identity or an older portal.
    }
    await _portal
        .getProperty(_interface, 'version')
        .timeout(const Duration(seconds: 5));
    if (_closed) return;
    _portalOwner = await _bus
        .getNameOwner(_service)
        .timeout(const Duration(seconds: 5));
    _events =
        DBusRemoteObjectSignalStream(
          object: _object(_portalPath, name: _portalOwner),
          interface: _interface,
          name: 'Activated',
          signature: DBusSignature('osta{sv}'),
        ).listen((signal) {
          if (signal.values[0] != _session) return;
          final id = _ids[signal.values[1].asString()];
          if (id == null) return;
          final token = signal.values[3]
              .asStringVariantDict()['activation_token']
              ?.asString();
          unawaited(onShortcut(id, token));
        }, onError: (Object _) {});
    _initialized = true;
  }

  Future<Map<String, DBusValue>> _request(
    String method,
    List<DBusValue> arguments,
    Map<String, DBusValue> options,
  ) async {
    final token = _token();
    final sender = _bus.uniqueName.substring(1).replaceAll('.', '_');
    final path = DBusObjectPath(
      '/org/freedesktop/portal/desktop/request/$sender/$token',
    );
    final result = Completer<DBusSignal>();
    final response =
        DBusRemoteObjectSignalStream(
          object: _object(path.value, name: _portalOwner),
          interface: 'org.freedesktop.portal.Request',
          name: 'Response',
          signature: DBusSignature('ua{sv}'),
        ).listen((signal) {
          if (!result.isCompleted) result.complete(signal);
        }, onError: (Object _) {});
    try {
      await _portal
          .callMethod(_interface, method, [
            ...arguments,
            DBusDict.stringVariant({
              ...options,
              'handle_token': DBusString(token),
            }),
          ])
          .timeout(const Duration(seconds: 10));
      final reply = await result.future.timeout(const Duration(minutes: 2));
      return reply.values[0].asUint32() == 0
          ? reply.values[1].asStringVariantDict()
          : {};
    } on TimeoutException {
      await _closeObject(path, 'org.freedesktop.portal.Request');
      rethrow;
    } finally {
      await response.cancel();
    }
  }

  Future<void> _desktopEntry() async {
    final home = Platform.environment['HOME'];
    if (home == null) return;
    final data = Platform.environment['XDG_DATA_HOME'];
    final base = data != null && data.startsWith('/')
        ? data
        : '$home/.local/share';
    final search = Platform.environment['XDG_DATA_DIRS'];
    for (final directory in (search ?? '/usr/local/share:/usr/share').split(
      ':',
    )) {
      if (directory.startsWith('/') &&
          await File('$directory/applications/$_appId.desktop').exists()) {
        return;
      }
    }
    final entry = File('$base/applications/$_appId.desktop');
    if (await entry.exists()) return;
    await entry.parent.create(recursive: true);
    final executable = Platform.resolvedExecutable;
    // Escape the desktop-entry value and the Exec argument separately.
    final exec = executable
        .replaceAll(r'\', r'\\')
        .replaceAllMapped(RegExp(r'["`$]'), (match) => r'\' + match[0]!)
        .replaceAll('%', '%%')
        .replaceAll(r'\', r'\\')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\r')
        .replaceAll('\t', r'\t');
    await entry.writeAsString(
      '[Desktop Entry]\nType=Application\nName=Pepeunit\nExec="$exec"\nStartupWMClass=$_appId\n',
    );
  }

  Future<void> close() async {
    _closed = true;
    await _events?.cancel();
    await _endSession();
    await _bus.close();
  }

  Future<void> _endSession() async {
    _ids = const {};
    final session = _session;
    _session = null;
    if (session != null) {
      await _closeObject(session, 'org.freedesktop.portal.Session');
    }
  }

  Future<void> _closeObject(DBusObjectPath path, String interface) async {
    try {
      await _object(path.value)
          .callMethod(interface, 'Close', [])
          .timeout(const Duration(seconds: 3));
    } on Exception {
      // The portal may have already discarded the object.
    }
  }

  DBusRemoteObject _object(String path, {String? name}) => DBusRemoteObject(
    _bus,
    name: name ?? _service,
    path: DBusObjectPath(path),
  );

  String _token() => 'pu${_random.nextInt(1 << 32).toRadixString(16)}';
}

String _trigger(String shortcut) {
  final parts = shortcut.split('+');
  final key = parts.removeLast();
  return [
    for (final modifier in parts)
      modifier == 'Meta' ? 'LOGO' : modifier.toUpperCase(),
    switch (key) {
      'SPACE' => 'space',
      'TAB' => 'Tab',
      'ESC' => 'Escape',
      'ENTER' => 'Return',
      'DELETE' => 'Delete',
      'LEFT' => 'Left',
      'RIGHT' => 'Right',
      'UP' => 'Up',
      'DOWN' => 'Down',
      _ => key.length == 1 ? key.toLowerCase() : key,
    },
  ].join('+');
}
