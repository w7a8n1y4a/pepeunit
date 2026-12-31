import 'dart:convert';

import '../instances/network_view.dart';

const billingNoticeTypes = {'OwnerAnnouncement', 'Calibration'};

/// Wire names of `NotificationType`, in the settings menu order.
const noticeTypes = <String>[
  'InstanceDailyState',
  'InstanceResourceLimit',
  'FederationKeyMismatch',
  'FederationPending',
  'UnitDailySummary',
  'DataPipeAlert',
  'FederationLink',
  'FirmwareUpdateFailed',
  'ExportAccount',
  'ImportAccount',
  'IntegrationTests',
  'ScanAllPeers',
  'ScanPeer',
  'UpdateAllRepos',
  'UpdateRepo',
  'UpdateAllUnitsFirmware',
  'RebootInstance',
  ...billingNoticeTypes,
];

/// Notifications available to both administrators and the owner.
const _staffTypes = <String>{
  'InstanceDailyState',
  'IntegrationTests',
  'ScanAllPeers',
  'ScanPeer',
  'UpdateAllRepos',
  'UpdateAllUnitsFirmware',
};

const _ownerTypes = <String>{
  'InstanceResourceLimit',
  'FederationKeyMismatch',
  'FederationPending',
  'RebootInstance',
  'Calibration',
};

/// Types this role can receive.
///
/// A plain user gets summaries, data-pipe alerts, firmware failures and their
/// own repository updates. Admin adds the instance commands. Owner adds
/// peer trust notices, reboot and resource limits.
List<String> noticeTypesForRole(
  String? role, {
  bool federation = true,
  bool billing = false,
}) {
  final staff = role == 'Admin' || role == 'Owner';
  final owner = role == 'Owner';
  return [
    for (final type in noticeTypes)
      if (billing || !billingNoticeTypes.contains(type))
        if (federation ||
            !const {
              'FederationLink',
              'FederationKeyMismatch',
              'FederationPending',
              'ExportAccount',
              'ImportAccount',
            }.contains(type))
          if ((!_staffTypes.contains(type) && !_ownerTypes.contains(type)) ||
              (staff && _staffTypes.contains(type)) ||
              (owner && _ownerTypes.contains(type)))
            type,
  ];
}

/// Read filter of the list, in menu order. The backend sorts by creation
/// time, newest first.
const noticeReads = ['unread', 'read', 'all'];

class NoticeQuery {
  String read = 'unread';

  /// Selected wire names. Empty until the role is known, then every type
  /// that role can receive.
  final Set<String> types = {};
  var tuned = false;

  bool showsAll(List<String> available) {
    if (available.isEmpty) return types.isEmpty;
    return available.every(types.contains);
  }

  bool accepts(Notice notice) {
    if (!types.contains(notice.type)) return false;
    return switch (read) {
      'read' => notice.isRead,
      'unread' => !notice.isRead,
      _ => true,
    };
  }
}

/// One row of `GET /notifications`.
class Notice {
  const Notice({
    required this.uuid,
    required this.created,
    required this.type,
    required this.smallText,
    required this.tableText,
    required this.isRead,
    this.bigText = '',
    this.unit,
    this.peer,
    this.repositoryUuid,
    this.peerUuid,
    this.linkStatus,
  });

  final String uuid;
  final String created;
  final String type;
  final String smallText;
  final String tableText;
  final bool isRead;
  final ({String uuid, String name})? unit;
  final ({String url, String keyHash})? peer;
  final String? repositoryUuid;
  final String? peerUuid;
  final String? linkStatus;

  final String bigText;

  bool get hasLog =>
      (type == 'IntegrationTests' || type == 'Calibration') &&
      bigText.trim().isNotEmpty;

  bool get isPendingLink =>
      type == 'FederationLink' && (linkStatus ?? smallText) == 'Pending';

  static final _exportResult = RegExp(
    r'^\| *(?:Result|Результат) *\| *([0-9a-fA-F]{64}) *\|$',
    multiLine: true,
  );

  String? get exportKey {
    if (type != 'ExportAccount') return null;
    final result = _exportResult.firstMatch(tableText);
    if (result != null) return result.group(1);
    // Older servers sent the archive name and key on separate lines.
    final value = bigText.trim().split('\n').last.trim();
    return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value) ? value : null;
  }

  Notice copyWith({bool? isRead}) {
    return Notice(
      uuid: uuid,
      created: created,
      type: type,
      smallText: smallText,
      tableText: tableText,
      bigText: bigText,
      unit: unit,
      peer: peer,
      repositoryUuid: repositoryUuid,
      peerUuid: peerUuid,
      linkStatus: linkStatus,
      isRead: isRead ?? this.isRead,
    );
  }

  factory Notice.fromJson(Map<String, Object?> json) {
    return Notice(
      uuid: json['uuid'] as String? ?? '',
      created: json['create_datetime'] as String? ?? '',
      type: json['type'] as String? ?? '',
      smallText: json['small_text'] as String? ?? '',
      tableText: json['table_text'] as String? ?? '',
      bigText: json['big_text'] as String? ?? '',
      repositoryUuid: switch (json['data']) {
        {'repository_uuid': final String uuid}
            when json['type'] == 'UpdateRepo' && uuid.trim().isNotEmpty =>
          uuid,
        _ => null,
      },
      peerUuid: switch (json['data']) {
        {'peer_uuid': final String uuid}
            when json['type'] == 'ScanPeer' && uuid.trim().isNotEmpty =>
          uuid,
        _ => null,
      },
      peer: switch (json['data']) {
        {'url': final String url, 'instance_key_hash': final String hash}
            when json['type'] == 'FederationKeyMismatch' =>
          (url: url, keyHash: hash),
        _ => null,
      },
      linkStatus: switch (json['data']) {
        {'status': final String status} when json['type'] == 'FederationLink' =>
          status,
        _ => null,
      },
      unit: switch (json['unit']) {
        {'uuid': final String uuid, 'name': final String name}
            when uuid.isNotEmpty =>
          (uuid: uuid, name: name),
        _ => null,
      },
      isRead: json['is_read'] as bool? ?? false,
    );
  }
}

/// `MM.DD HH:MM` in the client zone. [zoneMinutes] is the stored UTC offset.
String noticeWhen(String raw, String zoneMinutes) {
  final instant = DateTime.tryParse(raw);
  if (instant == null || !instant.isUtc) return '';
  final shift = int.tryParse(zoneMinutes) ?? 0;
  final local = instant.add(Duration(minutes: shift));
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$month.$day $hour:$minute';
}

/// Back, filter, type menu, then notice cards. The tick caps the disk.
NetworkBoard noticesBoard({
  required int tick,
  required List<String> uuids,
  bool wide = false,
}) => listBoard(
  tick: tick,
  head: const ['filter', 'types'],
  ids: uuids,
  prefix: 'notice:',
  wide: wide,
);

/// Pulls complete SSE frames out of a byte stream and reads `data:` lines.
class SseBuffer {
  String _pending = '';

  List<Notice> add(String chunk) {
    _pending += chunk;
    final frames = _pending.split('\n\n');
    _pending = frames.removeLast();
    final found = <Notice>[];
    for (final frame in frames) {
      for (final line in frame.split('\n')) {
        if (!line.startsWith('data:')) continue;
        final raw = line.substring(5).trim();
        if (raw.isEmpty) continue;
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        found.add(Notice.fromJson(decoded.cast<String, Object?>()));
      }
    }
    return found;
  }
}
