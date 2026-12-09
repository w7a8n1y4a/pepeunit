import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// The favorite instance `INSTANCE_URL` names, or null when it is not set.
///
/// The published web client reads `instance-config.json`, which the container
/// writes at startup. Native builds and local web debugging can use a Dart
/// define.
Future<String?> readHostedInstanceUrl({http.Client? client}) async {
  const defined = String.fromEnvironment('INSTANCE_URL');
  final local = defined.trim();
  if (!kIsWeb) return local.isEmpty ? null : local;
  final httpClient = client ?? http.Client();
  final close = client == null;
  try {
    final response = await httpClient
        .get(Uri.base.resolve('/instance-config.json'))
        .timeout(const Duration(seconds: 3));
    final body = response.body.trimLeft();
    if (response.statusCode == 200 &&
        body.isNotEmpty &&
        !body.startsWith('<')) {
      final json = jsonDecode(response.body);
      if (json is Map) {
        final url = json['instanceUrl'];
        if (url is String && url.trim().isNotEmpty) return url.trim();
      }
    }
  } catch (_) {
  } finally {
    if (close) httpClient.close();
  }
  return kDebugMode && local.isNotEmpty ? local : null;
}
