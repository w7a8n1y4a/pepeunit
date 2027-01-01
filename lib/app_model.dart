import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'account/alerts.dart';
import 'alerts/notice.dart';
import 'billing/account.dart';
import 'billing/amounts.dart';
import 'billing/calculator.dart';
import 'billing/calibration.dart';
import 'billing/transactions.dart';
import 'account/icon_file.dart';
import 'account/identity.dart';
import 'account/key_file_port.dart';
import 'account/key_mark.dart';
import 'account/login_name.dart';
import 'account/vault.dart';
import 'account/vault_store.dart';
import 'api/backend_version.dart';
import 'api/github_token.dart';
import 'api/icon_disk.dart';
import 'api/icon_disk_open.dart';
import 'api/icon_store.dart';
import 'api/pepeunit_api.dart';
import 'client_version.dart';
import 'dashboards/dashboard.dart';
import 'dashboards/dashboard_shortcut.dart';
import 'desktop/desktop_channel.dart' show isNativeDesktop;
import 'desktop/shortcut.dart';
import 'federation/contract.dart';
import 'federation/directory.dart';
import 'instances/dashboard.dart';
import 'instances/directory_user.dart';
import 'instances/hosted_url.dart';
import 'instances/instance.dart';
import 'instances/link.dart';
import 'instances/network_view.dart';
import 'instances/overview_resources.dart';
import 'instances/portrait.dart';
import 'instances/resources.dart';
import 'instances/session.dart';
import 'library/updates.dart';
import 'locale/failure.dart';
import 'locale/fonts.dart';
import 'locale/languages.dart';
import 'locale/time_zones.dart';
import 'registry/registry_view.dart';
import 'registry/repo.dart';
import 'units/environment.dart';
import 'units/manifest.dart';
import 'units/unit.dart';
import 'units/unit_overview.dart';
import 'units/unit_view.dart';

part 'account/profile_session.dart';
part 'account/transfer.dart';
part 'alerts/notice_session.dart';
part 'billing/session.dart';
part 'dashboards/dashboard_session.dart';
part 'federation/peer_directory.dart';
part 'federation/session.dart';
part 'instances/member_session.dart';
part 'instances/monitoring_session.dart';
part 'registry/repository_session.dart';
part 'units/unit_session.dart';

/// One row of a name picker: the value it answers with and its label.
typedef PickItem = ({String id, String label});

class AppModel extends _SessionState
    with
        _ProfileSession,
        _BillingSession,
        _MemberSession,
        _RepositorySession,
        _UnitSession,
        _DashboardSession,
        _PeerDirectory,
        _NoticeSession,
        _MonitoringSession {
  AppModel({
    required super.store,
    super.files,
    super.api,
    super.hostedUrl,
    super.iconDisk,
    super.client,
    super.openLink,
  });

  static const profileCooldown = Duration(minutes: 1);
  static const registrationCooldown = Duration(minutes: 2);

  bool ready = false;
  bool networkBusy = false;
  String? _pendingHostedUrl;

  Map<String, Object?>? targetSettings;
  var _ticket = 0;

  @override
  void dispose() {
    _disposed = true;
    // Cached api objects share [_apiClient]; the cache never fills when a
    // caller injected its own factory.
    _apiCache.clear();
    _apiClient.close();
    _noticeTicket++;
    _noticeClient?.close();
    unawaited(_dashboardShortcutActivations.close());
    super.dispose();
  }

  /// With [waitForNetwork] false the first screen opens at once and the
  /// instance refresh runs behind it, so a slow or unreachable instance
  /// does not hold the start.
  Future<void> load({String? hostedUrl, bool waitForNetwork = true}) async {
    vault = await store.read();
    final chosen = _canonicalHostedUrl(
      hostedUrl ?? (await _readHostedConfig()).instanceUrl,
    );
    final current = vault.target;
    if (chosen != null &&
        (current == null ||
            (_loopback(current.url) && current.url != chosen))) {
      _pendingHostedUrl = chosen;
    }
    if (!vault.hasKey) {
      if (vault.instances.any((record) => record.signedIn)) {
        vault.clearSession();
        await _commit();
      }
      ready = true;
      notifyListeners();
      return;
    }
    if (_pendingHostedUrl != null) {
      _activateHosted();
      await _commit();
    }
    ready = true;
    if (vault.target != null) {
      final refresh = refreshTarget();
      if (waitForNetwork) await refresh;
    } else {
      notifyListeners();
    }
  }

  void _activateHosted() {
    final chosen = _pendingHostedUrl;
    if (chosen == null) return;
    _pendingHostedUrl = null;
    vault.instances.removeWhere((instance) => _loopback(instance.url));
    _activate(chosen);
  }

  Future<void> adoptIdentity(
    Identity identity, {
    bool loadProfile = false,
  }) async {
    final publicKey = identity.publicKeyBase64;
    if (vault.publicKey != publicKey &&
        (vault.publicKey != null ||
            vault.instances.any((record) => record.signedIn))) {
      _clearIdentity();
    }
    vault.publicKey = publicKey;
    vault.secretKey = identity.secretKeyBase64;
    _activateHosted();
    _profileSync = loadProfile ? _ProfileSync(vault, atSignIn: true) : null;
    profileLoadFailure = null;
    final epoch = _targetEpoch;
    await _commit();
    if (!_activeEpoch(epoch) ||
        vault.publicKey != publicKey ||
        target == null) {
      return;
    }
    if (loadProfile) {
      unawaited(refreshTarget());
    } else {
      await refreshTarget();
    }
  }

  Future<void> signOut() {
    _clearIdentity();
    return _commit();
  }

  void _clearIdentity() {
    _accountEpoch++;
    vault.clearSession();
    portraits.clear();
    _resetTarget();
  }

  Future<void> selectTarget(String raw) async {
    if (!vault.hasKey) throw const LocalFailure('Нет ключа', 'No key');
    final url = canonicalInstanceUrl(raw);
    targetSettings = null;
    _activate(url);
    final epoch = _targetEpoch;
    await _commit();
    if (_activeEpoch(epoch)) await refreshTarget();
  }

  Future<void> clearTarget() async {
    for (final instance in vault.instances) {
      instance.active = false;
    }
    _resetTarget();
    await _commit();
  }

  void _resetTarget() {
    _invalidateTarget();
    targetSettings = null;
    _profileSync = null;
    networkFailure = null;
    _checkingTargetProfile = false;
    networkBusy = false;
    _syncSession();
  }

  /// Reads the code names the backend lists, once per run. A failure is
  /// ignored: an error with a code then gets the general line of its status.
  Future<void> _learnErrorCodes(PepeunitApi client, String token) async {
    if (ErrorCatalog.loaded) return;
    try {
      ErrorCatalog.learn(await client.errorCodes(token));
    } catch (_) {}
  }

  void _activate(String url) {
    if (target?.url != url) {
      _invalidateTarget();
      if (target != null) _profileSync = null;
      _checkingTargetProfile = true;
    }
    for (final instance in vault.instances) {
      instance.active = instance.url == url;
    }
    _ensureRecord(url).active = true;
  }

  void _invalidateTarget() {
    _ticket++;
    _targetEpoch++;
    _resetBalance();
    profileLoadFailure = null;
    _targetProfileFailure = null;
    peers.clear();
    discovered.clear();
    federationPeers = const [];
    federationSummary = null;
    federationScanPending = false;
    _directoryTicket++;
    _registryTicket++;
    _moderationTicket++;
    moderationBusy = false;
    moderationFailure = null;
    directory = null;
    registry = null;
    directoryOffset = 0;
  }

  Future<void> refreshTarget() async {
    final current = vault.target;
    if (current == null || (!vault.hasKey && !current.signedIn)) return;
    final ticket = ++_ticket;
    bool active() => ticket == _ticket && !_disposed;
    if (portraitOf(current.url) == null) _checkingTargetProfile = true;
    networkBusy = true;
    networkFailure = null;
    notifyListeners();
    final knownUrls = visibleInstances(searched: false).toSet()
      ..remove(current.url);
    Future<void>? known;
    Future<void>? currentIcon;
    var checkedProfile = false;
    try {
      final client = _clientFor(current.url);
      final user = await _ensureTargetSession(current, client);
      if (!active()) return;
      final token = _token;
      final portrait = await _fetchPortrait(current.url, token);
      if (!active()) return;
      final cached = targetSettings;
      if (cached != null &&
          current.ownsInstance &&
          portrait.flagsDifferFrom(cached)) {
        // An owner may have changed a flag from another session.
        final latest = await client.settings(token);
        if (!active()) return;
        if (identical(cached, targetSettings)) targetSettings = latest;
      }
      final effective = targetSettings == null
          ? portrait
          : portrait.applySettings(targetSettings!);
      portraits[current.url] = effective;
      final version = portrait.version;
      if (!backendCompatible(version)) {
        throw ApiException.local(
          'На инстансе установлена версия $version. Этот клиент поддерживает '
              '$backendVersionRange. Обновите клиент или выберите другой инстанс.',
          'The instance is running version $version. This client supports '
              '$backendVersionRange. Update the client or choose another instance.',
        );
      }
      checkedProfile = true;
      _checkingTargetProfile = false;
      _targetProfileFailure = null;
      current.telegram = effective.telegram;
      _notifySoon();
      if (!federationApiAvailable) known = _loadPortraits(knownUrls, active);
      final profile = _profileSync;
      currentIcon = _loadTargetIcons(
        current,
        profile == null ? user : null,
        active,
      );
      unawaited(_learnErrorCodes(client, token));
      if (profile != null &&
          profile.atSignIn &&
          !profile.started &&
          current.signedIn &&
          current.userUuid != null) {
        profile.started = true;
        unawaited(_restoreProfile(profile, current, client));
      }
      await _commit();
      if (federationApiAvailable) {
        if (current.signedIn) await refreshFederation();
      } else {
        await _refreshLegacyPeers(
          client,
          current.url,
          knownUrls,
          active,
          limit: cappedLimit(
            effective.pagination < 1 ? 100 : effective.pagination,
          ),
        );
      }
    } catch (error) {
      if (!active()) return;
      networkFailure = '$error';
      if (!checkedProfile) {
        _checkingTargetProfile = false;
        _targetProfileFailure = networkFailure;
        _notifySoon();
      }
      if (_profileSync case _ProfileSync(atSignIn: true, started: false)) {
        _profileSync = null;
        profileLoadFailure = _problem(instanceHost(current.url), error);
      }
    } finally {
      await Future.wait([?known, ?currentIcon]);
      if (active()) {
        networkBusy = false;
        if (checkedProfile || !current.signedIn) _syncSession();
        notifyListeners();
      }
    }
  }

  /// Saving an address must not register the account on that server.
  Future<void> rememberInstance(String raw) async {
    if (!vault.hasKey) throw const LocalFailure('Нет ключа', 'No key');
    final url = canonicalInstanceUrl(raw);
    if (!vault.pinned.contains(url)) vault.pinned.add(url);
    _ensureRecord(url);
    await _commit();
  }

  Future<void> loadInstancePortrait(String raw, {bool refresh = false}) async {
    final url = canonicalInstanceUrl(raw);
    if (url == target?.url || vault.recordFor(url)?.signedIn != true) return;
    final epoch = _targetEpoch;
    bool active() => _activeEpoch(epoch) && url != target?.url;
    if (!refresh && portraits.containsKey(url)) {
      await _loadPortraitIcon(url, active);
    } else {
      await _readPortrait(url, active);
    }
  }

  Future<void> loadNetworkAvatars(Iterable<String> urls) async {
    if (federationApiAvailable) return;
    final epoch = _targetEpoch;
    await _loadPortraits(urls, () => _activeEpoch(epoch), onlyMissing: true);
  }

  Future<void> refreshKnownInstances() async {
    if (target != null) return refreshTarget();
    final epoch = _targetEpoch;
    await _loadPortraits(
      visibleInstances(searched: false),
      () => _activeEpoch(epoch),
    );
  }

  Future<void> setTrust(String url, String trust) async {
    final current = _staffTarget();
    final head = peers[url];
    if (head == null) {
      throw StateError('peer');
    }
    if (federationApiAvailable) return moderatePeer(head, trust);
    await _clientFor(current.url).updatePeer(current.token!, head.uuid, trust);
    if (identical(current, target)) await refreshModerationPeers();
  }

  Future<void> loadSettings() async {
    final current = _ownerTarget();
    final epoch = _targetEpoch;
    final settings = await _clientFor(current.url).settings(current.token!);
    if (!_activeEpoch(epoch)) return;
    _applyTargetSettings(current, settings);
    notifyListeners();
  }

  Future<GitHubTokenInfo> verifyGitHubToken(String token) {
    _ownerTarget();
    return checkGitHubToken(_apiClient, token);
  }

  Future<void> patchSettings(Map<String, Object?> patch) async {
    final current = _ownerTarget();
    final epoch = _targetEpoch;
    final settings = await _clientFor(current.url)
        .patchSettings(current.token!, patch);
    if (!_activeEpoch(epoch)) return;
    _applyTargetSettings(current, settings);
    await _commit();
    if (_activeEpoch(epoch)) await refreshTarget();
  }

  void _applyTargetSettings(
    InstanceRecord current,
    Map<String, Object?> settings,
  ) {
    targetSettings = settings;
    final existing = portraits[current.url];
    if (existing == null) return;
    final updated = existing.applySettings(settings);
    portraits[current.url] = updated;
    current.telegram = updated.telegram;
  }

  Future<void> reboot() async => _ownerApi.reboot(_token);

  Future<void> runIntegrationTests() async =>
      _ownerApi.integrationTests(_token);

  Future<void> setInstanceIcon(Uint8List png) async {
    final current = _ownerTarget();
    final epoch = _targetEpoch;
    final newUuid = await _clientFor(current.url)
        .uploadInstanceIcon(current.token!, png);
    if (!_activeEpoch(epoch)) return;
    if (newUuid == null || newUuid.isEmpty) return refreshTarget();
    await _icons.remember(IconStore.keyOf(originOf(current.url), newUuid), png);
    if (!_activeEpoch(epoch)) return;
    if (targetSettings != null) {
      targetSettings = {...targetSettings!, 'icon_uuid': newUuid};
    }
    final existing = portraits[current.url];
    if (existing == null) return refreshTarget();
    portraits[current.url] = existing.copyWith(iconUuid: newUuid, image: png);
    notifyListeners();
  }

  Future<String> verificationLink(String url) async {
    if (!vault.hasKey) throw StateError('key');
    final record = _ensureRecord(url);
    final client = _clientFor(url);
    final identity = Identity.fromParts(vault.publicKey!, vault.secretKey!);
    await _open(record, client, identity);
    await _commit();
    return client.verificationLink(record.token!);
  }

  Future<void> openExternal(Uri uri) => (openLink ?? launchExternal)(uri);

  Future<bool> saveBytes(String fileName, Uint8List bytes) =>
      files.save(fileName: fileName, bytes: bytes);

  Future<Uint8List> downloadFile(Uri uri) async {
    final response = await _apiClient.get(uri);
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Download failed: ${response.statusCode}',
        uri,
      );
    }
    return response.bodyBytes;
  }

  /// Check updates of the Library: the newest release against this client.
  Future<UpdateCheck> checkUpdates() => checkForUpdate(
    client: _apiClient,
    current: clientVersion,
    platform: nativePlatform(),
  );

  final _picks = <({Completer<Object?> answer, List<PickItem>? items})>[];

  bool get pickOpen => _picks.isNotEmpty;

  List<PickItem>? get pickItems => pickOpen ? _picks.last.items : null;

  Future<T?> beginPick<T extends Object>({
    List<PickItem>? items,
    bool nested = false,
  }) {
    if (!nested) {
      while (pickOpen) {
        finishPick(null);
      }
    }
    final answer = Completer<Object?>();
    _picks.add((answer: answer, items: items));
    return answer.future.then((value) => value is T ? value : null);
  }

  void finishPick(Object? value) {
    if (pickOpen) _picks.removeLast().answer.complete(value);
  }

  void _syncSession() {
    syncDashboardTotal();
    _syncNoticeStream();
  }
}

/// Shared state and services used by the domain mixins.
abstract class _SessionState extends ChangeNotifier {
  _SessionState({
    required this.store,
    KeyFilePort? files,
    PepeunitApi Function(String origin)? api,
    Future<String?> Function()? hostedUrl,
    Future<IconDisk?> Function()? iconDisk,
    http.Client? client,
    this.openLink,
  }) : files = files ?? PlatformKeyFilePort(),
       _readHostedConfig = hostedUrl == null
           ? readHostedInstanceConfig
           : (() async => HostedInstanceConfig(instanceUrl: await hostedUrl())),
       _apiClient = client ?? http.Client(),
       _icons = IconStore(openDisk: iconDisk ?? openIconDisk) {
    this.api = api ?? _cachedApi;
  }

  final VaultStore store;
  final KeyFilePort files;
  late final PepeunitApi Function(String origin) api;
  final Future<HostedInstanceConfig> Function() _readHostedConfig;
  final Future<void> Function(Uri uri)? openLink;

  Vault vault = Vault.fresh();
  bool _checkingTargetProfile = false;
  String? _targetProfileFailure;

  String? get targetProfileFailure => _targetProfileFailure;

  bool get targetProfilePending =>
      _checkingTargetProfile && _targetProfileFailure == null;

  /// One HTTP client is shared by every origin the model talks to, so a
  /// page or an icon does not open a fresh pool and handshake per call.
  final http.Client _apiClient;
  final Map<String, PepeunitApi> _apiCache = {};

  PepeunitApi _cachedApi(String origin) {
    return _apiCache[origin] ??= PepeunitApi(origin, client: _apiClient);
  }

  var _directoryTicket = 0;
  var _registryTicket = 0;

  final Set<String> discovered = {};
  final Map<String, PeerHead> peers = {};
  bool get federationApiAvailable {
    final current = target;
    return current != null &&
        backendUsesFederationApi(portraits[current.url]?.version);
  }

  final Map<String, InstancePortrait> portraits = {};
  final _portraitReads = <(String, String), Future<InstancePortrait>>{};

  /// Icon bytes, keyed by origin and uuid. Reads go through [_icons].
  final IconStore _icons;
  Map<String, Uint8List> get icons => _icons.memory;

  Future<void> _pending = Future<void>.value();
  var _targetEpoch = 0;
  var _accountEpoch = 0;
  ({int epoch, Future<DirectoryUser?> ready})? _sessionRefresh;
  var _disposed = false;
  var _notifyScheduled = false;

  /// Marks the model dirty and notifies once on the next microtask. A burst
  /// of notices or icons rebuilds the screens once, not once per event.
  void _notifySoon() {
    if (_notifyScheduled) return;
    _notifyScheduled = true;
    scheduleMicrotask(() {
      _notifyScheduled = false;
      if (_disposed) return;
      notifyListeners();
    });
  }

  InstanceRecord? get target => vault.target;

  /// The active instance has a signed-in person.
  bool get signedIn => target?.signedIn == true;

  /// The note a screen shows when it was opened without a sign-in.
  String get notSignedIn =>
      localized(vault.language, 'Нет входа', 'Not signed in');

  InstancePortrait? portraitOf(String url) =>
      portraits[url] ?? peers[url]?.portrait;

  bool get billingSupported =>
      signedIn && portraitOf(target!.url)?.billing != null;

  bool get billingEnabled =>
      signedIn && portraitOf(target!.url)?.billing == true;

  bool get balanceVisible =>
      billingEnabled ||
      (billingSupported && portraitOf(target!.url)!.isBillingInitialized);

  bool get dataPipeEnabled => portraitOf(target?.url ?? '')?.datapipe != false;

  /// `pu_instance_max_pagination_size` from the instance profile.
  int get pageLimit {
    final url = target?.url;
    final size = url == null ? null : portraitOf(url)?.pagination;
    if (size == null || size < 1) return 100;
    return size;
  }

  /// A list request never asks for more rows than [pageLimit].
  int cappedLimit(int asked) {
    final cap = pageLimit;
    if (asked < 1) return 1;
    if (asked > cap) return cap;
    return asked;
  }

  /// Rows one screen can show at most, the cells that fit at the last scale
  /// tick or [pageLimit], whichever is smaller. Page arrows wait for a list
  /// longer than this, so a small page size never hides rows behind them.
  int pageCapacity(int fits) => cappedLimit(fits);

  /// The largest message a node takes, in bytes, from
  /// `pu_mqtt_max_payload_size` of the favorite instance. Null when unknown.
  int? get payloadLimitBytes {
    final url = target?.url;
    final kb = url == null ? null : portraitOf(url)?.mqttMaxPayloadKb;
    if (kb == null || kb < 1) return null;
    return kb * 1024;
  }

  /// Nodes one panel holds, from `pu_datapipe_limit_unit_io_per_one_panel` of
  /// the favorite instance. Null when unknown.
  int? get panelNodeLimit {
    final url = target?.url;
    final size = url == null ? null : portraitOf(url)?.panelNodeLimit;
    if (size == null || size < 1) return null;
    return size;
  }

  Uint8List? cachedIcon(String? uuid) {
    if (!signedIn) return null;
    final url = target?.url;
    if (url == null || uuid == null || uuid.isEmpty) return null;
    return _icons.peek(IconStore.keyOf(originOf(url), uuid));
  }

  Uint8List? iconOf(String url) {
    if (!portraits.containsKey(url) && peers[url]?.trusted == true) {
      return peers[url]?.image;
    }
    final portrait = portraitOf(url);
    if (portrait?.image case final bytes?) return bytes;
    final uuid = portrait?.iconUuid;
    if (uuid == null) return null;
    return _icons.peek(IconStore.keyOf(originOf(url), uuid));
  }

  /// The client of one instance, shared by every call to that origin.
  PepeunitApi _clientFor(String url) =>
      api(originOf(canonicalInstanceUrl(url)));

  PepeunitApi get _api => _clientFor(_signedTarget().url);
  PepeunitApi get _staffApi => _clientFor(_staffTarget().url);
  PepeunitApi get _ownerApi => _clientFor(_ownerTarget().url);

  String get _token => _signedTarget().token!;

  bool _activeEpoch(int epoch) => !_disposed && epoch == _targetEpoch;

  bool _sameSession(InstanceRecord current, String token) =>
      target?.url == current.url && target?.token == token;

  bool _notifyIfChanged(bool changed) {
    if (changed) notifyListeners();
    return changed;
  }

  Future<void> uploadEntityIcon(
    String entityUuid,
    String entityType,
    Uint8List png,
  ) async {
    final current = _signedTarget();
    final uuid = await _clientFor(current.url)
        .uploadEntityIcon(current.token!, entityUuid, entityType, png);
    if (uuid != null && uuid.isNotEmpty) {
      await _icons.remember(IconStore.keyOf(originOf(current.url), uuid), png);
      _notifySoon();
    }
  }

  /// Loads every icon the current instance still lacks, through [IconStore].
  Future<void> ensureIcons(Iterable<String?> uuids) {
    final current = target;
    if (current == null) return Future<void>.value();
    return _fillIcons(url: current.url, uuids: uuids, active: () => !_disposed);
  }

  Future<void> ensureIcon(String? uuid) => ensureIcons([uuid]);

  Future<void> _loadMemberIcons(
    int ticket,
    String url,
    List<DirectoryUser> users,
  ) {
    return _fillIcons(
      url: url,
      uuids: [for (final user in users) user.iconUuid],
      active: () => ticket == _directoryTicket,
    );
  }

  Future<void> _loadRepoIcons(
    int ticket,
    String url,
    List<RegistryRepo> repos,
  ) {
    return _fillIcons(
      url: url,
      uuids: [for (final repo in repos) repo.iconUuid],
      active: () => ticket == _registryTicket,
    );
  }

  Future<void> _fillIcons({
    required String url,
    required Iterable<String?> uuids,
    required bool Function() active,
  }) async {
    final record = vault.recordFor(url);
    if (record == null || !record.signedIn) return;
    final token = record.token!;
    final origin = originOf(url);
    bool current() =>
        !_disposed && vault.recordFor(url)?.token == token && active();
    final filled = await _icons.loadMany(
      origin: origin,
      uuids: uuids,
      active: current,
      fetch: (ids) => api(origin).readIcons(token, ids),
    );
    if (filled && current()) _notifySoon();
  }

  /// [width] requests at a time. A step that returns false stops that lane.
  Future<void> _lanes(
    int count,
    Future<bool> Function(int index) step, {
    int width = 4,
  }) async {
    if (count <= 0) return;
    var index = 0;
    final lanes = count < width ? count : width;
    await Future.wait<void>([
      for (var lane = 0; lane < lanes; lane++)
        () async {
          while (index < count) {
            final current = index++;
            if (!await step(current)) return;
          }
        }(),
    ]);
  }

  InstanceRecord _signedTarget() {
    final current = vault.target;
    if (current == null || !current.signedIn) {
      throw StateError('role');
    }
    return current;
  }

  InstanceRecord _staffTarget() {
    final current = _signedTarget();
    if (!current.managesPeers) throw StateError('role');
    return current;
  }

  InstanceRecord _ownerTarget() {
    final current = _signedTarget();
    if (!current.ownsInstance) throw StateError('role');
    return current;
  }

  String? _canonicalHostedUrl(String? raw) {
    final value = raw?.trim();
    if (value == null || value.isEmpty) return null;
    try {
      return canonicalInstanceUrl(value);
    } catch (_) {
      return null;
    }
  }

  bool _loopback(String url) {
    final host = Uri.parse(url).host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  InstanceRecord _ensureRecord(String url) {
    final existing = vault.recordFor(url);
    if (existing != null) return existing;
    final created = InstanceRecord(url: url);
    vault.instances.add(created);
    return created;
  }

  Future<DirectoryUser?> _ensureTargetSession(
    InstanceRecord record,
    PepeunitApi client,
  ) async {
    if (!vault.hasKey) return null;
    final epoch = _targetEpoch;
    if (_sessionRefresh case (epoch: final activeEpoch, :final ready)
        when epoch == activeEpoch) {
      return ready;
    }
    final ready = _validateOrOpenSession(record, client);
    _sessionRefresh = (epoch: epoch, ready: ready);
    try {
      return await ready;
    } finally {
      if (_sessionRefresh?.ready == ready) _sessionRefresh = null;
    }
  }

  Future<DirectoryUser?> _validateOrOpenSession(
    InstanceRecord record,
    PepeunitApi client,
  ) async {
    final epoch = _accountEpoch;
    final publicKey = vault.publicKey!;
    final token = record.token;
    final userUuid = record.userUuid;
    bool sameSession() =>
        !_disposed &&
        epoch == _accountEpoch &&
        vault.publicKey == publicKey &&
        record.token == token &&
        record.userUuid == userUuid;
    if (record.signedIn && token != null && userUuid != null) {
      try {
        final user = await client.user(token, userUuid);
        if (!sameSession()) return null;
        record.role = user.role;
        return user;
      } on ApiException catch (error) {
        if (!sameSession()) return null;
        if (error.status != 401 && error.status != 403) rethrow;
        record.token = null;
        record.role = null;
      }
    }
    final identity = Identity.fromParts(publicKey, vault.secretKey!);
    return _open(record, client, identity);
  }

  Future<DirectoryUser> _open(
    InstanceRecord record,
    PepeunitApi client,
    Identity identity,
  ) async {
    final epoch = _accountEpoch;
    final session = await openSession(client, identity);
    if (_disposed ||
        epoch != _accountEpoch ||
        vault.publicKey != identity.publicKeyBase64 ||
        !identical(vault.recordFor(record.url), record)) {
      throw const LocalFailure(
        'Вход отменён, потому что аккаунт изменился.',
        'Sign-in was cancelled because the account changed.',
      );
    }
    record.token = session.token;
    record.userUuid = session.uuid;
    record.role = session.role;
    return session.user;
  }

  Future<void> _loadPortraits(
    Iterable<String> urls,
    bool Function() active, {
    bool onlyMissing = false,
  }) async {
    final pending = urls
        .where((url) => vault.recordFor(url)?.signedIn == true)
        .toList();
    await _lanes(pending.length, (index) async {
      if (!active()) return false;
      final url = pending[index];
      try {
        if (onlyMissing && portraitOf(url) != null) {
          await _loadPortraitIcon(url, active);
        } else {
          await _readPortrait(url, active);
        }
      } catch (_) {}
      return active();
    });
  }

  Future<InstancePortrait> _fetchPortrait(String url, String token) =>
      _portraitReads[(url, token)] ??= _clientFor(url)
          .portrait(token)
          .then((portrait) {
            if (portrait.version.isEmpty) {
              throw ApiException.local(
                'Инстанс не сообщил версию сервера. Проверьте адрес или выберите другой инстанс.',
                'The instance did not report a server version. Check the address or choose another instance.',
              );
            }
            return portrait;
          })
          .whenComplete(() {
            _portraitReads.remove((url, token));
          });

  Future<void> _readPortrait(String url, bool Function() active) async {
    final record = vault.recordFor(url);
    if (record == null || !record.signedIn) return;
    final token = record.token!;
    try {
      final portrait = await _fetchPortrait(url, token);
      if (!active() || record.token != token) return;
      portraits[url] = portrait;
      _notifySoon();
    } finally {
      if (active()) await _loadPortraitIcon(url, active);
    }
  }

  Future<void> _loadPortraitIcon(
    String url,
    bool Function() active, {
    String? avatar,
  }) async {
    final portrait = portraitOf(url);
    final icon = portrait?.image == null ? portrait?.iconUuid : null;
    if (icon == null && avatar == null) return;
    await _fillIcons(url: url, uuids: [icon, avatar], active: active);
  }

  String _keepUrl(String raw) {
    try {
      return canonicalInstanceUrl(raw);
    } catch (_) {
      return '';
    }
  }

  Future<void> _commit() {
    notifyListeners();
    final snapshot = vault.copy();
    _pending = _pending.then((_) => store.write(snapshot));
    return _pending;
  }
}
