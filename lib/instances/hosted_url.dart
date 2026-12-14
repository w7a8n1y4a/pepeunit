import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'native_instance_url_stub.dart'
    if (dart.library.io) 'native_instance_url.dart';

String? _nonemptyString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

class HostedInstanceConfig {
  const HostedInstanceConfig({this.instanceUrl});

  factory HostedInstanceConfig.fromJson(
    Map<String, Object?> json, {
    String? fallbackInstanceUrl,
  }) => HostedInstanceConfig(
    instanceUrl: _nonemptyString(json['instanceUrl']) ?? fallbackInstanceUrl,
  );

  final String? instanceUrl;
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
}) async => HostedInstanceConfig.fromJson(
  await _readWebConfig(client, browserUrl),
  fallbackInstanceUrl: developmentInstanceUrl,
);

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
