import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'native_instance_url_stub.dart'
    if (dart.library.io) 'native_instance_url.dart';

String? _nonemptyString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

/// The deployment or local setup can suggest an initial instance.
Future<String?> readHostedInstanceUrl({http.Client? client}) async {
  const defined = String.fromEnvironment('INSTANCE_URL');
  final local = _nonemptyString(defined);
  if (!kIsWeb) return _nonemptyString(readNativeInstanceUrl() ?? local);

  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .get(Uri.base.resolve('/instance-config.json'))
        .timeout(const Duration(seconds: 3));
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body);
      if (json is Map) {
        final url = _nonemptyString(json['instanceUrl']);
        if (url != null) return url;
      }
    }
  } catch (_) {
    // Static hosts may serve the app shell when the configuration is absent.
  } finally {
    if (client == null) httpClient.close();
  }
  return kDebugMode ? local : null;
}
