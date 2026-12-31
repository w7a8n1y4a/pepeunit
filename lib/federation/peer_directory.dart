part of '../app_model.dart';

mixin _PeerDirectory on _SessionState {
  String? networkFailure;
  final NetworkQuery query = NetworkQuery();
  List<PeerHead> federationPeers = const [];
  FederationSummary? federationSummary;
  Iterable<PeerHead> get moderationPeers =>
      federationApiAvailable ? federationPeers : peers.values;
  var moderationBusy = false;
  bool federationScanPending = false;
  String? moderationFailure;
  var _moderationTicket = 0;
  var _peerDirectoryRevision = 0;

  bool get canSeeBlockedPeers => signedIn && target!.managesPeers;

  // The server still supports local links and the 1.7 API when federation is off.
  bool get federationDisabled =>
      portraitOf(target?.url ?? '')?.federation == false ||
      (federationApiAvailable && federationSummary?.enabled == false);

  /// Known instance URLs visible to the current session.
  List<String> visibleInstances({bool searched = true}) {
    if (!vault.hasKey && !signedIn) return const [];
    final known = <String>{
      ...defaultInstanceUrls,
      if (!federationDisabled)
        ...discovered
      else
        for (final record in vault.instances)
          if (record.signedIn) record.url,
      ...vault.pinned,
      if (target != null) target!.url,
    };
    return [
      for (final url in known)
        if (searched ? matchesNetworkQuery(url) : _peerVisible(url)) url,
    ]..sort();
  }

  String? _instanceHash(String url) =>
      url == target?.url && federationApiAvailable
      ? federationSummary?.keyHash
      : peers[url]?.keyHash;

  bool matchesNetworkQuery(String url) =>
      _peerVisible(url) &&
      query.matches(
        url,
        peers[url]?.trust,
        name: portraitOf(url)?.name,
        keyHash: _instanceHash(url),
      );

  /// Saved addresses and the current instance supplement the peer directory.
  Iterable<String> directoryAddresses(String text) {
    final search = InstanceSearch(text);
    final showPeers = !federationApiAvailable || federationDisabled;
    return visibleInstances(searched: false).where(
      (url) =>
          (showPeers || url == target?.url || !peers.containsKey(url)) &&
          search.matches(
            url,
            name: portraitOf(url)?.name,
            keyHash: _instanceHash(url),
          ),
    );
  }

  bool _peerVisible(String url) =>
      peers[url]?.blocked != true || canSeeBlockedPeers;

  void setSearch(String text) {
    query.text = text;
    notifyListeners();
  }

  void toggleTrust(String status) {
    if (status == 'Blocking' && !canSeeBlockedPeers) return;
    query.toggleTrust(status);
    notifyListeners();
  }

  /// In 1.6 addresses and trust records are independent. Keep results from
  /// either request when the other fails, unless moderation has superseded it.
  Future<void> _refreshLegacyPeers(
    PepeunitApi client,
    String currentUrl,
    Set<String> knownUrls,
    bool Function() active, {
    required int limit,
  }) async {
    final directoryRevision = _peerDirectoryRevision;
    Object? directoryFailure;
    Future<List<T>?> readDirectory<T>(Future<List<T>> request) async {
      try {
        return await request;
      } catch (error) {
        directoryFailure ??= error;
        return null;
      }
    }

    final (urls, heads) = await (
      readDirectory(
        collectPages(
          fetch: (offset) => client.peerUrls(offset: offset, limit: limit),
        ),
      ),
      readDirectory(
        collectPages(
          fetch: (offset) => client.peers(offset: offset, limit: limit),
        ),
      ),
    ).wait;
    if (!active()) return;
    if (directoryRevision == _peerDirectoryRevision) {
      if (heads case final rows?) _replacePeers(rows);
      if (urls case final rows?) {
        discovered
          ..clear()
          ..addAll(rows.map(_keepUrl))
          ..remove('');
      }
      discovered.addAll(peers.keys);
    }
    if (directoryFailure case final failure?) networkFailure = '$failure';
    final registered = vault.instances.map((record) => record.url).toSet();
    final newUrls = discovered.where(registered.add).toList();
    if (newUrls.isEmpty) {
      _notifySoon();
    } else {
      vault.instances.addAll(newUrls.map((url) => InstanceRecord(url: url)));
      await _commit();
    }
    await _loadPortraits(
      discovered.where(
        (url) =>
            url != currentUrl &&
            (!knownUrls.contains(url) || !portraits.containsKey(url)),
      ),
      active,
    );
  }

  /// Peers without a public URL and peers sharing a domain are distinct records.
  Future<void> refreshFederation() async {
    if (!signedIn || !federationApiAvailable || _disposed) return;
    final ticket = ++_moderationTicket;
    final current = target!;
    final token = _token;
    final client = _api;
    bool active() =>
        !_disposed &&
        ticket == _moderationTicket &&
        identical(current, target) &&
        current.token == token;
    moderationBusy = true;
    federationScanPending = false;
    moderationFailure = null;
    notifyListeners();
    try {
      final (summary, rows) = await (
        client.federationSummary(token),
        collectPages(
          fetch: (offset) => client.moderationPeerPage(
            token,
            offset: offset,
            limit: cappedLimit(50),
          ),
        ),
      ).wait;
      if (!active()) return;
      federationSummary = summary;
      federationPeers = rows;
      _replacePeers(rows);
      discovered.addAll(peers.keys);
    } on ParallelWaitError catch (error) {
      final failures = error.errors as (AsyncError?, AsyncError?);
      if (active()) {
        moderationFailure = '${(failures.$1 ?? failures.$2)!.error}';
      }
    } catch (error) {
      if (active()) moderationFailure = '$error';
    } finally {
      if (active()) {
        moderationBusy = false;
        notifyListeners();
      }
    }
  }

  Future<void> refreshModerationPeers() async {
    if (federationApiAvailable) return refreshFederation();
    final current = target;
    if (_disposed ||
        current == null ||
        !current.signedIn ||
        !current.managesPeers) {
      return;
    }
    final ticket = ++_moderationTicket;
    final userUuid = current.userUuid;
    bool active() => ticket == _moderationTicket && !_disposed;
    bool hasAccess() =>
        active() &&
        current.userUuid == userUuid &&
        current.signedIn &&
        current.managesPeers;
    moderationBusy = true;
    moderationFailure = null;
    notifyListeners();
    try {
      final client = _clientFor(current.url);
      final token = current.token!;
      final rows = await collectPages(
        fetch: (offset) => client.moderationPeerPage(token, offset: offset),
      );
      if (!hasAccess()) return;
      _peerDirectoryRevision++;
      _replacePeers(rows);
      discovered.addAll(peers.keys);
      unawaited(
        _loadPortraits(
          peers.keys.where((url) => url != current.url),
          hasAccess,
          onlyMissing: true,
        ),
      );
    } catch (error) {
      if (hasAccess()) moderationFailure = '$error';
    } finally {
      if (active()) {
        moderationBusy = false;
        notifyListeners();
      }
    }
  }

  void _replacePeers(List<PeerHead> rows) {
    discovered.removeAll(peers.keys);
    peers.clear();
    final federation = federationApiAvailable;
    for (final head in rows) {
      if (head.local) continue;
      final canonical = _keepUrl(head.url);
      if (canonical.isEmpty) continue;
      if (federation && canonical != target?.url) {
        // Prefer a trusted peer for address lookups. The directory itself
        // always retains every UUID, even when two peers share a domain.
        if (peers[canonical]?.trusted == true) continue;
        if (head.trusted && head.portrait != null) {
          // A preview from before sign-in must not mask a fresh exchange.
          portraits.remove(canonical);
        }
      }
      peers[canonical] = canonical == head.url
          ? head
          : PeerHead(
              uuid: head.uuid,
              url: canonical,
              trust: head.trust,
              keyHash: head.keyHash,
              relays: head.relays,
              blockReason: head.blockReason,
              image: head.image,
              connected: head.connected,
              lastPing: head.lastPing,
              collectionStatus: head.collectionStatus,
              collectionError: head.collectionError,
              consecutiveSuccessCount: head.consecutiveSuccessCount,
              lastSuccessDatetime: head.lastSuccessDatetime,
              lastAttemptDatetime: head.lastAttemptDatetime,
              portrait: head.portrait,
            );
    }
  }

  Future<void> createPeer(String raw) async {
    final current = _staffTarget();
    final url = canonicalInstanceUrl(raw);
    await _clientFor(
      current.url,
    ).createPeer(current.token!, federationApiAvailable ? originOf(url) : url);
    if (identical(current, target)) await refreshModerationPeers();
  }

  bool get canTrackPeer =>
      signedIn &&
      !federationDisabled &&
      (federationApiAvailable
          ? target?.managesPeers == true
          : target?.ownsInstance == true);

  Future<void> trackInstance(String raw) async {
    if (!federationApiAvailable) _ownerTarget();
    await createPeer(raw);
  }

  Future<void> deletePeer(String url) async {
    final current = federationApiAvailable ? _ownerTarget() : _staffTarget();
    final head = peers[url];
    if (head == null) throw StateError('peer');
    await _clientFor(current.url).deletePeer(current.token!, head.uuid);
    if (identical(current, target)) await refreshModerationPeers();
  }

  Future<void> scanPeer(String url) async {
    final head = peers[url];
    if (head == null) throw StateError('peer');
    await _scanPeers(head.uuid);
  }

  Future<void> scanAll() => _scanPeers(null);

  Future<void> _scanPeers(String? uuid) async {
    final current = _staffTarget();
    final token = current.token!;
    final epoch = _targetEpoch;
    final waiting = federationApiAvailable;
    final finished = await _clientFor(current.url)
        .scanPeers(token, uuid: uuid, wait: waiting);
    if (!_activeEpoch(epoch) || current.token != token) return;
    if (waiting && !finished) {
      federationScanPending = true;
      notifyListeners();
      return;
    }
    if (waiting || uuid != null) await refreshModerationPeers();
  }
}
