part of 'pepeunit_api.dart';

mixin _RepositoriesApi on _ApiTransport {
  Future<({int count, List<RegistryRepo> repos})> repos({
    required String token,
    required int offset,
    required int limit,
    required String search,
    required String order,
    String? creatorUuid,
    bool? public,
    bool? hasManifest,
  }) async {
    final response = await _send(
      'GET',
      '/repos',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        if (order == 'units')
          'order_by_child_unit_count': 'desc'
        else
          'order_by_repository_url': order,
        if (search.trim().isNotEmpty) 'search_string': search.trim(),
        'creator_uuid': ?creatorUuid,
        'is_public_repository': ?public,
        'is_have_front_unit_yml': ?hasManifest,
      },
    );
    final page = _entityPage(response, 'repos', RegistryRepo.fromJson);
    return (count: page.count, repos: page.rows);
  }

  /// `POST /repos`. `credentials` goes only with a private repository.
  Future<RegistryRepo> createRepo(
    String token, {
    required String url,
    required String platform,
    required bool public,
    String? username,
    String? pat,
  }) async {
    final response = await _send(
      'POST',
      '/repos',
      token: token,
      body: {
        'repository_url': url,
        'platform': platform,
        'is_public_repository': public,
        if (!public) 'credentials': {'username': username, 'pat_token': pat},
      },
    );
    return RegistryRepo.fromJson(_object(response));
  }

  Future<RegistryRepo> readRepo(String token, String uuid) async {
    return RegistryRepo.fromJson(await _getObject(token, '/repos/$uuid'));
  }

  Future<void> deleteRepo(String token, String uuid) async {
    await _send('DELETE', '/repos/$uuid', token: token);
  }

  Future<void> blockUnitCreation(
    String token,
    String uuid,
    bool blocked,
  ) async {
    await _send(
      'PATCH',
      '/repos/$uuid',
      token: token,
      body: {'is_creation_blocked': blocked},
    );
  }

  Future<void> updateLocalRepository(String token, String uuid) async {
    await _send('POST', '/repos/$uuid/sync', token: token);
  }

  Future<RepoCredentials?> repoCredentials(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/repos/$uuid/credentials',
      token: token,
    );
    final decoded = jsonDecode(response.body);
    if (decoded == null) return null;
    if (decoded is! Map) {
      throw ApiException(response.statusCode, response.body);
    }
    return RepoCredentials.fromJson(decoded.cast<String, Object?>());
  }

  Future<void> setRepoCredentials(
    String token,
    String uuid,
    String username,
    String pat,
  ) async {
    await _send(
      'PUT',
      '/repos/$uuid/credentials',
      token: token,
      body: {'username': username, 'pat_token': pat},
    );
  }

  Future<void> updateAllRepos(String token) async {
    await _send('POST', '/repos/sync', token: token);
  }

  Future<({int count, List<RepoTag> tags})> repositoryTags(
    String token,
    String uuid, {
    String? branch,
    bool releasesOnly = false,
    String search = '',
    int offset = 0,
    int limit = 100,
  }) async {
    final needle = search.trim();
    final response = await _send(
      'GET',
      '/repos/$uuid/tags',
      token: token,
      query: {
        'repo_branch': ?branch,
        if (releasesOnly) 'releases_only': true,
        'offset': offset,
        'limit': limit,
        if (needle.isNotEmpty) 'search_string': needle,
      },
    );
    final page = _page(response, 'tags', RepoTag.fromJson);
    return (count: page.count, tags: page.rows);
  }

  Future<List<String>> firmwareAssets(
    String token,
    String uuid, {
    required String branch,
    String? tagUuid,
  }) async {
    final response = await _send(
      'GET',
      '/repos/$uuid/assets',
      token: token,
      query: {'repo_branch': branch, 'repository_tag_uuid': ?tagUuid},
    );
    return (jsonDecode(response.body) as List).cast<String>();
  }
}
