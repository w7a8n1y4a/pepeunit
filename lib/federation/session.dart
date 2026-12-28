part of '../app_model.dart';

typedef _OutputSessions = ({
  int epoch,
  String publicKey,
  String inputKey,
  InstanceRecord input,
  String inputToken,
  String inputUser,
  String outputKey,
  InstanceRecord output,
  String outputToken,
  String outputUser,
});

/// A reviewed proposal can only be sent with the two sessions that prepared it.
class RemoteOutputProposal {
  const RemoteOutputProposal._(this.contract, this._sessions);

  final LinkContract contract;
  final _OutputSessions _sessions;
}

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

  /// Selecting an output never opens a session or changes the active instance.
  InstanceRecord? outputSession(PeerHead peer) {
    if (_disposed ||
        !federationEnabled ||
        !vault.hasKey ||
        target?.userUuid?.isNotEmpty != true ||
        !isFingerprint(federationSummary!.keyHash) ||
        !peer.trusted ||
        !isFingerprint(peer.keyHash) ||
        peer.keyHash == federationSummary!.keyHash) {
      return null;
    }
    final url = _canonicalHostedUrl(peer.url);
    if (url == null || url == target!.url) return null;
    final session = vault.recordFor(url);
    if (session == null ||
        !session.signedIn ||
        session.userUuid?.isNotEmpty != true) {
      return null;
    }
    final current = peerById(peer.uuid);
    if (current == null ||
        !current.trusted ||
        current.keyHash != peer.keyHash ||
        current.url != peer.url) {
      return null;
    }
    final portrait = portraitOf(url) ?? current.portrait;
    if (portrait != null &&
        (portrait.federation == false ||
            portrait.version.isNotEmpty &&
                !portrait.version.startsWith('1.7.'))) {
      return null;
    }
    return session;
  }

  _OutputSessions _outputSessions(PeerHead peer) {
    final output = outputSession(peer);
    if (output == null) throw invalidContract;
    final input = target!;
    return (
      epoch: _targetEpoch,
      publicKey: vault.publicKey!,
      inputKey: federationSummary!.keyHash,
      input: input,
      inputToken: input.token!,
      inputUser: input.userUuid!,
      outputKey: peer.keyHash,
      output: output,
      outputToken: output.token!,
      outputUser: output.userUuid!,
    );
  }

  Future<PepeunitApi> _outputApi(_OutputSessions sessions) async {
    final client = _clientFor(sessions.output.url);
    final summary = await client.federationSummary(sessions.outputToken);
    if (!summary.enabled || summary.keyHash != sessions.outputKey) {
      throw invalidContract;
    }
    return client;
  }

  Future<({int count, List<Unit> units})> outputUnits(
    PeerHead peer, {
    required String search,
    required int offset,
    required int limit,
  }) async {
    final sessions = _outputSessions(peer);
    final client = await _outputApi(sessions);
    if (sessions != _outputSessions(peer)) throw invalidContract;
    final cap = (portraitOf(sessions.output.url) ?? peer.portrait)?.pagination;
    final result = await client.units(
      token: sessions.outputToken,
      creatorUuid: sessions.outputUser,
      ioTypes: const ['Output'],
      search: search,
      offset: offset,
      limit: cap != null && cap > 0 && limit > cap ? cap : limit,
    );
    if (sessions != _outputSessions(peer) ||
        result.units.any(
          (unit) =>
              unit.creatorUuid != sessions.outputUser ||
              unit.ios.any(
                (io) =>
                    io.type != 'Output' ||
                    io.unitUuid != unit.uuid ||
                    io.creatorUuid != sessions.outputUser,
              ),
        )) {
      throw invalidContract;
    }
    return result;
  }

  Future<RemoteOutputProposal> prepareRemoteOutput(
    PeerHead peer, {
    required String unit,
    required String output,
    required String inputUnit,
    required String input,
  }) async {
    final sessions = _outputSessions(peer);
    final owner = _contractSigner(external: true).hashPublicKey;
    final topic = await _api.readUnitIo(sessions.inputToken, input);
    if (sessions != _outputSessions(peer) ||
        !topic.input ||
        topic.uuid != input ||
        topic.unitUuid != inputUnit ||
        topic.creatorUuid != sessions.inputUser) {
      throw invalidContract;
    }
    final destination = (
      instance: sessions.inputKey,
      unit: inputUnit,
      io: input,
      owner: owner,
    );
    // The output server checks its trust in the input server on both POSTs.
    final client = await _outputApi(sessions);
    if (sessions != _outputSessions(peer)) throw invalidContract;
    final contract = await client.prepareContract(
      sessions.outputToken,
      output,
      destination,
    );
    if (sessions != _outputSessions(peer)) throw invalidContract;
    contract.checkEndpoints((
      instance: sessions.outputKey,
      unit: unit,
      io: output,
      owner: owner,
    ), destination);
    return RemoteOutputProposal._(contract, sessions);
  }

  Future<void> proposeRemoteOutput(
    PeerHead peer,
    RemoteOutputProposal proposal,
  ) async {
    final sessions = _outputSessions(peer);
    if (proposal._sessions != sessions) throw invalidContract;
    final signer = _contractSigner(external: true);
    final contract = proposal.contract;
    final signature = await contract.sign(signer, accepting: false);
    if (sessions != _outputSessions(peer)) throw invalidContract;
    await _clientFor(sessions.output.url)
        .proposeConnection(sessions.outputToken, contract.payload, signature);
  }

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
    final current = delete ? _ownerTarget() : _staffTarget();
    if (delete) {
      await _api.deletePeer(_token, peer.uuid);
    } else {
      await _api.scanPeer(_token, peer.uuid);
    }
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

  Identity _contractSigner({required bool external}) {
    if (!vault.hasKey || !federationApiAvailable || federationSummary == null) {
      throw const LocalFailure(
        'Для подписи войдите по ключу и обновите сведения об инстансе.',
        'Sign in with a key and refresh the instance details before signing.',
      );
    }
    if (external && !federationEnabled) throw invalidContract;
    return Identity.fromParts(vault.publicKey!, vault.secretKey!);
  }

  /// The server resolves the owner of another local user's input. A remote
  /// peer supplied its owner fingerprint when listing the unit's topics.
  ContractEnd _selectedInput(ContractEnd input, String? resolvedOwner) {
    if (input.instance == federationSummary?.keyHash) {
      if (input.owner.isNotEmpty) return input;
      return (
        instance: input.instance,
        unit: input.unit,
        io: input.io,
        owner: resolvedOwner ?? '',
      );
    }
    if (!trustedInstances.any((p) => p.keyHash == input.instance) ||
        !isFingerprint(input.owner)) {
      throw invalidContract;
    }
    return input;
  }

  Future<LinkContract> prepareContract(
    String unit,
    String output,
    ContractEnd input,
  ) async {
    final signer = _contractSigner(
      external: input.instance != federationSummary?.keyHash,
    );
    final endpoint = (
      instance: federationSummary!.keyHash,
      owner: signer.hashPublicKey,
      unit: unit,
      io: output,
    );
    final contract = await _api.prepareContract(
      _token,
      output,
      _selectedInput(input, null),
    );
    contract.checkEndpoints(
      endpoint,
      _selectedInput(input, contract.input.owner),
    );
    return contract;
  }

  Future<void> proposeConnection(
    LinkContract contract,
    ContractEnd input,
  ) async {
    final signer = _contractSigner(external: contract.external);
    final token = _token;
    final url = target?.url;
    final signature = await contract.sign(signer, accepting: false);
    if (token != _token ||
        target?.url != url ||
        contract.output.instance != federationSummary?.keyHash ||
        contract.input != _selectedInput(input, contract.input.owner)) {
      throw invalidContract;
    }
    await _api.proposeConnection(token, contract.payload, signature);
  }

  Future<void> acceptConnection(Connection link) async {
    final signer = _contractSigner(external: link.external);
    final token = _token;
    final url = target?.url;
    link.verifyProposal(federationSummary!.keyHash, signer.hashPublicKey);
    final signature = await link.contract!.sign(signer, accepting: true);
    if (token != _token ||
        target?.url != url ||
        link.external && !federationEnabled) {
      throw invalidContract;
    }
    await _api.acceptConnection(token, link.uuid, signature);
  }

  Future<void> sendConnection(Connection link) =>
      _api.sendConnection(_token, link.uuid);

  Future<void> removeConnection(Connection link) => link.contract != null
      ? _api.deleteConnection(_token, link.uuid)
      : deleteIoLink(outputUuid: link.output, inputUuid: link.input);
}
