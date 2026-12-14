import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/instances/hosted_url.dart';

const _browserOrigin = 'http://localhost:43125';
final _browserUrl = Uri.parse('$_browserOrigin/dashboards/example');
const _pageInstance = 'https://page.example/api/v1/instance';
const _developmentInstance = 'https://dev.example/api/v1/instance';

void main() {
  test(
    'the browser page config takes precedence over the debug default',
    () async {
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add(request.url.toString());
        return _configResponse({'instanceUrl': ' $_pageInstance '});
      });
      addTearDown(client.close);

      final config = await readWebHostedInstanceConfig(
        client,
        _browserUrl,
        developmentInstanceUrl: _developmentInstance,
      );

      expect(config.instanceUrl, _pageInstance);
      expect(requests, ['$_browserOrigin/instance-config.json']);
    },
  );

  test('an unavailable page config uses the debug default', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      return http.Response('<!doctype html>', 200);
    });
    addTearDown(client.close);

    final config = await readWebHostedInstanceConfig(
      client,
      _browserUrl,
      developmentInstanceUrl: _developmentInstance,
    );

    expect(config.instanceUrl, _developmentInstance);
    expect(requests, ['$_browserOrigin/instance-config.json']);
  });

  test('an empty page config leaves the instance URL unset', () async {
    final client = MockClient((request) async => _configResponse({}));
    addTearDown(client.close);

    final config = await readWebHostedInstanceConfig(client, _browserUrl);

    expect(config.instanceUrl, isNull);
  });
}

http.Response _configResponse(Map<String, Object?> config) => http.Response(
  jsonEncode(config),
  200,
  headers: {'content-type': 'application/json'},
);
