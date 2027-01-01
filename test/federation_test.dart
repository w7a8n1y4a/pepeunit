import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_source_picker.dart';
import 'package:pepeunit_client/features/federation/links_page.dart';
import 'package:pepeunit_client/features/federation/peer_page.dart';
import 'package:pepeunit_client/features/federation/peer_search.dart';
import 'package:pepeunit_client/features/units/unit_io_page.dart';
import 'package:pepeunit_client/features/units/unit_page.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/unit_overview.dart';
import 'package:pepeunit_client/units/unit_view.dart';
import 'package:pqcrypto/pqcrypto.dart';

final _home = 'a' * 64;
final _away = 'b' * 64;
const _outUnit = '811a5133-3dc9-4c1d-8cf9-d41b47c9e6d9';
const _inUnit = '43012de5-2c71-4560-897d-39bcad19d50e';
const _outIo = 'c0d34df0-f8ea-4fef-9137-84f3efc75401';
const _inIo = '1653d482-dc9e-4009-b6f6-b6f55d11bfde';
const _proposal = 'e40246d1-1912-47cd-beb7-ab41059b9d1c';

typedef _Handler = Object? Function(http.Request request);

AppModel _model(_Handler handler, {Identity? key, String role = 'User'}) {
  final model = AppModel(
    store: MemoryVaultStore(),
    api: (url) => PepeunitApi(
      url,
      client: MockClient((request) async {
        expect(request.url.host, 'devunit.pepeunit.com');
        expect(request.headers['x-auth-token'], 'token');
        expect(request.followRedirects, isFalse);
        final result = handler(request);
        return result == null
            ? http.Response('', 204)
            : http.Response(
                jsonEncode(result),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
      }),
    ),
  );
  addTearDown(model.dispose);
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      userUuid: 'me',
      token: 'token',
      active: true,
      role: role,
    ),
  );
  model.vault.publicKey = key?.publicKeyBase64;
  model.vault.secretKey = key?.secretKeyBase64;
  model.portraits[devInstanceUrl] = const InstancePortrait(
    url: devInstanceUrl,
    version: '1.7.0',
    federation: true,
  );
  model.federationSummary = FederationSummary.fromJson({
    'instance_key_hash': _home,
    'enabled': true,
  });
  model.federationPeers = [
    PeerHead(uuid: 'peer', url: '', trust: 'Trust', keyHash: _away),
  ];
  return model;
}

ContractEnd _output(Identity owner, String instance) => (
  instance: instance,
  owner: owner.hashPublicKey,
  io: _outIo,
  unit: _outUnit,
);
ContractEnd _input(Identity owner, String instance) =>
    (instance: instance, owner: owner.hashPublicKey, io: _inIo, unit: _inUnit);

String _payload(ContractEnd output, ContractEnd input) =>
    const JsonEncoder.withIndent('  ').convert({
      'proposal_uuid': _proposal,
      'output': output.toJson(),
      'input': input.toJson(),
    });

Widget _wrap(AppModel model, Widget child) => AppScope(
  model: model,
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  test(
    'private filters on my units do not hide the rest of the directory',
    () async {
      final requests = <Map<String, String>>[];
      final model = _model((request) {
        requests.add(request.url.queryParameters);
        return {'count': 0, 'units': []};
      });
      final query = UnitQuery()
        ..status = UnitStatus.offline
        ..toggleAuto('off');
      await model.listUnits(offset: 0, limit: 10, query: query);
      query.setOwner('all');
      await model.listUnits(offset: 0, limit: 10, query: query);
      for (final name in ['creator_uuid', 'is_auto_update_unit', 'status']) {
        expect(requests.first.containsKey(name), isTrue);
        expect(requests.last.containsKey(name), isFalse);
      }
    },
  );

  testWidgets('a 1.7 dashboard can only select the user’s devices', (
    tester,
  ) async {
    final model = _model((request) {
      expect(request.url.queryParameters['creator_uuid'], 'me');
      expect(
        request.url.queryParameters.containsKey('dashboard_shared'),
        isFalse,
      );
      return {'count': 0, 'units': []};
    });
    await tester.pumpWidget(
      _wrap(
        model,
        DashboardSourcePicker(
          model: model,
          language: 'en',
          selected: const {},
          inputOnly: true,
          onToggle: (_, _, _, _) => fail('Unexpected selection'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No devices found.'), findsOneWidget);
    expect(find.text('Filters'), findsNothing);
  });

  test('1.7 overview requests stay on the signed-in instance', () async {
    final requests = <String>[];
    final model = _model((request) {
      requests.add(request.url.path);
      return {
        'range_start': '2026-12-06T00:00:00Z',
        'range_end': '2026-12-13T00:00:00Z',
        'instance_load': [],
        'device_activity': [],
        'statistics': {
          'active_instances': 3,
          'repositories': 2,
          'users': 8,
          'devices': 12,
        },
        'instances': [],
      };
    });
    await model.publicInstanceResources(devInstanceUrl);
    await model.publicInstanceDashboard(devInstanceUrl);
    await model.publicInstanceVersions(devInstanceUrl);
    await model.publicInstanceDevices(devInstanceUrl);
    final denied = throwsA(isA<LocalFailure>());
    await expectLater(model.publicInstanceResources(mainInstanceUrl), denied);
    expect(
      () => model.accessGrants(
        resourceUuid: _inIo,
        resourceType: 'UnitIO',
        offset: 0,
        limit: 1,
      ),
      denied,
    );
    model.target!.token = null;
    await expectLater(model.publicInstanceDashboard(devInstanceUrl), denied);
    expect(() => model.validateManifest(Uint8List(1)), denied);
    expect(requests, [
      '/api/v1/instance/resources/public',
      '/api/v1/instance/dashboard/public',
      '/api/v1/instance/dashboard/public/versions',
      '/api/v1/instance/dashboard/public/devices',
    ]);
  });

  testWidgets('foreign unit and topic use only directory metadata in 1.7', (
    tester,
  ) async {
    final requests = <String>[];
    final model = _model((request) {
      requests.add(request.url.path);
      if (request.url.path.endsWith(_inUnit)) {
        return {
          'uuid': _inUnit,
          'name': 'Lamp',
          'creator_uuid': 'other',
          'is_offline': true,
          'create_datetime': '2026-12-06T00:00:00Z',
          'unit_ios': [],
        };
      }
      return {
        'uuid': _inIo,
        'unit_uuid': _inUnit,
        'creator_uuid': 'other',
        'topic_name': 'power',
        'type': 'Input',
      };
    }, role: 'Admin');
    await tester.pumpWidget(
      _wrap(
        model,
        const UnitPage(uuid: _inUnit, initialView: UnitView.environment),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lamp'), findsWidgets);
    expect(find.text('Переменные окружения'), findsNothing);
    await model.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Lamp'), findsNothing);
    expect(model.portraits, isEmpty);
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      version: '1.7.0',
    );
    model.target!
      ..token = 'token'
      ..userUuid = 'me';
    await tester.pumpWidget(
      _wrap(
        model,
        const UnitIoPage(unitUuid: _inUnit, uuid: _inIo, openPipe: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('power'), findsOneWidget);
    expect(find.text('Связать топики'), findsNothing);
    expect(find.text('Доступы'), findsNothing);
    expect(requests, ['/api/v1/units/$_inUnit', '/api/v1/unit-io/$_inIo']);
  });

  test(
    'a local input owner is resolved at prepare, a remote one is pinned',
    () async {
      final key = Identity.generate(), receiver = Identity.generate();
      final output = _output(key, _home);
      final model = _model((request) {
        expect(request.url.path, '/api/v1/federation/links/prepare');
        final input = jsonDecode(request.body)['input'];
        final instance = input['instance_key_hash'] as String;
        expect(input['owner_key_hash'], instance == _home ? '' : _away);
        return {'payload': _payload(output, _input(receiver, instance))};
      }, key: key);
      final local = (instance: _home, owner: '', unit: _inUnit, io: _inIo);
      final contract = await model.prepareContract(_outUnit, _outIo, local);
      expect(contract.input.owner, receiver.hashPublicKey);
      final remote = (instance: _away, owner: _away, unit: _inUnit, io: _inIo);
      await expectLater(
        model.prepareContract(_outUnit, _outIo, remote),
        throwsA(invalidContract),
      );
    },
  );

  test(
    '1.8 sign-in starts alerts and reads only the local directory',
    () async {
      final requests = <http.Request>[];
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (url) => PepeunitApi(
          url,
          client: MockClient((request) async {
            requests.add(request);
            final body = switch (request.url.path) {
              '/api/v1/instance' => {
                'version': '1.8.1',
                'feature_flags': {'pu_ff_federation_enable': true},
              },
              '/api/v1/notifications' => {
                'count': request.url.queryParameters.containsKey('is_read')
                    ? 2
                    : 5,
                'notifications': [],
              },
              '/api/v1/federation/summary' => {
                'instance_key_hash': _home,
                'enabled': true,
              },
              '/api/v1/peers' => {
                'count': 1,
                'peers': [
                  {
                    'uuid': 'peer',
                    'url': 'https://remote.example',
                    'trust_status': 'Trust',
                    'instance_key_hash': _away,
                  },
                ],
              },
              _ => <String, Object?>{},
            };
            return http.Response(jsonEncode(body), 200);
          }),
        ),
      );
      addTearDown(model.dispose);
      final target = InstanceRecord(url: devInstanceUrl, active: true);
      model.vault.instances.add(target);
      await model.refreshTarget();
      await model.loadNetworkAvatars([mainInstanceUrl]);
      expect(model.federationApiAvailable, isFalse);
      expect(model.federationPeers, isEmpty);
      expect(requests, isEmpty);
      target.token = 'token';
      target.userUuid = 'me';
      final stream = Completer<http.Request>();
      await http.runWithClient(
        model.refreshTarget,
        () => MockClient((request) async {
          stream.complete(request);
          return http.Response('', 403);
        }),
      );
      final subscription = await stream.future;
      expect(model.federationApiAvailable, isTrue);
      expect(
        requests.every((r) => r.headers['x-auth-token'] == 'token'),
        isTrue,
      );
      expect(subscription.url.path, '/api/v1/notifications/stream');
      expect(subscription.headers['x-auth-token'], 'token');
      expect(subscription.headers['accept'], 'text/event-stream');
      expect(model.unreadCount, 2);
      expect(model.noticeTotal, 5);
      expect(model.peerById('peer')?.keyHash, _away);
      expect(requests.map((r) => r.url.host).toSet(), {'devunit.pepeunit.com'});
      expect(
        requests
            .where((r) => r.url.path.endsWith('/peers'))
            .single
            .headers['x-auth-token'],
        'token',
      );
      expect(
        requests
            .where((r) => r.url.path.endsWith('/summary'))
            .single
            .headers['x-auth-token'],
        'token',
      );
      expect(requests.any((r) => r.url.path.contains('addresses')), isFalse);
    },
  );

  test('the peer directory keeps Local identities and advances by actual page size', () async {
    final offsets = <String?>[];
    final model = _model((request) {
      if (request.url.path.endsWith('/summary')) {
        return {
          'instance_key_hash': _home,
          'enabled': true,
          'total_count': 3,
          'user_count': 17,
        };
      }
      expect(request.url.path, '/api/v1/peers');
      final offset = request.url.queryParameters['offset'];
      offsets.add(offset);
      return {
        'count': 3,
        'peers': [
          if (offset == '0') ...[
            {
              'uuid': 'a',
              'url': '',
              'trust_status': 'Trust',
              'instance_key_hash': _away,
              'state': {
                'instance': {'version': '1.7.0'},
                'state': {
                  'unit_count': 5,
                  'internal_link_count': 2,
                  'external_link_count': 1,
                },
              },
            },
            {
              'uuid': 'b',
              'url': '',
              'trust_status': 'Pending',
              'instance_key_hash': 'c' * 64,
            },
          ] else
            {
              'uuid': 'c',
              'url': 'https://relay.example',
              'trust_status': 'New',
            },
        ],
      };
    });
    await model.refreshFederation();
    expect(model.moderationFailure, isNull);
    expect(offsets, ['0', '2']);
    expect(model.federationSummary?.users, 17);
    expect(model.federationPeers.map((p) => p.uuid), ['a', 'b', 'c']);
    expect(model.trustedInstances.single.uuid, 'a');
    expect(model.peerById('a')?.portrait?.links, 3);
    expect(model.peerById('a')?.portrait?.units, 5);
  });

  test(
    'search by URL, fingerprint, topic or name produces distinct filters',
    () {
      expect(
        directoryFilter(' https://remote.example/units/$_inUnit/io/$_inIo '),
        {
          'unit_io_uuids': [_inIo],
        },
      );
      expect(directoryFilter(_outUnit), {
        'uuids': [_outUnit],
      });
      expect(directoryFilter(_away.toUpperCase(), user: true), {
        'hash_public_key': _away,
      });
      expect(directoryFilter(' relay '), {'search_string': 'relay'});
      expect(directoryFilter('   '), isEmpty);
    },
  );

  test(
    'only the owner can pin a fingerprint, staff can block creation',
    () async {
      final changes = <(String, Object?)>[];
      final model = _model((request) {
        if (request.method == 'PATCH') {
          changes.add((request.url.path, jsonDecode(request.body)));
        }
        if (request.url.path.endsWith('/summary')) {
          return {'enabled': true, 'instance_key_hash': _home};
        }
        if (request.url.path.endsWith('/peers')) {
          return {'count': 0, 'peers': []};
        }
        return null;
      }, role: 'Admin');
      final peer = PeerHead(
        uuid: 'peer',
        url: '',
        trust: 'Pending',
        keyHash: _away,
      );
      model.federationPeers = [peer];
      await expectLater(model.moderatePeer(peer, 'Trust'), throwsA(anything));
      expect(changes, isEmpty);
      await model.blockUnitCreation('repo', true);
      expect(
        RegistryRepo.fromJson({'is_creation_blocked': true}).creationBlocked,
        isTrue,
      );
      model.target!.role = 'Owner';
      await model.moderatePeer(peer, 'Trust');
      expect(changes.first.$1, '/api/v1/repos/repo');
      expect(changes.first.$2, {'is_creation_blocked': true});
      expect(changes.last.$1, '/api/v1/peers/peer');
      expect(changes.last.$2, {
        'trust_status': 'Trust',
        'instance_key_hash': _away,
      });
    },
  );

  testWidgets('a trusted Local peer can be searched by owner and unit', (
    tester,
  ) async {
    final calls = <String>[];
    final owner = 'd' * 64;
    final model = _model((request) {
      final op = request.url.pathSegments.last;
      expect(request.url.path, '/api/v1/federation/peer/$op');
      final body = jsonDecode(request.body);
      calls.add(op);
      if (op == 'list-unit-io') {
        expect(body, {'unit_uuid': _inUnit});
        return {
          'owner_key_hash': owner,
          'unit_ios': [
            {'uuid': _inIo, 'name': 'power', 'type': 'Input'},
          ],
        };
      }
      expect(body['offset'], 0);
      expect(body['limit'], 10);
      if (op == 'search-users') {
        return {
          'count': 1,
          'users': [
            {'uuid': 'nika', 'login': 'nika', 'hash_public_key': owner},
          ],
        };
      }
      if (calls.length > 1) expect(body['creator_uuid'], 'nika');
      return {
        'count': 1,
        'units': [
          {'uuid': _inUnit, 'name': 'Lamp'},
        ],
      };
    });
    await tester.pumpWidget(_wrap(model, const PeerPage(uuid: 'peer')));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    for (final finder in [
      find.text('Аппараты'),
      find.text('Пользователи'),
      find.byKey(const ValueKey('peer-user:nika')),
      find.byKey(const ValueKey('peer-unit:$_inUnit')),
    ]) {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    expect(calls, [
      'search-units',
      'search-users',
      'search-units',
      'list-unit-io',
    ]);
    expect(find.text(owner), findsOneWidget);
    expect(find.byKey(const ValueKey('peer-topic:$_inIo')), findsOneWidget);
    expect(find.byIcon(Icons.link), findsNothing);
  });

  testWidgets('owner can unblock an address before a first key exchange', (
    tester,
  ) async {
    final changes = <Object?>[];
    final model = _model((request) {
      if (request.method == 'PATCH') {
        changes.add(jsonDecode(request.body));
        return {};
      }
      if (request.url.path.endsWith('/summary')) {
        return {'enabled': true, 'instance_key_hash': _home};
      }
      return {'count': 0, 'peers': []};
    }, role: 'Owner');
    model.federationPeers = const [
      PeerHead(uuid: 'peer', url: 'https://other.example', trust: 'Blocked'),
    ];
    await tester.pumpWidget(_wrap(model, const PeerPage(uuid: 'peer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('peer-action:Trust')), findsNothing);
    final unblock = find.byKey(const ValueKey('peer-action:Pending'));
    await tester.ensureVisible(unblock);
    await tester.tap(unblock);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подтвердить'));
    await tester.pumpAndSettle();
    expect(changes.single, {'trust_status': 'Pending'});
  });

  testWidgets(
    'an unsigned peer cannot be trusted without matching the owner fingerprint',
    (tester) async {
      final model = _model((_) => fail('Unexpected mutation'), role: 'Owner');
      model.federationPeers = [
        PeerHead(uuid: 'peer', url: '', trust: 'Pending', keyHash: _away),
      ];
      await tester.pumpWidget(_wrap(model, const PeerPage(uuid: 'peer')));
      await tester.pumpAndSettle();
      expect(find.byType(PeerSearch), findsNothing);
      final trust = find.byKey(const ValueKey('peer-action:Trust'));
      await tester.ensureVisible(trust);
      await tester.tap(trust);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('verify-fingerprint')),
        _home,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Подтвердить'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('verify-fingerprint')), findsOneWidget);
    },
  );

  testWidgets(
    'reviewing the two endpoints does not sign until explicitly approved',
    (tester) async {
      final key = Identity.generate(), receiver = Identity.generate();
      final output = _output(key, _home);
      final input = _input(receiver, _away);
      final payload = _payload(output, input);
      var sent = 0;
      final model = _model((request) {
        final path = request.url.path;
        if (path.endsWith('/links') && request.method == 'GET') {
          return {'count': 0, 'links': []};
        }
        if (path.endsWith('/search-units')) {
          return {
            'count': 1,
            'units': [
              {'uuid': _inUnit, 'name': 'Lamp'},
            ],
          };
        }
        if (path.endsWith('/list-unit-io')) {
          return {
            'owner_key_hash': input.owner,
            'unit_ios': [
              {'uuid': _inIo, 'type': 'Input', 'name': 'power'},
              {'uuid': _outIo, 'type': 'Output', 'name': 'wrong-end'},
            ],
          };
        }
        if (path.endsWith('/units')) {
          expect(
            request.url.queryParameters.containsKey('visibility_level'),
            isFalse,
          );
          return {
            'count': 1,
            'units': [
              {'uuid': _outUnit, 'name': 'Sensor', 'creator_uuid': 'me'},
            ],
          };
        }
        if (path.endsWith('/unit-io')) {
          return {
            'count': 1,
            'unit_ios': [
              {
                'uuid': _outIo,
                'type': 'Output',
                'topic_name': 'reading',
                'creator_uuid': 'me',
                'unit_uuid': _outUnit,
              },
            ],
          };
        }
        final json = jsonDecode(request.body);
        if (path.endsWith('/prepare')) {
          expect(json, {'output_uuid': _outIo, 'input': input.toJson()});
          return {'payload': payload};
        }
        expect(path, '/api/v1/federation/links');
        expect(json['payload'], payload);
        expect(
          MlDsa.verify(
            key.publicKey,
            utf8.encode(payload),
            base64Decode(json['signature']),
            Identity.params,
          ),
          isTrue,
        );
        sent++;
        return {};
      }, key: key);
      await tester.pumpWidget(_wrap(model, const LinksPage()));
      await tester.pumpAndSettle();
      for (final finder in [
        find.byKey(const ValueKey('links-create')),
        find.text('Внешняя'),
        find.byKey(const ValueKey('link-peer:peer')),
        find.text('Sensor'),
        find.byKey(const ValueKey('connection-topic:$_outIo')),
        find.text('Lamp'),
        find.byKey(const ValueKey('connection-topic:$_inIo')),
        find.text('Проверить предложение'),
      ]) {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('wrong-end'), findsNothing);
      }
      expect(sent, 0);
      expect(find.textContaining(_proposal), findsOneWidget);
      expect(find.text('Текст для подписи'), findsNothing);
      expect(find.text(payload), findsNothing);
      await tester.ensureVisible(find.text('Подписать и отправить'));
      await tester.tap(find.text('Подписать и отправить'));
      await tester.pumpAndSettle();
      expect(sent, 1);
    },
  );

  for (final external in [true, false]) {
    testWidgets(
      'accepting ${external ? "external" : "local"} proposals checks both signatures and the original bytes',
      (tester) async {
        final key = Identity.generate(), sender = Identity.generate();
        final destination = _input(key, _home);
        final output = _output(sender, external ? _away : _home);
        final payload = _payload(output, destination);
        final signature = base64Encode(sender.signChallenge(payload));
        final row = {
          'type': external ? 'External' : 'Internal',
          'uuid': 'link',
          'direction': 'Input',
          'status': 'Pending',
          'proposal_uuid': _proposal,
          'payload': payload,
          'input_unit_uuid': _inUnit,
          'input_uuid': _inIo,
          'output_unit_uuid': _outUnit,
          'output_uuid': _outIo,
          'output_public_key': sender.publicKeyBase64,
          'output_signature': signature,
        };
        var accepted = false;
        final model = _model((request) {
          final path = request.url.path;
          if (path.endsWith('/units')) return {'count': 0, 'units': []};
          if (path.endsWith('/links')) {
            expect(request.url.queryParameters['status'], 'Pending');
            return {
              'count': accepted ? 0 : 1,
              'links': [if (!accepted) row],
            };
          }
          expect(path, '/api/v1/federation/links/link/accept');
          final signature = jsonDecode(request.body)['signature'];
          expect(
            MlDsa.verify(
              key.publicKey,
              utf8.encode(payload),
              base64Decode(signature),
              Identity.params,
            ),
            isTrue,
          );
          accepted = true;
          return {};
        }, key: key);
        if (!external) {
          model.federationSummary = FederationSummary.fromJson({
            'enabled': false,
            'instance_key_hash': _home,
          });
        }
        final changed = Connection.fromJson({...row, 'payload': '$payload '});
        await expectLater(
          model.acceptConnection(changed),
          throwsA(invalidContract),
        );
        await tester.pumpWidget(
          _wrap(model, const LinksPage(status: 'Pending')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Проверить и принять'));
        await tester.pumpAndSettle();
        expect(accepted, isFalse);
        await tester.tap(find.text('Подписать и принять'));
        await tester.pumpAndSettle();
        expect(accepted, isTrue);
        expect(find.text('Нет предложений'), findsOneWidget);
      },
    );
  }
}
