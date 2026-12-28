part of '../app_model.dart';

mixin _UnitSession on _SessionState {
  final UnitQuery unitQuery = UnitQuery();

  void setUnitSearch(String text) {
    if (unitQuery.text == text) return;
    unitQuery.text = text;
    notifyListeners();
  }

  bool setUnitOwner(String value) =>
      _notifyIfChanged(unitQuery.setOwner(value));

  bool toggleUnitVisibility(String level) =>
      _notifyIfChanged(unitQuery.toggleVisibility(level));

  bool toggleUnitAuto(String auto) =>
      _notifyIfChanged(unitQuery.toggleAuto(auto));

  bool setUnitOrder(String value) =>
      _notifyIfChanged(unitQuery.setOrder(value));

  bool setUnitStatus(UnitStatus? value) =>
      _notifyIfChanged(unitQuery.setStatus(value));

  Future<UnitOverview> unitOverview() => _api.unitOverview(_token);

  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) {
    final current = query ?? unitQuery;
    final target = _signedTarget();
    final ownerFilters =
        !federationApiAvailable ||
        current.owner == 'mine' &&
            (creatorUuid == null || creatorUuid == target.userUuid);
    if (!federationApiAvailable && current.visibility.isEmpty ||
        ownerFilters && current.autos.isEmpty) {
      return Future.value((count: 0, units: const <Unit>[]));
    }
    final mine = current.owner == 'mine' ? target.userUuid : null;
    return _api.units(
      token: _token,
      offset: offset,
      limit: cappedLimit(limit),
      search: current.text,
      order: current.order,
      creatorUuid: creatorUuid ?? mine,
      visibility: federationApiAvailable ? null : current.visibilityFilter,
      auto: ownerFilters ? current.autoOnly : null,
      status: ownerFilters ? current.status?.wire : null,
      inputUuid: inputUuid,
      includeIos: includeIos,
      ioTypes: ioTypes,
    );
  }

  Future<Unit> readUnit(String uuid) async {
    final unit = await _api.readUnit(_token, uuid);
    unawaited(ensureIcon(unit.iconUuid));
    return unit;
  }

  Future<Unit> createUnit(Map<String, Object?> body) =>
      _api.createUnit(_token, body);

  Future<UnitUpdatePreview> checkManualUpdate(
    String uuid,
    Map<String, Object?> patch,
  ) => _api.checkManualUpdate(_token, uuid, patch);

  Future<Unit> updateUnit(String uuid, Map<String, Object?> patch) =>
      _api.updateUnit(_token, uuid, patch);

  Future<void> deleteUnit(String uuid) => _api.deleteUnit(_token, uuid);

  Future<UnitEnvironment> unitEnv(String uuid) => _api.unitEnv(_token, uuid);

  Future<num> unitEnvMaxChars(String uuid) =>
      _api.unitEnvMaxChars(_token, uuid);

  Future<void> setUnitEnv(String uuid, UnitEnvironment env) =>
      _api.setUnitEnv(_token, uuid, env);

  Future<void> resetUnitEnv(String uuid) => _api.resetUnitEnv(_token, uuid);

  Future<String?> saveUnitEnvFile(String uuid) {
    final api = _api;
    final token = _token;
    return files.saveEnvironment(
      loadBytes: () => api.unitEnvFile(token, uuid),
      dialogTitle: localized(vault.language, 'Сохранить .env', 'Save .env'),
    );
  }

  Future<Uint8List> unitIoTopics(String uuid) =>
      _api.unitIoTopics(_token, uuid);

  Future<String> unitStateStorage(String uuid) =>
      _api.unitStateStorage(_token, uuid);

  Future<void> bulkUpdateUnits() => _api.bulkUpdateUnits(_token);

  Future<({int count, List<UnitLog> logs})> unitLogs({
    required String uuid,
    required int offset,
    required int limit,
    List<String>? levels,
  }) => _api.unitLogs(
    token: _token,
    uuid: uuid,
    offset: offset,
    limit: cappedLimit(limit),
    levels: levels,
  );

  Future<Uint8List> unitFirmware(String uuid, String tagUuid, String asset) =>
      _api.unitFirmware(_token, uuid, tagUuid, asset);

  Future<UnitDocumentation> unitDocumentation(String uuid) =>
      _api.unitDocumentation(_token, uuid);

  Future<String> manifestReadme(Uint8List yaml) =>
      _api.manifestReadme(_token, yaml);

  Future<List<ManifestIssue>> validateManifest(Uint8List yaml) {
    final current = target;
    if (current == null) {
      throw const LocalFailure(
        'Выберите инстанс для проверки манифеста',
        'Choose an instance to validate the manifest',
      );
    }
    if (!current.signedIn && (federationApiAvailable || targetProfilePending)) {
      throw const LocalFailure('Нет входа', 'Not signed in');
    }
    return _clientFor(current.url).validateManifest(current.token, yaml);
  }

  Future<Uint8List> downloadUnitLogs(String uuid) =>
      _api.downloadUnitLogs(_token, uuid);

  Future<void> requestUnitFirmwareUpdate(String uuid, {bool latest = true}) =>
      _api.requestFirmwareUpdate(_token, uuid, latest: latest);

  Future<void> sendUnitCommand(String unitUuid, String topic) async {
    final command = unitInputCommands[topic];
    if (command == null) throw ArgumentError.value(topic, 'topic');
    final current = _signedTarget();
    final api = _clientFor(current.url);
    final token = current.token!;
    final limit = cappedLimit(16);
    for (var offset = 0; ; offset += limit) {
      final page = await api.unitIos(
        token: token,
        offset: offset,
        limit: limit,
        unitUuid: unitUuid,
        types: const ['Input'],
        search: topic,
      );
      if (!_sameSession(current, token)) {
        throw const LocalFailure(
          'Активный инстанс или сеанс изменился.',
          'The active instance or session changed.',
        );
      }
      final input = page.ios.where((io) {
        return io.unitUuid == unitUuid && io.input && io.topic == topic;
      }).firstOrNull;
      if (input != null) {
        return api.publishInputMessage(
          token,
          input.uuid,
          jsonEncode({'command': command}),
        );
      }
      if (page.ios.isEmpty || offset + limit >= page.count) break;
    }
    throw LocalFailure(
      'В выбранной версии аппарата нет входа $topic.',
      'The selected unit version has no $topic input.',
    );
  }

  /// Direction of every IO seen so far, so a child screen takes its color
  /// before its own request returns.
  final _ioInputs = <String, bool>{};

  bool? ioIsInput(String uuid) => _ioInputs[uuid];

  UnitIo _noteIo(UnitIo io) {
    _ioInputs[io.uuid] = io.input;
    return io;
  }

  Future<({int count, List<UnitIo> ios})> listIos({
    required int offset,
    required int limit,
    String? unitUuid,
    List<String>? types,
  }) async {
    final page = await searchIos(
      offset: offset,
      limit: limit,
      search: '',
      unitUuid: unitUuid,
      types: types,
    );
    page.ios.forEach(_noteIo);
    return page;
  }

  Future<({int count, List<UnitIo> ios})> listLinkedInputs(
    String outputUuid, {
    required int offset,
    required int limit,
  }) => _api.unitIos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    outputUuid: outputUuid,
    types: const ['Input'],
  );

  Future<Map<String, String>> visibleUnitNames(Set<String> uuids) =>
      _api.unitNames(_token, uuids);

  Future<({int count, List<UnitIo> ios})> searchIos({
    required int offset,
    required int limit,
    required String search,
    String? unitUuid,
    List<String>? types,
  }) => _api.unitIos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
    unitUuid: unitUuid,
    types: types,
  );

  Future<UnitIo> readUnitIo(String uuid) async =>
      _noteIo(await _api.readUnitIo(_token, uuid));

  Future<UnitIoSchema?> readUnitIoSchema(String uuid) =>
      _api.readUnitIoSchema(_token, uuid);

  Future<UnitIo> updateUnitIo(String uuid, Map<String, Object?> patch) async =>
      _noteIo(await _api.updateUnitIo(_token, uuid, patch));

  Future<UnitIo> setInputState(String uuid, String state) async =>
      _api.setInputState(_token, uuid, state);

  Future<void> publishUnitIoMessage(String uuid, String payload) =>
      _api.publishInputMessage(_token, uuid, payload);

  Future<void> createIoLink({
    required String outputUuid,
    required String inputUuid,
  }) => _api.createIoLink(_token, outputUuid: outputUuid, inputUuid: inputUuid);

  Future<IoLinkCompatibility> checkLinkCompatibility({
    required String outputUuid,
    required String inputUuid,
  }) => _api.checkLinkCompatibility(
    _token,
    outputUuid: outputUuid,
    inputUuid: inputUuid,
  );

  Future<void> deleteIoLink({
    required String outputUuid,
    required String inputUuid,
  }) => _api.deleteIoLink(_token, outputUuid: outputUuid, inputUuid: inputUuid);

  Future<Map<String, Object?>> pipeOptions(String uuid) =>
      _api.pipeOptions(_token, uuid);

  Future<List<PipeIssue>> checkPipe(String uuid, Uint8List yml) =>
      _api.checkPipe(_token, yml, uuid: uuid);

  Future<void> setPipe(String uuid, Uint8List yml) =>
      _api.setPipe(_token, uuid, yml);

  Future<Uint8List> pipeConfig(String uuid) => _api.pipeConfig(_token, uuid);

  Future<({int count, List<PipeRow> rows})> pipeData({
    required String uuid,
    required String type,
    required int offset,
    required int limit,
  }) => _api.pipeData(
    token: _token,
    uuid: uuid,
    type: type,
    offset: offset,
    limit: cappedLimit(limit),
  );

  Future<Uint8List> pipeCsv(String uuid) => _api.pipeCsv(_token, uuid);

  Future<void> uploadPipeCsv(String uuid, Uint8List csv) =>
      _api.uploadPipeCsv(_token, uuid, csv);

  Future<void> deletePipeData(String uuid) => _api.deletePipeData(_token, uuid);

  // The permissions API was removed in 1.7. A dialog opened on an older
  // instance can outlive a session change.
  String get _permissionToken {
    if (federationApiAvailable || targetProfilePending) {
      throw const LocalFailure(
        'Управление доступом недоступно на этом инстансе',
        'This instance does not support access grants',
      );
    }
    return _token;
  }

  Future<({int count, List<AccessGrant> grants})> accessGrants({
    required String resourceUuid,
    required String resourceType,
    required int offset,
    required int limit,
  }) => _api.accessGrants(
    token: _permissionToken,
    resourceUuid: resourceUuid,
    resourceType: resourceType,
    offset: offset,
    limit: cappedLimit(limit),
  );

  Future<AccessGrant> createAccess({
    required String agentUuid,
    required String agentType,
    required String resourceUuid,
    required String resourceType,
  }) => _api.createAccess(
    _permissionToken,
    agentUuid: agentUuid,
    agentType: agentType,
    resourceUuid: resourceUuid,
    resourceType: resourceType,
  );

  Future<void> deleteAccess(AccessGrant grant) => _api.deleteAccess(
    _permissionToken,
    agentUuid: grant.agentUuid,
    resourceUuid: grant.resourceUuid,
  );
}
