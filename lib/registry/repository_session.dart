part of '../app_model.dart';

mixin _RepositorySession on _SessionState {
  final RepoQuery repoQuery = RepoQuery();
  ({int count, List<RegistryRepo> repos})? registry;

  void setRepoSearch(String text) {
    if (repoQuery.text == text) return;
    repoQuery.text = text;
    notifyListeners();
  }

  bool toggleRepoKind(String kind) =>
      _notifyIfChanged(repoQuery.toggleKind(kind));

  bool setRepoOrder(String value) =>
      _notifyIfChanged(repoQuery.setOrder(value));

  void setRepoManifest(bool? value) {
    repoQuery.hasManifest = value;
    notifyListeners();
  }

  Future<bool> loadRegistry({required int offset, required int limit}) async {
    final current = _signedTarget();
    final ticket = ++_registryTicket;
    final page = repoQuery.kinds.isEmpty
        ? (count: 0, repos: const <RegistryRepo>[])
        : await listRepos(
            offset: offset,
            limit: limit,
            search: repoQuery.text,
            order: repoQuery.order,
            public: repoQuery.publicOnly,
            hasManifest: repoQuery.hasManifest,
          );
    if (ticket != _registryTicket) return false;
    registry = page;
    notifyListeners();
    unawaited(_loadRepoIcons(ticket, current.url, page.repos));
    return true;
  }

  Future<({int count, List<RegistryRepo> repos})> listRepos({
    required int offset,
    required int limit,
    required String search,
    String order = 'asc',
    bool? public,
    bool? hasManifest,
  }) => _api.repos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
    order: order,
    public: public,
    hasManifest: hasManifest,
  );

  Future<int> profileRepositoryCount() async {
    final current = _signedTarget();
    final creator = current.userUuid;
    if (creator == null || creator.isEmpty) throw StateError('user');
    final page = await _api.repos(
      token: current.token!,
      creatorUuid: creator,
      offset: 0,
      limit: 0,
      order: 'asc',
      search: '',
    );
    return page.count;
  }

  Future<RegistryRepo> readRepo(String uuid) async {
    final repo = await _api.readRepo(_token, uuid);
    _replaceListedRepo(repo);
    unawaited(ensureIcon(repo.iconUuid));
    return repo;
  }

  Future<RegistryRepo> createRepo({
    required String url,
    required String platform,
    required bool public,
    String? username,
    String? pat,
  }) async {
    final repo = await _api.createRepo(
      _token,
      url: url,
      platform: platform,
      public: public,
      username: username,
      pat: pat,
    );
    unawaited(ensureIcon(repo.iconUuid));
    return repo;
  }

  Future<void> deleteRepo(String uuid) async {
    await _api.deleteRepo(_token, uuid);
    final page = registry;
    if (page == null) return;
    registry = (
      count: page.count > 0 ? page.count - 1 : 0,
      repos: [
        for (final item in page.repos)
          if (item.uuid != uuid) item,
      ],
    );
    notifyListeners();
  }

  void _replaceListedRepo(RegistryRepo repo) {
    final page = registry;
    if (page == null) return;
    if (!page.repos.any((item) => item.uuid == repo.uuid)) return;
    registry = (
      count: page.count,
      repos: [
        for (final item in page.repos)
          if (item.uuid == repo.uuid) repo else item,
      ],
    );
    notifyListeners();
  }

  Future<void> blockUnitCreation(String uuid, bool blocked) =>
      _staffApi.blockUnitCreation(_token, uuid, blocked);

  Future<void> updateLocalRepo(String uuid) async =>
      _api.updateLocalRepository(_token, uuid);

  Future<RepoCredentials?> readRepoCredentials(String uuid) async =>
      _api.repoCredentials(_token, uuid);

  Future<void> saveRepoCredentials(
    String uuid,
    String username,
    String pat,
  ) async => _api.setRepoCredentials(_token, uuid, username, pat);

  Future<({int count, List<RepoTag> tags})> repositoryTags(
    String uuid, {
    String? branch,
    bool releasesOnly = false,
    String search = '',
    int offset = 0,
    int limit = 100,
  }) => _api.repositoryTags(
    _token,
    uuid,
    branch: branch,
    releasesOnly: releasesOnly,
    search: search,
    offset: offset,
    limit: limit,
  );

  Future<List<String>> firmwareAssets(
    String uuid, {
    required String branch,
    String? tagUuid,
  }) => _api.firmwareAssets(_token, uuid, branch: branch, tagUuid: tagUuid);

  /// Admin and Owner. Schedules an update of every repository.
  Future<void> updateAllRepos() async => _staffApi.updateAllRepos(_token);
}
