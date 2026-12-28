part of 'pepeunit_api.dart';

mixin _PeersApi on _ApiTransport {
  bool _legacyDirectory = false;

  Future<({int total, List<String> items})> peerUrls({
    required int offset,
    required int limit,
  }) async {
    final response = await _send(
      'GET',
      '/peers/addresses',
      query: {'offset': offset, 'limit': limit},
    );
    final json = _object(response);
    final urls = [
      for (final item in json['urls'] as List<Object?>? ?? const [])
        if (item is String) item,
    ];
    return (total: json['total_count'] as int? ?? urls.length, items: urls);
  }

  Future<({int total, List<PeerHead> items})> peers({
    required int offset,
    required int limit,
  }) => _peerPage(offset: offset, limit: limit);

  Future<({int total, List<PeerHead> items})> moderationPeerPage(
    String token, {
    required int offset,
    int? limit,
  }) => _peerPage(offset: offset, token: token, limit: limit);

  Future<({int total, List<PeerHead> items})> _peerPage({
    required int offset,
    int? limit,
    String? token,
  }) async {
    final response = await _send(
      'GET',
      '/peers',
      token: token,
      query: {'offset': offset, 'limit': limit},
    );
    final json = _object(response);
    final items = <PeerHead>[];
    for (final item in json['peers'] as List<Object?>? ?? const []) {
      if (item is! Map) continue;
      final row = item.cast<String, Object?>();
      final url = row['url'] as String? ?? '';
      final uuid = row['uuid'] as String?;
      if (uuid == null || uuid.isEmpty) continue;
      final stateRaw = row['state'];
      InstancePortrait? cachedPortrait;
      if (stateRaw is Map) {
        try {
          cachedPortrait = portraitFromJson(
            stateRaw.cast<String, Object?>(),
            url: url,
          );
        } catch (_) {}
      }
      final pingRaw = row['last_ping'];
      final countRaw = row['consecutive_success_count'];
      items.add(
        PeerHead(
          uuid: uuid,
          url: url,
          trust: row['trust_status'] as String? ?? '',
          keyHash: row['instance_key_hash'] as String? ?? '',
          relays:
              (row['relay_instance_key_hashes'] as List?)
                  ?.whereType<String>()
                  .toList() ??
              const [],
          blockReason: row['block_reason'] as String?,
          connected: row['connected'] == true,
          image:
              cachedPortrait?.image ??
              federationImage(stateRaw is Map ? stateRaw['image_bin'] : null),
          lastPing: pingRaw is num ? pingRaw.toDouble() : null,
          collectionStatus: row['last_collection_status'] as String?,
          collectionError: row['last_collection_error'] as String?,
          consecutiveSuccessCount: countRaw is num ? countRaw.round() : 0,
          lastSuccessDatetime: row['last_success_datetime'] as String?,
          lastAttemptDatetime: row['last_attempt_datetime'] as String?,
          portrait: cachedPortrait,
        ),
      );
    }
    return (
      total:
          json['total_count'] as int? ?? json['count'] as int? ?? items.length,
      items: items,
    );
  }

  Future<void> createPeer(String token, String url) async {
    await _send('POST', '/peers', token: token, body: {'url': url});
  }

  Future<void> updatePeer(String token, String uuid, String trust) async {
    await _send(
      'PATCH',
      '/peers/$uuid',
      token: token,
      body: {'trust_status': trust},
    );
  }

  Future<void> deletePeer(String token, String uuid) async {
    await _send('DELETE', '/peers/$uuid', token: token);
  }

  Future<bool> scanPeers(
    String token, {
    String? uuid,
    required bool wait,
  }) async {
    final response = await _send(
      'POST',
      uuid == null ? '/peers/scan' : '/peers/$uuid/scan',
      token: token,
      query: wait ? {'wait': true} : null,
    );
    return response.statusCode != 202;
  }
}
