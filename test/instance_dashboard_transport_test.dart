import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/instances/dashboard.dart';
import 'package:pepeunit_client/instances/instance.dart';

void main() {
  test(
    'returns the existing dashboard snapshot for identical responses',
    () async {
      var prometheus = true;
      var proxyPage = false;
      final api = PepeunitApi(
        'https://instance.example',
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/instance/dashboard');
          expect(request.followRedirects, isFalse);
          if (proxyPage) {
            return http.Response('  <html>Proxy page</html>', 200);
          }
          return http.Response(
            jsonEncode({
              'status': {'prometheus': prometheus},
              'metrics': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(api.close);
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token',
          role: 'Owner',
          active: true,
        ),
      );
      final cache = InstanceDashboardResponseCache();
      Future<InstanceDashboard> read() =>
          model.instanceDashboard('1h', group: 'backend', responseCache: cache);
      final first = await read();
      expect(await read(), same(first));
      prometheus = false;
      expect((await read()).prometheus, isFalse);
      proxyPage = true;
      await expectLater(
        read(),
        throwsA(
          isA<ApiException>().having((error) => error.status, 'status', 0),
        ),
      );
    },
  );

  test(
    'follows native firmware asset redirects with unauthenticated requests',
    () async {
      final destinations = <Uri>[];
      final api = PepeunitApi(
        'https://instance.example',
        client: MockClient((request) async {
          destinations.add(request.url);
          expect(request.followRedirects, isFalse);
          expect(request.headers['accept'], 'application/octet-stream');
          if (request.url.host == 'instance.example') {
            expect(request.headers['authorization'], 'Bearer firmware-session');
            return http.Response(
              '',
              307,
              isRedirect: true,
              headers: {'location': 'https://cdn.example/download'},
            );
          }
          expect(request.headers['authorization'], isNull);
          if (request.url.path == '/download') {
            return http.Response(
              '',
              302,
              isRedirect: true,
              headers: {'location': '/asset'},
            );
          }
          return http.Response.bytes([1, 2, 3], 200);
        }),
      );
      addTearDown(api.close);

      expect(
        await api.unitFirmware('firmware-session', 'unit', 'tag', 'asset'),
        [1, 2, 3],
      );
      expect(destinations.map((uri) => uri.path), [
        '/api/v1/units/unit/firmware/asset',
        '/download',
        '/asset',
      ]);
    },
    skip: kIsWeb,
  );

  for (final logs in [false, true]) {
    final path = '/api/v1/instance/dashboard${logs ? '/logs' : ''}';
    test('cancels the response body from $path', () async {
      final abort = Completer<void>();
      final reading = Completer<void>();
      final body = StreamController<List<int>>(onListen: reading.complete);
      final api = PepeunitApi(
        'https://instance.example',
        client: MockClient.streaming((request, _) async {
          expect(request.method, 'GET');
          expect(request.url.path, path);
          expect(request.headers['x-auth-token'], 'token');
          expect(request.followRedirects, isFalse);
          expect(request.url.queryParameters['window'], '1h');
          expect(request, isA<http.AbortableRequest>());
          final abortTrigger = (request as http.AbortableRequest).abortTrigger!;
          unawaited(
            abortTrigger.then((_) async {
              body.addError(http.RequestAbortedException(request.url));
              await body.close();
            }),
          );
          body.add(utf8.encode('{'));
          return http.StreamedResponse(body.stream, 200);
        }),
      );
      addTearDown(api.close);
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token',
          role: 'Owner',
          active: true,
        ),
      );
      final request = logs
          ? model.instanceDashboardLogs(
              window: '1h',
              source: 'backend',
              search: '',
              abortTrigger: abort.future,
            )
          : model.instanceDashboard(
              '1h',
              group: 'backend',
              abortTrigger: abort.future,
            );
      final result = expectLater(
        request,
        throwsA(isA<http.RequestAbortedException>()),
      );
      await reading.future;
      abort.complete();
      await result;
    });
  }
}
