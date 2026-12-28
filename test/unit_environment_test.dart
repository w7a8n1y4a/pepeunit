import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/units/environment.dart';

void main() {
  test(
    'the editor and the installer request different representations',
    () async {
      const source = 'PUC_WIFI_SSID=\nPERIOD=1\nPUC_TLS_CA=null\n';
      const draft =
          '# Настройки\r\nPUC_WIFI_SSID="Сеть = 42"\r\n'
          'PASSWORD=abc==\r\nCOUNT=9007199254740993\r\nPERIOD=15\r\n';
      final methods = <String>[];
      final api = PepeunitApi(
        'https://unit.example',
        client: MockClient((req) async {
          expect(req.followRedirects, isFalse);
          expect(req.url.path, '/api/v1/units/u1/env');
          expect(req.headers['x-auth-token'], 'token');
          methods.add(req.method);
          if (req.method == 'PATCH') {
            expect(req.headers['content-type'], 'text/plain; charset=utf-8');
            expect(req.bodyBytes, utf8.encode(draft));
            return http.Response('', 204);
          }
          if (req.headers['accept'] == 'text/plain') {
            return http.Response.bytes(
              utf8.encode('PUC_WIFI_SSID=Сеть\n'),
              200,
            );
          }
          expect(req.headers['accept'], 'text/x-dotenv');
          return http.Response.bytes(utf8.encode(source), 200);
        }),
      );
      final env = await api.unitEnv('token', 'u1');
      expect(env.text, source);
      expect(env.hasEmptySettings, isTrue);
      final edited = env.edit(draft);
      expect(edited.values['PUC_WIFI_SSID'], 'Сеть = 42');
      expect(edited.values['PASSWORD'], 'abc==');
      await api.setUnitEnv('token', 'u1', edited);
      expect(
        utf8.decode(await api.unitEnvFile('token', 'u1')),
        'PUC_WIFI_SSID=Сеть\n',
      );
      expect(methods, ['GET', 'PATCH', 'GET']);
    },
  );

  test('a rejected text save never retries as JSON', () async {
    var count = 0;
    final api = PepeunitApi(
      'https://unit.example',
      client: MockClient((req) async {
        count++;
        return http.Response('{"error_code":385118}', 422);
      }),
    );
    await expectLater(
      api.setUnitEnv('token', 'u1', UnitEnvironment.parse('DELAY=80')),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
    );
    expect(count, 1);
  });

  test(
    'old instances keep typed values without showing the JSON wrapper',
    () async {
      final values = <String, Object?>{
        'MODE': 'normal',
        'PASS': '0012',
        'LABEL': 'false',
        'NULL_STRING': 'null',
        'QUOTED': 'a "β"\nline',
        'SIZE': 10,
        'ENABLED': true,
        'OPTIONAL': null,
        'PROFILE': {
          'label': "A'B\\C",
          'pins': [1, 2],
        },
        'ARRAY': [false, 'a=b'],
      };
      final api = PepeunitApi(
        'https://legacy.example',
        client: MockClient((req) async {
          if (req.method == 'GET') {
            return http.Response.bytes(utf8.encode(jsonEncode(values)), 200);
          }
          expect(req.method, 'PATCH');
          expect(req.headers['content-type'], startsWith('application/json'));
          final body = jsonDecode(utf8.decode(req.bodyBytes)) as Map;
          expect(jsonDecode(body['env_json_string'] as String), {
            ...values,
            'SIZE': 42,
            'PASS': '1234',
          });
          return http.Response('', 204);
        }),
      );
      final env = await api.unitEnv('token', 'u1');
      expect(env.text, startsWith('MODE=normal\n'));
      expect(env.text, contains('LABEL="false"\n'));
      expect(env.text, contains("ARRAY='[false,\"a=b\"]'"));
      expect(env.values, values);
      final draft = env.text
          .replaceFirst('SIZE=10', 'SIZE=42')
          .replaceFirst('PASS=0012', 'PASS=1234');
      await api.setUnitEnv('token', 'u1', env.edit(draft));
    },
  );

  test('syntax failures report the offending line without exposing values', () {
    for (final (source, line) in [
      ('', 1),
      ('  # comment\n\n', 1),
      ('{"A":1}', 1),
      ('POWER=1\nBAD KEY=private', 2),
      ('A=1\n\nA=private', 3),
      ('# ignored\nPASSWORD="private', 2),
      ('# ignored\nPASSWORD="private"junk', 2),
      ('A=1\nB=private\u0000', 2),
      ("A=1\nLIST='[1,private]'", 2),
      ("A=1\nLIST='[1,2]", 2),
    ]) {
      expect(
        () => UnitEnvironment.parse(source),
        throwsA(
          isA<EnvSyntax>()
              .having((e) => e.line, 'line', line)
              .having(
                (e) => e.toString(),
                'message',
                isNot(contains('private')),
              ),
        ),
      );
    }
  });

  test('an error path or a missing key maps back to its assignment', () {
    final env = UnitEnvironment.parse(
      "# Header\n\n CONFIG = '{\"limits\":[1,99]}'\nNAME=\n",
    );
    final issue = envServerIssue(
      'en',
      jsonEncode({
        'environment_issue': {
          'reason': 'number_range',
          'path': ['CONFIG', 'limits', 1],
          'actual': 99,
          'min': 0,
          'max': 30,
        },
      }),
      env.lines,
    );
    expect(issue?.line, 3);
    expect(issue?.text, contains('CONFIG.limits[1]'));
    expect(issue?.text, contains('0–30'));
    final missing = envServerIssue(
      'en',
      jsonEncode({
        'environment_issue': {
          'reason': 'missing_fields',
          'fields': ['OMITTED', 'NAME'],
        },
      }),
      env.lines,
    );
    expect(missing?.line, 4);
    expect(missing?.text, contains('NAME'));
  });
}
