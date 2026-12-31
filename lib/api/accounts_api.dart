part of 'pepeunit_api.dart';

mixin _AccountsApi on _ApiTransport {
  Future<void> register(String publicKeyBase64) async {
    await _send('POST', '/users', body: {'public_key': publicKeyBase64});
  }

  Future<String> challenge(String hashPublicKey) async {
    final response = await _send(
      'POST',
      '/auth/challenge',
      body: {'hash_public_key': hashPublicKey},
    );
    return _object(response)['challenge']! as String;
  }

  Future<String> auth(String challengeToken, String signatureBase64) async {
    final response = await _send(
      'POST',
      '/auth/token',
      body: {'challenge': challengeToken, 'signature': signatureBase64},
    );
    return _object(response)['token']! as String;
  }

  Future<DirectoryUser> user(String token, String uuid) async {
    final user = await readDirectoryUser(token, uuid);
    if (user.uuid != uuid) {
      throw ApiException.local(
        'Инстанс вернул профиль другого пользователя.',
        'The instance returned a different user profile.',
      );
    }
    return user;
  }

  Future<String> verificationLink(String token) async {
    final response = await _send('POST', '/auth/telegram-link', token: token);
    final decoded = jsonDecode(response.body);
    if (decoded is String && decoded.isNotEmpty) return decoded;
    throw ApiException(response.statusCode, response.body);
  }

  Future<void> updateLogin(
    String token,
    String userUuid,
    String login, {
    String? language,
    int? timeZone,
    String? font,
  }) async {
    await _send(
      'PATCH',
      '/users/$userUuid',
      token: token,
      body: {
        'login': login,
        'language': ?language,
        'time_zone': ?timeZone,
        'font': ?font,
      },
    );
  }

  Future<Map<String, Object?>> notificationSettings(String token) async {
    final response = await _send(
      'GET',
      '/notifications/settings',
      token: token,
    );
    return _object(response);
  }

  Future<void> updateNotificationSettings(
    String token,
    Map<String, Object?> patch,
  ) async {
    await _send('PATCH', '/notifications/settings', token: token, body: patch);
  }

  Future<({int count, List<DirectoryUser> users})> directoryUsers({
    required String token,
    required int offset,
    required int limit,
    required String search,
    required List<String> roles,
    required List<String> statuses,
    required String order,
  }) async {
    final response = await _send(
      'GET',
      '/users',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'order_by_create_date': order,
        if (search.trim().isNotEmpty) 'search_string': search.trim(),
        'role': roles,
        'status': statuses,
      },
    );
    final page = _entityPage(response, 'users', DirectoryUser.fromJson);
    return (count: page.count, users: page.rows);
  }

  Future<DirectoryUser> readDirectoryUser(String token, String uuid) async {
    return DirectoryUser.fromJson(await _getObject(token, '/users/$uuid'));
  }

  Future<DirectoryUser> grantAdmin(String token, String uuid) {
    return _changeUserAdmin('PUT', token, uuid);
  }

  Future<DirectoryUser> revokeAdmin(String token, String uuid) {
    return _changeUserAdmin('DELETE', token, uuid);
  }

  Future<DirectoryUser> blockUser(String token, String uuid) async {
    await _send('PUT', '/users/$uuid/block', token: token);
    return readDirectoryUser(token, uuid);
  }

  Future<DirectoryUser> unblockUser(String token, String uuid) async {
    await _send('DELETE', '/users/$uuid/block', token: token);
    return readDirectoryUser(token, uuid);
  }

  Future<DirectoryUser> _changeUserAdmin(
    String method,
    String token,
    String uuid,
  ) async {
    final response = await _send(method, '/users/$uuid/admin', token: token);
    return DirectoryUser.fromJson(_object(response));
  }
}
