part of 'pepeunit_api.dart';

mixin _UnitsApi on _ApiTransport {
  Future<Unit> createUnit(String token, Map<String, Object?> body) async {
    final response = await _send('POST', '/units', token: token, body: body);
    return Unit.fromJson(_object(response));
  }

  Future<({int count, List<Unit> units})> units({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'asc',
    String? creatorUuid,
    List<String>? visibility,
    bool? auto,
    String? status,
    String? repoUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async {
    final response = await _send(
      'GET',
      '/units',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'order_by_unit_name': order,
        if (search.trim().isNotEmpty) 'search_string': search.trim(),
        if (creatorUuid != null && creatorUuid.isNotEmpty)
          'creator_uuid': creatorUuid,
        'visibility_level': ?visibility,
        'is_auto_update_unit': ?auto,
        'status': ?status,
        if (repoUuid != null && repoUuid.isNotEmpty) 'repo_uuid': repoUuid,
        if (inputUuid != null && inputUuid.isNotEmpty)
          'unit_io_input_uuid': inputUuid,
        'unit_io_type': ?ioTypes,
        if (includeIos || ioTypes != null) 'is_include_output_unit_ios': true,
      },
    );
    return _units(response);
  }

  Future<Unit> readUnit(String token, String uuid) async {
    return Unit.fromJson(await _getObject(token, '/units/$uuid'));
  }

  Future<Map<String, String>> unitNames(String token, Set<String> uuids) async {
    if (uuids.isEmpty) return const {};
    final page = _units(
      await _send(
        'GET',
        '/units',
        token: token,
        query: {'limit': uuids.length, 'uuids': uuids},
      ),
    );
    return {for (final unit in page.units) unit.uuid: unit.name};
  }

  Future<UnitOverview> unitOverview(String token) async {
    return UnitOverview.fromJson(await _getObject(token, '/units/overview'));
  }

  Future<UnitDocumentation> unitDocumentation(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/firmware/documentation',
      token: token,
    );
    return UnitDocumentation.fromJson(_object(response));
  }

  Future<({int count, List<Unit> units})> dashboardSharedUnits({
    required String token,
    required int offset,
    required int limit,
    required String search,
  }) async => _units(
    await _send(
      'GET',
      '/units',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'search_string': search,
        'order_by_unit_name': 'asc',
        'dashboard_shared': 'true',
      },
    ),
  );

  Future<UnitUpdatePreview> checkManualUpdate(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'POST',
      '/units/$uuid/firmware/preview',
      token: token,
      body: patch,
    );
    return UnitUpdatePreview.fromJson(_object(response));
  }

  Future<Unit> updateUnit(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'PATCH',
      '/units/$uuid',
      token: token,
      body: patch,
    );
    return Unit.fromJson(_object(response));
  }

  Future<void> deleteUnit(String token, String uuid) async {
    await _send('DELETE', '/units/$uuid', token: token);
  }

  Future<UnitEnvironment> unitEnv(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/env',
      token: token,
      accept: 'text/x-dotenv',
    );
    return UnitEnvironment.read(utf8.decode(response.bodyBytes));
  }

  Future<num> unitEnvMaxChars(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/env/max-size',
      token: token,
    );
    return _object(response)['max_chars'] as num;
  }

  Future<void> setUnitEnv(
    String token,
    String uuid,
    UnitEnvironment env,
  ) async {
    final path = '/units/$uuid/env';
    if (env.legacy) {
      await _send(
        'PATCH',
        path,
        token: token,
        body: {'env_json_string': jsonEncode(env.values)},
      );
      return;
    }
    await _send('PATCH', path, token: token, body: utf8.encode(env.text));
  }

  Future<void> resetUnitEnv(String token, String uuid) async {
    await _send('DELETE', '/units/$uuid/env', token: token);
  }

  Future<Uint8List> unitIoTopics(String token, String uuid) async {
    final response = await _send('GET', '/units/$uuid/topics', token: token);
    return response.bodyBytes;
  }

  Future<Uint8List> unitEnvFile(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/env',
      token: token,
      accept: 'text/plain',
      bytes: true,
    );
    return response.bodyBytes;
  }

  Future<Uint8List> unitFirmware(
    String token,
    String uuid,
    String tagUuid,
    String asset,
  ) async {
    final uri = _uri('/units/$uuid/firmware/asset', {
      'repository_tag_uuid': tagUuid,
      'asset_name': asset,
    });
    final response = await _downloadFirmware(
      uri,
      token,
    ).timeout(const Duration(seconds: 60));
    _ensureOk(response, bytes: true);
    return response.bodyBytes;
  }

  Future<http.Response> _downloadFirmware(Uri uri, String token) async {
    const headers = {'accept': 'application/octet-stream'};
    final request = http.Request('GET', uri)
      // Fetch strips Authorization on cross-origin redirects. On native
      // targets follow the asset Location with a fresh, unauthenticated GET.
      ..followRedirects = kIsWeb
      ..headers.addAll({...headers, 'authorization': 'Bearer $token'});
    var response = await _request(request);
    if (kIsWeb) return response;
    var source = uri;
    for (var jump = 0; jump < request.maxRedirects; jump++) {
      final location = response.headers['location'];
      if (!response.isRedirect || location == null) return response;
      final destination = source.resolve(location);
      if ((destination.scheme != 'http' && destination.scheme != 'https') ||
          (source.scheme == 'https' && destination.scheme != 'https') ||
          destination.host.isEmpty ||
          destination.userInfo.isNotEmpty) {
        return response;
      }
      response = await _request(
        http.Request('GET', destination)
          ..followRedirects = false
          ..headers.addAll(headers),
      );
      source = destination;
    }
    return response;
  }

  Future<List<ManifestIssue>> validateManifest(
    String? token,
    Uint8List yaml,
  ) async {
    final response = await _file(
      token,
      '/manifests/validate',
      yaml,
      unitManifestFilename,
      field: 'file',
    );
    return _list(response, ManifestIssue.fromJson);
  }

  Future<String> manifestReadme(String token, Uint8List yaml) async {
    final response = await _file(
      token,
      '/manifests/readme',
      yaml,
      unitManifestFilename,
      field: 'file',
    );
    return utf8.decode(response.bodyBytes);
  }

  Future<String> unitStateStorage(String token, String uuid) async {
    final response = await _send('GET', '/units/$uuid/storage', token: token);
    return jsonDecode(response.body) as String;
  }

  Future<void> requestFirmwareUpdate(
    String token,
    String uuid, {
    bool latest = false,
  }) async {
    await _send(
      'POST',
      '/units/$uuid/firmware/update',
      token: token,
      query: {if (latest) 'latest': true},
    );
  }

  Future<void> bulkUpdateUnits(String token) async {
    await _send('POST', '/units/firmware/update', token: token);
  }

  Future<({int count, List<UnitLog> logs})> unitLogs({
    required String token,
    required String uuid,
    required int offset,
    required int limit,
    List<String>? levels,
    String order = 'desc',
  }) async {
    final response = await _send(
      'GET',
      '/unit-logs',
      token: token,
      query: {
        'uuid': uuid,
        'offset': offset,
        'limit': limit,
        'order_by_create_date': order,
        'level': ?levels,
      },
    );
    final page = _entityPage(response, 'unit_logs', UnitLog.fromJson);
    return (count: page.count, logs: page.rows);
  }

  Future<Uint8List> downloadUnitLogs(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/unit-logs/$uuid/export',
      token: token,
      timeout: const Duration(seconds: 60),
      bytes: true,
    );
    return response.bodyBytes;
  }

  ({int count, List<Unit> units}) _units(http.Response response) {
    final page = _entityPage(response, 'units', Unit.fromJson);
    return (count: page.count, units: page.rows);
  }
}
