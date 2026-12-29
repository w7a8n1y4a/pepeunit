import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/features/federation/links_page.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pqcrypto/pqcrypto.dart';

import 'federation_fixture.dart';

void main() {
  final inputOwner = Identity.generate(), outputOwner = Identity.generate();
  final output = (
    instance: remoteKey,
    owner: outputOwner.hashPublicKey,
    unit: outputUnit,
    io: outputIo,
  );
  final input = (
    instance: localKey,
    owner: inputOwner.hashPublicKey,
    unit: inputUnit,
    io: inputIo,
  );
  final fields = {
    'proposal_uuid': proposalId,
    'output': output.toJson(),
    'input': input.toJson(),
    'initiator': 'Input',
  };
  final wire = ' ${jsonEncode(fields)}\n';
  final atOutput = jsonEncode({
    ...fields,
    'input': {...input.toJson(), 'instance_key_hash': remoteKey},
    'output': {...output.toJson(), 'instance_key_hash': localKey},
  });
  final pending = {
    ...proposal(incoming: true),
    'payload': wire,
    'input_public_key': inputOwner.publicKeyBase64,
    'input_signature': base64Encode(inputOwner.signChallenge(wire)),
    'output_public_key': '',
    'output_signature': '',
    'output_unit_name': 'Remote sensor',
    'input_unit_name': 'Local display',
  };
  final rejected = throwsA(invalidContract);
  const links = '/federation/links';

  testWidgets('a gateway exposes public outputs without a remote session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = FederationFixture(identity: inputOwner);
    final model = fixture.model;
    final local = model.target;
    model.federationPeers = [
      PeerHead(
        uuid: peerId,
        url: '',
        trust: 'Trust',
        keyHash: remoteKey,
        relays: ['3c' * 32],
      ),
    ];
    var sent = false;
    fixture.replies['GET $links'] = (_) => {
      'count': sent ? 1 : 0,
      'links': [if (sent) pending],
    };
    fixture.replies['GET /units'] = (_) => {
      'count': 1,
      'units': [
        {
          'uuid': inputUnit,
          'name': 'Local display',
          'creator_uuid': 'me',
          'unit_ios': [
            {
              'uuid': inputIo,
              'type': 'Input',
              'unit_uuid': inputUnit,
              'creator_uuid': 'me',
              'topic_name': 'Display temperature',
            },
          ],
        },
      ],
    };
    fixture.replies['POST /federation/$peerId/search-units'] = (_) => {
      'count': 1,
      'units': [
        {'uuid': outputUnit, 'name': 'Remote sensor'},
      ],
    };
    fixture.replies['POST /federation/$peerId/list-unit-io'] = (_) => {
      'owner_key_hash': output.owner,
      'unit_ios': [
        {'uuid': outputIo, 'type': 'Output', 'name': 'Temperature'},
        {'uuid': inputIo, 'type': 'Input', 'name': 'Wrong direction'},
      ],
    };
    fixture.replies['POST $links/prepare'] = (_) => {'payload': wire};
    fixture.replies['POST $links'] = (_) {
      sent = true;
      return {};
    };

    await tester.pumpWidget(fixture.screen(const LinksPage()));
    await tester.pumpAndSettle();
    await tester.click(find.byKey(const ValueKey('links-create')));
    await tester.click(find.text('External'));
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
      expect(find.text('Wrong direction'), findsNothing);
      expect(find.byKey(const ValueKey('link-input-all')), findsNothing);
    }
    expect(sent, isFalse);
    expect(
      find.textContaining('when the output owner accepts'),
      findsOneWidget,
    );
    expect(find.text('Proposed by the input owner'), findsOneWidget);
    expect(fixture.requests.last.json, {
      'input_uuid': inputIo,
      'output': output.toJson(),
    });
    final localUnits = fixture.requests.lastWhere(
      (r) => r.route == 'GET /units',
    );
    expect(localUnits.url.queryParameters['creator_uuid'], 'me');
    expect(localUnits.url.queryParametersAll['unit_io_type'], ['Input']);
    final search = fixture.requests.singleWhere(
      (r) => r.route.endsWith('/search-units'),
    );
    expect(search.json.containsKey('creator_uuid'), isFalse);
    final topics = fixture.requests.singleWhere(
      (r) => r.route.endsWith('/list-unit-io'),
    );
    expect(topics.json, {'unit_uuid': outputUnit});

    await tester.click(find.byKey(const ValueKey('link-submit')));
    final post = fixture.requests.singleWhere((r) => r.route == 'POST $links');
    expect(post.json['payload'], wire);
    Connection.fromJson({
      ...pending,
      'direction': 'Output',
      'input_signature': post.json['signature'],
    }).verifyProposal(remoteKey, outputOwner.hashPublicKey);
    expect(fixture.requests.last.url.queryParameters['status'], 'Pending');
    expect(find.byTooltip('Resend'), findsOneWidget);
    expect(find.byTooltip('Review and accept'), findsNothing);
    expect(model.target, same(local));
    expect(model.vault.instances, hasLength(1));
  });

  testWidgets(
    'the output owner accepts using the exact payload signed by the input owner',
    (tester) async {
      final fixture = FederationFixture(identity: outputOwner);
      final row = {
        ...pending,
        'direction': 'Output',
        'payload': atOutput,
        'input_signature': base64Encode(inputOwner.signChallenge(atOutput)),
      };
      var accepted = false;
      fixture.replies['GET $links'] = (_) => {
        'count': accepted ? 0 : 1,
        'links': [if (!accepted) row],
      };
      fixture.replies['POST $links/signed/accept'] = (_) {
        accepted = true;
        return {};
      };
      await tester.pumpWidget(
        fixture.screen(const LinksPage(status: 'Pending')),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Resend'), findsNothing);
      await tester.click(find.byTooltip('Review and accept'));
      expect(accepted, isFalse);
      expect(find.text('Proposed by the input owner'), findsOneWidget);
      await tester.click(find.text('Sign and accept'));
      final post = fixture.requests.singleWhere(
        (r) => r.route.endsWith('/accept'),
      );
      expect(
        MlDsa.verify(
          outputOwner.publicKey,
          utf8.encode(atOutput),
          base64Decode(post.json['signature'] as String),
          Identity.params,
        ),
        isTrue,
      );
      expect(accepted, isTrue);
    },
  );

  test(
    'delivery follows the last signer, independently of message direction',
    () async {
      for (final localInput in [true, false]) {
        final fixture = FederationFixture(
          identity: localInput ? inputOwner : outputOwner,
        );
        const resend = 'POST $links/signed/send';
        fixture.replies[resend] = (_) => {};
        final payload = localInput ? wire : atOutput;
        for (final waiting in [true, false]) {
          final row = Connection.fromJson({
            ...pending,
            'payload': payload,
            'input_signature': base64Encode(inputOwner.signChallenge(payload)),
            if (!waiting) ...{
              'output_public_key': outputOwner.publicKeyBase64,
              'output_signature': base64Encode(
                outputOwner.signChallenge(payload),
              ),
            },
            'direction': localInput ? 'Input' : 'Output',
            'status': waiting ? 'Pending' : 'Active',
          });
          expect(row.incoming, localInput);
          expect(row.canAccept, waiting && !localInput);
          expect(row.canSend, waiting == localInput);
          if (row.canSend) {
            await fixture.model.sendConnection(row);
          } else {
            await expectLater(fixture.model.sendConnection(row), rejected);
          }
        }
        expect(fixture.routes, [resend]);
      }
    },
  );

  test('only the input owner can sign the original proposal', () async {
    final row = {...pending, 'direction': 'Output'};
    final link = Connection.fromJson(row);
    link.verifyProposal(remoteKey, output.owner);
    expect(() => link.verifyProposal(localKey, output.owner), rejected);
    expect(() => link.verifyProposal(remoteKey, input.owner), rejected);
    await expectLater(
      link.contract!.sign(inputOwner, accepting: true),
      rejected,
    );
    await expectLater(
      link.contract!.sign(outputOwner, accepting: false),
      rejected,
    );
    for (final change in [
      {'input_public_key': outputOwner.publicKeyBase64},
      {'input_signature': base64Encode(inputOwner.signChallenge('changed'))},
      {'output_public_key': outputOwner.publicKeyBase64},
      {'output_signature': pending['input_signature']},
      {
        'output_public_key': pending['input_public_key'],
        'input_public_key': '',
      },
      {'output_signature': pending['input_signature'], 'input_signature': ''},
      {'payload': '$wire '},
      {'direction': 'Input'},
    ]) {
      final bad = Connection.fromJson({...row, ...change});
      expect(() => bad.verifyProposal(remoteKey, output.owner), rejected);
    }
  });

  test('prepare pins the local input and the selected output and rejects a different initiator', () async {
    final fixture = FederationFixture(identity: inputOwner);
    for (final body in [
      Map.of(fields)..remove('initiator'),
      {
        ...fields,
        'output': {...output.toJson(), 'owner_key_hash': input.owner},
      },
      {
        ...fields,
        'input': {...input.toJson(), 'owner_key_hash': output.owner},
      },
      {
        ...fields,
        'input': {...input.toJson(), 'unit_io_uuid': outputIo},
      },
      {
        ...fields,
        'output': {...output.toJson(), 'unit_io_uuid': inputIo},
      },
    ]) {
      fixture.replies['POST $links/prepare'] = (_) => {
        'payload': jsonEncode(body),
      };
      await expectLater(
        fixture.model.prepareContract(
          inputUnit,
          inputIo,
          output,
          fromInput: true,
        ),
        rejected,
      );
    }
    expect(fixture.routes, everyElement('POST $links/prepare'));
  });

  test('session or trust changes cancel the local request', () async {
    final fixture = FederationFixture(identity: inputOwner);
    final model = fixture.model;
    fixture.replies['POST $links/prepare'] = (_) => {'payload': wire};
    Future<LinkContract> prepare() =>
        model.prepareContract(inputUnit, inputIo, output, fromInput: true);
    final preparing = prepare();
    model.target!.token = 'changed';
    await expectLater(preparing, rejected);
    model.target!.token = 'my-session';
    final contract = await prepare();
    model.federationPeers = [];
    await expectLater(model.proposeConnection(contract, output), rejected);
    await expectLater(prepare(), rejected);
    model.federationPeers = [trustedPeer];
    final sending = model.proposeConnection(contract, output);
    model.target!.token = 'changed';
    await expectLater(sending, rejected);
    expect(fixture.routes, ['POST $links/prepare', 'POST $links/prepare']);
  });
}
