part of 'pepeunit_api.dart';

mixin _UnitIoApi on _ApiTransport {
  Future<({int count, List<UnitIo> ios})> unitIos({
    required String token,
    required int offset,
    required int limit,
    String? unitUuid,
    String search = '',
    List<String>? types,
    String? outputUuid,
    String order = 'asc',
  }) => _unitIoPage(token, {
    'offset': offset,
    'limit': limit,
    'order_by_create_date': order,
    if (unitUuid != null && unitUuid.isNotEmpty) 'unit_uuid': unitUuid,
    if (search.trim().isNotEmpty) 'search_string': search.trim(),
    'type': ?types,
    if (outputUuid != null && outputUuid.isNotEmpty) 'output_uuid': outputUuid,
  });

  Future<({int count, List<UnitIo> ios})> dashboardIos({
    required String token,
    required String unitUuid,
    required int offset,
    required int limit,
    String search = '',
  }) => _unitIoPage(token, {
    'offset': offset,
    'limit': limit,
    'unit_uuid': unitUuid,
    'order_by_create_date': 'asc',
    'dashboard_source': true,
    if (search.trim().isNotEmpty) 'search_string': search.trim(),
  });

  Future<({int count, List<UnitIo> ios})> _unitIoPage(
    String token,
    Map<String, Object?> query,
  ) async {
    final response = await _send('GET', '/unit-io', token: token, query: query);
    final page = _entityPage(response, 'unit_ios', UnitIo.fromJson);
    return (count: page.count, ios: page.rows);
  }

  Future<UnitIo> readUnitIo(String token, String uuid) async {
    return UnitIo.fromJson(await _getObject(token, '/unit-io/$uuid'));
  }

  Future<UnitIoSchema?> readUnitIoSchema(String token, String uuid) async {
    try {
      final response = await _send(
        'GET',
        '/unit-io/$uuid/schema',
        token: token,
      );
      return UnitIoSchema.fromJson(_object(response));
    } on ApiException catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  Future<UnitIo> updateUnitIo(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'PATCH',
      '/unit-io/$uuid',
      token: token,
      body: patch,
    );
    return UnitIo.fromJson(_object(response));
  }

  Future<UnitIo> setInputState(String token, String uuid, String state) async {
    final response = await _send(
      'PATCH',
      '/unit-io/$uuid/state',
      token: token,
      body: {'state': state},
    );
    return UnitIo.fromJson(_object(response));
  }

  Future<void> checkInputState(String token, String uuid, String state) async {
    await _send(
      'POST',
      '/unit-io/$uuid/messages/validate',
      token: token,
      body: {'state': state},
    );
  }

  Future<void> publishInputMessage(
    String token,
    String uuid,
    String state,
  ) async {
    await _send(
      'POST',
      '/unit-io/$uuid/messages',
      token: token,
      body: {'state': state},
    );
  }

  Future<IoLinkCompatibility> checkLinkCompatibility(
    String token, {
    required String outputUuid,
    required String inputUuid,
  }) async {
    final response = await _send(
      'POST',
      '/io-links/validate',
      token: token,
      body: {'output_uuid': outputUuid, 'input_uuid': inputUuid},
    );
    return IoLinkCompatibility.fromJson(_object(response));
  }

  Future<void> createIoLink(
    String token, {
    required String outputUuid,
    required String inputUuid,
  }) async {
    await _send(
      'POST',
      '/io-links',
      token: token,
      body: {'output_uuid': outputUuid, 'input_uuid': inputUuid},
    );
  }

  Future<void> deleteIoLink(
    String token, {
    required String outputUuid,
    required String inputUuid,
  }) async {
    await _send(
      'DELETE',
      '/io-links',
      token: token,
      query: {'input_uuid': inputUuid, 'output_uuid': outputUuid},
    );
  }

  Future<Map<String, Object?>> pipeOptions(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/data-pipes/$uuid/options',
      token: token,
    );
    return _object(response);
  }

  Future<List<PipeIssue>> checkPipe(
    String token,
    Uint8List yml, {
    String? uuid,
  }) async {
    final response = await _file(
      token,
      '/data-pipes/validate',
      yml,
      'pipe.yml',
      query: uuid == null ? null : {'uuid': uuid},
    );
    return _list(response, PipeIssue.fromJson);
  }

  Future<void> setPipe(String token, String uuid, Uint8List yml) async {
    await _file(
      token,
      '/data-pipes/$uuid/config',
      yml,
      'pipe.yml',
      method: 'PUT',
    );
  }

  Future<Uint8List> pipeConfig(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/data-pipes/$uuid/config',
      token: token,
      bytes: true,
    );
    return response.bodyBytes;
  }

  Future<({int count, List<PipeRow> rows})> pipeData({
    required String token,
    required String uuid,
    required String type,
    required int offset,
    required int limit,
  }) async {
    final response = await _send(
      'GET',
      '/data-pipes/$uuid/samples',
      token: token,
      query: {
        'type': type,
        'offset': offset,
        'limit': limit,
        'order_by_create_date': 'desc',
      },
    );
    final page = _page(response, 'pipe_data', PipeRow.fromJson);
    return (count: page.count, rows: page.rows);
  }

  Future<Uint8List> pipeCsv(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/data-pipes/$uuid/samples/csv',
      token: token,
      timeout: const Duration(seconds: 60),
      bytes: true,
    );
    return response.bodyBytes;
  }

  Future<void> uploadPipeCsv(String token, String uuid, Uint8List csv) async {
    await _file(token, '/data-pipes/$uuid/samples/csv', csv, 'pipe.csv');
  }

  Future<void> deletePipeData(String token, String uuid) async {
    await _send('DELETE', '/data-pipes/$uuid/samples', token: token);
  }
}
