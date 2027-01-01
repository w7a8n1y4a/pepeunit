import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../alerts/notice.dart';
import '../billing/account.dart';
import '../billing/amounts.dart';
import '../billing/calculator.dart';
import '../billing/calibration.dart';
import '../billing/transactions.dart';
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

part 'accounts_api.dart';
part 'billing_api.dart';
part 'dashboards_api.dart';
part 'federation_api.dart';
part 'icons_api.dart';
part 'instance_api.dart';
part 'legacy_access_api.dart';
part 'notifications_api.dart';
part 'peers_api.dart';
part 'repositories_api.dart';
part 'unit_io_api.dart';
part 'units_api.dart';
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

  bool get _unknownRoute =>
      (status == 404 || status == 405) && backendErrorCode(body) == null;

  bool get missingUser => backendErrorCode(body) == _userNotFound;
  bool get registrationClosed => backendErrorCode(body) == 933113;

  /// `HTTP <status> <body>`, which `describeFailure` turns into a message by
  /// the backend code in the body. A local failure is its own text.
  @override
  String toString() {
    if (status == 0) return body;
    return body.isEmpty ? 'HTTP $status' : 'HTTP $status $body';
  }
}

const _defaultTimeout = Duration(seconds: 20);

class PepeunitApi extends _ApiTransport
    with
        _InstanceApi,
        _PeersApi,
        _AccountsApi,
        _BillingApi,
        _NotificationsApi,
        _RepositoriesApi,
        _UnitsApi,
        _UnitIoApi,
        _LegacyAccessApi,
        _DashboardsApi,
        _IconsApi {
  PepeunitApi(super.origin, {super.client});
}

abstract class _ApiTransport {
  _ApiTransport(String origin, {http.Client? client})
    : origin = origin.replaceAll(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String origin;
  final http.Client _client;

  /// Releases the HTTP client this api owns. A client shared with the model
  /// is closed by the model instead.
  void close() => _client.close();

  Uri _uri(String path, [Map<String, Object?>? query]) {
    final base = Uri.parse('$origin$apiV1Path$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(
      queryParameters: {
        for (final entry in query.entries)
          if (entry.value case final value?)
            entry.key: value is Iterable<String> ? value : value.toString(),
      },
    );
  }

  Map<String, String> _jsonHeaders(String? token) {
    return {
      'content-type': 'application/json',
      if (token != null && token.isNotEmpty) 'x-auth-token': token,
    };
  }

  /// A query may contain lists for repeated keys. Only anonymous GETs omit JSON headers.
  Future<http.Response> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? query,
    Object? body,
    Duration? timeout,
    Future<void>? abortTrigger,
    String? accept,
    bool bytes = false,
  }) async {
    final uri = _uri(path, query);
    final request = abortTrigger == null
        ? http.Request(method, uri)
        : http.AbortableRequest(method, uri, abortTrigger: abortTrigger);
    if (method != 'GET' || token != null) {
      request.headers.addAll(_jsonHeaders(token));
    }
    if (accept != null) request.headers['accept'] = accept;
    if (body is Uint8List) {
      request.headers['content-type'] = 'text/plain; charset=utf-8';
      request.bodyBytes = body;
    } else if (body != null) {
      request.body = _encodeBody(body);
    }
    // Redirect clients can forward custom headers and request bodies.
    request.followRedirects =
        !request.headers.containsKey('x-auth-token') && body == null;
    final response = await _request(request)
        .timeout(timeout ?? _defaultTimeout);
    _ensureOk(response, bytes: bytes);
    return response;
  }

  Future<http.Response> _request(http.BaseRequest request) =>
      _client.send(request).then(http.Response.fromStream);

  Future<Map<String, Object?>> _getObject(String? token, String path) async =>
      _object(await _send('GET', path, token: token));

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

  ({int count, List<T> rows}) _entityPage<T>(
    http.Response response,
    String key,
    T Function(Map<String, Object?>) read,
  ) => _page(
    response,
    key,
    (row) => (row['uuid'] as String?)?.isNotEmpty == true ? read(row) : null,
  );

  Future<http.Response> _file(
    String? token,
    String path,
    Uint8List bytes,
    String filename, {
    Map<String, Object?>? query,
    String field = 'data',
    Map<String, String> fields = const {},
    Duration timeout = const Duration(seconds: 60),
    String method = 'POST',
  }) async {
    final request = http.MultipartRequest(method, _uri(path, query))
      ..followRedirects = false;
    if (token != null && token.isNotEmpty) {
      request.headers['x-auth-token'] = token;
    }
    request.fields.addAll(fields);
    request.files.add(
      http.MultipartFile.fromBytes(field, bytes, filename: filename),
    );
    final response = await _request(request).timeout(timeout);
    _ensureOk(response);
    return response;
  }

  void _ensureOk(http.Response response, {bool bytes = false}) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        response.body,
        retryAfterSeconds: int.tryParse(response.headers['retry-after'] ?? ''),
      );
    }
    if (bytes) return;
    // Inspect the prefix only. Decoding the full body here would decode every JSON response twice.
    final data = response.bodyBytes;
    var start =
        data.length >= 3 &&
            data[0] == 0xef &&
            data[1] == 0xbb &&
            data[2] == 0xbf
        ? 3
        : 0;
    while (start < data.length && data[start] <= 0x20) {
      start++;
    }
    if (start < data.length && data[start] == 0x3c) {
      throw ApiException.local(
        'Адрес не похож на сервер Pepeunit: вместо данных пришла '
            'веб-страница. Проверьте адрес инстанса и настройки прокси.',
        'The address does not look like a Pepeunit server: a web page came '
            'instead of data. Check the instance address and the proxy '
            'settings.',
      );
    }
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
