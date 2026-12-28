import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/federation/links_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

import 'federation_fixture.dart';

const _inputUser = 'e40246d1-1912-47cd-beb7-ab41059b9d1d';
const _outputUser = 'e40246d1-1912-47cd-beb7-ab41059b9d1e';

class _Pair {
  _Pair(this.identity) {
    model = AppModel(
      client: MockClient(_serve),
      store: MemoryVaultStore(),
      files: MemoryKeyFilePort(),
    );
    addTearDown(model.dispose);
    model.vault
      ..publicKey = identity.publicKeyBase64
      ..secretKey = identity.secretKeyBase64
      ..instances.addAll([local, remote]);
    model.portraits[local.url] = InstancePortrait(
      url: local.url,
      version: '1.7.0',
    );
    model.portraits[remote.url] = InstancePortrait(
      url: remote.url,
      version: '1.7.0',
      pagination: 3,
    );
    model.federationSummary = FederationSummary.fromJson({
      'enabled': true,
      'instance_key_hash': localKey,
    });
    model.federationPeers = [trustedPeer];
  }

  final Identity identity;
  late final AppModel model;
  final local = InstanceRecord(
    url: devInstanceUrl,
    userUuid: _inputUser,
    token: 'input-session',
    active: true,
  );
  final remote = InstanceRecord(
    url: canonicalInstanceUrl(trustedPeer.url),
    userUuid: _outputUser,
    token: 'output-session',
  );
  final requests = <http.Request>[];
  Iterable<String> get routes => requests.map((r) => r.route);
  final summary = {'enabled': true, 'instance_key_hash': remoteKey};
  final input = {
    'uuid': inputIo,
    'type': 'Input',
    'unit_uuid': inputUnit,
    'creator_uuid': _inputUser,
  };
  final output = {
    'uuid': outputIo,
    'type': 'Output',
    'unit_uuid': outputUnit,
    'creator_uuid': _outputUser,
    'topic_name': 'Temperature',
  };
  late final payload = {
    'proposal_uuid': proposalId,
    'input': {
      'instance_key_hash': localKey,
      'owner_key_hash': identity.hashPublicKey,
      'unit_uuid': inputUnit,
      'unit_io_uuid': inputIo,
    },
    'output': {
      'instance_key_hash': remoteKey,
      'owner_key_hash': identity.hashPublicKey,
      'unit_uuid': outputUnit,
      'unit_io_uuid': outputIo,
    },
  };
  String get wire => ' ${jsonEncode(payload)}\n';

  Future<http.Response> _serve(http.Request request) async {
    requests.add(request);
    final isLocal =
        request.route == 'GET /unit-io/$inputIo' ||
        request.route == 'GET /federation/links' ||
        request.route == 'GET /units' &&
            request.url.queryParameters['creator_uuid'] == _inputUser;
    expect(request.url.origin, originOf(isLocal ? local.url : remote.url));
    expect(
      request.headers['x-auth-token'],
      isLocal ? 'input-session' : 'output-session',
    );
    expect(request.followRedirects, isFalse);
    final data = switch (request.route) {
      'GET /unit-io/$inputIo' => input,
      'GET /federation/summary' => summary,
      'GET /federation/links' => {'count': 0, 'links': []},
      'GET /units' when isLocal => {
        'count': 1,
        'units': [
          {
            'uuid': inputUnit,
            'name': 'Local display',
            'creator_uuid': _inputUser,
            'unit_ios': [
              {...input, 'topic_name': 'Display temperature'},
            ],
          },
        ],
      },
      'GET /units' => {
        'count': 4,
        'units': [
          {
            'uuid': outputUnit,
            'name': 'Remote sensor',
            'creator_uuid': _outputUser,
            'unit_ios': [output],
          },
        ],
      },
      'POST /federation/links/prepare' => {'payload': wire},
      'POST /federation/links' => {},
      _ => fail('Unexpected ${request.route}'),
    };
    return http.Response(jsonEncode(data), 200);
  }

  Future<RemoteOutputProposal> prepare() => model.prepareRemoteOutput(
    trustedPeer,
    unit: outputUnit,
    output: outputIo,
    inputUnit: inputUnit,
    input: inputIo,
  );
}

void main() {
  final identity = Identity.generate();
  late _Pair pair;
  setUp(() => pair = _Pair(identity));

  testWidgets(
    'a remote output signs at its origin, then returns to local proposals',
    (tester) async {
      await tester.pumpWidget(
        AppScope(
          model: pair.model,
          child: const MaterialApp(home: Scaffold(body: LinksPage())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.click(find.byKey(const ValueKey('links-create')));
      await tester.click(find.text('Внешняя'));
      for (final id in [
        'link-remote-output',
        'link-peer:$peerId',
        'connection-unit:$outputUnit',
        'connection-topic:$outputIo',
        'connection-unit:$inputUnit',
        'connection-topic:$inputIo',
        'link-submit',
      ]) {
        await tester.click(find.byKey(ValueKey(id)));
      }
      expect(find.text('Подписать и отправить'), findsOneWidget);
      expect(pair.routes, isNot(contains('POST /federation/links')));
      await tester.click(find.byKey(const ValueKey('link-submit')));
      expect(
        pair.routes.where((r) => r == 'POST /federation/links'),
        hasLength(1),
      );
      expect(pair.requests.last.url.queryParameters['status'], 'Pending');
      expect(pair.model.target, same(pair.local));
    },
  );

  test('only already signed-in, trusted peers can supply an output', () {
    final model = pair.model;
    expect(model.outputSession(trustedPeer), same(pair.remote));
    for (final peer in [
      PeerHead(uuid: peerId, url: '', keyHash: remoteKey, trust: 'Trust'),
      PeerHead(
        uuid: peerId,
        url: devInstanceUrl,
        keyHash: remoteKey,
        trust: 'Trust',
      ),
      PeerHead(
        uuid: peerId,
        url: trustedPeer.url,
        keyHash: localKey,
        trust: 'Trust',
      ),
      PeerHead(
        uuid: peerId,
        url: trustedPeer.url,
        keyHash: remoteKey,
        trust: 'New',
      ),
    ]) {
      expect(model.outputSession(peer), isNull);
    }
    pair.remote.token = null;
    expect(model.outputSession(trustedPeer), isNull);
    pair.remote.token = 'output-session';
    model.vault.secretKey = null;
    expect(model.outputSession(trustedPeer), isNull);
    expect(pair.requests, isEmpty);
  });

  test(
    'the output instance lists its own outputs with topics and pagination',
    () async {
      final result = await pair.model.outputUnits(
        trustedPeer,
        search: 'Sensor',
        offset: 3,
        limit: 10,
      );
      expect(result.count, 4);
      expect(result.units.single.ios.single.topic, 'Temperature');
      expect(pair.requests.last.url.queryParameters, {
        'unit_io_type': 'Output',
        'is_include_output_unit_ios': 'true',
        'creator_uuid': _outputUser,
        'search_string': 'Sensor',
        'order_by_unit_name': 'asc',
        'offset': '3',
        'limit': '3',
      });
      expect(pair.model.target, same(pair.local));
    },
  );

  test(
    'disabled federation, a new key and foreign topics block selection',
    () async {
      Future<void> rejected() => expectLater(
        pair.model.outputUnits(trustedPeer, search: '', offset: 0, limit: 1),
        throwsA(invalidContract),
      );
      pair.summary['enabled'] = false;
      await rejected();
      pair.summary['enabled'] = true;
      pair.summary['instance_key_hash'] = '8' * 64;
      await rejected();
      pair.summary['instance_key_hash'] = remoteKey;
      expect(pair.routes, isNot(contains('GET /units')));
      pair.output['creator_uuid'] = _inputUser;
      await rejected();
    },
  );

  test('only the output instance gets the exact reviewed proposal and its signature', () async {
    final reviewed = await pair.prepare();
    expect(pair.requests.last.json, {
      'output_uuid': outputIo,
      'input': pair.payload['input'],
    });
    await pair.model.proposeRemoteOutput(trustedPeer, reviewed);
    expect(pair.model.target, same(pair.local));
    expect(pair.requests.last.route, 'POST /federation/links');
    final body = pair.requests.last.json;
    expect(body['payload'], pair.wire);
    Connection.fromJson({
      ...proposal(incoming: true),
      'payload': body['payload'],
      'output_signature': body['signature'],
      'output_public_key': identity.publicKeyBase64,
    }).verifyProposal(localKey, identity.hashPublicKey);
  });

  test('foreign inputs and altered proposals cannot be signed', () async {
    pair.input['creator_uuid'] = _outputUser;
    await expectLater(pair.prepare(), throwsA(invalidContract));
    expect(pair.routes, ['GET /unit-io/$inputIo']);
    pair.input['creator_uuid'] = _inputUser;
    (pair.payload['output'] as Map)['unit_io_uuid'] = inputIo;
    await expectLater(pair.prepare(), throwsA(invalidContract));
    expect(pair.routes, isNot(contains('POST /federation/links')));
  });

  test('revoked trust or a different key invalidates the review', () async {
    final reviewed = await pair.prepare();
    final sent = pair.requests.length;
    pair.model.federationPeers = [];
    await expectLater(
      pair.model.proposeRemoteOutput(trustedPeer, reviewed),
      throwsA(invalidContract),
    );
    pair.model.federationPeers = [trustedPeer];
    pair.model.vault.publicKey = Identity.generate().publicKeyBase64;
    await expectLater(
      pair.model.proposeRemoteOutput(trustedPeer, reviewed),
      throwsA(invalidContract),
    );
    expect(pair.requests, hasLength(sent));
  });

  test('session changes cancel preparation, review and signing', () async {
    final preparing = pair.prepare();
    pair.local.token = 'replaced';
    await expectLater(preparing, throwsA(invalidContract));
    pair.local.token = 'input-session';
    final reviewed = await pair.prepare();
    pair.remote.token = 'replaced';
    await expectLater(
      pair.model.proposeRemoteOutput(trustedPeer, reviewed),
      throwsA(invalidContract),
    );
    pair.remote.token = 'output-session';
    final sending = pair.model.proposeRemoteOutput(trustedPeer, reviewed);
    pair.local.token = 'changed';
    await expectLater(sending, throwsA(invalidContract));
    expect(pair.routes, isNot(contains('POST /federation/links')));
  });
}
