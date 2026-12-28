import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/alerts/notice.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/locale/failure.dart';

void main() {
  const origin = 'https://source.example';
  const token = 'test-token';
  const filename = 'pepeunit-c2850041-e961-4aa3-8161-fd92a09fd149.tar.gz.cms';
  final key = 'cd' * 32;
  final archive = Uint8List.fromList([0x30, 0x82, 0x03, 0xff, 0x00, 0x80]);

  test('export notices copy only the key and do not open as test logs', () {
    final notice = Notice.fromJson({
      'type': 'ExportAccount',
      'big_text': '$filename\n$key',
    });
    expect(notice.hasLog, isFalse);
    expect(notice.exportKey, key);
    expect(notice.copyWith(isRead: true).exportKey, key);
    expect(Notice.fromJson({'type': 'ExportAccount'}).exportKey, isNull);
    expect(
      Notice.fromJson({'type': 'IntegrationTests', 'big_text': key}).exportKey,
      isNull,
    );
  });

  test('only an exact export Result cell exposes a key', () {
    Notice result(String type, String value) =>
        Notice.fromJson({'type': type, 'table_text': '| Result | $value |'});
    expect(result('ExportAccount', key).copyWith(isRead: true).exportKey, key);
    for (final value in [key.substring(1), '${key}0', 'error $key', 'gg' * 32]) {
      expect(result('ExportAccount', value).exportKey, isNull);
    }
    expect(result('ImportAccount', key).exportKey, isNull);
  });

  test('account archive downloads bytes and only submits the key in multipart data', () async {
    final api = PepeunitApi(
      origin,
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.query, isEmpty);
        expect(request.followRedirects, isFalse);
        expect(request.headers['x-auth-token'], token);
        if (request.url.path == '/api/v1/account/export') {
          return http.Response.bytes(
            archive,
            200,
            headers: {
              'content-disposition': 'attachment; filename="$filename"',
            },
          );
        }
        expect(request.url.path, '/api/v1/account/import');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data;'),
        );
        final form = latin1.decode(request.bodyBytes);
        expect(form, contains('name="file"'));
        expect(form, contains('name="key"'));
        expect(form, contains(key));
        expect(form, contains(latin1.decode(archive)));
        return http.Response('{"task_uuid":"example-task"}', 202);
      }),
    );
    final file = await api.exportAccount(token);
    expect(file.bytes, archive);
    expect(file.filename, filename);
    expect(await api.importAccount(token, file.bytes, key), 'example-task');
  });

  test('invalid account data never starts an upload', () async {
    final api = PepeunitApi(
      origin,
      client: MockClient((_) => throw StateError('unexpected network request')),
    );
    for (final (bytes, secret) in [
      (archive, 'short'),
      (Uint8List(0), key),
      (Uint8List(accountArchiveLimit + 1), key),
    ]) {
      await expectLater(
        api.importAccount(token, bytes, secret),
        throwsA(isA<ApiException>()),
      );
    }
  });

  test('unit override keeps .env bytes and can be cancelled', () async {
    final env = Uint8List.fromList(
      utf8.encode(
        'PU_DOMAIN=target.example\nPU_AUTH_TOKEN=example\nPU_TAG_VERSION=v1.7.0\nLABEL=Лампа\n',
      ),
    );
    final calls = <String>[];
    final api = PepeunitApi(
      origin,
      client: MockClient((request) async {
        expect(
          request.url.toString(),
          '$origin/api/v1/units/unit/env/override',
        );
        expect(request.followRedirects, isFalse);
        expect(request.headers['x-auth-token'], token);
        calls.add(request.method);
        if (request.method == 'POST') {
          expect(request.headers['content-type'], 'text/plain; charset=utf-8');
          expect(request.bodyBytes, env);
        }
        return http.Response('', 204);
      }),
    );
    for (final invalid in [
      Uint8List(0),
      Uint8List.fromList([0xff, 0x00]),
      utf8.encode('PU_DOMAIN=target.example\n'),
      utf8.encode('{"PU_DOMAIN":"target.example"}'),
      utf8.encode('${utf8.decode(env)}PU_DOMAIN=twice.example\n'),
      utf8.encode('${utf8.decode(env)}# not an installation file\n'),
      utf8.encode('${utf8.decode(env)}BROKEN="\n'),
    ]) {
      await expectLater(
        api.putEnvironmentOverride(token, 'unit', invalid),
        throwsA(isA<LocalFailure>()),
      );
    }
    expect(calls, isEmpty);
    await api.putEnvironmentOverride(token, 'unit', env);
    await api.cancelEnvironmentOverride(token, 'unit');
    expect(calls, ['POST', 'DELETE']);
    expect(Unit.fromJson({'has_env_override': true}).hasEnvOverride, isTrue);
    expect(Unit.fromJson({}).hasEnvOverride, isFalse);
    expect(
      noticeTypesForRole('User', federation: false),
      isNot(contains('ExportAccount')),
    );
  });
}
