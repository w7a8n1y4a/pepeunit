part of 'pepeunit_api.dart';

mixin _NotificationsApi on _ApiTransport {
  Future<({int count, List<Notice> items})> notices({
    required String token,
    required int offset,
    required int limit,
    bool? isRead,
    List<String>? types,
  }) async {
    final response = await _send(
      'GET',
      '/notifications',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'is_read': ?isRead,
        'type': ?types,
      },
    );
    final page = _entityPage(response, 'notifications', Notice.fromJson);
    return (count: page.count, items: page.rows);
  }

  Future<Notice> markNoticeRead(String token, String uuid) async {
    final response = await _send(
      'PATCH',
      '/notifications/$uuid/read',
      token: token,
    );
    return Notice.fromJson(_object(response));
  }

  Future<int> markAllNoticesRead(String token) async {
    final response = await _send('PATCH', '/notifications/read', token: token);
    final decoded = jsonDecode(response.body);
    return decoded is num ? decoded.round() : 0;
  }

  /// Live events for one signed-in user. [client] is closed by the caller
  /// to drop the connection. Comment frames (`: ping`) are skipped.
  Stream<Notice> watchNotices(String token, http.Client client) async* {
    final request = http.Request('GET', _uri('/notifications/stream'))
      ..followRedirects = false;
    request.headers.addAll(_jsonHeaders(token));
    request.headers['accept'] = 'text/event-stream';
    final response = await client.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.stream.bytesToString();
      throw ApiException(response.statusCode, body);
    }
    final buffer = SseBuffer();
    await for (final chunk in response.stream.transform(utf8.decoder)) {
      for (final notice in buffer.add(chunk)) {
        yield notice;
      }
    }
  }
}
