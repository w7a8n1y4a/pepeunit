import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/instances/directory_user.dart';
import 'package:pepeunit_client/locale/fonts.dart';
import 'package:pepeunit_client/locale/time_zones.dart';

void main() {
  test('profile preferences use the existing user PATCH and GET', () async {
    final patches = <Object?>[];
    final api = PepeunitApi(
      'https://example.test',
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/users/me');
        expect(request.headers['x-auth-token'], 'session');
        if (request.method == 'PATCH') {
          patches.add(jsonDecode(request.body));
          return http.Response('', 204);
        }
        expect(request.method, 'GET');
        return http.Response(jsonEncode(patches.first), 200);
      }),
    );
    await api.updateLogin(
      'session',
      'me',
      'test',
      language: 'en',
      timeZone: 345,
      font: 'open_sans',
    );
    await api.updateLogin('session', 'me', 'legacy');
    expect(patches, [
      {
        'login': 'test',
        'language': 'en',
        'time_zone': 345,
        'font': 'open_sans',
      },
      {'login': 'legacy'},
    ]);
    final read = await api.readDirectoryUser('session', 'me');
    expect(read.login, 'test');
    expect(read.language, 'en');
    expect(read.timeZone, 345);
    expect(read.font, 'open_sans');
  });

  test('profile fonts accept known codes and ignore unsupported values', () {
    for (final code in appFonts.keys) {
      expect(DirectoryUser.fromJson({'font': code}).font, code);
    }
    for (final raw in [null, 7, '', 'Fira Code', 'INTER', 'missing']) {
      expect(DirectoryUser.fromJson({'font': raw}).font, isNull);
    }
  });

  test('the profile accepts only supported languages and integer offsets', () {
    for (final zone in timeZones) {
      final user = DirectoryUser.fromJson({
        'language': 'ru',
        'time_zone': zone.minutes,
      });
      expect(user.language, 'ru');
      expect(user.timeZone, zone.minutes);
    }
    for (final raw in [null, 180, 'de', '', 'EN']) {
      final user = DirectoryUser.fromJson({'language': raw, 'time_zone': 0});
      expect(user.language, isNull);
      expect(user.timeZone, 0);
    }
    for (final raw in [null, '180', 180.5, true, -720, 1, 841]) {
      final user = DirectoryUser.fromJson({'language': 'en', 'time_zone': raw});
      expect(user.timeZone, isNull);
      expect(user.language, 'en');
    }
    final legacy = DirectoryUser.fromJson({'login': 'older'});
    expect(legacy.language, isNull);
    expect(legacy.timeZone, isNull);
    expect(legacy.font, isNull);
  });
}
