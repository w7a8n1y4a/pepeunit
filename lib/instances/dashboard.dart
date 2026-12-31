import 'dart:typed_data';

import '../billing/amounts.dart';
import '../dashboards/dashboard.dart';
import 'portrait.dart';

Iterable<Map<String, Object?>> _rows(Object? value) =>
    (value as List).cast<Map<String, Object?>>();

class PublicInstanceDashboard {
  PublicInstanceDashboard.fromJson(Map<String, Object?> json)
    : statistics = FederationStatistics.fromJson(
        (json['statistics'] as Map).cast<String, Object?>(),
      ),
      instances = _rows(json['instances'])
          .map(PublicDashboardPeer.fromJson)
          .toList();

  final FederationStatistics statistics;
  final List<PublicDashboardPeer> instances;
}

class FederationStatistics {
  FederationStatistics.fromJson(Map<String, Object?> json)
    : activeInstances = json['active_instances'] as int,
      repositories = json['repositories'] as int,
      devices = json['devices'] as int,
      connectionsPercent = (json['connections_percent'] as num?)?.toDouble(),
      users = json['users'] as int;

  final int activeInstances;
  final int repositories;
  final int devices;
  final double? connectionsPercent;
  final int users;
}

class PublicDashboardPeer {
  PublicDashboardPeer.fromDirectory(
    this.url, {
    PeerHead? peer,
    InstancePortrait? portrait,
  }) : isUp = switch (peer?.collectionStatus) {
         'Success' => true,
         'Error' || 'Timeout' || 'Blocking' => false,
         _ => null,
       },
       version = portrait?.version,
       lastCheckedAt = DateTime.tryParse(peer?.lastSuccessDatetime ?? ''),
       firstSeenAt = null,
       users = portrait?.users,
       devices = portrait?.units,
       repositories = portrait?.repos,
       messagePrice = portrait?.messagePrice,
       storagePrice = portrait?.storagePrice,
       dailyBonus = portrait?.dailyBonus,
       flags = {
         'pu_ff_datapipe_enable': ?portrait?.datapipe,
         'pu_ff_federation_enable': ?portrait?.federation,
         'pu_ff_telegram_bot_enable': ?portrait?.telegram,
         'pu_ff_billing_enable': ?portrait?.billing,
         'pu_ff_registration_enable': ?portrait?.registration,
       };

  PublicDashboardPeer.fromJson(Map<String, Object?> json)
    : url = json['url'] as String,
      isUp = json['is_up'] as bool?,
      version = json['version'] as String?,
      lastCheckedAt = DateTime.tryParse(
        json['last_scraped_at'] as String? ?? '',
      ),
      firstSeenAt = DateTime.tryParse(json['first_seen_at'] as String? ?? ''),
      users = json['user_count'] as num?,
      devices = json['unit_count'] as num?,
      repositories = json['repo_count'] as num?,
      messagePrice = PublishedRate.parse(json['billing_message_price_wei']),
      storagePrice = PublishedRate.parse(json['billing_storage_price_wei']),
      dailyBonus = (json['flags'] as Map?)?['pu_ff_billing_enable'] == true
          ? publishedDailyBonus(json['billing_daily_bonus_wei'])
          : null,
      flags = (json['flags'] as Map?)?.cast<String, bool>() ?? const {};

  final String url;
  final bool? isUp;
  final String? version;
  final DateTime? lastCheckedAt;
  final DateTime? firstSeenAt;
  final num? users;
  final num? devices;
  final num? repositories;
  final Map<String, bool> flags;
  final PublishedRate? messagePrice;
  final PublishedRate? storagePrice;
  final PublishedRate? dailyBonus;
  bool? get billing => flags['pu_ff_billing_enable'];
}

class NetworkVersionDay {
  const NetworkVersionDay({required this.date, required this.counts});

  NetworkVersionDay.fromJson(Map<String, Object?> json)
    : date = DateTime.parse('${json['date']}T00:00:00Z'),
      counts = (json['counts'] as Map).cast<String, int>();

  final DateTime date;
  final Map<String, int> counts;

  static List<NetworkVersionDay>? historyFromJson(Map<String, Object?> json) {
    final history = json['version_history'];
    return history == null
        ? null
        : _rows(history).map(NetworkVersionDay.fromJson).toList();
  }
}

class NetworkDeviceHour {
  const NetworkDeviceHour({required this.timestamp, required this.count});

  NetworkDeviceHour.fromJson(Map<String, Object?> json)
    : timestamp = DateTime.parse(json['timestamp'] as String).toUtc(),
      count = json['count'] as int;

  final DateTime timestamp;
  final int count;

  static List<NetworkDeviceHour>? historyFromJson(Map<String, Object?> json) {
    final history = json['device_history'];
    return history == null
        ? null
        : _rows(history).map(NetworkDeviceHour.fromJson).toList();
  }
}

class InstanceDashboard {
  InstanceDashboard.fromJson(Map<String, Object?> json)
    : metrics = _readMetrics(json['metrics']),
      prometheus = (json['status'] as Map)['prometheus'] == true;

  final List<InstanceDashboardMetric> metrics;
  final bool prometheus;

  static List<InstanceDashboardMetric> _readMetrics(Object? value) {
    final timestamps = <String, DateTime>{};
    DateTime parseTime(String text) =>
        timestamps[text] ??= DateTime.parse(text);
    return [
      for (final row in _rows(value))
        InstanceDashboardMetric.fromJson(row, parseTime: parseTime),
    ];
  }
}

class InstanceDashboardResponseCache {
  static const _maxResponseBytes = 8 * 1024 * 1024;

  Uint8List? _body;
  InstanceDashboard? _snapshot;

  InstanceDashboard parse(Uint8List body, InstanceDashboard Function() decode) {
    final previous = _body;
    if (previous != null && _sameBody(previous, body)) return _snapshot!;

    final snapshot = decode();
    final retain = body.length <= _maxResponseBytes;
    _body = retain ? body : null;
    _snapshot = retain ? snapshot : null;
    return snapshot;
  }

  bool _sameBody(Uint8List previous, Uint8List current) {
    if (previous.length != current.length) return false;
    for (var index = 0; index < current.length; index++) {
      if (previous[index] != current[index]) return false;
    }
    return true;
  }
}

class InstanceDashboardMetric {
  InstanceDashboardMetric.fromJson(
    Map<String, Object?> json, {
    DateTime Function(String) parseTime = DateTime.parse,
  }) : id = json['id'] as String,
       group = json['group'] as String,
       title = json['title'] as String,
       unit = json['unit'] as String,
       kind = json['kind'] as String,
       available = json['available'] != false,
       series = [
         for (final (index, source) in _rows(json['series']).indexed)
           DashboardSeries(
             unitIoUuid: '${json['id']}:$index',
             name: source['name'] as String,
             points: [
               for (final point in _rows(source['points']))
                 DashboardPoint(
                   time: parseTime(point['timestamp'] as String),
                   value: point['value'],
                 ),
             ],
           ),
       ];

  final String id;
  final String group;
  final String title;
  final String unit;
  final String kind;
  final bool available;
  final List<DashboardSeries> series;
}

class InstanceDashboardLogs {
  InstanceDashboardLogs.fromJson(Map<String, Object?> json)
    : containers =
          (json['containers'] as List?)?.whereType<String>().toList() ??
          const [],
      entries = _rows(json['entries']).map(InstanceLogEntry.fromJson).toList()
        ..sort((left, right) => left.timestamp.compareTo(right.timestamp)),
      groups = _rows(json['groups']).map(InstanceLogGroup.fromJson).toList(),
      aggregationAvailable = json['aggregation_available'] != false,
      truncated = json['truncated'] == true;

  final List<String> containers;
  final List<InstanceLogEntry> entries;
  final List<InstanceLogGroup> groups;
  final bool aggregationAvailable;
  final bool truncated;
}

class InstanceLogEntry {
  InstanceLogEntry.fromJson(Map<String, Object?> json)
    : timestamp = DateTime.parse(json['timestamp'] as String),
      container = json['container'] as String? ?? '',
      level = json['level'] as String?,
      message = json['message'] as String,
      traceback = json['traceback'] as String?;

  final DateTime timestamp;
  final String container;
  final String? level;
  final String message;
  final String? traceback;
}

class InstanceLogGroup {
  InstanceLogGroup.fromJson(Map<String, Object?> json)
    : level = json['level'] as String?,
      logger = json['logger'] as String?,
      message = json['message'] as String,
      count = json['count'] as int,
      traceback = json['traceback'] as String?;

  final String? level;
  final String? logger;
  final String message;
  final int count;
  final String? traceback;
}
