part of 'pepeunit_api.dart';

mixin _IconsApi on _ApiTransport {
  Future<String?> uploadIcon(String token, String userUuid, Uint8List png) {
    return _uploadIcon(token, userUuid, 'User', png);
  }

  Future<String?> uploadInstanceIcon(String token, Uint8List png) {
    return _uploadIcon(token, instanceSettingsUuid, 'Instance', png);
  }

  Future<String?> uploadEntityIcon(
    String token,
    String entityUuid,
    String entityType,
    Uint8List png,
  ) {
    return _uploadIcon(token, entityUuid, entityType, png);
  }

  bool _legacyIcons = false;

  Future<Map<String, Uint8List>> readIcons(
    String token,
    List<String> uuids,
  ) async {
    if (uuids.isEmpty) return {};
    if (uuids.length == 1) {
      return {uuids.single: await icon(token, uuids.single)};
    }
    if (!_legacyIcons) {
      try {
        final response = await _send(
          'GET',
          '/icons',
          token: token,
          query: {'uuids': uuids},
        );
        final icons = _object(response)['icons'] as Map;
        return {
          for (final uuid in uuids)
            uuid: ?federationImage(icons[uuid.toLowerCase()]),
        };
      } on ApiException catch (error) {
        if (!error._unknownRoute) rethrow;
        _legacyIcons = true;
      }
    }

    final result = <String, Uint8List>{};
    for (var start = 0; start < uuids.length; start += 4) {
      await Future.wait(
        uuids.skip(start).take(4).map((uuid) async {
          try {
            result[uuid] = await icon(token, uuid);
          } on ApiException catch (error) {
            if (error.status != 404) rethrow;
          }
        }),
      );
    }
    return result;
  }

  Future<Uint8List> icon(String token, String uuid) async {
    final page = kIsWeb ? Uri.base : null;
    // Keep an immutable response cached for another origin out of this fetch.
    final webOrigin =
        page != null &&
            (page.scheme == 'http' || page.scheme == 'https') &&
            page.origin != Uri.parse(origin).origin
        ? page.origin
        : null;
    final response = await _send(
      'GET',
      '/icons/$uuid',
      bytes: true,
      token: token,
      query: webOrigin == null ? null : {'web_origin': webOrigin},
    );
    return response.bodyBytes;
  }

  Future<String?> _uploadIcon(
    String token,
    String entityUuid,
    String entityType,
    Uint8List png,
  ) async {
    final response = await _file(
      token,
      '/icons',
      png,
      'icon.png',
      field: 'file',
      fields: {'entity_uuid': entityUuid, 'entity_type': entityType},
      timeout: _defaultTimeout,
    );
    if (response.body.trim().isEmpty) return null;
    try {
      final json = jsonDecode(response.body);
      if (json is Map) return json['uuid'] as String?;
    } catch (_) {}
    return null;
  }
}
