import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/federation/contract.dart';
import 'package:pepeunit_client/locale/failure.dart';

import 'federation_fixture.dart';

void main() {
  final base = proposal();
  final payload = base['payload'] as String;
  final fields = jsonDecode(payload) as Map<String, dynamic>;
  final rejected = throwsA(invalidContract);

  test(
    'the payload byte limit includes whitespace and valid bytes are preserved',
    () {
      final atLimit = payload.padRight(4096);
      final contract = LinkContract.parse(atLimit);
      expect(contract.payload, atLimit);
      expect(contract.output, source);
      expect(contract.input, destination);
      expect(() => LinkContract.parse('$atLimit '), rejected);
    },
  );

  test(
    'contracts reject incomplete, extended or non-canonical endpoint data',
    () {
      for (final raw in [
        '{',
        'null',
        '[]',
        for (final initiator in ['Output', 'input', '', null, 1])
          jsonEncode({...fields, 'initiator': initiator}),
        jsonEncode({...fields, 'initiator': 'Input', 'extra': true}),
        jsonEncode({
          ...fields,
          'initiator': 'Input',
          'input': {...destination.toJson(), 'instance_key_hash': localKey},
        }),
        jsonEncode({...fields, 'extra': true}),
        jsonEncode({...fields, 'proposal_uuid': 0}),
        jsonEncode({
          ...fields,
          'proposal_uuid': '00000000-0000-0000-0000-000000000000',
        }),
        jsonEncode({...fields, 'input': null}),
        jsonEncode({
          ...fields,
          'input': {...destination.toJson(), 'extra': false},
        }),
      ]) {
        expect(() => LinkContract.parse(raw), rejected, reason: raw);
      }
      for (final side in ['output', 'input']) {
        for (final (key, bad) in <(String, Object?)>[
          ('unit_uuid', 'https://other.example/units/$inputUnit'),
          ('unit_io_uuid', inputIo.toUpperCase()),
          ('unit_io_uuid', null),
          ('owner_key_hash', ''),
          ('owner_key_hash', 'f' * 63),
          ('owner_key_hash', destination.owner.toUpperCase()),
          ('instance_key_hash', 'z' * 64),
          ('instance_key_hash', localKey.toUpperCase()),
        ]) {
          final endpoint = fields[side] as Map<String, dynamic>;
          final raw = jsonEncode({
            ...fields,
            side: {...endpoint, key: bad},
          });
          expect(
            () => LinkContract.parse(raw),
            rejected,
            reason: '$side.$key = $bad',
          );
        }
      }
      // One account's own local links use the unsigned internal link API.
      final sameOwner = {
        ...destination.toJson(),
        'instance_key_hash': localKey,
        'owner_key_hash': source.owner,
      };
      expect(
        () => LinkContract.parse(jsonEncode({...fields, 'input': sameOwner})),
        rejected,
      );
    },
  );

  test(
    'list metadata cannot replace the proposal, direction or either endpoint',
    () {
      for (final (field, wrong) in <(String, Object?)>[
        ('type', 'Internal'),
        ('proposal_uuid', inputUnit),
        ('direction', 'Unknown'),
        ('input_uuid', outputIo),
        ('output_uuid', inputIo),
        ('input_unit_uuid', outputUnit),
        ('output_unit_uuid', inputUnit),
        ('payload', null),
      ]) {
        expect(
          () => Connection.fromJson({...base, field: wrong}),
          rejected,
          reason: field,
        );
      }
      expect(
        () => Connection.fromJson({...internalLink, 'status': 'Pending'}),
        rejected,
      );
      final contract = LinkContract.parse(payload);
      expect(() => contract.checkEndpoints(destination, source), rejected);
    },
  );

  test('only an incoming pending offer is accepted, only the last sender can repeat delivery', () {
    for (final external in [true, false]) {
      for (final incoming in [true, false]) {
        for (final pending in [true, false]) {
          final connection = Connection.fromJson(
            proposal(
              external: external,
              incoming: incoming,
              status: pending ? 'Pending' : 'Active',
            ),
          );
          expect(connection.canAccept, incoming && pending);
          expect(
            connection.canSend,
            external && (incoming ? !pending : pending),
          );
        }
      }
    }
    final local = Connection.fromJson(internalLink);
    expect(local.canAccept, isFalse);
    expect(local.canSend, isFalse);
  });

  test('incoming proposals bind the original bytes, public key, recipient and instance', () async {
    final sender = Identity.generate(), receiver = Identity.generate();
    final signed = proposal(incoming: true, sender: sender, receiver: receiver);
    final link = Connection.fromJson(signed);
    link.verifyProposal(localKey, receiver.hashPublicKey);
    expect(
      () => link.verifyProposal(remoteKey, receiver.hashPublicKey),
      rejected,
    );
    expect(() => link.verifyProposal(localKey, sender.hashPublicKey), rejected);
    await expectLater(link.contract!.sign(sender, accepting: true), rejected);
    await expectLater(
      link.contract!.sign(receiver, accepting: false),
      rejected,
    );
    final fixture = FederationFixture(identity: receiver);
    for (final (key, wrong) in <(String, Object?)>[
      ('output_public_key', null),
      ('output_public_key', '!'),
      ('output_public_key', 'AQID'),
      ('output_public_key', receiver.publicKeyBase64),
      ('output_signature', null),
      ('output_signature', '!'),
      ('output_signature', 'AQID'),
      ('output_signature', base64Encode(sender.signChallenge('unrelated'))),
      ('direction', 'Output'),
      ('status', 'Active'),
      ('payload', ' ${signed['payload']}'),
    ]) {
      final invalid = Connection.fromJson({...signed, key: wrong});
      await expectLater(
        fixture.model.acceptConnection(invalid),
        rejected,
        reason: key,
      );
    }
    expect(fixture.requests, isEmpty);
  });

  test('disabled federation, missing credentials and stale peer keys prevent signing', () async {
    final sender = Identity.generate();
    final signed = Connection.fromJson(proposal(sender: sender)).contract!;
    final disabled = FederationFixture(identity: sender, enabled: false);
    await expectLater(
      disabled.model.proposeConnection(signed, destination),
      rejected,
    );
    final missing = FederationFixture();
    await expectLater(
      missing.model.prepareContract(outputUnit, outputIo, destination),
      throwsA(isA<LocalFailure>()),
    );
    final stale = FederationFixture(identity: sender);
    stale.model.federationPeers = [];
    await expectLater(
      stale.model.prepareContract(outputUnit, outputIo, destination),
      rejected,
    );
    await expectLater(
      stale.model.proposeConnection(signed, destination),
      rejected,
    );
    stale.model.federationPeers = [trustedPeer];
    final pending = stale.model.proposeConnection(signed, destination);
    stale.model.target!.token = 'different-session';
    await expectLater(pending, rejected);
    expect([
      ...disabled.requests,
      ...missing.requests,
      ...stale.requests,
    ], isEmpty);
  });
}
