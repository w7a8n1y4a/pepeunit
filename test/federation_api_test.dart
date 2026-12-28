import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

import 'federation_fixture.dart';

void main() {
  test('directory filters are paged at the instance limit and keep only relevant fields', () async {
    final fixture = FederationFixture(limit: 3);
    final model = fixture.model;
    fixture.replies['POST /federation/$peerId/search-users'] = (_) => {
      'count': 12,
      'users': [
        {'uuid': proposalId, 'hash_public_key': source.owner, 'image_bin': '!'},
        {
          'uuid': inputUnit,
          'login': 'Женя',
          'hash_public_key': destination.owner,
          'image_bin': 'AQID',
        },
      ],
    };
    fixture.replies['POST /federation/$peerId/search-units'] = (_) => {
      'count': 1,
      'units': [
        {
          'uuid': inputUnit,
          'name': 'Реле',
          'repo_name': 'relay',
          'is_offline': true,
        },
      ],
    };
    fixture.replies['POST /federation/$peerId/list-unit-io'] = (_) => {
      'unit_ios': [],
    };
    final people = await model.peerUsers(peerId, source.owner.toUpperCase(), 6);
    expect(people.count, 12);
    expect(people.rows.first.label, shortFingerprint(source.owner));
    expect(people.rows.first.image, isNull);
    expect(people.rows.last.label, 'Женя');
    expect(people.rows.last.image, [1, 2, 3]);
    expect(fixture.requests.last.json, {
      'hash_public_key': source.owner,
      'limit': 3,
      'offset': 6,
    });
    final units = await model.peerUnits(
      peerId,
      inputIo,
      0,
      byIo: true,
      creator: proposalId,
      repository: 'https://forge.example/team/relay.git',
    );
    expect(units.rows.single.offline, isTrue);
    expect(units.rows.single.repo, 'relay');
    expect(units.rows.single.name, 'Реле');
    expect(fixture.requests.last.json, {
      'unit_io_uuids': [inputIo],
      'creator_uuid': proposalId,
      'repository_url': 'https://forge.example/team/relay.git',
      'limit': 3,
      'offset': 0,
    });
    final topics = await model.peerTopics(peerId, inputUnit);
    expect(topics.owner, isEmpty);
    expect(topics.topics, isEmpty);
    expect(fixture.requests.last.json, {'unit_uuid': inputUnit});
    expect(
      directoryFilter(
        'https://other.example/people?uuid=$proposalId',
        user: true,
      ),
      {
        'uuids': [proposalId],
      },
    );
  });

  test('peer registration, manual scan and deletion use separate roles and a bare address', () async {
    final fixture = FederationFixture()..stubRefresh();
    final model = fixture.model;
    final route = 'POST /peers/$peerId/scan';
    fixture.replies['POST /peers'] = (_) => {};
    fixture.replies[route] = (_) => null;
    fixture.replies['DELETE /peers/$peerId'] = (_) => null;
    await expectLater(model.managePeer(trustedPeer), throwsStateError);
    await expectLater(model.trackInstance(trustedPeer.url), throwsStateError);
    expect(fixture.requests, isEmpty);
    model.target!.role = 'Admin';
    await model.trackInstance('${trustedPeer.url}$instancePath');
    expect(fixture.requests.first.json, {'url': trustedPeer.url});
    await model.managePeer(trustedPeer);
    await expectLater(
      model.managePeer(trustedPeer, delete: true),
      throwsStateError,
    );
    model.target!.role = 'Owner';
    await model.managePeer(trustedPeer, delete: true);
    expect(fixture.routes.where((r) => !r.startsWith('GET')), [
      'POST /peers',
      route,
      'DELETE /peers/$peerId',
    ]);
  });

  test(
    'single and bulk polls refresh trusted cards and totals after completion',
    () async {
      final fixture = FederationFixture(role: 'Owner');
      final model = fixture.model;
      model.portraits[mainInstanceUrl] = const InstancePortrait(
        url: mainInstanceUrl,
        version: '1.6.1',
        units: 3,
      );
      var units = 42;
      fixture.replies['GET /federation/summary'] = (_) => {
        'instance_key_hash': localKey,
        'enabled': true,
        'unit_count': units + 8,
      };
      fixture.replies['GET /peers'] = (_) => {
        'total_count': 1,
        'peers': [
          {
            'uuid': peerId,
            'url': originOf(mainInstanceUrl),
            'trust_status': 'Trust',
            'instance_key_hash': remoteKey,
            'state': {
              'instance': {'version': '1.7.1'},
              'state': {'unit_count': units},
              'image_bin': 'AQID',
            },
          },
        ],
      };
      for (final single in [true, false]) {
        final path = single ? 'POST /peers/$peerId/scan' : 'POST /peers/scan';
        final started = Completer<void>();
        final done = Completer<void>();
        fixture.replies[path] = (request) async {
          expect(request.url.queryParameters, {'wait': 'true'});
          started.complete();
          await done.future;
          return null;
        };
        final previous = model.portraitOf(mainInstanceUrl);
        final index = fixture.requests.length;
        final poll = single ? model.managePeer(trustedPeer) : model.scanAll();
        await started.future;
        expect(fixture.routes.skip(index), [path]);
        expect(model.portraitOf(mainInstanceUrl), same(previous));
        done.complete();
        await poll;
        expect(
          fixture.routes.skip(index + 1),
          unorderedEquals(['GET /peers', 'GET /federation/summary']),
        );
        expect(model.federationScanPending, isFalse);
        expect(model.federationSummary?.units, units + 8);
        expect(model.peerById(peerId)?.portrait?.units, units);
        expect(model.portraitOf(mainInstanceUrl)?.units, units);
        expect(model.iconOf(mainInstanceUrl), [1, 2, 3]);
        units++;
      }
    },
  );

  test('peer selection respects trust, role and local identity', () async {
    final fixture = FederationFixture();
    final model = fixture.model;
    model.federationPeers = [
      trustedPeer,
      PeerHead(
        uuid: 'self',
        url: devInstanceUrl,
        trust: 'Trust',
        keyHash: localKey,
      ),
      PeerHead(
        uuid: 'blocked',
        url: 'https://disabled.example',
        trust: 'Blocked',
        keyHash: 'd' * 64,
      ),
      PeerHead(
        uuid: 'noUrl',
        url: '',
        trust: 'Trust',
        keyHash: 'a' * 64,
        portrait: const InstancePortrait(url: '', name: 'Lab 42'),
      ),
      const PeerHead(
        uuid: 'bad',
        url: 'ftp://example.org',
        trust: 'Trust',
        keyHash: 'unusable',
      ),
    ];
    expect(model.trustedInstances.map((p) => p.uuid), [peerId, 'noUrl']);
    expect(model.directoryPeers('42  LOCAL Lab').single.uuid, 'noUrl');
    expect(model.directoryPeers('other').single.uuid, peerId);
    expect(model.directoryPeers('other', moderation: true).single.uuid, peerId);
    expect(model.directoryPeers('disabled', moderation: true), isEmpty);
    model.target!.role = 'Admin';
    expect(
      model.directoryPeers('disabled', moderation: true).single.uuid,
      'blocked',
    );
    await expectLater(
      model.moderatePeer(trustedPeer, 'Pending'),
      throwsStateError,
    );
    model.target!.role = 'Owner';
    model.federationPeers = [
      PeerHead(
        uuid: peerId,
        url: trustedPeer.url,
        trust: 'Pending',
        keyHash: 'f' * 64,
      ),
    ];
    await expectLater(
      model.moderatePeer(trustedPeer, 'Trust'),
      throwsA(invalidContract),
    );
    expect(fixture.requests, isEmpty);
  });

  test(
    'one failed page cannot replace the last complete directory or totals',
    () async {
      final fixture = FederationFixture(limit: 2)..stubRefresh();
      final model = fixture.model;
      final cached = model.federationSummary;
      fixture.replies['GET /peers'] = (r) =>
          r.url.queryParameters['offset'] == '0'
          ? {
              'count': 2,
              'peers': [
                {'uuid': 'partial', 'url': '', 'trust_status': 'New'},
              ],
            }
          : http.Response('unavailable', 503);
      await model.refreshFederation();
      expect(model.federationSummary, same(cached));
      expect(model.federationPeers.single, same(trustedPeer));
      expect(model.moderationBusy, isFalse);
      expect(model.moderationFailure, contains('503'));
      expect(
        fixture.requests
            .where((r) => r.route == 'GET /peers')
            .map((r) => r.url.queryParameters),
        [
          {'offset': '0', 'limit': '2'},
          {'offset': '1', 'limit': '2'},
        ],
      );
      fixture.stubRefresh();
      await model.refreshFederation();
      expect(model.moderationFailure, isNull);
      expect(model.federationPeers, isEmpty);
    },
  );

  test('a late response cannot overwrite a newer sync or repopulate the directory after sign-out', () async {
    final fixture = FederationFixture()..stubRefresh();
    final model = fixture.model;
    for (final signOut in [false, true]) {
      final first = Completer<void>(), release = Completer<void>();
      fixture.replies['GET /federation/summary'] = (_) async {
        first.complete();
        await release.future;
        return {'instance_key_hash': localKey, 'total_count': 999};
      };
      final old = model.refreshFederation();
      await first.future;
      expect(model.moderationBusy, isTrue);
      if (signOut) {
        await model.signOut();
      } else {
        fixture.stubRefresh();
        await model.refreshFederation();
      }
      release.complete();
      await old;
      expect(model.moderationBusy, isFalse);
      expect(model.federationSummary?.total, signOut ? null : 0);
    }
  });

  test(
    'a guest cannot read directories or mutate links, even from a stale dialog',
    () async {
      final fixture = FederationFixture(role: 'Owner');
      final model = fixture.model;
      final connection = Connection.fromJson(proposal());
      await model.signOut();
      await model.refreshFederation();
      for (final request in [
        () => model.peerUsers(peerId, '', 0),
        () => model.peerUnits(peerId, '', 0),
        () => model.peerTopics(peerId, inputUnit),
        () => model.connections(offset: 0, limit: 10),
        () => model.sendConnection(connection),
        () => model.removeConnection(connection),
        () => model.managePeer(trustedPeer),
      ]) {
        await expectLater(Future.sync(request), throwsStateError);
      }
      expect(model.directoryPeers('', moderation: true), isEmpty);
      expect(fixture.requests, isEmpty);
    },
  );

  test('an old origin only needs one directory capability check', () async {
    final fixture = FederationFixture();
    final route = '/$peerId/search-users';
    fixture.replies['POST /federation$route'] = (_) => http.Response('', 404);
    fixture.replies['POST /peers$route'] = (_) => {'users': []};
    await fixture.model.peerUsers(peerId, 'alex', 0);
    await fixture.model.peerUsers(peerId, 'bob', 0);
    expect(fixture.routes, [
      'POST /federation$route',
      'POST /peers$route',
      'POST /peers$route',
    ]);
  });

  test('domain and auth failures never retry via a legacy path', () async {
    final fixture = FederationFixture();
    for (final status in [401, 403, 404, 422, 503]) {
      fixture.replies['POST /federation/$peerId/search-users'] = (_) =>
          http.Response(jsonEncode({'error_code': 999999}), status);
      await expectLater(
        fixture.model.peerUsers(peerId, 'alex', 0),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', status)),
      );
    }
    expect(fixture.requests, hasLength(5));
  });

  test('privileged requests never follow a redirect to a peer', () async {
    final fixture = FederationFixture();
    fixture.replies['POST /federation/$peerId/search-users'] = (_) =>
        http.Response(
          jsonEncode({}),
          307,
          headers: {'location': trustedPeer.url},
        );
    await expectLater(
      fixture.model.peerUsers(peerId, 'alex', 0),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 307)),
    );
    expect(fixture.requests, hasLength(1));
  });
}
