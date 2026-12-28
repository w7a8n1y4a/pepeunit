import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pqcrypto/pqcrypto.dart';

import '../account/identity.dart';
import '../account/key_mark.dart';
import '../instances/test_env_stub.dart'
    if (dart.library.io) '../instances/test_env_io.dart';
import '../locale/failure.dart';
import 'directory.dart';

const invalidContract = LocalFailure(
  'Контракт не соответствует выбранным топикам или ключам владельцев.',
  'The contract does not match the selected topics or owner keys.',
);

typedef ContractEnd = ({String instance, String unit, String io, String owner});

extension ContractEndFields on ContractEnd {
  Map<String, String> toJson() => {
    'instance_key_hash': instance,
    'unit_uuid': unit,
    'unit_io_uuid': io,
    'owner_key_hash': owner,
  };
}

/// Only a proposal with the two expected endpoints can be signed. Keep the
/// original UTF-8 bytes, including whitespace, throughout the approval flow.
class LinkContract {
  LinkContract._(this.payload, this.proposal, this.output, this.input);

  final String payload, proposal;
  final ContractEnd output, input;

  bool get external => output.instance != input.instance;

  factory LinkContract.parse(String payload) {
    if (utf8.encode(payload).length > 4096) throw invalidContract;
    final Object? value;
    try {
      value = jsonDecode(payload);
    } on FormatException {
      throw invalidContract;
    }
    String uuid(String id) {
      if (directoryUuid(id) != id ||
          id == '00000000-0000-0000-0000-000000000000') {
        throw invalidContract;
      }
      return id;
    }

    if (value is! Map ||
        value.length != 3 ||
        value['proposal_uuid'] is! String) {
      throw invalidContract;
    }
    ContractEnd endpoint(Object? entry) {
      if (entry is! Map || entry.length != 4) throw invalidContract;
      String field(String key) {
        final v = entry[key];
        if (v is! String || v.isEmpty) throw invalidContract;
        return v;
      }

      final instance = field('instance_key_hash');
      final owner = field('owner_key_hash');
      if (!isFingerprint(instance) ||
          !isFingerprint(owner) ||
          instance != instance.toLowerCase() ||
          owner != owner.toLowerCase()) {
        throw invalidContract;
      }
      return (
        instance: instance,
        owner: owner,
        unit: uuid(field('unit_uuid')),
        io: uuid(field('unit_io_uuid')),
      );
    }

    final result = LinkContract._(
      payload,
      uuid(value['proposal_uuid'] as String),
      endpoint(value['output']),
      endpoint(value['input']),
    );
    if (!result.external && result.output.owner == result.input.owner) {
      throw invalidContract;
    }
    return result;
  }

  void checkEndpoints(ContractEnd expectedOutput, ContractEnd expectedInput) {
    if (output != expectedOutput || input != expectedInput) {
      throw invalidContract;
    }
  }

  Future<String> sign(Identity signer, {required bool accepting}) async {
    if (signer.hashPublicKey != (accepting ? input : output).owner) {
      throw invalidContract;
    }
    final bytes = inFlutterTestRunner
        ? signer.signChallenge(payload)
        : await compute(signChallengeDetached, (
            secretKey: signer.secretKeyBase64,
            challenge: payload,
          ));
    return base64Encode(bytes);
  }
}

class Connection {
  Connection.fromJson(Map<String, Object?> json)
    : uuid = json['uuid']! as String,
      status = json['status'] as String? ?? 'Active',
      outputUnitName = json['output_unit_name'] as String?,
      inputUnitName = json['input_unit_name'] as String?,
      outputTopicName = json['output_topic_name'] as String?,
      inputTopicName = json['input_topic_name'] as String?,
      direction = json['direction'] as String?,
      error = json['last_delivery_error'] as String?,
      output = json['output_uuid']! as String,
      input = json['input_uuid']! as String,
      outputUnit = json['output_unit_uuid']! as String,
      inputUnit = json['input_unit_uuid']! as String,
      contract = json['payload'] is String
          ? LinkContract.parse(json['payload']! as String)
          : null,
      _outputKey = json['output_public_key'] as String?,
      _signature = json['output_signature'] as String? {
    if (external != (json['type'] == 'External') ||
        pending && contract == null) {
      throw invalidContract;
    }
    if (contract case final c?) {
      if (c.proposal != json['proposal_uuid'] ||
          c.input.io != input ||
          c.output.io != output ||
          c.input.unit != inputUnit ||
          c.output.unit != outputUnit ||
          !const {'Input', 'Output'}.contains(direction)) {
        throw invalidContract;
      }
    }
  }

  final String uuid, output, input, outputUnit, inputUnit, status;
  final String? outputUnitName, inputUnitName, outputTopicName, inputTopicName;
  final String? direction, error, _outputKey, _signature;
  final LinkContract? contract;

  bool get incoming => direction == 'Input';
  bool get pending => status == 'Pending';
  bool get external => contract?.external == true;
  bool get canAccept => contract != null && incoming && pending;
  bool get canSend => external && (incoming != pending);

  void verifyProposal(String instanceHash, String ownerHash) {
    final c = contract;
    if (!canAccept ||
        c == null ||
        c.input.instance != instanceHash ||
        c.input.owner != ownerHash ||
        _outputKey == null ||
        _signature == null) {
      throw invalidContract;
    }
    final Uint8List key;
    final Uint8List signature;
    try {
      key = base64Decode(_outputKey);
      signature = base64Decode(_signature);
    } on FormatException {
      throw invalidContract;
    }
    if (key.length != Identity.params.publicKeyBytes ||
        signature.length != Identity.params.signatureBytes ||
        publicKeyHashHex(key) != c.output.owner ||
        !MlDsa.verify(
          key,
          utf8.encode(c.payload),
          signature,
          Identity.params,
        )) {
      throw invalidContract;
    }
  }
}
