part of 'pepeunit_api.dart';

mixin _DashboardsApi on _ApiTransport {
  Future<Dashboard> createDashboard(String token, String name) async {
    final response = await _send(
      'POST',
      '/dashboards',
      token: token,
      body: {'name': name},
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<Dashboard> importDashboard(String token, Dashboard board) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        'POST',
        '/dashboards/import',
        token: token,
        body: board.toJson()..remove('revision'),
      ),
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<DashboardBindingHint> dashboardBinding(
    String token,
    String uuid, {
    required bool control,
    Map<String, Object?>? command,
  }) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        command == null ? 'GET' : 'POST',
        '/dashboards/bindings/${Uri.encodeComponent(uuid)}',
        token: token,
        query: command == null && control ? {'control': true} : null,
        body: command,
      ),
    );
    return DashboardBindingHint.fromJson(_object(response));
  }

  Future<Dashboard> createUnitDashboard(String token, String uuid) async {
    final response = await _send(
      'POST',
      '/units/${Uri.encodeComponent(uuid)}/dashboard',
      token: token,
    );
    return Dashboard.fromJson(_object(response));
  }

  /// Dashboards of the signed-in user. The backend lists no one else's.
  Future<({int count, List<Dashboard> dashboards})> dashboards({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    final response = await _send(
      'GET',
      '/dashboards',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'order_by_create_date': order,
        if (search.trim().isNotEmpty) 'search_string': search.trim(),
      },
    );
    final page = _entityPage(response, 'dashboards', Dashboard.fromJson);
    return (count: page.count, dashboards: page.rows);
  }

  Future<Dashboard> readDashboard(String token, String uuid) async {
    return Dashboard.fromJson(await _getObject(token, '/dashboards/$uuid'));
  }

  Future<Dashboard> saveDashboard(String token, Dashboard board) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        'PUT',
        '/dashboards/${board.uuid}',
        token: token,
        body: board.toJson(),
      ),
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<http.Response> _retryDashboardRateLimit(
    Future<http.Response> Function() send,
  ) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await send();
      } on ApiException catch (error) {
        final seconds = error.retryAfterSeconds ?? 1;
        if (error.status != 429 || attempt >= 2 || seconds < 0 || seconds > 5) {
          rethrow;
        }
        await Future<void>.delayed(Duration(seconds: seconds));
      }
    }
  }

  Future<void> deleteDashboard(String token, String uuid) async {
    await _send('DELETE', '/dashboards/$uuid', token: token);
  }

  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) => _dashboardData(token, uuid, from: from, to: to, previous: previous);

  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String token,
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) async {
    try {
      return await _dashboardData(
        token,
        uuid,
        from: from,
        to: to,
        previous: previous,
        draft: {
          'time_range_seconds': timeRangeSeconds,
          'tiles': tiles.map((tile) => tile.toJson()).toList(),
        },
      );
    } on ApiException catch (error) {
      final body = error.body.trimLeft();
      if (error.status == 405 &&
          !body.startsWith('{') &&
          !body.startsWith('[')) {
        throw const LocalFailure(
          'На инстансе недоступен предпросмотр графиков (HTTP 405). '
              'Обновите серверную сборку и перезапустите инстанс.',
          'Chart previews are unavailable on this instance (HTTP 405). '
              'Update the server build and restart the instance.',
        );
      }
      rethrow;
    }
  }

  Future<Map<String, List<DashboardSeries>>> _dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    required Map<String, List<DashboardSeries>> previous,
    Map<String, Object?>? draft,
  }) async {
    final response = await _send(
      draft == null ? 'GET' : 'POST',
      '/dashboards/$uuid/data',
      token: token,
      body: draft,
      query: {
        if (from != null) 'from': from.millisecondsSinceEpoch.toString(),
        if (to != null) 'to': to.millisecondsSinceEpoch.toString(),
      },
    );
    return DashboardSeries.tiles(_object(response), previous: previous);
  }
}
