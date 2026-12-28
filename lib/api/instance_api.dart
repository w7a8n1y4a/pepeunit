part of 'pepeunit_api.dart';

mixin _InstanceApi on _ApiTransport {
  static final _resourceLimitNumber = RegExp(
    '"(${instanceResourceLimitKeys.join('|')})"'
    r'\s*:\s*(\d+)(?=\s*[,}])',
  );

  Map<String, Object?> _settingsObject(http.Response response) {
    final settings = _object(response);
    // JSON decoding uses double precision for numbers on JavaScript.
    for (final limit in _resourceLimitNumber.allMatches(response.body)) {
      settings[limit[1]!] = BigInt.parse(limit[2]!);
    }
    return settings;
  }

  Future<InstancePortrait> portrait(String token) async {
    final profileUrl = '$origin$instancePath';
    final response = await _send('GET', '/instance', token: token);
    return portraitFromJson(_object(response), url: profileUrl);
  }

  Future<Map<String, Object?>> errorCodes(String token) async {
    final response = await _send('GET', '/error-codes', token: token);
    return _object(response);
  }

  Future<Map<String, Object?>> settings(String token) async {
    final response = await _send('GET', '/instance/settings', token: token);
    return _settingsObject(response);
  }

  Future<Map<String, Object?>> patchSettings(
    String token,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'PATCH',
      '/instance/settings',
      token: token,
      body: patch,
    );
    return _settingsObject(response);
  }

  Future<List<InstanceResourceSample>> instanceResources(
    String token, {
    required DateTime start,
    required DateTime end,
  }) async {
    final response = await _send(
      'GET',
      '/instance/resources',
      token: token,
      query: {
        'start_datetime': start.toUtc().toIso8601String(),
        'end_datetime': end.toUtc().toIso8601String(),
      },
    );
    return _list(response, InstanceResourceSample.fromJson);
  }

  Future<PublicInstanceDashboard> publicInstanceDashboard({
    String? token,
  }) async {
    return PublicInstanceDashboard.fromJson(
      await _getObject(token, '/instance/dashboard/public'),
    );
  }

  Future<InstanceOverviewResources> publicInstanceResources({
    String? token,
  }) async {
    return InstanceOverviewResources.fromJson(
      await _getObject(token, '/instance/resources/public'),
    );
  }

  Future<List<NetworkVersionDay>?> publicInstanceVersions({
    String? token,
  }) async {
    return NetworkVersionDay.historyFromJson(
      await _getObject(token, '/instance/dashboard/public/versions'),
    );
  }

  Future<List<NetworkDeviceHour>?> publicInstanceDevices({
    String? token,
  }) async {
    return NetworkDeviceHour.historyFromJson(
      await _getObject(token, '/instance/dashboard/public/devices'),
    );
  }

  Future<InstanceDashboard> instanceDashboard(
    String token,
    String window, {
    String? group,
    Future<void>? abortTrigger,
    InstanceDashboardResponseCache? responseCache,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard',
      token: token,
      query: {'window': window, 'group': ?group},
      abortTrigger: abortTrigger,
      bytes: responseCache != null,
    );
    InstanceDashboard decode() {
      if (responseCache != null) _ensureOk(response);
      return InstanceDashboard.fromJson(_object(response));
    }

    return responseCache?.parse(response.bodyBytes, decode) ?? decode();
  }

  Future<InstanceDashboardLogs> instanceDashboardLogs(
    String token, {
    required String window,
    required String source,
    required String search,
    String? level,
    String? container,
    List<String> levels = const [],
    String? view,
    Future<void>? abortTrigger,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard/logs',
      token: token,
      query: {
        'window': window,
        'source': source,
        'search': search.isEmpty ? null : search,
        'level': level,
        'container': container,
        'levels': levels.isEmpty ? null : levels.join(','),
        'view': view,
      },
      abortTrigger: abortTrigger,
    );
    return InstanceDashboardLogs.fromJson(_object(response));
  }

  Future<InstanceNetworkTraffic> instanceNetworkTraffic(String token) async {
    return InstanceNetworkTraffic.fromJson(
      await _getObject(token, '/instance/traffic'),
    );
  }

  Future<InstanceStorageUsage> instanceStorageUsage(String token) async {
    return InstanceStorageUsage.fromJson(
      await _getObject(token, '/instance/storage'),
    );
  }

  Future<void> reboot(String token) async {
    await _send('POST', '/instance/restart', token: token);
  }

  Future<void> integrationTests(String token) async {
    await _send('POST', '/maintenance/test-runs', token: token);
  }
}
