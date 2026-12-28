part of '../app_model.dart';

mixin _MemberSession on _SessionState {
  final UserQuery userQuery = UserQuery();
  ({int count, List<DirectoryUser> users})? directory;
  var directoryOffset = 0;
  var directoryLimit = 16;

  void setUserSearch(String text) {
    if (userQuery.text == text) return;
    userQuery.text = text;
    notifyListeners();
  }

  bool toggleUserRole(String role) =>
      _notifyIfChanged(userQuery.toggleRole(role));

  bool toggleUserStatus(String status) =>
      _notifyIfChanged(userQuery.toggleStatus(status));

  bool setUserOrder(String value) =>
      _notifyIfChanged(userQuery.setOrder(value));

  Future<bool> loadDirectory({required int offset, required int limit}) async {
    final current = _signedTarget();
    final ticket = ++_directoryTicket;
    final page = await listUsers(
      offset: offset,
      limit: limit,
      search: userQuery.text,
      roles: [
        for (final role in userRoles)
          if (userQuery.roles.contains(role)) role,
      ],
      statuses: [
        for (final status in userStatuses)
          if (userQuery.statuses.contains(status)) status,
      ],
      order: userQuery.order,
    );
    if (ticket != _directoryTicket) return false;
    directory = page;
    directoryOffset = offset;
    directoryLimit = limit;
    notifyListeners();
    unawaited(_loadMemberIcons(ticket, current.url, page.users));
    return true;
  }

  Future<({int count, List<DirectoryUser> users})> listUsers({
    required int offset,
    required int limit,
    required String search,
    List<String> roles = userRoles,
    List<String> statuses = userStatuses,
    String order = 'desc',
  }) {
    final token = _token;
    if (roles.isEmpty || statuses.isEmpty) {
      return Future.value((count: 0, users: const <DirectoryUser>[]));
    }
    return _api.directoryUsers(
      token: token,
      offset: offset,
      limit: cappedLimit(limit),
      search: search,
      roles: roles,
      statuses: statuses,
      order: order,
    );
  }

  Future<DirectoryUser> readMember(String uuid) async {
    final user = await _api.readDirectoryUser(_token, uuid);
    unawaited(ensureIcon(user.iconUuid));
    return user;
  }

  Future<DirectoryUser> grantMember(String uuid) =>
      _changeMember((api, token) => api.grantAdmin(token, uuid), owner: true);

  Future<DirectoryUser> revokeMember(String uuid) =>
      _changeMember((api, token) => api.revokeAdmin(token, uuid), owner: true);

  Future<DirectoryUser> blockMember(String uuid) =>
      _changeMember((api, token) => api.blockUser(token, uuid));

  Future<DirectoryUser> unblockMember(String uuid) =>
      _changeMember((api, token) => api.unblockUser(token, uuid));

  Future<DirectoryUser> _changeMember(
    Future<DirectoryUser> Function(PepeunitApi client, String token) change, {
    bool owner = false,
  }) async {
    final current = owner ? _ownerTarget() : _staffTarget();
    final user = await change(_clientFor(current.url), current.token!);
    try {
      if (directory != null) {
        await loadDirectory(offset: directoryOffset, limit: directoryLimit);
      }
    } catch (_) {}
    unawaited(ensureIcon(user.iconUuid));
    return user;
  }
}
