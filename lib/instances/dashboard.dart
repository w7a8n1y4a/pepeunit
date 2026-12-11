import '../dashboards/dashboard.dart';

Iterable<Map<String, Object?>> _rows(Object? value) =>
    (value as List).cast<Map<String, Object?>>();

class PublicInstanceDashboard {
  PublicInstanceDashboard.fromJson(Map<String, Object?> json)
    : generatedAt = DateTime.parse(json['generated_at'] as String),
      totals = (json['totals'] as Map).cast<String, num?>(),
      instanceLoad = _rows(json['instance_load']).toList(),
      deviceActivity = _rows(json['device_activity']).toList(),
      instances = _rows(json['instances'])
          .map(PublicDashboardPeer.fromJson)
          .toList(),
      versions = {
        for (final row in _rows(json['versions']))
          row['version'] as String: row['count'] as num,
      };

  final DateTime generatedAt;
  final Map<String, num?> totals;
  final List<Map<String, Object?>> instanceLoad;
  final List<Map<String, Object?>> deviceActivity;
  final List<PublicDashboardPeer> instances;
  final Map<String, num> versions;
}

class PublicDashboardPeer {
  PublicDashboardPeer.fromJson(Map<String, Object?> json)
    : url = json['url'] as String,
      version = json['version'] as String?,
      scrapedAt = DateTime.tryParse(json['last_scraped_at'] as String? ?? ''),
      users = json['user_count'] as num?,
      devices = json['unit_count'] as num?;

  final String url;
  final String? version;
  final DateTime? scrapedAt;
  final num? users;
  final num? devices;
}

class InstanceDashboard {
  InstanceDashboard.fromJson(Map<String, Object?> json)
    : metrics = _rows(json['metrics'])
          .map(InstanceDashboardMetric.fromJson)
          .toList(),
      prometheus = (json['status'] as Map)['prometheus'] == true;

  final List<InstanceDashboardMetric> metrics;
  final bool prometheus;
}

class InstanceDashboardMetric {
  InstanceDashboardMetric.fromJson(Map<String, Object?> json)
    : id = json['id'] as String,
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
                  time: DateTime.parse(point['timestamp'] as String),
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
    : entries = _rows(json['entries']).map(InstanceLogEntry.fromJson).toList(),
      groups = _rows(json['groups']).map(InstanceLogGroup.fromJson).toList(),
      aggregationAvailable = json['aggregation_available'] != false,
      truncated = json['truncated'] == true;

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
      message = json['message'] as String;

  final DateTime timestamp;
  final String container;
  final String? level;
  final String message;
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
