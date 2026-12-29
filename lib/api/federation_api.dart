part of 'pepeunit_api.dart';

extension FederationApi on PepeunitApi {
  Future<FederationSummary> federationSummary(String token) async {
    final response = await _send('GET', '/federation/summary', token: token);
    return FederationSummary.fromJson(_object(response));
  }

  Future<void> changeTrust(
    String token,
    String uuid, {
    required String trust,
    String? keyHash,
    String? reason,
  }) async {
    await _send(
      'PATCH',
      '/peers/$uuid',
      token: token,
      body: {
        'trust_status': trust,
        'instance_key_hash': ?keyHash,
        'block_reason': ?reason,
      },
    );
  }

  Future<http.Response> _lookup(
    String token,
    String peer,
    String action,
    Map<String, Object?> body,
  ) async {
    Future<http.Response> post(String group) =>
        _send('POST', '/$group/$peer/$action', token: token, body: body);
    if (_legacyDirectory) return post('peers');
    try {
      return await post('federation');
    } on ApiException catch (error) {
      if (!error._unknownRoute) rethrow;
      final response = await post('peers');
      _legacyDirectory = true;
      return response;
    }
  }

  Future<({int count, List<PeerUser> rows})> peerUsers(
    String token,
    String peer, {
    required int offset,
    required int limit,
    required String text,
  }) async {
    final response = await _lookup(token, peer, 'search-users', {
      ...directoryFilter(text, user: true),
      'offset': offset,
      'limit': limit,
    });
    return _page(response, 'users', PeerUser.fromJson);
  }

  Future<({int count, List<PeerUnit> rows})> peerUnits(
    String token,
    String peer, {
    required int offset,
    required int limit,
    required String text,
    String? creator,
    String? repository,
    bool byIo = false,
  }) async {
    final response = await _lookup(token, peer, 'search-units', {
      ...directoryFilter(text, byIo: byIo),
      'creator_uuid': ?creator,
      'repository_url': ?repository,
      'offset': offset,
      'limit': limit,
    });
    return _page(response, 'units', PeerUnit.fromJson);
  }

  Future<PeerTopics> peerTopics(String token, String peer, String unit) async {
    final response = await _lookup(token, peer, 'list-unit-io', {
      'unit_uuid': unit,
    });
    final json = _object(response);
    return (
      owner: json['owner_key_hash'] as String? ?? '',
      topics: [
        for (final item in json['unit_ios']! as List)
          PeerIo.fromJson(item as Map<String, Object?>),
      ],
    );
  }

  static const _links = '/federation/links';

  Future<({int count, List<Connection> rows})> connections(
    String token, {
    required int offset,
    required int limit,
    String? status,
    String? type,
    String? topic,
    String? search,
  }) async {
    final response = await _send(
      'GET',
      _links,
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'status': status,
        'type': type,
        'unit_io_uuid': topic,
        'search_string': search,
      },
    );
    return _page(response, 'links', Connection.fromJson);
  }

  Future<LinkContract> prepareContract(
    String token,
    String localIo,
    ContractEnd other, {
    bool fromInput = false,
  }) async {
    final response = await _send(
      'POST',
      '$_links/prepare',
      token: token,
      body: fromInput
          ? {'input_uuid': localIo, 'output': other.toJson()}
          : {'output_uuid': localIo, 'input': other.toJson()},
    );
    return LinkContract.parse(_object(response)['payload']! as String);
  }

  Future<void> proposeConnection(
    String token,
    String payload,
    String signature,
  ) async {
    await _send(
      'POST',
      _links,
      token: token,
      body: {'payload': payload, 'signature': signature},
    );
  }

  Future<void> acceptConnection(
    String token,
    String uuid,
    String signature,
  ) async {
    await _send(
      'POST',
      '$_links/$uuid/accept',
      token: token,
      body: {'signature': signature},
    );
  }

  Future<void> sendConnection(String token, String uuid) async {
    await _send('POST', '$_links/$uuid/send', token: token);
  }

  Future<void> deleteConnection(String token, String uuid) async {
    await _send('DELETE', '$_links/$uuid', token: token);
  }
}
