import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/instances/hosted_url.dart';

const _instance = 'https://test.example';
const _alias = 'http://192.0.2.5:8080';
const _dashboard = '3cc6c611-ce45-4c6e-883b-647e32f29ee2';
const _dashboardUrl = '$_instance/dashboards/$_dashboard';

bool _allows(
  HostedInstanceConfig config, {
  String browserUrl = _dashboardUrl,
  String? instanceUrl = '$_instance/api/v1/instance',
  String dashboardUuid = _dashboard,
}) => config.allowsTestDashboardControls(
  browserUrl: Uri.parse(browserUrl),
  instanceUrl: instanceUrl,
  dashboardUuid: dashboardUuid,
);

void main() {
  test('a hosted instance URL alone does not enable controls', () {
    final config = HostedInstanceConfig.fromJson({'instanceUrl': _instance});

    expect(config.instanceUrl, _instance);
    expect(_allows(config), isFalse);
  });

  test(
    'the configured dashboard allows either explicitly configured origin',
    () {
      final config = HostedInstanceConfig.fromJson({
        'instanceUrl': _instance,
        'testDashboardControlsUrl': _dashboardUrl,
        'testDashboardControlsOrigins': [_alias],
      });

      expect(_allows(config), isTrue);
      expect(
        _allows(config, browserUrl: '$_alias/dashboards/$_dashboard'),
        isTrue,
      );
      expect(_allows(config, instanceUrl: '$_alias/api/v1/instance'), isTrue);
    },
  );

  test(
    'controls stay scoped to the dashboard, browser and selected instance',
    () {
      final config = HostedInstanceConfig.fromJson({
        'testDashboardControlsUrl': _dashboardUrl,
        'testDashboardControlsOrigins': [_alias],
      });

      expect(_allows(config, dashboardUuid: 'a-different-dashboard'), isFalse);
      expect(_allows(config, instanceUrl: null), isFalse);
      expect(
        _allows(config, instanceUrl: 'https://another.example/api/v1/instance'),
        isFalse,
      );
      expect(
        _allows(config, browserUrl: 'http://localhost/dashboards/$_dashboard'),
        isFalse,
      );
      expect(
        _allows(config, browserUrl: 'http://192.0.2.5/dashboards/$_dashboard'),
        isFalse,
      );
    },
  );

  test('malformed dashboard URLs fail closed', () {
    for (final url in [
      '/dashboards/$_dashboard',
      '$_dashboardUrl?scope=1',
      '$_dashboardUrl#chart',
      '$_instance/dashboards/$_dashboard/edit',
      'https://user@test.example/dashboards/$_dashboard',
      42,
    ]) {
      final config = HostedInstanceConfig.fromJson({
        'testDashboardControlsUrl': url,
      });

      expect(_allows(config), isFalse, reason: '$url');
    }
  });

  test('an alias must be an origin', () {
    final config = HostedInstanceConfig.fromJson({
      'testDashboardControlsUrl': _dashboardUrl,
      'testDashboardControlsOrigins': [
        '$_alias/dashboards/$_dashboard',
        '$_alias?scope=1',
        42,
      ],
    });

    expect(
      _allows(config, browserUrl: '$_alias/dashboards/$_dashboard'),
      isFalse,
    );
  });

  test('loopback development loads the current hosted fixture', () async {
    const browserOrigin = 'http://localhost:43125';
    const browser = '$browserOrigin/dashboards/$_dashboard';
    const developmentInstance = '$_instance/api/v1/instance';
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      return _configResponse(
        request.url.origin == browserOrigin
            ? {'instanceUrl': '$_alias/api/v1/instance'}
            : {
                'instanceUrl': 'https://another.example',
                'testDashboardControlsUrl': _dashboardUrl,
                'testDashboardControlsOrigins': [_alias],
              },
      );
    });
    addTearDown(client.close);

    final config = await readWebHostedInstanceConfig(
      client,
      Uri.parse(browser),
      developmentInstanceUrl: developmentInstance,
    );

    expect(requests, [
      '$browserOrigin/instance-config.json',
      '$_instance/instance-config.json',
    ]);
    expect(config.instanceUrl, '$_alias/api/v1/instance');
    expect(_allows(config, browserUrl: browser), isTrue);
    expect(_allows(config, browserUrl: browser, instanceUrl: _alias), isTrue);
    expect(
      _allows(config, browserUrl: browser, instanceUrl: browserOrigin),
      isFalse,
    );
    expect(
      _allows(config, browserUrl: browser, dashboardUuid: 'another-board'),
      isFalse,
    );
    expect(
      _allows(
        config,
        browserUrl: 'http://localhost:43126/dashboards/$_dashboard',
      ),
      isFalse,
    );
  });

  test(
    'configured browser controls take precedence over development fallback',
    () async {
      const browserOrigin = 'http://127.0.0.1:43125';
      const browser = '$browserOrigin/dashboards/$_dashboard';
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add(request.url.toString());
        return _configResponse({
          'testDashboardControlsUrl': _dashboardUrl,
          'testDashboardControlsOrigins': [browserOrigin],
        });
      });
      addTearDown(client.close);

      final config = await readWebHostedInstanceConfig(
        client,
        Uri.parse(browser),
        developmentInstanceUrl: _instance,
      );

      expect(requests, ['$browserOrigin/instance-config.json']);
      expect(config.instanceUrl, _instance);
      expect(_allows(config, browserUrl: browser), isTrue);
    },
  );

  test(
    'remote discovery requires loopback and a development instance',
    () async {
      for (final (browser, instance) in [
        ('https://other.example', _instance),
        ('http://127.0.0.1:43125', null),
      ]) {
        final requests = <String>[];
        final client = MockClient((request) async {
          requests.add(request.url.toString());
          return _configResponse({});
        });
        addTearDown(client.close);

        final config = await readWebHostedInstanceConfig(
          client,
          Uri.parse('$browser/dashboards/$_dashboard'),
          developmentInstanceUrl: instance,
        );

        expect(requests, ['$browser/instance-config.json']);
        expect(_allows(config), isFalse);
      }
    },
  );

  test(
    'an unavailable hosted fixture preserves the development instance',
    () async {
      const browserOrigin = 'http://127.0.0.1:43125';
      const developmentInstance = '$_instance/api/v1/instance';
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add(request.url.toString());
        if (request.url.origin == browserOrigin) return _configResponse({});
        return http.Response('Unavailable', 503);
      });
      addTearDown(client.close);

      final config = await readWebHostedInstanceConfig(
        client,
        Uri.parse('$browserOrigin/dashboards/$_dashboard'),
        developmentInstanceUrl: developmentInstance,
      );

      expect(requests, [
        '$browserOrigin/instance-config.json',
        '$_instance/instance-config.json',
      ]);
      expect(config.instanceUrl, developmentInstance);
      expect(_allows(config), isFalse);
    },
  );
}

http.Response _configResponse(Map<String, Object?> config) => http.Response(
  jsonEncode(config),
  200,
  headers: {'content-type': 'application/json'},
);
