part of '../app_model.dart';

mixin _DashboardSession on _SessionState, _UnitSession {
  /// How many dashboards the signed-in user owns, for the home cell. The
  /// instance portrait carries no such number.
  int? dashboardTotal;
  int _dashboardDeletionRevision = 0;
  int get dashboardDeletionRevision => _dashboardDeletionRevision;
  String? _dashboardKey;
  int _dashboardTicket = 0;

  void syncDashboardTotal({bool refresh = false}) {
    final current = target;
    if (current == null || !current.signedIn || !dataPipeEnabled) {
      if (_dashboardKey == null) return;
      _dashboardKey = null;
      _dashboardTicket++;
      final dirty = dashboardTotal != null;
      dashboardTotal = null;
      if (dirty) notifyListeners();
      return;
    }
    final key = '${current.url}|${current.token}';
    if (key == _dashboardKey && !refresh) return;
    _dashboardKey = key;
    dashboardTotal = null;
    final ticket = ++_dashboardTicket;
    unawaited(_loadDashboardTotal(ticket, current));
  }

  Future<void> _loadDashboardTotal(int ticket, InstanceRecord record) async {
    final token = record.token;
    if (token == null || token.isEmpty) return;
    try {
      final page = await _clientFor(record.url)
          .dashboards(token: token, offset: 0, limit: 1);
      if (ticket != _dashboardTicket || !dataPipeEnabled) return;
      dashboardTotal = page.count;
      notifyListeners();
    } catch (_) {}
  }

  void _shiftDashboardTotal(int by) {
    if (dashboardTotal case final total?) {
      dashboardTotal = total + by < 0 ? 0 : total + by;
    }
    notifyListeners();
  }

  Future<({int count, List<Dashboard> dashboards})> listDashboards({
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    final deletionRevision = _dashboardDeletionRevision;
    final page = await _api.dashboards(
      token: _token,
      offset: offset,
      limit: cappedLimit(limit),
      search: search,
      order: order,
    );
    if (deletionRevision == _dashboardDeletionRevision &&
        search.isEmpty &&
        page.count != dashboardTotal) {
      dashboardTotal = page.count;
      notifyListeners();
    }
    return page;
  }

  Future<Dashboard> readDashboard(String uuid) =>
      _api.readDashboard(_token, uuid);

  Future<Dashboard> createDashboard(String name) async {
    final dashboard = await _api.createDashboard(_token, name);
    _shiftDashboardTotal(1);
    return dashboard;
  }

  Future<Dashboard> importDashboard(Dashboard board) async {
    final current = _signedTarget();
    final token = current.token!;
    final epoch = _targetEpoch;
    final dashboard = await _clientFor(current.url)
        .importDashboard(token, board);
    if (_activeEpoch(epoch) && current.token == token) {
      _shiftDashboardTotal(1);
    }
    return dashboard;
  }

  Future<DashboardBindingHint?> dashboardBinding(
    String uuid, {
    required bool control,
    Map<String, Object?>? command,
  }) async {
    final current = _signedTarget();
    try {
      return await _clientFor(current.url).dashboardBinding(
        current.token!,
        uuid,
        control: control,
        command: command,
      );
    } on ApiException catch (error) {
      final code = backendErrorCode(error.body);
      if (error.status == 404 ||
          const {
            100110, // ACCESS_NOT_CREATOR
            100115, // ACCESS_PRIVATE_VISIBILITY
            929100, // UNIT_IO_NOT_FOUND
          }.contains(code) ||
          command != null &&
              const {
                287111, // DASHBOARD_SETTINGS_INVALID
                385100, // GIT_REPO_VERSION_MISSING
                531101, // MQTT_PAYLOAD_TOO_LARGE
                920100, // UNIT_NOT_FOUND
                929105, // UNIT_IO_NOT_INPUT
                929108, // UNIT_IO_STATE_JSON_INVALID
                929109, // UNIT_IO_STATE_INVALID
              }.contains(code)) {
        return null;
      }
      rethrow;
    }
  }

  Future<Dashboard> createUnitDashboard(String uuid) async {
    if (!dataPipeEnabled) {
      throw const LocalFailure(
        'На инстансе отключён DataPipe.',
        'DataPipe is disabled on this instance.',
      );
    }
    final current = _signedTarget();
    final token = current.token!;
    final epoch = _targetEpoch;
    final dashboard = await _clientFor(current.url)
        .createUnitDashboard(token, uuid);
    if (_activeEpoch(epoch) &&
        target == current &&
        current.token == token &&
        dataPipeEnabled) {
      _shiftDashboardTotal(1);
    }
    return dashboard;
  }

  Future<Dashboard> saveDashboard(Dashboard board) =>
      _api.saveDashboard(_token, board);

  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) =>
      _api.dashboardData(_token, uuid, from: from, to: to, previous: previous);

  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) => _api.previewDashboardData(
    _token,
    uuid,
    tiles: tiles,
    timeRangeSeconds: timeRangeSeconds,
    from: from,
    to: to,
    previous: previous,
  );

  Future<({int count, List<Unit> units})> listDashboardSharedUnits({
    required int offset,
    required int limit,
    required String search,
  }) => _api.dashboardSharedUnits(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
  );

  Future<DashboardSourceSchema> inspectDashboardSource(String uuid) async {
    final schema = await readUnitIoSchema(uuid);
    return DashboardSourceSchema.fromDefinition(schema?.valueType);
  }

  Future<void> deleteDashboard(String uuid) async {
    final scope = controlScope;
    await _api.deleteDashboard(_token, uuid);
    _dashboardDeletionRevision++;
    _shiftDashboardTotal(-1);
    if (scope == null) return;
    final bindings = vault.dashboardShortcuts[scope];
    if (bindings == null) return;
    final remaining = bindings
        .where((binding) => binding.target.dashboardUuid != uuid)
        .toList();
    if (remaining.length != bindings.length) {
      await _writeDashboardShortcuts(scope, remaining);
    }
  }

  Future<({int count, List<UnitIo> ios})> listDashboardIos(
    String unitUuid, {
    required int offset,
    required int limit,
    String search = '',
  }) => _api.dashboardIos(
    token: _token,
    unitUuid: unitUuid,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
  );

  Future<void> validateDashboardControlPayload(
    String unitIoUuid,
    String payload,
  ) => _api.checkInputState(_token, unitIoUuid, payload);

  String? get controlScope {
    final current = target;
    final user = current?.userUuid;
    if (current == null || !current.signedIn || user == null) return null;
    return jsonEncode([current.url, user]);
  }

  List<DashboardShortcutBinding> get dashboardShortcuts => isNativeDesktop
      ? vault.dashboardShortcuts[controlScope] ?? const []
      : const [];

  String? dashboardShortcut(DashboardShortcutTarget target) =>
      dashboardShortcuts
          .where((binding) => binding.target == target)
          .firstOrNull
          ?.shortcut;

  void checkDashboardShortcuts(
    String scope,
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) {
    if (!isNativeDesktop) return;
    _controlTarget(scope);
    _dashboardShortcutChanges(dashboardUuid, tileUuid, shortcuts);
  }

  Future<void> setDashboardShortcuts(
    String scope,
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) async {
    if (!isNativeDesktop) return;
    _controlTarget(scope);
    final updated = _dashboardShortcutChanges(
      dashboardUuid,
      tileUuid,
      shortcuts,
    );
    await _writeDashboardShortcuts(scope, updated);
  }

  Future<void> _writeDashboardShortcuts(
    String scope,
    List<DashboardShortcutBinding> updated,
  ) async {
    if (updated.isEmpty) {
      if (vault.dashboardShortcuts.remove(scope) == null) return;
    } else {
      vault.dashboardShortcuts[scope] = List.unmodifiable(updated);
    }
    await _commit();
  }

  List<DashboardShortcutBinding> _dashboardShortcutChanges(
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) {
    final updated = [
      for (final binding in dashboardShortcuts)
        if (binding.target.dashboardUuid != dashboardUuid ||
            binding.target.tileUuid != tileUuid)
          binding,
    ];
    final reserved = {
      ?vault.controlShortcut,
      for (final binding in updated) binding.shortcut,
    };
    for (final entry in shortcuts.entries) {
      final target = entry.key;
      if (target.dashboardUuid != dashboardUuid ||
          target.tileUuid != tileUuid) {
        throw _missingDashboardShortcut;
      }
      final shortcut = _shortcut(entry.value);
      if (shortcut == null) continue;
      if (!reserved.add(shortcut)) throw _duplicateShortcut;
      updated.add(DashboardShortcutBinding(target, shortcut));
    }
    return updated;
  }

  Set<String> failedDesktopShortcuts = const {};
  ({String scope, String error})? _backgroundControlFailure;
  final _runningDashboardControls = <(String, String, String), Future<void>>{};
  final _dashboardShortcutActivations =
      StreamController<
        ({String scope, DashboardShortcutTarget target})
      >.broadcast();

  Stream<({String scope, DashboardShortcutTarget target})>
  get dashboardShortcutActivations => _dashboardShortcutActivations.stream;

  String? get controlShortcutId => switch (vault.controlShortcut) {
    final shortcut? => 'open:$shortcut',
    null => null,
  };

  void updateDesktopShortcuts(Set<String> failed) {
    if (setEquals(failedDesktopShortcuts, failed)) return;
    failedDesktopShortcuts = Set.unmodifiable(failed);
    _notifySoon();
  }

  String? get backgroundControlError {
    final failure = _backgroundControlFailure;
    return failure?.scope == controlScope ? failure?.error : null;
  }

  void reportBackgroundControlError(String scope, String? error) {
    if (controlScope != scope) return;
    _backgroundControlFailure = error == null
        ? null
        : (scope: scope, error: error);
    _notifySoon();
  }

  Future<void> setControlShortcut(String raw) async {
    final shortcut = _shortcut(raw);
    if (shortcut != null &&
        dashboardShortcuts.any((binding) => binding.shortcut == shortcut)) {
      throw _duplicateShortcut;
    }
    if (vault.controlShortcut == shortcut) return;
    vault.controlShortcut = shortcut;
    await _commit();
  }

  Future<void> fireBoundDashboardShortcut(
    String scope,
    DashboardShortcutBinding binding,
  ) async {
    if (!isNativeDesktop || !dataPipeEnabled) return;
    final current = _controlTarget(scope);
    final target = binding.target;
    if (dashboardShortcut(target) != binding.shortcut) return;
    final board = await _clientFor(current.url)
        .readDashboard(current.token!, target.dashboardUuid);
    if (!dataPipeEnabled) return;
    _controlTarget(scope);
    if (dashboardShortcut(target) != binding.shortcut) return;
    final action = target.resolve(board);
    if (action == null) throw _missingDashboardShortcut;
    await fireDashboardControl(
      scope,
      target.tileUuid,
      target.fingerprint,
      action.unitIoUuid,
      action.payload,
    );
    if (!_disposed && dataPipeEnabled && controlScope == scope) {
      _dashboardShortcutActivations.add((scope: scope, target: target));
    }
  }

  Future<void> fireDashboardControl(
    String scope,
    String tileUuid,
    String action,
    String input,
    String payload,
  ) => _fireDashboardControl(
    scope,
    tileUuid,
    action,
    (api, token) => api.publishInputMessage(token, input, payload),
  );

  Future<void> fireDashboardFirmwareUpdate(
    String scope,
    String tileUuid,
    String input,
  ) => _fireDashboardControl(
    scope,
    tileUuid,
    '$dashboardFirmwareUpdateMode:$input',
    (api, token) async {
      final io = await api.readUnitIo(token, input);
      if (_disposed || _controlTarget(scope).token != token) {
        throw const LocalFailure(
          'Активный инстанс или сеанс изменился.',
          'The active instance or session changed.',
        );
      }
      if (io.uuid != input ||
          !io.input ||
          io.topic != firmwareUpdateInputTopic ||
          io.unitUuid.isEmpty ||
          !unitOwnedBy(io.creatorUuid, target?.userUuid)) {
        throw const LocalFailure(
          'Вход обновления прошивки недоступен.',
          'The firmware update input is unavailable.',
        );
      }
      await api.requestFirmwareUpdate(token, io.unitUuid, latest: false);
    },
  );

  Future<void> _fireDashboardControl(
    String scope,
    String tileUuid,
    String action,
    Future<void> Function(PepeunitApi, String) send,
  ) async {
    if (!dataPipeEnabled) {
      throw const LocalFailure(
        'На инстансе отключён DataPipe.',
        'DataPipe is disabled on this instance.',
      );
    }
    final current = _controlTarget(scope);
    final key = (scope, tileUuid, action);
    final running = _runningDashboardControls[key];
    if (running != null) return running;

    final request = send(_clientFor(current.url), current.token!);
    _runningDashboardControls[key] = request;
    try {
      await request;
    } finally {
      _runningDashboardControls.remove(key);
    }
  }

  InstanceRecord _controlTarget(String scope) {
    if (controlScope != scope) {
      throw const LocalFailure(
        'Войдите на инстанс, для которого сохранена команда.',
        'Sign into the instance where this command was saved.',
      );
    }
    return _signedTarget();
  }

  static const _duplicateShortcut = LocalFailure(
    'Это сочетание уже назначено в клиенте.',
    'This shortcut is already assigned in the client.',
  );

  static const _missingDashboardShortcut = LocalFailure(
    'Команда на панели изменилась. Проверьте сочетание клавиш в настройках плитки.',
    'The dashboard command changed. Check its shortcut in the tile settings.',
  );

  String? _shortcut(String raw) {
    if (raw.trim().isEmpty) return null;
    return normalizeShortcut(raw) ??
        (throw const LocalFailure(
          'Введите сочетание клавиш, например Ctrl+Alt+K.',
          'Enter a shortcut such as Ctrl+Alt+K.',
        ));
  }
}
