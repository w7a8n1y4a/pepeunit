import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/instances/instance.dart';

import 'support/local_account.dart';

const _target = 'https://target.test$instancePath';
const _pending = 'https://pending.test$instancePath';
const _trusted = 'https://trusted.test$instancePath';
const _blocked = 'https://blocked.test$instancePath';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('moderation reads the peer table with the staff session', () async {
    final offsets = <int>[];
    var pendingStatus = 'Pending';
    final model = _model(
      MockClient((request) async {
        switch ((request.method, request.url.path)) {
          case ('GET', '/api/v1/peers'):
            expect(request.url.host, 'target.test');
            expect(request.headers['x-auth-token'], 'staff-token');
            expect(request.url.queryParameters.keys, ['offset']);
            final offset = int.parse(request.url.queryParameters['offset']!);
            offsets.add(offset);
            return _peerPage(3, [
              [
                _peer('pending', _pending, pendingStatus),
                _peer('trusted', _trusted, 'Trust'),
                _peer('blocked', _blocked, 'Blocking'),
              ][offset],
            ]);
          case ('PATCH', '/api/v1/peers/pending'):
            expect(request.headers['x-auth-token'], 'staff-token');
            expect(jsonDecode(request.body), {'trust_status': 'Blocking'});
            pendingStatus = 'Blocking';
            return _json(_peer('pending', _pending, pendingStatus));
          default:
            return http.Response('Unavailable', 503);
        }
      }),
    );
    addTearDown(model.dispose);

    await model.load();
    expect(model.networkFailure, contains('503'));
    model.setSearch('no matching address');
    expect(model.visibleInstances(), isEmpty);

    await model.refreshModerationPeers();
    expect(model.moderationFailure, isNull);
    expect(model.moderationBusy, isFalse);
    expect(offsets, [0, 1, 2]);
    expect(model.moderationPeers.map((peer) => peer.trust), [
      'Pending',
      'Trust',
      'Blocking',
    ]);

    await model.setTrust(_pending, 'Blocking');
    expect(model.peers[_pending]?.trust, 'Blocking');
    expect(offsets, [0, 1, 2, 0, 1, 2]);
  });

  test('an older public request cannot overwrite a moderated peer', () async {
    final publicRead = Completer<http.Response>();
    final publicStarted = Completer<void>();
    final model = _model(
      MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/users/staff':
            return _json({'uuid': 'staff', 'role': 'Admin'});
          case instancePath:
            return _json({'version': '1.6.0'});
          case '/api/v1/peers/addresses':
            return _json({
              'total_count': 1,
              'urls': [_pending],
            });
          case '/api/v1/peers':
            if (request.headers['x-auth-token'] == null) {
              publicStarted.complete();
              return publicRead.future;
            }
            return _peerPage(1, [_peer('pending', _pending, 'Blocking')]);
          default:
            return _json({});
        }
      }),
    );
    addTearDown(model.dispose);
    model.vault = await model.store.read();

    final publicRefresh = model.refreshTarget();
    await publicStarted.future;
    await model.refreshModerationPeers();
    publicRead.complete(_peerPage(1, [_peer('pending', _pending, 'Pending')]));
    await publicRefresh;

    expect(model.moderationPeers.single.trust, 'Blocking');
    expect(model.peers[_pending]?.trust, 'Blocking');
  });
}

AppModel _model(http.Client client) {
  final store = MemoryVaultStore();
  useLocalAccount(store.vault);
  store.vault.instances.add(
    InstanceRecord(
      url: _target,
      token: 'staff-token',
      userUuid: 'staff',
      role: 'Admin',
      active: true,
    ),
  );
  return AppModel(store: store, client: client, hostedUrl: () async => null);
}

Map<String, Object?> _peer(String uuid, String url, String trust) => {
  'uuid': uuid,
  'url': url,
  'trust_status': trust,
};

http.Response _peerPage(int total, List<Map<String, Object?>> peers) =>
    _json({'total_count': total, 'peers': peers});

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);
