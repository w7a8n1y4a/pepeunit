part of 'pepeunit_api.dart';

mixin _LegacyAccessApi on _ApiTransport {
  Future<AccessGrant> createAccess(
    String token, {
    required String agentUuid,
    required String agentType,
    required String resourceUuid,
    required String resourceType,
  }) async {
    final response = await _send(
      'POST',
      '/permissions',
      token: token,
      body: {
        'agent_uuid': agentUuid,
        'agent_type': agentType,
        'resource_uuid': resourceUuid,
        'resource_type': resourceType,
      },
    );
    return AccessGrant.fromJson(_object(response));
  }

  Future<({int count, List<AccessGrant> grants})> accessGrants({
    required String token,
    required String resourceUuid,
    required String resourceType,
    required int offset,
    required int limit,
  }) async {
    final response = await _send(
      'GET',
      '/permissions',
      token: token,
      query: {
        'resource_uuid': resourceUuid,
        'resource_type': resourceType,
        'offset': offset,
        'limit': limit,
      },
    );
    final page = _entityPage(response, 'permissions', AccessGrant.fromJson);
    return (count: page.count, grants: page.rows);
  }

  Future<void> deleteAccess(
    String token, {
    required String agentUuid,
    required String resourceUuid,
  }) async {
    await _send(
      'DELETE',
      '/permissions',
      token: token,
      query: {'agent_uuid': agentUuid, 'resource_uuid': resourceUuid},
    );
  }
}
