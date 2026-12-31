part of '../app_model.dart';

mixin _NoticeSession on _SessionState, _PeerDirectory {
  final NoticeQuery noticeQuery = NoticeQuery();
  ({int count, List<Notice> items})? notices;
  var noticeOffset = 0;
  var noticeLimit = 0;
  var noticeRevision = 0;
  var unreadCount = 0;

  /// Every notice of this user, read and unread. Null until the first fetch.
  int? noticeTotal;

  var _noticeTicket = 0;
  var _noticeLoad = 0;
  String? _noticeKey;
  http.Client? _noticeClient;
  final Set<String> _noticeSeen = {};
  int _noticeRetrySeconds = 3;

  List<String> availableNoticeTypes(String? role) =>
      noticeTypesForRole(
            role,
            billing: billingSupported,
            federation: federationApiAvailable,
          )
          .where(
            (type) => switch (type) {
              'Calibration' || 'DataPipeAlert' => dataPipeEnabled,
              'ScanAllPeers' ||
              'ScanPeer' ||
              'FederationKeyMismatch' ||
              'FederationPending' => !federationDisabled,
              _ => true,
            },
          )
          .toList();

  /// Keeps every type the role can receive selected until the user toggles one.
  void alignNoticeTypes(String? role) =>
      _alignNoticeTypes(availableNoticeTypes(role));

  void _alignNoticeTypes(List<String> available) {
    if (noticeQuery.tuned) {
      noticeQuery.types.retainAll(available);
    } else {
      noticeQuery.types
        ..clear()
        ..addAll(available);
    }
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
    final available = availableNoticeTypes(target?.role);
    if (!available.contains(type)) return false;
    _alignNoticeTypes(available);
    noticeQuery.tuned = true;
    if (!noticeQuery.types.add(type)) noticeQuery.types.remove(type);
    noticeRevision++;
    notifyListeners();
    return true;
  }

  /// Reads the selected notification types and status without replacing the
  /// live list. Archive search uses this while walking older pages.
  Future<({int count, List<Notice> items})> listNotices({
    required int offset,
    required int limit,
  }) {
    final current = _signedTarget();
    final available = availableNoticeTypes(current.role);
    _alignNoticeTypes(available);
    final types = available.where(noticeQuery.types.contains).toList();
    if (types.isEmpty) {
      return Future.value((count: 0, items: const <Notice>[]));
    }
    final totalTypes =
        noticeTypes.length - (billingSupported ? 0 : billingNoticeTypes.length);
    return _clientFor(current.url).notices(
      token: current.token!,
      offset: offset,
      limit: cappedLimit(limit),
      isRead: switch (noticeQuery.read) {
        'read' => true,
        'unread' => false,
        _ => null,
      },
      // Older 1.7 servers may reject new type names even for an unfiltered list.
      types: types.length == totalTypes ? null : types,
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
        !_sameSession(current, token) ||
        (background && before != notices)) {
      return false;
    }
    noticeOffset = offset;
    noticeLimit = limit;
    notices = page;
    if (offset == 0 &&
        noticeQuery.read == 'unread' &&
        noticeQuery.showsAll(availableNoticeTypes(current.role))) {
      unreadCount = page.count;
    }
    notifyListeners();
    return true;
  }

  Future<void> markNoticeRead(String uuid) async {
    final current = _signedTarget();
    final token = current.token!;
    final updated = await _clientFor(current.url).markNoticeRead(token, uuid);
    if (!_sameSession(current, token)) return;
    final page = notices;
    final previous = page?.items.where((item) => item.uuid == uuid).firstOrNull;
    if (page != null) {
      final hide = noticeQuery.read == 'unread' && updated.isRead;
      final removed = hide && previous != null;
      notices = (
        count: removed && page.count > 0 ? page.count - 1 : page.count,
        items: [
          for (final item in page.items)
            if (item.uuid != uuid) item else if (!hide) updated,
        ],
      );
    }
    if (previous?.isRead != true && updated.isRead && unreadCount > 0) {
      unreadCount -= 1;
    }
    notifyListeners();
  }

  Future<void> markAllNoticesRead() async {
    final current = _signedTarget();
    final token = current.token!;
    await _clientFor(current.url).markAllNoticesRead(token);
    if (!_sameSession(current, token)) return;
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

  void _syncNoticeStream() {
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
}
