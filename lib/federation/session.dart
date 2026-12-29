part of '../app_model.dart';

extension FederationSession on AppModel {
  bool get federationEnabled =>
      signedIn &&
      federationApiAvailable &&
      portraits[target!.url]?.federation != false &&
      federationSummary?.enabled == true;

  /// Searches only cached cards, including Local instances without a URL.
  Iterable<PeerHead> directoryPeers(String query, {bool moderation = false}) {
    final terms = query.toLowerCase().split(RegExp(r'\s+'));
    return federationPeers.where((peer) {
      if (!signedIn || peer.blocked && !canSeeBlockedPeers) return false;
      if (!moderation && !peer.local && instanceSite(peer.url) == null) {
        return false;
      }
      final text = [
        peer.url,
        peer.label,
        peer.keyHash,
        ?peer.portrait?.name,
      ].join(' ').toLowerCase();
      return terms.every(text.contains);
    });
  }

  Iterable<PeerHead> get trustedInstances =>
      directoryPeers('')
          .where((p) => p.trusted && p.keyHash != federationSummary?.keyHash);

  PeerHead? peerById(String uuid) =>
      federationPeers.where((p) => p.uuid == uuid).firstOrNull;

  Future<void> moderatePeer(
    PeerHead peer,
    String trust, {
    String? reason,
  }) async {
    final owner = _ownerTarget();
    if (peerById(peer.uuid)?.keyHash != peer.keyHash) throw invalidContract;
    await _api.changeTrust(
      _token,
      peer.uuid,
      trust: trust,
      keyHash: trust == 'Trust' ? peer.keyHash : null,
      reason: reason,
    );
    if (identical(target, owner)) await refreshFederation();
  }

  Future<void> managePeer(PeerHead peer, {bool delete = false}) async {
    if (!delete) return _scanPeers(peer.uuid);
    final current = _ownerTarget();
    await _api.deletePeer(_token, peer.uuid);
    if (identical(target, current)) await refreshFederation();
  }

  int get peerSearchLimit => cappedLimit(10);

  Future<({int count, List<PeerUser> rows})> peerUsers(
    String peer,
    String text,
    int offset,
  ) => _api.peerUsers(
    _token,
    peer,
    text: text,
    offset: offset,
    limit: peerSearchLimit,
  );

  Future<({int count, List<PeerUnit> rows})> peerUnits(
    String peer,
    String text,
    int offset, {
    String? creator,
    String? repository,
    bool byIo = false,
  }) => _api.peerUnits(
    _token,
    peer,
    text: text,
    offset: offset,
    limit: peerSearchLimit,
    creator: creator,
    repository: repository,
    byIo: byIo,
  );

  Future<PeerTopics> peerTopics(String peer, String unit) =>
      _api.peerTopics(_token, peer, unit);

  Future<({int count, List<Connection> rows})> connections({
    required int offset,
    required int limit,
    String? type,
    String? status,
    String? topic,
    String? search,
  }) => _api.connections(
    _token,
    offset: offset,
    limit: limit,
    type: type,
    status: status,
    topic: topic,
    search: search,
  );

  /// Both directions use the current account and its own instance, even
  /// when the selected peer is only reachable through a gateway.
  (Identity, void Function()) _contractSession(ContractEnd other) {
    if (!vault.hasKey || !federationApiAvailable || federationSummary == null) {
      throw const LocalFailure(
        'Для подписи войдите по ключу и обновите сведения об инстансе.',
        'Sign in with a key and refresh the instance details before signing.',
      );
    }
    final current = _signedTarget();
    final token = _token;
    final user = current.userUuid;
    final epoch = _targetEpoch;
    final key = vault.publicKey!;
    final instance = federationSummary!.keyHash;
    void check() {
      if (!_activeEpoch(epoch) ||
          !_sameSession(current, token) ||
          target?.userUuid != user ||
          !vault.hasKey ||
          vault.publicKey != key ||
          federationSummary?.keyHash != instance ||
          !federationApiAvailable) {
        throw invalidContract;
      }
      if (other.instance != instance &&
          (!federationEnabled ||
              !trustedInstances.any((p) => p.keyHash == other.instance) ||
              !isFingerprint(other.owner))) {
        throw invalidContract;
      }
    }

    check();
    return (Identity.fromParts(key, vault.secretKey!), check);
  }

  /// Only another local user's input can have an unresolved owner.
  ContractEnd _recipient(ContractEnd selected, LinkContract contract) {
    if (selected.owner.isNotEmpty || contract.external) return selected;
    return (
      instance: selected.instance,
      unit: selected.unit,
      io: selected.io,
      owner: contract.input.owner,
    );
  }

  Future<LinkContract> prepareContract(
    String unit,
    String localIo,
    ContractEnd other, {
    bool fromInput = false,
  }) async {
    final (signer, check) = _contractSession(other);
    final local = (
      instance: federationSummary!.keyHash,
      owner: signer.hashPublicKey,
      unit: unit,
      io: localIo,
    );
    if (fromInput && other.instance == local.instance) throw invalidContract;
    final contract = await _api.prepareContract(
      _token,
      localIo,
      other,
      fromInput: fromInput,
    );
    check();
    if (contract.initiatedByInput != fromInput) throw invalidContract;
    final recipient = _recipient(other, contract);
    contract.checkEndpoints(
      fromInput ? recipient : local,
      fromInput ? local : recipient,
    );
    return contract;
  }

  Future<void> proposeConnection(
    LinkContract contract,
    ContractEnd other,
  ) async {
    final (signer, check) = _contractSession(other);
    if (contract.proposer.instance != federationSummary!.keyHash ||
        contract.recipient != _recipient(other, contract)) {
      throw invalidContract;
    }
    final signature = await contract.sign(signer, accepting: false);
    check();
    await _api.proposeConnection(_token, contract.payload, signature);
  }

  Future<void> acceptConnection(Connection link) async {
    final contract = link.contract;
    if (contract == null) throw invalidContract;
    final (signer, check) = _contractSession(contract.proposer);
    link.verifyProposal(federationSummary!.keyHash, signer.hashPublicKey);
    final signature = await contract.sign(signer, accepting: true);
    check();
    await _api.acceptConnection(_token, link.uuid, signature);
  }

  Future<void> sendConnection(Connection link) async {
    final token = _token;
    final contract = link.contract;
    if (!link.canSend || contract == null || !federationEnabled) {
      throw invalidContract;
    }
    final local = link.pending ? contract.proposer : contract.recipient;
    final peer = link.pending ? contract.recipient : contract.proposer;
    if (local.instance != federationSummary!.keyHash ||
        !trustedInstances.any((p) => p.keyHash == peer.instance)) {
      throw invalidContract;
    }
    await _api.sendConnection(token, link.uuid);
  }

  Future<void> removeConnection(Connection link) => link.contract != null
      ? _api.deleteConnection(_token, link.uuid)
      : deleteIoLink(outputUuid: link.output, inputUuid: link.input);
}
