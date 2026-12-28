import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

final localKey = '1a' * 32;
final remoteKey = '2b' * 32;
const outputUnit = '811a5133-3dc9-4c1d-8cf9-d41b47c9e6d9';
const inputUnit = '43012de5-2c71-4560-897d-39bcad19d50e';
const outputIo = 'c0d34df0-f8ea-4fef-9137-84f3efc75401';
const inputIo = '1653d482-dc9e-4009-b6f6-b6f55d11bfde';
const proposalId = 'e40246d1-1912-47cd-beb7-ab41059b9d1c';
const peerId = '19e7f295-4ca9-4cf3-9fed-c464ee6f4132';
final trustedPeer = PeerHead(
  uuid: peerId,
  url: 'https://other.example',
  trust: 'Trust',
  keyHash: remoteKey,
);
final source = (
  instance: localKey,
  unit: outputUnit,
  io: outputIo,
  owner: 'c3' * 32,
);
final destination = (
  instance: remoteKey,
  unit: inputUnit,
  io: inputIo,
  owner: 'd4' * 32,
);
const internalLink = {
  'uuid': 'local',
  'type': 'Internal',
  'status': 'Active',
  'output_unit_uuid': outputUnit,
  'output_uuid': outputIo,
  'input_unit_uuid': inputUnit,
  'input_uuid': inputIo,
};

Map<String, Object?> proposal({
  bool incoming = false,
  bool external = true,
  String status = 'Pending',
  Identity? sender,
  Identity? receiver,
}) {
  final output = (
    instance: external && incoming ? remoteKey : localKey,
    owner: sender?.hashPublicKey ?? source.owner,
    unit: outputUnit,
    io: outputIo,
  );
  final input = (
    instance: external && !incoming ? remoteKey : localKey,
    owner: receiver?.hashPublicKey ?? destination.owner,
    unit: inputUnit,
    io: inputIo,
  );
  final payload = jsonEncode({
    'proposal_uuid': proposalId,
    'input': input.toJson(),
    'output': output.toJson(),
  });
  return {
    ...internalLink,
    'uuid': 'signed',
    'type': external ? 'External' : 'Internal',
    'proposal_uuid': proposalId,
    'direction': incoming ? 'Input' : 'Output',
    'status': status,
    'payload': payload,
    if (sender != null) ...{
      'output_public_key': sender.publicKeyBase64,
      'output_signature': base64Encode(sender.signChallenge(payload)),
    },
  };
}

extension RecordedRequest on http.Request {
  String get route => '$method ${url.path.substring(apiV1Path.length)}';
  Map<String, dynamic> get json => jsonDecode(body) as Map<String, dynamic>;
}

/// The real client, with only the HTTP transport and file picker replaced.
class FederationFixture {
  FederationFixture({
    Identity? identity,
    String role = 'User',
    bool enabled = true,
    int limit = 50,
    KeyFilePort? files,
  }) {
    model = AppModel(
      client: MockClient(_serve),
      store: MemoryVaultStore(),
      files: files ?? MemoryKeyFilePort(),
    );
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        userUuid: 'me',
        token: 'my-session',
        role: role,
        active: true,
      ),
    );
    model.vault.language = 'en';
    model.vault.publicKey = identity?.publicKeyBase64;
    model.vault.secretKey = identity?.secretKeyBase64;
    model.portraits[devInstanceUrl] = InstancePortrait(
      url: devInstanceUrl,
      version: '1.7.0',
      federation: enabled,
      pagination: limit,
    );
    model.federationSummary = FederationSummary.fromJson({
      'instance_key_hash': localKey,
      'enabled': enabled,
    });
    model.federationPeers = [trustedPeer];
    addTearDown(() {
      model.dispose();
      // Check here too, since an error inside a widget's request may be caught
      // and converted to inline feedback.
      expect(unexpected, isEmpty);
      for (final request in requests) {
        expect(request.url.origin, originOf(devInstanceUrl));
        expect(request.headers['x-auth-token'], 'my-session');
        expect(request.followRedirects, isFalse);
        expect(request.url.query, isNot(contains('my-session')));
      }
    });
  }

  late final AppModel model;
  final requests = <http.Request>[];
  final unexpected = <String>[];
  final replies = <String, FutureOr<Object?> Function(http.Request)>{};
  Iterable<String> get routes => requests.map((r) => r.route);

  Future<http.Response> _serve(http.Request request) async {
    requests.add(request);
    final handler = replies[request.route];
    if (handler == null) {
      unexpected.add(request.route);
      return http.Response('', 404);
    }
    final data = await handler(request);
    if (data is http.Response) return data;
    if (data == null) return http.Response('', 204);
    return http.Response(
      jsonEncode(data),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  void stubRefresh() {
    replies['GET /federation/summary'] = (_) => {
      'instance_key_hash': localKey,
      'enabled': true,
    };
    replies['GET /peers'] = (_) => {'count': 0, 'peers': []};
  }

  Widget screen(Widget child) => AppScope(
    model: model,
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

extension FederationSteps on WidgetTester {
  Future<void> click(Finder finder) async {
    await ensureVisible(finder);
    await tap(finder);
    await pumpAndSettle();
  }
}
