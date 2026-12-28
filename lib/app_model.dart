import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'account/alerts.dart';
import 'alerts/notice.dart';
import 'account/icon_file.dart';
import 'account/identity.dart';
import 'account/key_file_port.dart';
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
import 'locale/languages.dart';
import 'locale/time_zones.dart';
import 'registry/registry_view.dart';
import 'registry/repo.dart';
import 'units/environment.dart';
import 'units/manifest.dart';
import 'units/unit.dart';
import 'units/unit_overview.dart';
import 'units/unit_view.dart';

part 'federation/session.dart';
part 'account/transfer.dart';

class SyncReport {
  const SyncReport(this.reached, this.problems);

  final int reached;
  final List<String> problems;

  bool get empty => reached == 0 && problems.isEmpty;
}

enum _ProfileTransfer { send, receive, settings }

/// One transfer keeps the values from before its first asynchronous operation.
class _ProfileSync {
  _ProfileSync(Vault vault, {this.atSignIn = false})
    : login = vault.login,
      language = vault.language,
      timeZone = vault.timeZone,
      icon = vault.iconPng,
      alerts = vault.alerts;

  final bool atSignIn;
  final String login;
  final String language;
  final String timeZone;
  final String? icon;
  final AlertPrefs alerts;
  bool started = false;
  bool languageEdited = false;
  bool timeZoneEdited = false;
}

/// One row of a name picker: the value it answers with and its label.
typedef PickItem = ({String id, String label});

class AppModel extends ChangeNotifier {
  AppModel({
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
  bool ready = false;
  bool networkBusy = false;
  String? networkFailure;
  bool _checkingTargetProfile = false;
  String? _targetProfileFailure;

  String? get targetProfileFailure => _targetProfileFailure;

  bool get targetProfilePending =>
      _checkingTargetProfile && _targetProfileFailure == null;

  String? profileLoadFailure;
  bool get profileLoading => _profileSync?.atSignIn == true && target != null;

  /// One HTTP client is shared by every origin the model talks to, so a
  /// page or an icon does not open a fresh pool and handshake per call.
  final http.Client _apiClient;
  final Map<String, PepeunitApi> _apiCache = {};

  PepeunitApi _cachedApi(String origin) {
    return _apiCache[origin] ??= PepeunitApi(origin, client: _apiClient);
  }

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

  final NetworkQuery query = NetworkQuery();
  final UserQuery userQuery = UserQuery();
  ({int count, List<DirectoryUser> users})? directory;
  var directoryOffset = 0;
  var directoryLimit = 16;
  var _directoryTicket = 0;
  final RepoQuery repoQuery = RepoQuery();
  final UnitQuery unitQuery = UnitQuery();
  ({int count, List<RegistryRepo> repos})? registry;
  var _registryTicket = 0;
  final NoticeQuery noticeQuery = NoticeQuery();
  ({int count, List<Notice> items})? notices;
  var noticeOffset = 0;
  var noticeLimit = 0;
  var noticeRevision = 0;
  var unreadCount = 0;

  /// Every notice of this user, read and unread. Null until the first fetch.
  int? noticeTotal;

  /// How many dashboards the signed-in user owns, for the home cell. The
  /// instance portrait carries no such number.
  int? dashboardTotal;
  int _dashboardDeletionRevision = 0;
  int get dashboardDeletionRevision => _dashboardDeletionRevision;
  String? _dashboardKey;
  int _dashboardTicket = 0;
  var _noticeTicket = 0;
  var _noticeLoad = 0;
  String? _noticeKey;
  http.Client? _noticeClient;
  final Set<String> _noticeSeen = {};
  int _noticeRetrySeconds = 3;
  final Set<String> discovered = {};
  final Map<String, PeerHead> peers = {};
  bool get federationApiAvailable {
    final current = target;
    return current != null &&
        portraits[current.url]?.version.startsWith('1.7.') == true;
  }

  List<PeerHead> federationPeers = const [];
  FederationSummary? federationSummary;
  Iterable<PeerHead> get moderationPeers =>
      federationApiAvailable ? federationPeers : peers.values;
  var moderationBusy = false;
  bool federationScanPending = false;
  String? moderationFailure;
  var _moderationTicket = 0;
  var _peerDirectoryRevision = 0;
  final Map<String, InstancePortrait> portraits = {};
  final _portraitReads = <(String, String), Future<InstancePortrait>>{};
  String? _pendingHostedUrl;

  /// Icon bytes, keyed by origin and uuid. Reads go through [_icons].
  final IconStore _icons;
  Map<String, Uint8List> get icons => _icons.memory;
  Map<String, Object?>? targetSettings;
  Future<void> _pending = Future<void>.value();
  var _ticket = 0;
  var _targetEpoch = 0;
  var _accountEpoch = 0;
  ({int epoch, Future<void> ready})? _sessionRefresh;
  _ProfileSync? _profileSync;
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

  static const profileCooldown = Duration(minutes: 1);
  static const registrationCooldown = Duration(minutes: 2);

  /// Time left before the profile can be sent again.
  Duration get profileCooldownLeft =>
      _windowLeft(vault.profileSentAt, profileCooldown);

  /// Time left before another account can be registered.
  Duration get registrationCooldownLeft =>
      _windowLeft(vault.registeredAt, registrationCooldown);

  bool get canSendProfile =>
      vault.target != null && profileCooldownLeft == Duration.zero;

  bool get legacyProfile =>
      portraitOf(target?.url ?? '')?.version.startsWith('1.6.') == true;

  InstancePortrait? portraitOf(String url) =>
      portraits[url] ?? peers[url]?.portrait;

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

  bool get canSeeBlockedPeers => signedIn && target!.managesPeers;

  /// Known instance URLs visible to the current session.
  List<String> visibleInstances({bool searched = true}) {
    if (!vault.hasKey && !signedIn) return const [];
    final known = <String>{
      ...defaultInstanceUrls,
      ...discovered,
      ...vault.pinned,
      if (target != null) target!.url,
    };
    return [
      for (final url in known)
        if (_peerVisible(url) &&
            (!searched || query.matches(url, peers[url]?.trust)))
          url,
    ]..sort();
  }

  bool _peerVisible(String url) =>
      peers[url]?.blocked != true || canSeeBlockedPeers;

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

  /// Starts the registration wait at the moment the cell is pressed.
  ///
  /// Sign out does not clear it, so the registration cell stays inactive
  /// while the new account is still signed in and after a quick sign-out.
  Future<void> holdRegistration() {
    vault.registeredAt = DateTime.now().millisecondsSinceEpoch;
    return _commit();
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
    if (_disposed ||
        epoch != _targetEpoch ||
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
    _ticket++;
    _targetEpoch++;
    _accountEpoch++;
    _clearCatalogs();
    vault.clearSession();
    portraits.clear();
    peers.clear();
    discovered.clear();
    _checkingTargetProfile = false;
    _targetProfileFailure = null;
    targetSettings = null;
    _profileSync = null;
    profileLoadFailure = null;
    networkBusy = false;
    networkFailure = null;
    _syncNoticeStream();
  }

  Future<void> setLogin(String login) {
    if (vault.login == login) return _pending;
    vault.login = login;
    return _commit();
  }

  Future<void> setIcon(Uint8List? png) {
    vault.iconPng = png == null || png.isEmpty ? null : base64.encode(png);
    return _commit();
  }

  Future<void> setLanguage(String code) {
    if (!knownLanguage(code) || vault.language == code) {
      return Future<void>.value();
    }
    _profileSync?.languageEdited = true;
    vault.language = code;
    return _commit();
  }

  Future<void> setLibraryRaw(bool value) {
    if (vault.libraryRaw == value) return Future<void>.value();
    vault.libraryRaw = value;
    return _commit();
  }

  Future<void> setTimeZone(int minutes) {
    if (!knownTimeZone(minutes)) return Future<void>.value();
    final stored = minutes.toString();
    if (vault.timeZone == stored) return Future<void>.value();
    _profileSync?.timeZoneEdited = true;
    vault.timeZone = stored;
    return _commit();
  }

  Future<void> setScheduledAlerts(bool value) {
    if (vault.alerts.scheduled == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(scheduled: value);
    return _commit();
  }

  Future<void> setDataPipeAlerts(bool value) {
    if (vault.alerts.dataPipe == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(dataPipe: value);
    return _commit();
  }

  Future<void> setTelegramAlerts(bool value) {
    if (vault.alerts.telegram == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(telegram: value);
    return _commit();
  }

  Future<void> setAlertTime(String raw) {
    final time = canonicalAlertTime(raw);
    if (time == null || vault.alerts.time == time) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(time: time);
    return _commit();
  }

  void setSearch(String text) {
    query.text = text;
    notifyListeners();
  }

  void toggleTrust(String status) {
    if (status == 'Blocking' && !canSeeBlockedPeers) return;
    query.toggleTrust(status);
    notifyListeners();
  }

  void setUserSearch(String text) {
    if (userQuery.text == text) return;
    userQuery.text = text;
    notifyListeners();
  }

  bool toggleUserRole(String role) {
    final changed = userQuery.toggleRole(role);
    if (changed) notifyListeners();
    return changed;
  }

  bool toggleUserStatus(String status) {
    final changed = userQuery.toggleStatus(status);
    if (changed) notifyListeners();
    return changed;
  }

  bool setUserOrder(String value) {
    final changed = userQuery.setOrder(value);
    if (changed) notifyListeners();
    return changed;
  }

  void setRepoSearch(String text) {
    if (repoQuery.text == text) return;
    repoQuery.text = text;
    notifyListeners();
  }

  bool toggleRepoKind(String kind) {
    final changed = repoQuery.toggleKind(kind);
    if (changed) notifyListeners();
    return changed;
  }

  bool setRepoOrder(String value) {
    final changed = repoQuery.setOrder(value);
    if (changed) notifyListeners();
    return changed;
  }

  void setRepoManifest(bool? value) {
    repoQuery.hasManifest = value;
    notifyListeners();
  }

  void setUnitSearch(String text) {
    if (unitQuery.text == text) return;
    unitQuery.text = text;
    notifyListeners();
  }

  bool setUnitOwner(String value) {
    final changed = unitQuery.setOwner(value);
    if (changed) notifyListeners();
    return changed;
  }

  bool toggleUnitVisibility(String level) {
    final changed = unitQuery.toggleVisibility(level);
    if (changed) notifyListeners();
    return changed;
  }

  bool toggleUnitAuto(String auto) {
    final changed = unitQuery.toggleAuto(auto);
    if (changed) notifyListeners();
    return changed;
  }

  bool setUnitOrder(String value) {
    final changed = unitQuery.setOrder(value);
    if (changed) notifyListeners();
    return changed;
  }

  bool setUnitStatus(UnitStatus? value) {
    final changed = unitQuery.setStatus(value);
    if (changed) notifyListeners();
    return changed;
  }

  Future<bool> loadDirectory({required int offset, required int limit}) async {
    final current = _signedTarget();
    final ticket = ++_directoryTicket;
    final page = await listUsers(
      offset: offset,
      limit: limit,
      search: userQuery.text,
      roles: [
        for (final role in userRoles)
          if (userQuery.roles.contains(role)) role,
      ],
      statuses: [
        for (final status in userStatuses)
          if (userQuery.statuses.contains(status)) status,
      ],
      order: userQuery.order,
    );
    if (ticket != _directoryTicket) return false;
    directory = page;
    directoryOffset = offset;
    directoryLimit = limit;
    notifyListeners();
    unawaited(_loadMemberIcons(ticket, current.url, page.users));
    return true;
  }

  Future<bool> loadRegistry({required int offset, required int limit}) async {
    final current = _signedTarget();
    final ticket = ++_registryTicket;
    final page = repoQuery.kinds.isEmpty
        ? (count: 0, repos: const <RegistryRepo>[])
        : await listRepos(
            offset: offset,
            limit: limit,
            search: repoQuery.text,
            order: repoQuery.order,
            public: repoQuery.publicOnly,
            hasManifest: repoQuery.hasManifest,
          );
    if (ticket != _registryTicket) return false;
    registry = page;
    notifyListeners();
    unawaited(_loadRepoIcons(ticket, current.url, page.repos));
    return true;
  }

  /// Keeps every type the role can receive selected until the user toggles one.
  void alignNoticeTypes(String? role) {
    final available = noticeTypesForRole(
      role,
      federation: federationApiAvailable,
    ).toSet();
    if (!noticeQuery.tuned) {
      noticeQuery.types
        ..clear()
        ..addAll(available);
      return;
    }
    noticeQuery.types.removeWhere((type) => !available.contains(type));
  }

  bool setNoticeRead(String value) {
    if (!noticeReads.contains(value) || value == noticeQuery.read) {
      return false;
    }
    noticeQuery.read = value;
    noticeRevision++;
    notifyListeners();
    return true;
  }

  bool toggleNoticeType(String type) {
    final role = target?.role;
    final available = noticeTypesForRole(
      role,
      federation: federationApiAvailable,
    );
    if (!available.contains(type)) return false;
    alignNoticeTypes(role);
    noticeQuery.tuned = true;
    if (noticeQuery.types.contains(type)) {
      noticeQuery.types.remove(type);
    } else {
      noticeQuery.types.add(type);
    }
    noticeRevision++;
    notifyListeners();
    return true;
  }

  List<String> _selectedNoticeTypes(String? role) {
    final available = noticeTypesForRole(
      role,
      federation: federationApiAvailable,
    );
    return [
      for (final type in available)
        if (noticeQuery.types.contains(type)) type,
    ];
  }

  /// Reads the selected notification types and status without replacing the
  /// live list. Archive search uses this while walking older pages.
  Future<({int count, List<Notice> items})> listNotices({
    required int offset,
    required int limit,
  }) {
    final current = _signedTarget();
    alignNoticeTypes(current.role);
    final types = _selectedNoticeTypes(current.role);
    if (types.isEmpty) {
      return Future.value((count: 0, items: const <Notice>[]));
    }
    return _clientFor(current.url).notices(
      token: current.token!,
      offset: offset,
      limit: cappedLimit(limit),
      isRead: switch (noticeQuery.read) {
        'read' => true,
        'unread' => false,
        _ => null,
      },
      types: types,
    );
  }

  Future<bool> loadNotices({
    required int offset,
    required int limit,
    bool background = false,
  }) async {
    final current = _signedTarget();
    final token = current.token!;
    final ticket = ++_noticeLoad;
    final revision = noticeRevision;
    final before = notices;
    final page = await listNotices(offset: offset, limit: limit);
    // Keep an update from the stream or a read action that overtook a poll.
    if (_disposed ||
        ticket != _noticeLoad ||
        revision != noticeRevision ||
        target?.url != current.url ||
        target?.token != token ||
        (background && before != notices)) {
      return false;
    }
    noticeOffset = offset;
    noticeLimit = limit;
    notices = page;
    if (offset == 0 &&
        noticeQuery.read == 'unread' &&
        noticeQuery.showsAll(
          current.role,
          federation: federationApiAvailable,
        )) {
      unreadCount = page.count;
    }
    notifyListeners();
    return true;
  }

  Future<void> markNoticeRead(String uuid) async {
    final current = _signedTarget();
    final token = current.token!;
    final updated = await _clientFor(current.url).markNoticeRead(token, uuid);
    if (target?.url != current.url || target?.token != token) return;
    final page = notices;
    if (page != null) {
      final hide = noticeQuery.read == 'unread' && updated.isRead;
      final items = <Notice>[];
      var removed = false;
      for (final item in page.items) {
        if (item.uuid != uuid) {
          items.add(item);
          continue;
        }
        if (hide) {
          removed = true;
          continue;
        }
        items.add(updated);
      }
      notices = (
        count: removed && page.count > 0 ? page.count - 1 : page.count,
        items: items,
      );
    }
    final wasRead = page?.items
        .where((item) => item.uuid == uuid)
        .firstOrNull
        ?.isRead;
    if (wasRead != true && updated.isRead && unreadCount > 0) {
      unreadCount -= 1;
    }
    notifyListeners();
  }

  Future<void> markAllNoticesRead() async {
    final current = _signedTarget();
    final token = current.token!;
    await _clientFor(current.url).markAllNoticesRead(token);
    if (target?.url != current.url || target?.token != token) return;
    unreadCount = 0;
    final page = notices;
    if (page != null) {
      if (noticeQuery.read == 'unread') {
        notices = (count: 0, items: const <Notice>[]);
      } else {
        notices = (
          count: page.count,
          items: [for (final item in page.items) item.copyWith(isRead: true)],
        );
      }
    }
    notifyListeners();
  }

  void _takeNotice(Notice notice) {
    if (notice.uuid.isEmpty || !_noticeSeen.add(notice.uuid)) return;
    if (_noticeSeen.length > 200) {
      _noticeSeen.remove(_noticeSeen.first);
    }
    if (federationScanPending &&
        (notice.type == 'ScanPeer' || notice.type == 'ScanAllPeers')) {
      unawaited(refreshFederation());
    }
    if (!notice.isRead) unreadCount += 1;
    if (noticeTotal != null) noticeTotal = noticeTotal! + 1;
    final page = notices;
    final current = target;
    if (page != null && current != null && noticeQuery.accepts(notice)) {
      final items = [...page.items];
      if (noticeOffset == 0 && !items.any((item) => item.uuid == notice.uuid)) {
        items.insert(0, notice);
        if (noticeLimit > 0 && items.length > noticeLimit) {
          items.removeLast();
        }
      }
      notices = (count: page.count + 1, items: items);
    }
    _notifySoon();
  }

  void syncDashboardTotal({bool refresh = false}) {
    final current = target;
    if (current == null || !current.signedIn || !dataPipeEnabled) {
      if (_dashboardKey == null) return;
      _dashboardKey = null;
      _dashboardTicket++;
      final dirty = dashboardTotal != null;
      dashboardTotal = null;
      if (dirty) notifyListeners();
      return;
    }
    final key = '${current.url}|${current.token}';
    if (key == _dashboardKey && !refresh) return;
    _dashboardKey = key;
    dashboardTotal = null;
    final ticket = ++_dashboardTicket;
    unawaited(_loadDashboardTotal(ticket, current));
  }

  Future<void> _loadDashboardTotal(int ticket, InstanceRecord record) async {
    final token = record.token;
    if (token == null || token.isEmpty) return;
    try {
      final page = await _clientFor(record.url)
          .dashboards(token: token, offset: 0, limit: 1);
      if (ticket != _dashboardTicket || !dataPipeEnabled) return;
      dashboardTotal = page.count;
      notifyListeners();
    } catch (_) {}
  }

  void _shiftDashboardTotal(int by) {
    if (dashboardTotal case final total?) {
      dashboardTotal = total + by < 0 ? 0 : total + by;
    }
    notifyListeners();
  }

  void _syncNoticeStream() {
    syncDashboardTotal();
    final current = target;
    if (current == null || !current.signedIn) {
      if (_noticeKey != null) _stopNoticeStream();
      return;
    }
    final key = '${current.url}|${current.token}';
    if (key == _noticeKey) return;
    _stopNoticeStream();
    _noticeKey = key;
    final ticket = ++_noticeTicket;
    unawaited(_followNotices(ticket, current));
  }

  void _stopNoticeStream() {
    _noticeTicket++;
    _noticeKey = null;
    _noticeClient?.close();
    _noticeClient = null;
    _noticeSeen.clear();
    _noticeRetrySeconds = 3;
    final dirty = unreadCount != 0 || notices != null || noticeTotal != null;
    notices = null;
    unreadCount = 0;
    noticeTotal = null;
    if (dirty) notifyListeners();
  }

  Future<void> _followNotices(int ticket, InstanceRecord record) async {
    final origin = originOf(record.url);
    final token = record.token;
    if (token == null || token.isEmpty) return;
    try {
      final clientApi = api(origin);
      final unread = clientApi.notices(
        token: token,
        offset: 0,
        limit: 1,
        isRead: false,
      );
      final total = clientApi.notices(token: token, offset: 0, limit: 1);
      final pages = await Future.wait([unread, total]);
      if (ticket != _noticeTicket) return;
      unreadCount = pages[0].count;
      noticeTotal = pages[1].count;
      notifyListeners();
    } catch (_) {}
    while (ticket == _noticeTicket) {
      final client = http.Client();
      _noticeClient = client;
      var received = false;
      try {
        await for (final notice in api(origin).watchNotices(token, client)) {
          if (ticket != _noticeTicket) return;
          received = true;
          _takeNotice(notice);
        }
      } on ApiException catch (error) {
        if (error.status >= 400 && error.status < 500) return;
      } catch (_) {
      } finally {
        client.close();
        if (identical(_noticeClient, client)) _noticeClient = null;
      }
      if (ticket != _noticeTicket) return;
      // A dead stream is retried 3, 6, 12 ... 60 seconds apart. A stream
      // that proved alive with at least one notice starts the ladder again.
      await Future<void>.delayed(Duration(seconds: _noticeRetrySeconds));
      _noticeRetrySeconds = received
          ? 3
          : (_noticeRetrySeconds * 2 < 60 ? _noticeRetrySeconds * 2 : 60);
    }
  }

  Future<RegistryRepo> readRepo(String uuid) async {
    final current = _signedTarget();
    final repo = await _clientFor(current.url).readRepo(current.token!, uuid);
    _replaceListedRepo(repo);
    unawaited(ensureIcon(repo.iconUuid));
    return repo;
  }

  Future<RegistryRepo> createRepo({
    required String url,
    required String platform,
    required bool public,
    String? username,
    String? pat,
  }) async {
    final current = _signedTarget();
    final repo = await _clientFor(current.url).createRepo(
      current.token!,
      url: url,
      platform: platform,
      public: public,
      username: username,
      pat: pat,
    );
    unawaited(ensureIcon(repo.iconUuid));
    return repo;
  }

  Future<void> deleteRepo(String uuid) async {
    final current = _signedTarget();
    await _clientFor(current.url).deleteRepo(current.token!, uuid);
    final page = registry;
    if (page == null) return;
    registry = (
      count: page.count > 0 ? page.count - 1 : 0,
      repos: [
        for (final item in page.repos)
          if (item.uuid != uuid) item,
      ],
    );
    notifyListeners();
  }

  void _replaceListedRepo(RegistryRepo repo) {
    final page = registry;
    if (page == null) return;
    if (!page.repos.any((item) => item.uuid == repo.uuid)) return;
    registry = (
      count: page.count,
      repos: [
        for (final item in page.repos)
          if (item.uuid == repo.uuid) repo else item,
      ],
    );
    notifyListeners();
  }

  Future<void> blockUnitCreation(String uuid, bool blocked) {
    final current = _staffTarget();
    return _clientFor(current.url)
        .blockUnitCreation(current.token!, uuid, blocked);
  }

  Future<void> updateLocalRepo(String uuid) async {
    final current = _signedTarget();
    await _clientFor(current.url).updateLocalRepository(current.token!, uuid);
  }

  Future<RepoCredentials?> readRepoCredentials(String uuid) async {
    final current = _signedTarget();
    return _clientFor(current.url).repoCredentials(current.token!, uuid);
  }

  Future<void> saveRepoCredentials(
    String uuid,
    String username,
    String pat,
  ) async {
    final current = _signedTarget();
    await _clientFor(current.url)
        .setRepoCredentials(current.token!, uuid, username, pat);
  }

  /// The client of one instance, shared by every call to that origin.
  PepeunitApi _clientFor(String url) =>
      api(originOf(canonicalInstanceUrl(url)));

  PepeunitApi get _api => _clientFor(_signedTarget().url);

  String get _token => _signedTarget().token!;

  Future<({int count, List<DirectoryUser> users})> listUsers({
    required int offset,
    required int limit,
    required String search,
    List<String> roles = userRoles,
    List<String> statuses = userStatuses,
    String order = 'desc',
  }) {
    final token = _token;
    if (roles.isEmpty || statuses.isEmpty) {
      return Future.value((count: 0, users: const <DirectoryUser>[]));
    }
    return _api.directoryUsers(
      token: token,
      offset: offset,
      limit: cappedLimit(limit),
      search: search,
      roles: roles,
      statuses: statuses,
      order: order,
    );
  }

  Future<({int count, List<RegistryRepo> repos})> listRepos({
    required int offset,
    required int limit,
    required String search,
    String order = 'asc',
    bool? public,
    bool? hasManifest,
  }) => _api.repos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
    order: order,
    public: public,
    hasManifest: hasManifest,
  );

  Future<int> profileRepositoryCount() async {
    final current = _signedTarget();
    final creator = current.userUuid;
    if (creator == null || creator.isEmpty) throw StateError('user');
    final page = await _api.repos(
      token: current.token!,
      creatorUuid: creator,
      offset: 0,
      limit: 0,
      order: 'asc',
      search: '',
    );
    return page.count;
  }

  Future<UnitOverview> unitOverview() {
    final current = _signedTarget();
    return _clientFor(current.url).unitOverview(current.token!);
  }

  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) {
    final current = query ?? unitQuery;
    final target = _signedTarget();
    final ownerFilters =
        !federationApiAvailable ||
        current.owner == 'mine' &&
            (creatorUuid == null || creatorUuid == target.userUuid);
    if (!federationApiAvailable && current.visibility.isEmpty ||
        ownerFilters && current.autos.isEmpty) {
      return Future.value((count: 0, units: const <Unit>[]));
    }
    final mine = current.owner == 'mine' ? target.userUuid : null;
    return _api.units(
      token: _token,
      offset: offset,
      limit: cappedLimit(limit),
      search: current.text,
      order: current.order,
      creatorUuid: creatorUuid ?? mine,
      visibility: federationApiAvailable ? null : current.visibilityFilter,
      auto: ownerFilters ? current.autoOnly : null,
      status: ownerFilters ? current.status?.wire : null,
      inputUuid: inputUuid,
      includeIos: includeIos,
      ioTypes: ioTypes,
    );
  }

  Future<Unit> readUnit(String uuid) async {
    final unit = await _api.readUnit(_token, uuid);
    unawaited(ensureIcon(unit.iconUuid));
    return unit;
  }

  Future<Unit> createUnit(Map<String, Object?> body) =>
      _api.createUnit(_token, body);

  Future<UnitUpdatePreview> checkManualUpdate(
    String uuid,
    Map<String, Object?> patch,
  ) => _api.checkManualUpdate(_token, uuid, patch);

  Future<Unit> updateUnit(String uuid, Map<String, Object?> patch) =>
      _api.updateUnit(_token, uuid, patch);

  Future<void> deleteUnit(String uuid) => _api.deleteUnit(_token, uuid);

  Future<UnitEnvironment> unitEnv(String uuid) => _api.unitEnv(_token, uuid);

  Future<num> unitEnvMaxChars(String uuid) =>
      _api.unitEnvMaxChars(_token, uuid);

  Future<void> setUnitEnv(String uuid, UnitEnvironment env) =>
      _api.setUnitEnv(_token, uuid, env);

  Future<void> resetUnitEnv(String uuid) => _api.resetUnitEnv(_token, uuid);

  Future<({int count, List<RepoTag> tags})> repositoryTags(
    String uuid, {
    String? branch,
    bool releasesOnly = false,
    String search = '',
    int offset = 0,
    int limit = 100,
  }) => _api.repositoryTags(
    _token,
    uuid,
    branch: branch,
    releasesOnly: releasesOnly,
    search: search,
    offset: offset,
    limit: limit,
  );

  Future<List<String>> firmwareAssets(
    String uuid, {
    required String branch,
    String? tagUuid,
  }) => _api.firmwareAssets(_token, uuid, branch: branch, tagUuid: tagUuid);

  Future<String?> saveUnitEnvFile(String uuid) {
    final api = _api;
    final token = _token;
    return files.saveEnvironment(
      loadBytes: () => api.unitEnvFile(token, uuid),
      dialogTitle: localized(vault.language, 'Сохранить .env', 'Save .env'),
    );
  }

  Future<Uint8List> unitIoTopics(String uuid) =>
      _api.unitIoTopics(_token, uuid);

  Future<String> unitStateStorage(String uuid) =>
      _api.unitStateStorage(_token, uuid);

  Future<void> bulkUpdateUnits() => _api.bulkUpdateUnits(_token);

  Future<({int count, List<UnitLog> logs})> unitLogs({
    required String uuid,
    required int offset,
    required int limit,
    List<String>? levels,
  }) => _api.unitLogs(
    token: _token,
    uuid: uuid,
    offset: offset,
    limit: cappedLimit(limit),
    levels: levels,
  );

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

  Future<Uint8List> unitFirmware(String uuid, String tagUuid, String asset) =>
      _api.unitFirmware(_token, uuid, tagUuid, asset);

  Future<UnitDocumentation> unitDocumentation(String uuid) =>
      _api.unitDocumentation(_token, uuid);

  Future<String> manifestReadme(Uint8List yaml) =>
      _api.manifestReadme(_token, yaml);

  Future<List<ManifestIssue>> validateManifest(Uint8List yaml) {
    final current = target;
    if (current == null) {
      throw const LocalFailure(
        'Выберите инстанс для проверки манифеста',
        'Choose an instance to validate the manifest',
      );
    }
    if (!current.signedIn && (federationApiAvailable || targetProfilePending)) {
      throw const LocalFailure('Нет входа', 'Not signed in');
    }
    return _clientFor(current.url).validateManifest(current.token, yaml);
  }

  Future<Uint8List> downloadUnitLogs(String uuid) =>
      _api.downloadUnitLogs(_token, uuid);

  Future<({int count, List<Dashboard> dashboards})> listDashboards({
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    final deletionRevision = _dashboardDeletionRevision;
    final page = await _api.dashboards(
      token: _token,
      offset: offset,
      limit: cappedLimit(limit),
      search: search,
      order: order,
    );
    if (deletionRevision == _dashboardDeletionRevision &&
        search.isEmpty &&
        page.count != dashboardTotal) {
      dashboardTotal = page.count;
      notifyListeners();
    }
    return page;
  }

  Future<Dashboard> readDashboard(String uuid) =>
      _api.readDashboard(_token, uuid);

  Future<Dashboard> createDashboard(String name) async {
    final dashboard = await _api.createDashboard(_token, name);
    _shiftDashboardTotal(1);
    return dashboard;
  }

  Future<Dashboard> importDashboard(Dashboard board) async {
    final current = _signedTarget();
    final token = current.token!;
    final epoch = _targetEpoch;
    final dashboard = await _clientFor(current.url)
        .importDashboard(token, board);
    if (!_disposed && epoch == _targetEpoch && current.token == token) {
      _shiftDashboardTotal(1);
    }
    return dashboard;
  }

  Future<DashboardBindingHint?> dashboardBinding(
    String uuid, {
    required bool control,
    Map<String, Object?>? command,
  }) async {
    final current = _signedTarget();
    try {
      return await _clientFor(current.url).dashboardBinding(
        current.token!,
        uuid,
        control: control,
        command: command,
      );
    } on ApiException catch (error) {
      final code = backendErrorCode(error.body);
      if (error.status == 404 ||
          const {
            100110, // ACCESS_NOT_CREATOR
            100115, // ACCESS_PRIVATE_VISIBILITY
            929100, // UNIT_IO_NOT_FOUND
          }.contains(code) ||
          command != null &&
              const {
                287111, // DASHBOARD_SETTINGS_INVALID
                385100, // GIT_REPO_VERSION_MISSING
                531101, // MQTT_PAYLOAD_TOO_LARGE
                920100, // UNIT_NOT_FOUND
                929105, // UNIT_IO_NOT_INPUT
                929108, // UNIT_IO_STATE_JSON_INVALID
                929109, // UNIT_IO_STATE_INVALID
              }.contains(code)) {
        return null;
      }
      rethrow;
    }
  }

  Future<Dashboard> createUnitDashboard(String uuid) async {
    if (!dataPipeEnabled) {
      throw const LocalFailure(
        'На инстансе отключён DataPipe.',
        'DataPipe is disabled on this instance.',
      );
    }
    final current = _signedTarget();
    final token = current.token!;
    final epoch = _targetEpoch;
    final dashboard = await _clientFor(current.url)
        .createUnitDashboard(token, uuid);
    if (!_disposed &&
        _targetEpoch == epoch &&
        target == current &&
        current.token == token &&
        dataPipeEnabled) {
      _shiftDashboardTotal(1);
    }
    return dashboard;
  }

  Future<Dashboard> saveDashboard(Dashboard board) =>
      _api.saveDashboard(_token, board);

  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) =>
      _api.dashboardData(_token, uuid, from: from, to: to, previous: previous);

  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) => _api.previewDashboardData(
    _token,
    uuid,
    tiles: tiles,
    timeRangeSeconds: timeRangeSeconds,
    from: from,
    to: to,
    previous: previous,
  );

  Future<({int count, List<Unit> units})> listDashboardSharedUnits({
    required int offset,
    required int limit,
    required String search,
  }) => _api.dashboardSharedUnits(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
  );

  Future<DashboardSourceSchema> inspectDashboardSource(String uuid) async {
    final schema = await readUnitIoSchema(uuid);
    return DashboardSourceSchema.fromDefinition(schema?.valueType);
  }

  Future<void> deleteDashboard(String uuid) async {
    final scope = controlScope;
    await _api.deleteDashboard(_token, uuid);
    _dashboardDeletionRevision++;
    _shiftDashboardTotal(-1);
    if (scope == null) return;
    final bindings = vault.dashboardShortcuts[scope];
    if (bindings == null) return;
    final remaining = bindings
        .where((binding) => binding.target.dashboardUuid != uuid)
        .toList();
    if (remaining.length != bindings.length) {
      await _writeDashboardShortcuts(scope, remaining);
    }
  }

  /// Direction of every IO seen so far, so a child screen takes its color
  /// before its own request returns.
  final _ioInputs = <String, bool>{};

  bool? ioIsInput(String uuid) => _ioInputs[uuid];

  void _noteIo(UnitIo io) => _ioInputs[io.uuid] = io.input;

  Future<({int count, List<UnitIo> ios})> listIos({
    required int offset,
    required int limit,
    String? unitUuid,
    List<String>? types,
  }) async {
    final page = await _api.unitIos(
      token: _token,
      offset: offset,
      limit: cappedLimit(limit),
      unitUuid: unitUuid,
      types: types,
    );
    page.ios.forEach(_noteIo);
    return page;
  }

  Future<({int count, List<UnitIo> ios})> listDashboardIos(
    String unitUuid, {
    required int offset,
    required int limit,
    String search = '',
  }) => _api.dashboardIos(
    token: _token,
    unitUuid: unitUuid,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
  );

  Future<({int count, List<UnitIo> ios})> listLinkedInputs(
    String outputUuid, {
    required int offset,
    required int limit,
  }) => _api.unitIos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    outputUuid: outputUuid,
    types: const ['Input'],
  );

  Future<Map<String, String>> visibleUnitNames(Set<String> uuids) =>
      _api.unitNames(_token, uuids);

  Future<({int count, List<UnitIo> ios})> searchIos({
    required int offset,
    required int limit,
    required String search,
    String? unitUuid,
    List<String>? types,
  }) => _api.unitIos(
    token: _token,
    offset: offset,
    limit: cappedLimit(limit),
    search: search,
    unitUuid: unitUuid,
    types: types,
  );

  Future<UnitIo> readUnitIo(String uuid) async {
    final io = await _api.readUnitIo(_token, uuid);
    _noteIo(io);
    return io;
  }

  Future<UnitIoSchema?> readUnitIoSchema(String uuid) =>
      _api.readUnitIoSchema(_token, uuid);

  Future<UnitIo> updateUnitIo(String uuid, Map<String, Object?> patch) async {
    final io = await _api.updateUnitIo(_token, uuid, patch);
    _noteIo(io);
    return io;
  }

  Future<UnitIo> setInputState(String uuid, String state) async {
    final current = _signedTarget();
    final api = _clientFor(current.url);
    return api.setInputState(current.token!, uuid, state);
  }

  Future<void> publishUnitIoMessage(String uuid, String payload) {
    final current = _signedTarget();
    return _clientFor(current.url)
        .publishInputMessage(current.token!, uuid, payload);
  }

  Future<void> validateDashboardControlPayload(
    String unitIoUuid,
    String payload,
  ) {
    final current = _signedTarget();
    return _clientFor(current.url)
        .checkInputState(current.token!, unitIoUuid, payload);
  }

  String? get controlScope {
    final current = target;
    final user = current?.userUuid;
    if (current == null || !current.signedIn || user == null) return null;
    return jsonEncode([current.url, user]);
  }

  List<DashboardShortcutBinding> get dashboardShortcuts => isNativeDesktop
      ? vault.dashboardShortcuts[controlScope] ?? const []
      : const [];

  String? dashboardShortcut(DashboardShortcutTarget target) =>
      dashboardShortcuts
          .where((binding) => binding.target == target)
          .firstOrNull
          ?.shortcut;

  void checkDashboardShortcuts(
    String scope,
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) {
    if (!isNativeDesktop) return;
    _controlTarget(scope);
    _dashboardShortcutChanges(dashboardUuid, tileUuid, shortcuts);
  }

  Future<void> setDashboardShortcuts(
    String scope,
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) async {
    if (!isNativeDesktop) return;
    _controlTarget(scope);
    final updated = _dashboardShortcutChanges(
      dashboardUuid,
      tileUuid,
      shortcuts,
    );
    await _writeDashboardShortcuts(scope, updated);
  }

  Future<void> _writeDashboardShortcuts(
    String scope,
    List<DashboardShortcutBinding> updated,
  ) async {
    if (updated.isEmpty) {
      if (vault.dashboardShortcuts.remove(scope) == null) return;
    } else {
      vault.dashboardShortcuts[scope] = List.unmodifiable(updated);
    }
    await _commit();
  }

  List<DashboardShortcutBinding> _dashboardShortcutChanges(
    String dashboardUuid,
    String tileUuid,
    Map<DashboardShortcutTarget, String> shortcuts,
  ) {
    final updated = [
      for (final binding in dashboardShortcuts)
        if (binding.target.dashboardUuid != dashboardUuid ||
            binding.target.tileUuid != tileUuid)
          binding,
    ];
    final reserved = {
      ?vault.controlShortcut,
      for (final binding in updated) binding.shortcut,
    };
    for (final entry in shortcuts.entries) {
      final target = entry.key;
      if (target.dashboardUuid != dashboardUuid ||
          target.tileUuid != tileUuid) {
        throw _missingDashboardShortcut;
      }
      final shortcut = _shortcut(entry.value);
      if (shortcut == null) continue;
      if (!reserved.add(shortcut)) throw _duplicateShortcut;
      updated.add(DashboardShortcutBinding(target, shortcut));
    }
    return updated;
  }

  Set<String> failedDesktopShortcuts = const {};
  ({String scope, String error})? _backgroundControlFailure;
  final _runningDashboardControls = <(String, String, String), Future<void>>{};
  final _dashboardShortcutActivations =
      StreamController<
        ({String scope, DashboardShortcutTarget target})
      >.broadcast();

  Stream<({String scope, DashboardShortcutTarget target})>
  get dashboardShortcutActivations => _dashboardShortcutActivations.stream;

  String? get controlShortcutId => switch (vault.controlShortcut) {
    final shortcut? => 'open:$shortcut',
    null => null,
  };

  void updateDesktopShortcuts(Set<String> failed) {
    if (setEquals(failedDesktopShortcuts, failed)) return;
    failedDesktopShortcuts = Set.unmodifiable(failed);
    _notifySoon();
  }

  String? get backgroundControlError {
    final failure = _backgroundControlFailure;
    return failure?.scope == controlScope ? failure?.error : null;
  }

  void reportBackgroundControlError(String scope, String? error) {
    if (controlScope != scope) return;
    _backgroundControlFailure = error == null
        ? null
        : (scope: scope, error: error);
    _notifySoon();
  }

  Future<void> setControlShortcut(String raw) async {
    final shortcut = _shortcut(raw);
    if (shortcut != null &&
        dashboardShortcuts.any((binding) => binding.shortcut == shortcut)) {
      throw _duplicateShortcut;
    }
    if (vault.controlShortcut == shortcut) return;
    vault.controlShortcut = shortcut;
    await _commit();
  }

  Future<void> requestUnitFirmwareUpdate(String uuid, {bool latest = true}) {
    final current = _signedTarget();
    return _clientFor(current.url)
        .requestFirmwareUpdate(current.token!, uuid, latest: latest);
  }

  Future<void> sendUnitCommand(String unitUuid, String topic) async {
    final command = unitInputCommands[topic];
    if (command == null) throw ArgumentError.value(topic, 'topic');
    final current = _signedTarget();
    final api = _clientFor(current.url);
    final token = current.token!;
    final limit = cappedLimit(16);
    for (var offset = 0; ; offset += limit) {
      final page = await api.unitIos(
        token: token,
        offset: offset,
        limit: limit,
        unitUuid: unitUuid,
        types: const ['Input'],
        search: topic,
      );
      if (target?.url != current.url || target?.token != token) {
        throw const LocalFailure(
          'Активный инстанс или сеанс изменился.',
          'The active instance or session changed.',
        );
      }
      final input = page.ios.where((io) {
        return io.unitUuid == unitUuid && io.input && io.topic == topic;
      }).firstOrNull;
      if (input != null) {
        return api.publishInputMessage(
          token,
          input.uuid,
          jsonEncode({'command': command}),
        );
      }
      if (page.ios.isEmpty || offset + limit >= page.count) break;
    }
    throw LocalFailure(
      'В выбранной версии аппарата нет входа $topic.',
      'The selected unit version has no $topic input.',
    );
  }

  Future<void> fireBoundDashboardShortcut(
    String scope,
    DashboardShortcutBinding binding,
  ) async {
    if (!isNativeDesktop || !dataPipeEnabled) return;
    final current = _controlTarget(scope);
    final target = binding.target;
    if (dashboardShortcut(target) != binding.shortcut) return;
    final board = await _clientFor(current.url)
        .readDashboard(current.token!, target.dashboardUuid);
    if (!dataPipeEnabled) return;
    _controlTarget(scope);
    if (dashboardShortcut(target) != binding.shortcut) return;
    final action = target.resolve(board);
    if (action == null) throw _missingDashboardShortcut;
    await fireDashboardControl(
      scope,
      target.tileUuid,
      target.fingerprint,
      action.unitIoUuid,
      action.payload,
    );
    if (!_disposed && dataPipeEnabled && controlScope == scope) {
      _dashboardShortcutActivations.add((scope: scope, target: target));
    }
  }

  Future<void> fireDashboardControl(
    String scope,
    String tileUuid,
    String action,
    String input,
    String payload,
  ) => _fireDashboardControl(
    scope,
    tileUuid,
    action,
    (api, token) => api.publishInputMessage(token, input, payload),
  );

  Future<void> fireDashboardFirmwareUpdate(
    String scope,
    String tileUuid,
    String input,
  ) => _fireDashboardControl(
    scope,
    tileUuid,
    '$dashboardFirmwareUpdateMode:$input',
    (api, token) async {
      final io = await api.readUnitIo(token, input);
      if (_disposed || _controlTarget(scope).token != token) {
        throw const LocalFailure(
          'Активный инстанс или сеанс изменился.',
          'The active instance or session changed.',
        );
      }
      if (io.uuid != input ||
          !io.input ||
          io.topic != firmwareUpdateInputTopic ||
          io.unitUuid.isEmpty ||
          !unitOwnedBy(io.creatorUuid, target?.userUuid)) {
        throw const LocalFailure(
          'Вход обновления прошивки недоступен.',
          'The firmware update input is unavailable.',
        );
      }
      await api.requestFirmwareUpdate(token, io.unitUuid, latest: false);
    },
  );

  Future<void> _fireDashboardControl(
    String scope,
    String tileUuid,
    String action,
    Future<void> Function(PepeunitApi, String) send,
  ) async {
    if (!dataPipeEnabled) {
      throw const LocalFailure(
        'На инстансе отключён DataPipe.',
        'DataPipe is disabled on this instance.',
      );
    }
    final current = _controlTarget(scope);
    final key = (scope, tileUuid, action);
    final running = _runningDashboardControls[key];
    if (running != null) return running;

    final request = send(_clientFor(current.url), current.token!);
    _runningDashboardControls[key] = request;
    try {
      await request;
    } finally {
      _runningDashboardControls.remove(key);
    }
  }

  InstanceRecord _controlTarget(String scope) {
    if (controlScope != scope) {
      throw const LocalFailure(
        'Войдите на инстанс, для которого сохранена команда.',
        'Sign into the instance where this command was saved.',
      );
    }
    return _signedTarget();
  }

  static const _duplicateShortcut = LocalFailure(
    'Это сочетание уже назначено в клиенте.',
    'This shortcut is already assigned in the client.',
  );

  static const _missingDashboardShortcut = LocalFailure(
    'Команда на панели изменилась. Проверьте сочетание клавиш в настройках плитки.',
    'The dashboard command changed. Check its shortcut in the tile settings.',
  );

  String? _shortcut(String raw) {
    if (raw.trim().isEmpty) return null;
    return normalizeShortcut(raw) ??
        (throw const LocalFailure(
          'Введите сочетание клавиш, например Ctrl+Alt+K.',
          'Enter a shortcut such as Ctrl+Alt+K.',
        ));
  }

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

  Future<void> createIoLink({
    required String outputUuid,
    required String inputUuid,
  }) => _api.createIoLink(_token, outputUuid: outputUuid, inputUuid: inputUuid);

  Future<IoLinkCompatibility> checkLinkCompatibility({
    required String outputUuid,
    required String inputUuid,
  }) => _api.checkLinkCompatibility(
    _token,
    outputUuid: outputUuid,
    inputUuid: inputUuid,
  );

  Future<void> deleteIoLink({
    required String outputUuid,
    required String inputUuid,
  }) => _api.deleteIoLink(_token, outputUuid: outputUuid, inputUuid: inputUuid);

  Future<Map<String, Object?>> pipeOptions(String uuid) =>
      _api.pipeOptions(_token, uuid);

  Future<List<PipeIssue>> checkPipe(String uuid, Uint8List yml) =>
      _api.checkPipe(_token, yml, uuid: uuid);

  Future<void> setPipe(String uuid, Uint8List yml) =>
      _api.setPipe(_token, uuid, yml);

  Future<Uint8List> pipeConfig(String uuid) => _api.pipeConfig(_token, uuid);

  Future<({int count, List<PipeRow> rows})> pipeData({
    required String uuid,
    required String type,
    required int offset,
    required int limit,
  }) => _api.pipeData(
    token: _token,
    uuid: uuid,
    type: type,
    offset: offset,
    limit: cappedLimit(limit),
  );

  Future<Uint8List> pipeCsv(String uuid) => _api.pipeCsv(_token, uuid);

  Future<void> uploadPipeCsv(String uuid, Uint8List csv) =>
      _api.uploadPipeCsv(_token, uuid, csv);

  Future<void> deletePipeData(String uuid) => _api.deletePipeData(_token, uuid);

  // The permissions API was removed in 1.7. A dialog opened on an older
  // instance can outlive a session change.
  String get _permissionToken {
    if (federationApiAvailable || targetProfilePending) {
      throw const LocalFailure(
        'Управление доступом недоступно на этом инстансе',
        'This instance does not support access grants',
      );
    }
    return _token;
  }

  Future<({int count, List<AccessGrant> grants})> accessGrants({
    required String resourceUuid,
    required String resourceType,
    required int offset,
    required int limit,
  }) => _api.accessGrants(
    token: _permissionToken,
    resourceUuid: resourceUuid,
    resourceType: resourceType,
    offset: offset,
    limit: cappedLimit(limit),
  );

  Future<AccessGrant> createAccess({
    required String agentUuid,
    required String agentType,
    required String resourceUuid,
    required String resourceType,
  }) => _api.createAccess(
    _permissionToken,
    agentUuid: agentUuid,
    agentType: agentType,
    resourceUuid: resourceUuid,
    resourceType: resourceType,
  );

  Future<void> deleteAccess(AccessGrant grant) => _api.deleteAccess(
    _permissionToken,
    agentUuid: grant.agentUuid,
    resourceUuid: grant.resourceUuid,
  );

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

  /// Admin and Owner. Schedules an update of every repository.
  Future<void> updateAllRepos() async {
    final current = _staffTarget();
    await _clientFor(current.url).updateAllRepos(current.token!);
  }

  Future<DirectoryUser> readMember(String uuid) async {
    final current = _signedTarget();
    final user = await _clientFor(current.url)
        .readDirectoryUser(current.token!, uuid);
    unawaited(ensureIcon(user.iconUuid));
    return user;
  }

  Future<DirectoryUser> grantMember(String uuid) {
    return _changeMember(
      uuid,
      (client, token) => client.grantAdmin(token, uuid),
      owner: true,
    );
  }

  Future<DirectoryUser> revokeMember(String uuid) {
    return _changeMember(
      uuid,
      (client, token) => client.revokeAdmin(token, uuid),
      owner: true,
    );
  }

  Future<DirectoryUser> blockMember(String uuid) {
    return _changeMember(
      uuid,
      (client, token) => client.blockUser(token, uuid),
    );
  }

  Future<DirectoryUser> unblockMember(String uuid) {
    return _changeMember(
      uuid,
      (client, token) => client.unblockUser(token, uuid),
    );
  }

  /// Loads every icon the current instance still lacks, through [IconStore].
  Future<void> ensureIcons(Iterable<String?> uuids) {
    final current = target;
    if (current == null) return Future<void>.value();
    return _fillIcons(url: current.url, uuids: uuids, active: () => !_disposed);
  }

  Future<void> ensureIcon(String? uuid) => ensureIcons([uuid]);

  Future<void> selectTarget(String raw) async {
    if (!vault.hasKey) throw const LocalFailure('Нет ключа', 'No key');
    final url = canonicalInstanceUrl(raw);
    targetSettings = null;
    _activate(url);
    final epoch = _targetEpoch;
    await _commit();
    if (!_disposed && epoch == _targetEpoch) await refreshTarget();
  }

  Future<void> clearTarget() async {
    _ticket++;
    _targetEpoch++;
    _clearCatalogs();
    peers.clear();
    discovered.clear();
    for (final instance in vault.instances) {
      instance.active = false;
    }
    targetSettings = null;
    _profileSync = null;
    profileLoadFailure = null;
    networkFailure = null;
    _checkingTargetProfile = false;
    _targetProfileFailure = null;
    networkBusy = false;
    _syncNoticeStream();
    await _commit();
  }

  /// Reads the code names the backend lists, once per run. A failure is
  /// ignored: an error with a code then gets the general line of its status.
  Future<void> _learnErrorCodes(PepeunitApi client, String token) async {
    if (ErrorCatalog.loaded) return;
    try {
      ErrorCatalog.learn(await client.errorCodes(token));
    } catch (_) {}
  }

  /// One line of a sync report: the host, then what went wrong in words.
  String _problem(String host, Object error) =>
      '$host: ${describeFailure('$error', vault.language)}';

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
      await _ensureTargetSession(current, client);
      if (!active()) return;
      final token = _token;
      final portrait = await _fetchPortrait(current.url, token);
      if (!active()) return;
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
      currentIcon = _loadPortraitIcon(current.url, active);
      unawaited(_learnErrorCodes(client, token));
      final profile = _profileSync;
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
        return;
      }
      final limit = effective.pagination < 1 ? 100 : effective.pagination;
      final pageLimit = cappedLimit(limit);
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
            fetch: (offset) =>
                client.peerUrls(offset: offset, limit: pageLimit),
          ),
        ),
        readDirectory(
          collectPages(
            fetch: (offset) => client.peers(offset: offset, limit: pageLimit),
          ),
        ),
      ).wait;
      if (ticket != _ticket || _disposed) return;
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
              url != current.url &&
              (!knownUrls.contains(url) || !portraits.containsKey(url)),
        ),
        active,
      );
    } catch (error) {
      if (ticket != _ticket || _disposed) return;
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
      if (ticket == _ticket && !_disposed) {
        networkBusy = false;
        if (checkedProfile || !current.signedIn) _syncNoticeStream();
        notifyListeners();
      }
    }
  }

  Future<void> _restoreProfile(
    _ProfileSync profile,
    InstanceRecord record,
    PepeunitApi client,
  ) async {
    final report = await _receiveProfile(record, client, profile);
    if (_disposed || !identical(_profileSync, profile)) return;
    _profileSync = null;
    profileLoadFailure = report.problems.isEmpty
        ? null
        : report.problems.join('\n');
    notifyListeners();
  }

  Future<SyncReport> saveProfileSettings(String login) async {
    if (!vault.hasKey || profileLoading) return const SyncReport(0, []);
    if (!loginStorable(login)) {
      throw const LocalFailure(
        'Проверьте логин в начале формы.',
        'Check the login at the top of the form.',
      );
    }
    final epoch = _targetEpoch;
    final current = target;
    await setLogin(login);
    if (_disposed || epoch != _targetEpoch || !identical(current, target)) {
      return const SyncReport(0, []);
    }
    return _transferProfile(_ProfileTransfer.settings);
  }

  /// Pushes the local profile to the favorite instance at most once a minute.
  Future<SyncReport> broadcast() => _transferProfile(_ProfileTransfer.send);

  /// Copies the favorite instance's profile onto this device.
  Future<SyncReport> recall() => _transferProfile(_ProfileTransfer.receive);

  Future<SyncReport> _transferProfile(_ProfileTransfer action) async {
    if (!vault.hasKey) return const SyncReport(0, ['no-key']);
    final current = vault.target;
    final send = action == _ProfileTransfer.send;
    final receive = action == _ProfileTransfer.receive;
    if (current == null || (send && profileCooldownLeft != Duration.zero)) {
      return const SyncReport(0, []);
    }
    final profile = _profileSync = _ProfileSync(vault);
    final epoch = _targetEpoch;
    final url = current.url;
    final host = instanceHost(url);
    bool active() =>
        !_disposed &&
        epoch == _targetEpoch &&
        identical(target, current) &&
        identical(_profileSync, profile);
    try {
      if (send) {
        vault.profileSentAt = DateTime.now().millisecondsSinceEpoch;
        await _commit();
        if (!active()) return const SyncReport(0, []);
      } else if (receive) {
        profileLoadFailure = null;
      }
      final client = _clientFor(url);
      await _ensureTargetSession(current, client);
      if (!active()) return const SyncReport(0, []);
      if (receive) return await _receiveProfile(current, client, profile);

      final token = current.token!;
      final userUuid = current.userUuid!;
      final png = send ? iconBytes(profile.icon) : null;
      final legacy = legacyProfile;
      final minutes = int.tryParse(profile.timeZone);
      final problems = <String>[];
      Future<void> run(String section, Future<void> job) async {
        try {
          await job;
        } catch (error) {
          problems.add('$section — ${_problem(host, error)}');
        }
      }

      await Future.wait([
        if (png != null)
          run(
            localized(profile.language, 'Аватар', 'Avatar'),
            client.uploadIcon(token, userUuid, png),
          ),
        run(
          localized(profile.language, 'Профиль', 'Profile'),
          client.updateLogin(
            token,
            userUuid,
            profile.login,
            language: !legacy && knownLanguage(profile.language)
                ? profile.language
                : null,
            timeZone: !legacy && minutes != null && knownTimeZone(minutes)
                ? minutes
                : null,
          ),
        ),
        run(
          localized(profile.language, 'Уведомления', 'Notifications'),
          client.updateNotificationSettings(token, profile.alerts.toPatch()),
        ),
      ]);
      if (!active()) return const SyncReport(0, []);
      await _commit();
      return SyncReport(problems.isEmpty ? 1 : 0, problems);
    } catch (error) {
      if (!active()) return const SyncReport(0, []);
      return SyncReport(0, [_problem(host, error)]);
    } finally {
      if (identical(_profileSync, profile)) _profileSync = null;
    }
  }

  /// Each field keeps any local edit made while the profile was in flight.
  Future<SyncReport> _receiveProfile(
    InstanceRecord record,
    PepeunitApi client,
    _ProfileSync profile,
  ) async {
    final epoch = _targetEpoch;
    final token = record.token!;
    final userUuid = record.userUuid!;
    final publicKey = vault.publicKey;
    final url = record.url;
    final host = instanceHost(url);
    bool active() =>
        !_disposed &&
        epoch == _targetEpoch &&
        identical(target, record) &&
        vault.publicKey == publicKey &&
        identical(_profileSync, profile) &&
        record.token == token &&
        record.userUuid == userUuid;

    try {
      final user = await client.readDirectoryUser(token, userUuid);
      if (!active()) return const SyncReport(0, []);
      final problems = <String>[];
      Uint8List? png;
      AlertPrefs? alerts;
      final iconUuid = user.iconUuid;
      Future<void> pullIcon() async {
        if (iconUuid == null) return;
        try {
          final bytes = await _icons.load(
            origin: originOf(url),
            uuid: iconUuid,
            fetch: () => client.icon(token, iconUuid),
          );
          if (pngSize(bytes) == null) return;
          if (!profile.atSignIn) {
            png = bytes;
          } else if (active() && vault.iconPng == profile.icon) {
            vault.iconPng = base64.encode(bytes);
            await _commit();
          }
        } catch (error) {
          problems.add(_problem(host, error));
        }
      }

      Future<void> pullAlerts() async {
        try {
          alerts = AlertPrefs.fromPatch(
            await client.notificationSettings(token),
          );
        } catch (error) {
          problems.add(_problem(host, error));
        }
      }

      await Future.wait([pullIcon(), pullAlerts()]);
      if (!active()) return const SyncReport(0, []);
      if (user.login case final login? when vault.login == profile.login) {
        vault.login = login;
      }
      if (user.language case final language?
          when !profile.languageEdited && vault.language == profile.language) {
        vault.language = language;
      }
      if (user.timeZone case final minutes?
          when !profile.timeZoneEdited && vault.timeZone == profile.timeZone) {
        vault.timeZone = minutes.toString();
      }
      final savedPng = png;
      if (savedPng != null && vault.iconPng == profile.icon) {
        vault.iconPng = base64.encode(savedPng);
      }
      final savedAlerts = alerts;
      if (savedAlerts != null && vault.alerts == profile.alerts) {
        vault.alerts = savedAlerts;
      }
      await _commit();
      return SyncReport(problems.isEmpty ? 1 : 0, problems);
    } catch (error) {
      if (!active()) return const SyncReport(0, []);
      return SyncReport(0, [_problem(host, error)]);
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
    bool active() => !_disposed && epoch == _targetEpoch && url != target?.url;
    if (!refresh && portraits.containsKey(url)) {
      await _loadPortraitIcon(url, active);
    } else {
      await _readPortrait(url, active);
    }
  }

  Future<void> loadNetworkAvatars(Iterable<String> urls) async {
    if (federationApiAvailable) return;
    final epoch = _targetEpoch;
    await _loadPortraits(
      urls,
      () => !_disposed && epoch == _targetEpoch,
      onlyMissing: true,
    );
  }

  Future<void> refreshKnownInstances() async {
    if (target != null) return refreshTarget();
    final epoch = _targetEpoch;
    await _loadPortraits(
      visibleInstances(searched: false),
      () => !_disposed && epoch == _targetEpoch,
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
      (federationApiAvailable
          ? target?.managesPeers == true
          : target?.ownsInstance == true);

  Future<void> trackInstance(String raw) async {
    if (!federationApiAvailable) _ownerTarget();
    await createPeer(raw);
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
    if (_disposed || epoch != _targetEpoch || current.token != token) return;
    if (waiting && !finished) {
      federationScanPending = true;
      notifyListeners();
      return;
    }
    if (waiting || uuid != null) await refreshModerationPeers();
  }

  Future<void> loadSettings() async {
    final current = _ownerTarget();
    final epoch = _targetEpoch;
    final settings = await _clientFor(current.url).settings(current.token!);
    if (epoch != _targetEpoch || _disposed) return;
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
    if (epoch != _targetEpoch || _disposed) return;
    _applyTargetSettings(current, settings);
    await _commit();
    if (epoch == _targetEpoch && !_disposed) await refreshTarget();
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

  Future<void> reboot() async {
    final current = _ownerTarget();
    await _clientFor(current.url).reboot(current.token!);
  }

  Future<List<InstanceResourceSample>> instanceResources({
    required DateTime start,
    required DateTime end,
  }) {
    final current = _ownerTarget();
    return _clientFor(current.url)
        .instanceResources(current.token!, start: start, end: end);
  }

  bool canReadInstanceOverview(String url) {
    if (!signedIn) return false;
    if (url == target?.url) {
      return !targetProfilePending && targetProfileFailure == null;
    }
    final portrait = portraitOf(url);
    return !federationApiAvailable &&
        portrait != null &&
        !portrait.version.startsWith('1.7.');
  }

  // The 1.6 overview endpoints are anonymous, including other instances.
  // Never send the current instance's session to another origin.
  String? _overviewToken(String url) {
    if (!canReadInstanceOverview(url)) {
      throw const LocalFailure(
        'Войдите на инстанс, чтобы увидеть статистику',
        'Sign in to this instance to see its statistics',
      );
    }
    return url == target?.url && federationApiAvailable ? _token : null;
  }

  Future<PublicInstanceDashboard> publicInstanceDashboard(String url) async =>
      _clientFor(url).publicInstanceDashboard(token: _overviewToken(url));

  Future<InstanceOverviewResources> publicInstanceResources(String url) async =>
      _clientFor(url).publicInstanceResources(token: _overviewToken(url));

  Future<List<NetworkVersionDay>?> publicInstanceVersions(String url) async =>
      _clientFor(url).publicInstanceVersions(token: _overviewToken(url));

  Future<List<NetworkDeviceHour>?> publicInstanceDevices(String url) async =>
      _clientFor(url).publicInstanceDevices(token: _overviewToken(url));

  Future<InstanceDashboard> instanceDashboard(
    String window, {
    String? group,
    Future<void>? abortTrigger,
    InstanceDashboardResponseCache? responseCache,
  }) {
    final current = _staffTarget();
    return _clientFor(current.url).instanceDashboard(
      current.token!,
      window,
      group: group,
      abortTrigger: abortTrigger,
      responseCache: responseCache,
    );
  }

  Future<InstanceDashboardLogs> instanceDashboardLogs({
    required String window,
    required String source,
    required String search,
    String? level,
    String? container,
    List<String> levels = const [],
    String? view,
    Future<void>? abortTrigger,
  }) {
    final current = _ownerTarget();
    return _clientFor(current.url).instanceDashboardLogs(
      current.token!,
      window: window,
      source: source,
      search: search,
      level: level,
      container: container,
      levels: levels,
      view: view,
      abortTrigger: abortTrigger,
    );
  }

  Future<InstanceNetworkTraffic> instanceNetworkTraffic() {
    final current = _ownerTarget();
    return _clientFor(current.url).instanceNetworkTraffic(current.token!);
  }

  Future<InstanceStorageUsage> instanceStorageUsage() {
    final current = _ownerTarget();
    return _clientFor(current.url).instanceStorageUsage(current.token!);
  }

  /// Backend allows Admin and Owner (`[UserRole.ADMIN]`) to start integration tests.
  Future<void> runIntegrationTests() async {
    final current = _staffTarget();
    await _clientFor(current.url).integrationTests(current.token!);
  }

  Future<void> setInstanceIcon(Uint8List png) async {
    final current = _ownerTarget();
    final epoch = _targetEpoch;
    final newUuid = await _clientFor(current.url)
        .uploadInstanceIcon(current.token!, png);
    if (epoch != _targetEpoch || _disposed) return;
    if (newUuid == null || newUuid.isEmpty) return refreshTarget();
    await _icons.remember(IconStore.keyOf(originOf(current.url), newUuid), png);
    if (epoch != _targetEpoch || _disposed) return;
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

  Future<DirectoryUser> _changeMember(
    String uuid,
    Future<DirectoryUser> Function(PepeunitApi client, String token) change, {
    bool owner = false,
  }) async {
    final current = owner ? _ownerTarget() : _staffTarget();
    final user = await change(_clientFor(current.url), current.token!);
    try {
      if (directory != null) {
        await loadDirectory(offset: directoryOffset, limit: directoryLimit);
      }
    } catch (_) {}
    unawaited(ensureIcon(user.iconUuid));
    return user;
  }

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

  /// Fetches the icons a page still lacks, four requests in flight, and
  /// notifies once for the batch instead of once per icon.
  Future<void> _fillIcons({
    required String url,
    required Iterable<String?> uuids,
    required bool Function() active,
  }) async {
    final record = vault.recordFor(url);
    if (record == null || !record.signedIn) return;
    final token = record.token!;
    final origin = originOf(url);
    bool current() => !_disposed && record.token == token && active();
    final missing = uuids
        .whereType<String>()
        .where(
          (uuid) =>
              uuid.isNotEmpty &&
              _icons.peek(IconStore.keyOf(origin, uuid)) == null,
        )
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    var filled = false;
    await _lanes(missing.length, (index) async {
      if (!current()) return false;
      final uuid = missing[index];
      try {
        await _icons.load(
          origin: origin,
          uuid: uuid,
          fetch: () => api(origin).icon(token, uuid),
        );
        if (!current()) return false;
        filled = true;
      } catch (_) {}
      return true;
    });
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
    final current = vault.target;
    if (current == null || !current.signedIn || !current.managesPeers) {
      throw StateError('role');
    }
    return current;
  }

  InstanceRecord _ownerTarget() {
    final current = vault.target;
    if (current == null || !current.signedIn || !current.ownsInstance) {
      throw StateError('role');
    }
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

  void _activate(String url) {
    if (target?.url != url) {
      _targetEpoch++;
      _ticket++;
      _clearCatalogs();
      peers.clear();
      discovered.clear();
      if (target != null) _profileSync = null;
      profileLoadFailure = null;
      _checkingTargetProfile = true;
      _targetProfileFailure = null;
    }
    var found = false;
    for (final instance in vault.instances) {
      instance.active = instance.url == url;
      if (instance.active) found = true;
    }
    if (!found) {
      vault.instances.add(InstanceRecord(url: url, active: true));
    }
  }

  void _clearCatalogs() {
    if (federationSummary != null) {
      peers.clear();
      discovered.clear();
    }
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

  InstanceRecord _ensureRecord(String url) {
    final existing = vault.recordFor(url);
    if (existing != null) return existing;
    final created = InstanceRecord(url: url);
    vault.instances.add(created);
    return created;
  }

  Future<void> _ensureTargetSession(
    InstanceRecord record,
    PepeunitApi client,
  ) async {
    if (!vault.hasKey) return;
    final epoch = _targetEpoch;
    if (_sessionRefresh case (epoch: final activeEpoch, :final ready)
        when epoch == activeEpoch) {
      return ready;
    }
    final ready = _validateOrOpenSession(record, client);
    _sessionRefresh = (epoch: epoch, ready: ready);
    try {
      await ready;
    } finally {
      if (_sessionRefresh?.ready == ready) _sessionRefresh = null;
    }
  }

  Future<void> _validateOrOpenSession(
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
        if (sameSession()) record.role = user.role;
        return;
      } on ApiException catch (error) {
        if (!sameSession()) return;
        if (error.status != 401 && error.status != 403) rethrow;
        record.token = null;
        record.role = null;
      }
    }
    final identity = Identity.fromParts(publicKey, vault.secretKey!);
    await _open(record, client, identity);
  }

  Future<void> _open(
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

  Future<void> _loadPortraitIcon(String url, bool Function() active) async {
    final portrait = portraitOf(url);
    if (portrait == null || portrait.image != null) return;
    await _fillIcons(url: url, uuids: [portrait.iconUuid], active: active);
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

Duration _windowLeft(int? stamp, Duration window) {
  if (stamp == null) return Duration.zero;
  final elapsed = DateTime.now().millisecondsSinceEpoch - stamp;
  final width = window.inMilliseconds;
  if (elapsed < 0 || elapsed >= width) return Duration.zero;
  return Duration(milliseconds: width - elapsed);
}
