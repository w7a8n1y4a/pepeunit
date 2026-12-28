import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../alerts/notice.dart';
import '../dashboards/dashboard.dart';
import '../federation/contract.dart';
import '../federation/directory.dart';
import '../instances/dashboard.dart';
import '../instances/directory_user.dart';
import '../instances/instance.dart';
import '../instances/overview_resources.dart';
import '../instances/portrait.dart';
import '../instances/resources.dart';
import '../locale/failure.dart';
import '../registry/repo.dart';
import '../units/environment.dart';
import '../units/manifest.dart';
import '../units/unit.dart';
import '../units/unit_overview.dart';

part 'federation_api.dart';
part 'migration_api.dart';

class ApiException implements Exception {
  ApiException(this.status, this.body, {this.retryAfterSeconds});

  /// A failure the client found itself. The lines are already sentences for
  /// the user in each language, so it carries no status.
  ApiException.local(String ru, String en)
    : status = 0,
      retryAfterSeconds = null,
      body = LocalFailure(ru, en).toString();

  final int status;
  final String body;
  final int? retryAfterSeconds;

  static const _userNotFound = 933100;

  bool get missingUser => backendErrorCode(body) == _userNotFound;

  /// `HTTP <status> <body>`, which `describeFailure` turns into a message by
  /// the backend code in the body. A local failure is its own text.
  @override
  String toString() {
    if (status == 0) return body;
    return body.isEmpty ? 'HTTP $status' : 'HTTP $status $body';
  }
}

class PepeunitApi {
  PepeunitApi(String origin, {http.Client? client})
    : origin = origin.replaceAll(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String origin;
  final http.Client _client;

  /// Releases the HTTP client this api owns. A client shared with the model
  /// is closed by the model instead.
  void close() => _client.close();

  static const _timeout = Duration(seconds: 20);

  Uri _uri(String path, [Map<String, Object?>? query]) {
    final base = Uri.parse('$origin$apiV1Path$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(
      queryParameters: {
        for (final entry in query.entries)
          if (entry.value != null) entry.key: '${entry.value}',
      },
    );
  }

  Map<String, String> _jsonHeaders(String? token) {
    return {
      'content-type': 'application/json',
      if (token != null && token.isNotEmpty) 'x-auth-token': token,
    };
  }

  /// One timeout, one status check, and one JSON header set for every call.
  ///
  /// [json] stays off for the public reads, which send no headers. A null
  /// [token] still sends `content-type` when [json] is on, matching register
  /// and the challenge. [pairs] keeps repeated query keys a map cannot.
  Future<http.Response> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? query,
    Object? body,
    List<String>? pairs,
    Duration? timeout,
    Future<void>? abortTrigger,
    bool bytes = false,
    bool json = true,
  }) async {
    final uri = pairs == null ? _uri(path, query) : _pairs(path, pairs);
    final request = abortTrigger == null
        ? http.Request(method, uri)
        : http.AbortableRequest(method, uri, abortTrigger: abortTrigger);
    if (json) request.headers.addAll(_jsonHeaders(token));
    if (body != null) request.body = _encodeBody(body);
    // Redirect clients can forward custom headers and request bodies.
    request.followRedirects =
        !request.headers.containsKey('x-auth-token') && body == null;
    final response = await _request(request).timeout(timeout ?? _timeout);
    if (bytes) {
      _ensureBytes(response);
    } else {
      _ensureOk(response);
    }
    return response;
  }

  Future<http.Response> _request(http.BaseRequest request) =>
      _client.send(request).then(http.Response.fromStream);

  Map<String, Object?> _object(http.Response response) =>
      (jsonDecode(response.body) as Map).cast<String, Object?>();

  /// Keep the 64-bit limits as JSON integers on web as well as native.
  String _encodeBody(Object body) {
    if (body is! Map<String, Object?> || !body.values.any((v) => v is BigInt)) {
      return jsonEncode(body);
    }
    final fields = [
      for (final entry in body.entries)
        '${jsonEncode(entry.key)}:${entry.value is BigInt ? entry.value : jsonEncode(entry.value)}',
    ];
    return '{${fields.join(',')}}';
  }

  static final _resourceLimitNumber = RegExp(
    '"(${instanceResourceLimitKeys.join('|')})"'
    r'\s*:\s*(\d+)(?=\s*[,}])',
  );

  Map<String, Object?> _settingsObject(http.Response response) {
    final settings = _object(response);
    // JSON decoding uses double precision for numbers on JavaScript.
    for (final limit in _resourceLimitNumber.allMatches(response.body)) {
      settings[limit[1]!] = BigInt.parse(limit[2]!);
    }
    return settings;
  }

  List<T> _list<T>(
    http.Response response,
    T Function(Map<String, Object?> row) read,
  ) {
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return <T>[];
    return [
      for (final item in decoded)
        if (item is Map) read(item.cast<String, Object?>()),
    ];
  }

  /// A counted page. [read] returns null to drop a row, such as an empty uuid.
  ({int count, List<T> rows}) _page<T>(
    http.Response response,
    String key,
    T? Function(Map<String, Object?> row) read,
  ) {
    final json = _object(response);
    final rows = <T>[];
    for (final item in json[key] as List<Object?>? ?? const []) {
      if (item is! Map) continue;
      final row = read(item.cast<String, Object?>());
      if (row == null) continue;
      rows.add(row);
    }
    final raw = json['count'];
    return (count: raw is num ? raw.round() : rows.length, rows: rows);
  }

  Future<InstancePortrait> portrait() async {
    final profileUrl = '$origin$instancePath';
    final response = await _client.get(Uri.parse(profileUrl)).timeout(_timeout);
    _ensureOk(response);
    return portraitFromJson(_object(response), url: profileUrl);
  }

  /// Error code names with their numbers. Public, like the portrait.
  Future<Map<String, Object?>> errorCodes() async {
    final response = await _send('GET', '/error-codes', json: false);
    return _object(response);
  }

  Future<({int total, List<String> items})> peerUrls({
    required int offset,
    required int limit,
  }) async {
    final response = await _send(
      'GET',
      '/peers/addresses',
      query: {'offset': offset, 'limit': limit},
      json: false,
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
      json: token != null,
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
          image: federationImage(
            stateRaw is Map ? stateRaw['image_bin'] : null,
          ),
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

  Future<({String role, String uuid})> user(String token, String uuid) async {
    final response = await _send('GET', '/users/$uuid', token: token);
    final json = _object(response);
    return (
      role: json['role'] as String? ?? 'User',
      uuid: json['uuid']! as String,
    );
  }

  Future<String> verificationLink(String token) async {
    final response = await _send('POST', '/auth/telegram-link', token: token);
    final decoded = jsonDecode(response.body);
    if (decoded is String && decoded.isNotEmpty) return decoded;
    throw ApiException(response.statusCode, response.body);
  }

  Future<Map<String, Object?>> settings(String token) async {
    final response = await _send('GET', '/instance/settings', token: token);
    return _settingsObject(response);
  }

  Future<Map<String, Object?>> patchSettings(
    String token,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'PATCH',
      '/instance/settings',
      token: token,
      body: patch,
    );
    return _settingsObject(response);
  }

  Future<List<InstanceResourceSample>> instanceResources(
    String token, {
    required DateTime start,
    required DateTime end,
  }) async {
    final response = await _send(
      'GET',
      '/instance/resources',
      token: token,
      query: {
        'start_datetime': start.toUtc().toIso8601String(),
        'end_datetime': end.toUtc().toIso8601String(),
      },
    );
    return _list(response, InstanceResourceSample.fromJson);
  }

  Future<PublicInstanceDashboard> publicInstanceDashboard({
    String? token,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard/public',
      token: token,
      json: token != null,
    );
    return PublicInstanceDashboard.fromJson(_object(response));
  }

  Future<InstanceOverviewResources> publicInstanceResources({
    String? token,
  }) async {
    final response = await _send(
      'GET',
      '/instance/resources/public',
      token: token,
      json: token != null,
    );
    return InstanceOverviewResources.fromJson(_object(response));
  }

  Future<List<NetworkVersionDay>?> publicInstanceVersions({
    String? token,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard/public/versions',
      token: token,
      json: token != null,
    );
    return NetworkVersionDay.historyFromJson(_object(response));
  }

  Future<List<NetworkDeviceHour>?> publicInstanceDevices({
    String? token,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard/public/devices',
      token: token,
      json: token != null,
    );
    return NetworkDeviceHour.historyFromJson(_object(response));
  }

  Future<InstanceDashboard> instanceDashboard(
    String token,
    String window, {
    String? group,
    Future<void>? abortTrigger,
    InstanceDashboardResponseCache? responseCache,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard',
      token: token,
      query: {'window': window, 'group': ?group},
      abortTrigger: abortTrigger,
      bytes: responseCache != null,
    );
    InstanceDashboard decode() {
      if (responseCache != null) _ensureOk(response);
      return InstanceDashboard.fromJson(_object(response));
    }

    return responseCache?.parse(response.bodyBytes, decode) ?? decode();
  }

  Future<InstanceDashboardLogs> instanceDashboardLogs(
    String token, {
    required String window,
    required String source,
    required String search,
    String? level,
    String? container,
    List<String> levels = const [],
    String? view,
    Future<void>? abortTrigger,
  }) async {
    final response = await _send(
      'GET',
      '/instance/dashboard/logs',
      token: token,
      query: {
        'window': window,
        'source': source,
        'search': search.isEmpty ? null : search,
        'level': level,
        'container': container,
        'levels': levels.isEmpty ? null : levels.join(','),
        'view': view,
      },
      abortTrigger: abortTrigger,
    );
    return InstanceDashboardLogs.fromJson(_object(response));
  }

  Future<InstanceNetworkTraffic> instanceNetworkTraffic(String token) async {
    final response = await _send('GET', '/instance/traffic', token: token);
    return InstanceNetworkTraffic.fromJson(_object(response));
  }

  Future<InstanceStorageUsage> instanceStorageUsage(String token) async {
    final response = await _send('GET', '/instance/storage', token: token);
    return InstanceStorageUsage.fromJson(_object(response));
  }

  Future<void> reboot(String token) async {
    await _send('POST', '/instance/restart', token: token);
  }

  Future<void> integrationTests(String token) async {
    await _send('POST', '/maintenance/test-runs', token: token);
  }

  Future<void> updateLogin(
    String token,
    String userUuid,
    String login, {
    String? language,
    int? timeZone,
  }) async {
    await _send(
      'PATCH',
      '/users/$userUuid',
      token: token,
      body: {'login': login, 'language': ?language, 'time_zone': ?timeZone},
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
      pairs: [
        'offset=$offset',
        'limit=$limit',
        if (isRead != null) 'is_read=$isRead',
        for (final type in types ?? const <String>[])
          'type=${Uri.encodeQueryComponent(type)}',
      ],
    );
    final page = _page(response, 'notifications', (row) {
      final notice = Notice.fromJson(row);
      return notice.uuid.isEmpty ? null : notice;
    });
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

  Future<String?> uploadIcon(String token, String userUuid, Uint8List png) {
    return _uploadIcon(token, userUuid, 'User', png);
  }

  Future<String?> uploadInstanceIcon(String token, Uint8List png) {
    return _uploadIcon(token, instanceSettingsUuid, 'Instance', png);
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
    final pairs = <String>[
      'offset=$offset',
      'limit=$limit',
      'order_by_create_date=${Uri.encodeQueryComponent(order)}',
      if (search.trim().isNotEmpty)
        'search_string=${Uri.encodeQueryComponent(search.trim())}',
      for (final role in roles) 'role=${Uri.encodeQueryComponent(role)}',
      for (final status in statuses)
        'status=${Uri.encodeQueryComponent(status)}',
    ];
    final response = await _send('GET', '/users', token: token, pairs: pairs);
    final page = _page(response, 'users', (row) {
      final user = DirectoryUser.fromJson(row);
      return user.uuid.isEmpty ? null : user;
    });
    return (count: page.count, users: page.rows);
  }

  Future<DirectoryUser> readDirectoryUser(String token, String uuid) async {
    final response = await _send('GET', '/users/$uuid', token: token);
    return DirectoryUser.fromJson(_object(response));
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
    final page = _page(response, 'repos', (row) {
      final repo = RegistryRepo.fromJson(row);
      return repo.uuid.isEmpty ? null : repo;
    });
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
    final response = await _send('GET', '/repos/$uuid', token: token);
    return RegistryRepo.fromJson(_object(response));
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

  Future<Unit> createUnit(String token, Map<String, Object?> body) async {
    final response = await _send('POST', '/units', token: token, body: body);
    return Unit.fromJson(_object(response));
  }

  Future<({int count, List<Unit> units})> units({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'asc',
    String? creatorUuid,
    List<String>? visibility,
    bool? auto,
    String? status,
    String? repoUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async {
    final pairs = <String>[
      'offset=$offset',
      'limit=$limit',
      'order_by_unit_name=${Uri.encodeQueryComponent(order)}',
      if (search.trim().isNotEmpty)
        'search_string=${Uri.encodeQueryComponent(search.trim())}',
      if (creatorUuid != null && creatorUuid.isNotEmpty)
        'creator_uuid=${Uri.encodeQueryComponent(creatorUuid)}',
      for (final level in visibility ?? const <String>[])
        'visibility_level=${Uri.encodeQueryComponent(level)}',
      if (auto != null) 'is_auto_update_unit=$auto',
      if (status != null) 'status=${Uri.encodeQueryComponent(status)}',
      if (repoUuid != null && repoUuid.isNotEmpty)
        'repo_uuid=${Uri.encodeQueryComponent(repoUuid)}',
      if (inputUuid != null && inputUuid.isNotEmpty)
        'unit_io_input_uuid=${Uri.encodeQueryComponent(inputUuid)}',
      // Only units that have a node of these types are listed, and each
      // carries those nodes.
      for (final type in ioTypes ?? const <String>[])
        'unit_io_type=${Uri.encodeQueryComponent(type)}',
      if (includeIos || ioTypes != null) 'is_include_output_unit_ios=true',
    ];
    final response = await _send('GET', '/units', token: token, pairs: pairs);
    return _units(response);
  }

  Future<Unit> readUnit(String token, String uuid) async {
    final response = await _send('GET', '/units/$uuid', token: token);
    return Unit.fromJson(_object(response));
  }

  Future<Map<String, String>> unitNames(String token, Set<String> uuids) async {
    if (uuids.isEmpty) return const {};
    final page = _units(
      await _send(
        'GET',
        '/units',
        token: token,
        pairs: [
          'limit=${uuids.length}',
          for (final uuid in uuids) 'uuids=${Uri.encodeQueryComponent(uuid)}',
        ],
      ),
    );
    return {for (final unit in page.units) unit.uuid: unit.name};
  }

  Future<UnitOverview> unitOverview(String token) async {
    final response = await _send('GET', '/units/overview', token: token);
    return UnitOverview.fromJson(_object(response));
  }

  Future<UnitDocumentation> unitDocumentation(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/firmware/documentation',
      token: token,
    );
    return UnitDocumentation.fromJson(_object(response));
  }

  Future<({int count, List<Unit> units})> dashboardSharedUnits({
    required String token,
    required int offset,
    required int limit,
    required String search,
  }) async => _units(
    await _send(
      'GET',
      '/units',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'search_string': search,
        'order_by_unit_name': 'asc',
        'dashboard_shared': 'true',
      },
    ),
  );

  Future<UnitUpdatePreview> checkManualUpdate(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'POST',
      '/units/$uuid/firmware/preview',
      token: token,
      body: patch,
    );
    return UnitUpdatePreview.fromJson(_object(response));
  }

  Future<Unit> updateUnit(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    final response = await _send(
      'PATCH',
      '/units/$uuid',
      token: token,
      body: patch,
    );
    return Unit.fromJson(_object(response));
  }

  Future<void> deleteUnit(String token, String uuid) async {
    await _send('DELETE', '/units/$uuid', token: token);
  }

  Future<UnitEnvironment> unitEnv(String token, String uuid) async {
    final request = http.Request('GET', _uri('/units/$uuid/env'))
      ..followRedirects = false
      ..headers.addAll({'x-auth-token': token, 'accept': 'text/x-dotenv'});
    final response = await _request(request).timeout(_timeout);
    _ensureOk(response);
    return UnitEnvironment.read(utf8.decode(response.bodyBytes));
  }

  Future<num> unitEnvMaxChars(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/units/$uuid/env/max-size',
      token: token,
    );
    return _object(response)['max_chars'] as num;
  }

  Future<void> setUnitEnv(
    String token,
    String uuid,
    UnitEnvironment env,
  ) async {
    final path = '/units/$uuid/env';
    if (env.legacy) {
      await _send(
        'PATCH',
        path,
        token: token,
        body: {'env_json_string': jsonEncode(env.values)},
      );
      return;
    }
    final request = http.Request('PATCH', _uri(path))
      ..followRedirects = false
      ..headers['x-auth-token'] = token
      ..headers['content-type'] = 'text/plain; charset=utf-8'
      ..bodyBytes = utf8.encode(env.text);
    _ensureOk(await _request(request).timeout(_timeout));
  }

  Future<void> resetUnitEnv(String token, String uuid) async {
    await _send('DELETE', '/units/$uuid/env', token: token);
  }

  Future<Uint8List> unitIoTopics(String token, String uuid) async {
    final response = await _send('GET', '/units/$uuid/topics', token: token);
    return response.bodyBytes;
  }

  Future<Uint8List> unitEnvFile(String token, String uuid) async {
    final request = http.Request('GET', _uri('/units/$uuid/env'))
      ..followRedirects = false
      ..headers.addAll({'x-auth-token': token, 'accept': 'text/plain'});
    final response = await _request(request).timeout(_timeout);
    _ensureBytes(response);
    return response.bodyBytes;
  }

  Future<Uint8List> unitFirmware(
    String token,
    String uuid,
    String tagUuid,
    String asset,
  ) async {
    final uri = _uri('/units/$uuid/firmware/asset', {
      'repository_tag_uuid': tagUuid,
      'asset_name': asset,
    });
    final response = await _downloadFirmware(
      uri,
      token,
    ).timeout(const Duration(seconds: 60));
    _ensureBytes(response);
    return response.bodyBytes;
  }

  Future<http.Response> _downloadFirmware(Uri uri, String token) async {
    const headers = {'accept': 'application/octet-stream'};
    final request = http.Request('GET', uri)
      // Fetch strips Authorization on cross-origin redirects. On native
      // targets follow the asset Location with a fresh, unauthenticated GET.
      ..followRedirects = kIsWeb
      ..headers.addAll({...headers, 'authorization': 'Bearer $token'});
    var response = await _request(request);
    if (kIsWeb) return response;
    var source = uri;
    for (var jump = 0; jump < request.maxRedirects; jump++) {
      final location = response.headers['location'];
      if (!response.isRedirect || location == null) return response;
      final destination = source.resolve(location);
      if ((destination.scheme != 'http' && destination.scheme != 'https') ||
          (source.scheme == 'https' && destination.scheme != 'https') ||
          destination.host.isEmpty ||
          destination.userInfo.isNotEmpty) {
        return response;
      }
      response = await _request(
        http.Request('GET', destination)
          ..followRedirects = false
          ..headers.addAll(headers),
      );
      source = destination;
    }
    return response;
  }

  Future<List<ManifestIssue>> validateManifest(
    String? token,
    Uint8List yaml,
  ) async {
    final response = await _file(
      token,
      '/manifests/validate',
      yaml,
      unitManifestFilename,
      field: 'file',
    );
    _ensureOk(response);
    return _list(response, ManifestIssue.fromJson);
  }

  Future<String> manifestReadme(String token, Uint8List yaml) async {
    final response = await _file(
      token,
      '/manifests/readme',
      yaml,
      unitManifestFilename,
      field: 'file',
    );
    _ensureOk(response);
    return utf8.decode(response.bodyBytes);
  }

  Future<String> unitStateStorage(String token, String uuid) async {
    final response = await _send('GET', '/units/$uuid/storage', token: token);
    return jsonDecode(response.body) as String;
  }

  Future<void> requestFirmwareUpdate(
    String token,
    String uuid, {
    bool latest = false,
  }) async {
    await _send(
      'POST',
      '/units/$uuid/firmware/update',
      token: token,
      query: {if (latest) 'latest': true},
    );
  }

  Future<void> bulkUpdateUnits(String token) async {
    await _send('POST', '/units/firmware/update', token: token);
  }

  Future<({int count, List<UnitLog> logs})> unitLogs({
    required String token,
    required String uuid,
    required int offset,
    required int limit,
    List<String>? levels,
    String order = 'desc',
  }) async {
    final pairs = <String>[
      'uuid=${Uri.encodeQueryComponent(uuid)}',
      'offset=$offset',
      'limit=$limit',
      'order_by_create_date=${Uri.encodeQueryComponent(order)}',
      for (final level in levels ?? const <String>[])
        'level=${Uri.encodeQueryComponent(level)}',
    ];
    final response = await _send(
      'GET',
      '/unit-logs',
      token: token,
      pairs: pairs,
    );
    final page = _page(response, 'unit_logs', (row) {
      final log = UnitLog.fromJson(row);
      return log.uuid.isEmpty ? null : log;
    });
    return (count: page.count, logs: page.rows);
  }

  Future<Uint8List> downloadUnitLogs(String token, String uuid) async {
    final response = await _send(
      'GET',
      '/unit-logs/$uuid/export',
      token: token,
      timeout: const Duration(seconds: 60),
      bytes: true,
    );
    return response.bodyBytes;
  }

  Future<({int count, List<UnitIo> ios})> unitIos({
    required String token,
    required int offset,
    required int limit,
    String? unitUuid,
    String search = '',
    List<String>? types,
    String? outputUuid,
    String order = 'asc',
  }) async {
    final pairs = <String>[
      'offset=$offset',
      'limit=$limit',
      'order_by_create_date=${Uri.encodeQueryComponent(order)}',
      if (unitUuid != null && unitUuid.isNotEmpty)
        'unit_uuid=${Uri.encodeQueryComponent(unitUuid)}',
      if (search.trim().isNotEmpty)
        'search_string=${Uri.encodeQueryComponent(search.trim())}',
      for (final type in types ?? const <String>[])
        'type=${Uri.encodeQueryComponent(type)}',
      if (outputUuid != null && outputUuid.isNotEmpty)
        'output_uuid=${Uri.encodeQueryComponent(outputUuid)}',
    ];
    return _unitIoPage(token, pairs);
  }

  Future<({int count, List<UnitIo> ios})> dashboardIos({
    required String token,
    required String unitUuid,
    required int offset,
    required int limit,
    String search = '',
  }) => _unitIoPage(token, [
    'offset=$offset',
    'limit=$limit',
    'unit_uuid=${Uri.encodeQueryComponent(unitUuid)}',
    'order_by_create_date=asc',
    'dashboard_source=true',
    if (search.trim().isNotEmpty)
      'search_string=${Uri.encodeQueryComponent(search.trim())}',
  ]);

  Future<({int count, List<UnitIo> ios})> _unitIoPage(
    String token,
    List<String> pairs,
  ) async {
    final response = await _send('GET', '/unit-io', token: token, pairs: pairs);
    final page = _page(response, 'unit_ios', (row) {
      final io = UnitIo.fromJson(row);
      return io.uuid.isEmpty ? null : io;
    });
    return (count: page.count, ios: page.rows);
  }

  Future<UnitIo> readUnitIo(String token, String uuid) async {
    final response = await _send('GET', '/unit-io/$uuid', token: token);
    return UnitIo.fromJson(_object(response));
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
    _ensureOk(response);
    return _list(response, PipeIssue.fromJson);
  }

  Future<void> setPipe(String token, String uuid, Uint8List yml) async {
    final response = await _file(
      token,
      '/data-pipes/$uuid/config',
      yml,
      'pipe.yml',
      method: 'PUT',
    );
    _ensureOk(response);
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
    final response = await _file(
      token,
      '/data-pipes/$uuid/samples/csv',
      csv,
      'pipe.csv',
    );
    _ensureOk(response);
  }

  Future<void> deletePipeData(String token, String uuid) async {
    await _send('DELETE', '/data-pipes/$uuid/samples', token: token);
  }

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
    final page = _page(response, 'permissions', (row) {
      final grant = AccessGrant.fromJson(row);
      return grant.uuid.isEmpty ? null : grant;
    });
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

  Future<String?> uploadEntityIcon(
    String token,
    String entityUuid,
    String entityType,
    Uint8List png,
  ) {
    return _uploadIcon(token, entityUuid, entityType, png);
  }

  Future<Dashboard> createDashboard(String token, String name) async {
    final response = await _send(
      'POST',
      '/dashboards',
      token: token,
      body: {'name': name},
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<Dashboard> importDashboard(String token, Dashboard board) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        'POST',
        '/dashboards/import',
        token: token,
        body: board.toJson()..remove('revision'),
      ),
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<DashboardBindingHint> dashboardBinding(
    String token,
    String uuid, {
    required bool control,
    Map<String, Object?>? command,
  }) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        command == null ? 'GET' : 'POST',
        '/dashboards/bindings/${Uri.encodeComponent(uuid)}',
        token: token,
        query: command == null && control ? {'control': true} : null,
        body: command,
      ),
    );
    return DashboardBindingHint.fromJson(_object(response));
  }

  Future<Dashboard> createUnitDashboard(String token, String uuid) async {
    final response = await _send(
      'POST',
      '/units/${Uri.encodeComponent(uuid)}/dashboard',
      token: token,
    );
    return Dashboard.fromJson(_object(response));
  }

  /// Dashboards of the signed-in user. The backend lists no one else's.
  Future<({int count, List<Dashboard> dashboards})> dashboards({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    final response = await _send(
      'GET',
      '/dashboards',
      token: token,
      query: {
        'offset': offset,
        'limit': limit,
        'order_by_create_date': order,
        if (search.trim().isNotEmpty) 'search_string': search.trim(),
      },
    );
    final page = _page(response, 'dashboards', (row) {
      final dashboard = Dashboard.fromJson(row);
      return dashboard.uuid.isEmpty ? null : dashboard;
    });
    return (count: page.count, dashboards: page.rows);
  }

  Future<Dashboard> readDashboard(String token, String uuid) async {
    final response = await _send('GET', '/dashboards/$uuid', token: token);
    return Dashboard.fromJson(_object(response));
  }

  Future<Dashboard> saveDashboard(String token, Dashboard board) async {
    final response = await _retryDashboardRateLimit(
      () => _send(
        'PUT',
        '/dashboards/${board.uuid}',
        token: token,
        body: board.toJson(),
      ),
    );
    return Dashboard.fromJson(_object(response));
  }

  Future<http.Response> _retryDashboardRateLimit(
    Future<http.Response> Function() send,
  ) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await send();
      } on ApiException catch (error) {
        final seconds = error.retryAfterSeconds ?? 1;
        if (error.status != 429 || attempt >= 2 || seconds < 0 || seconds > 5) {
          rethrow;
        }
        await Future<void>.delayed(Duration(seconds: seconds));
      }
    }
  }

  Future<void> deleteDashboard(String token, String uuid) async {
    await _send('DELETE', '/dashboards/$uuid', token: token);
  }

  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) => _dashboardData(token, uuid, from: from, to: to, previous: previous);

  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String token,
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) async {
    try {
      return await _dashboardData(
        token,
        uuid,
        from: from,
        to: to,
        previous: previous,
        draft: {
          'time_range_seconds': timeRangeSeconds,
          'tiles': tiles.map((tile) => tile.toJson()).toList(),
        },
      );
    } on ApiException catch (error) {
      final body = error.body.trimLeft();
      if (error.status == 405 &&
          !body.startsWith('{') &&
          !body.startsWith('[')) {
        throw const LocalFailure(
          'На инстансе недоступен предпросмотр графиков (HTTP 405). '
              'Обновите серверную сборку и перезапустите инстанс.',
          'Chart previews are unavailable on this instance (HTTP 405). '
              'Update the server build and restart the instance.',
        );
      }
      rethrow;
    }
  }

  Future<Map<String, List<DashboardSeries>>> _dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    required Map<String, List<DashboardSeries>> previous,
    Map<String, Object?>? draft,
  }) async {
    final response = await _send(
      draft == null ? 'GET' : 'POST',
      '/dashboards/$uuid/data',
      token: token,
      body: draft,
      query: {
        if (from != null) 'from': from.millisecondsSinceEpoch.toString(),
        if (to != null) 'to': to.millisecondsSinceEpoch.toString(),
      },
    );
    return DashboardSeries.tiles(_object(response), previous: previous);
  }

  Future<Uint8List> icon(String uuid) async {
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
      json: false,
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
    final request = http.MultipartRequest('POST', _uri('/icons'))
      ..followRedirects = false;
    request.headers['x-auth-token'] = token;
    request.fields['entity_uuid'] = entityUuid;
    request.fields['entity_type'] = entityType;
    request.files.add(
      http.MultipartFile.fromBytes('file', png, filename: 'icon.png'),
    );
    final response = await _request(request).timeout(_timeout);
    _ensureOk(response);
    if (response.body.trim().isEmpty) return null;
    try {
      final json = jsonDecode(response.body);
      if (json is Map) return json['uuid'] as String?;
    } catch (_) {}
    return null;
  }

  Uri _pairs(String path, List<String> pairs) {
    final tail = pairs.isEmpty ? '' : '?${pairs.join('&')}';
    return Uri.parse('$origin$apiV1Path$path$tail');
  }

  ({int count, List<Unit> units}) _units(http.Response response) {
    final page = _page(response, 'units', (row) {
      final unit = Unit.fromJson(row);
      return unit.uuid.isEmpty ? null : unit;
    });
    return (count: page.count, units: page.rows);
  }

  Future<http.Response> _file(
    String? token,
    String path,
    Uint8List bytes,
    String filename, {
    Map<String, Object?>? query,
    String field = 'data',
    String method = 'POST',
  }) async {
    final request = http.MultipartRequest(method, _uri(path, query))
      ..followRedirects = false;
    if (token != null && token.isNotEmpty) {
      request.headers['x-auth-token'] = token;
    }
    request.files.add(
      http.MultipartFile.fromBytes(field, bytes, filename: filename),
    );
    return _request(request).timeout(const Duration(seconds: 60));
  }

  void _ensureBytes(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw ApiException(response.statusCode, response.body);
  }

  void _ensureOk(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.trimLeft().startsWith('<')) {
        throw ApiException.local(
          'Адрес не похож на сервер Pepeunit: вместо данных пришла '
              'веб-страница. Проверьте адрес инстанса и настройки прокси.',
          'The address does not look like a Pepeunit server: a web page came '
              'instead of data. Check the instance address and the proxy '
              'settings.',
        );
      }
      return;
    }
    throw ApiException(
      response.statusCode,
      response.body,
      retryAfterSeconds: int.tryParse(response.headers['retry-after'] ?? ''),
    );
  }
}

String jwtUuid(String token) {
  final parts = token.split('.');
  if (parts.length < 2) {
    throw const LocalFailure(
      'Токен без полезной нагрузки',
      'The token has no payload',
    );
  }
  final payload = jsonDecode(
    utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
  ) as Map<String, Object?>;
  final uuid = payload['uuid'] as String?;
  if (uuid == null || uuid.isEmpty) {
    throw const LocalFailure('В токене нет uuid', 'The token has no uuid');
  }
  return uuid;
}
