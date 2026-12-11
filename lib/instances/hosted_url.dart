import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'native_instance_url_stub.dart'
    if (dart.library.io) 'native_instance_url.dart';

String? _nonemptyString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

Uri? _httpUrl(Object? value) {
  final url = Uri.tryParse(_nonemptyString(value) ?? '');
  if (url == null ||
      !(url.isScheme('http') || url.isScheme('https')) ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty) {
    return null;
  }
  return url;
}

class HostedInstanceConfig {
  const HostedInstanceConfig({this.instanceUrl})
    : _controlDashboard = null,
      _controlOrigins = const {},
      _developmentBrowserOrigin = null;

  const HostedInstanceConfig._(
    this.instanceUrl,
    this._controlDashboard,
    this._controlOrigins, [
    this._developmentBrowserOrigin,
  ]);

  factory HostedInstanceConfig.fromJson(
    Map<String, Object?> json, {
    String? fallbackInstanceUrl,
  }) {
    final dashboard = _httpUrl(json['testDashboardControlsUrl']);
    final aliases = json['testDashboardControlsOrigins'];
    return HostedInstanceConfig._(
      _nonemptyString(json['instanceUrl']) ?? fallbackInstanceUrl,
      dashboard == null || dashboard.hasQuery || dashboard.hasFragment
          ? null
          : dashboard,
      {
        if (dashboard != null) dashboard.origin,
        if (aliases is List)
          for (final alias in aliases)
            if (_httpUrl(alias) case final url?)
              if ((url.path.isEmpty || url.path == '/') &&
                  !url.hasQuery &&
                  !url.hasFragment)
                url.origin,
      },
    );
  }

  final String? instanceUrl;
  final Uri? _controlDashboard;
  final Set<String> _controlOrigins;
  final String? _developmentBrowserOrigin;

  bool allowsTestDashboardControls({
    required Uri browserUrl,
    required String? instanceUrl,
    required String dashboardUuid,
  }) {
    if (_controlDashboard?.path != '/dashboards/$dashboardUuid') return false;
    final browser = _httpUrl(browserUrl.toString());
    final instance = _httpUrl(instanceUrl);
    return browser != null &&
        (_controlOrigins.contains(browser.origin) ||
            browser.origin == _developmentBrowserOrigin) &&
        _controlOrigins.contains(instance?.origin);
  }
}

/// The deployment or local setup can suggest an initial instance.
Future<HostedInstanceConfig> readHostedInstanceConfig({
  http.Client? client,
}) async {
  const defined = String.fromEnvironment('INSTANCE_URL');
  final local = _nonemptyString(defined);
  if (!kIsWeb) {
    return HostedInstanceConfig(
      instanceUrl: _nonemptyString(readNativeInstanceUrl() ?? local),
    );
  }

  final httpClient = client ?? http.Client();
  try {
    return await readWebHostedInstanceConfig(
      httpClient,
      Uri.base,
      developmentInstanceUrl: kDebugMode ? local : null,
    );
  } finally {
    if (client == null) httpClient.close();
  }
}

Future<HostedInstanceConfig> readWebHostedInstanceConfig(
  http.Client client,
  Uri browserUrl, {
  String? developmentInstanceUrl,
}) async {
  final page = await _readWebConfig(client, browserUrl);
  final config = HostedInstanceConfig.fromJson(
    page,
    fallbackInstanceUrl: developmentInstanceUrl,
  );
  final instance = _httpUrl(developmentInstanceUrl);
  final localBrowser = _httpUrl(browserUrl.toString());
  if (config._controlDashboard != null ||
      localBrowser == null ||
      !const {'localhost', '127.0.0.1', '::1'}.contains(localBrowser.host) ||
      instance == null ||
      localBrowser.origin == instance.origin) {
    return config;
  }

  final remote = HostedInstanceConfig.fromJson(
    await _readWebConfig(client, instance),
  );
  return HostedInstanceConfig._(
    config.instanceUrl,
    remote._controlDashboard,
    remote._controlOrigins,
    localBrowser.origin,
  );
}

Future<Map<String, Object?>> _readWebConfig(http.Client client, Uri url) async {
  try {
    final response = await client
        .get(url.resolve('/instance-config.json'))
        .timeout(const Duration(seconds: 3));
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      if (json is Map<String, Object?>) return json;
    }
  } catch (_) {
    // Static hosts may serve the app shell when the configuration is absent.
  }
  return const {};
}
