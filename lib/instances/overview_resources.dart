class InstanceOverviewResources {
  const InstanceOverviewResources({
    required this.rangeStart,
    required this.rangeEnd,
    required this.instanceLoad,
    required this.deviceActivity,
  });

  InstanceOverviewResources.fromJson(Map<String, Object?> json)
    : rangeStart = DateTime.parse(json['range_start'] as String).toUtc(),
      rangeEnd = DateTime.parse(json['range_end'] as String).toUtc(),
      instanceLoad = (json['instance_load'] as List)
          .cast<Map<String, Object?>>()
          .map(InstanceLoadHour.fromJson)
          .toList(),
      deviceActivity = (json['device_activity'] as List)
          .cast<Map<String, Object?>>()
          .map(InstanceDeviceActivityHour.fromJson)
          .toList();

  final DateTime rangeStart;
  final DateTime rangeEnd;
  final List<InstanceLoadHour> instanceLoad;
  final List<InstanceDeviceActivityHour> deviceActivity;
}

class InstanceLoadHour {
  const InstanceLoadHour({
    required this.timestamp,
    this.cpuPercent,
    this.ramPercent,
    this.networkWidthPercent,
    this.pgDiskPercent,
    this.ccDiskPercent,
  });

  InstanceLoadHour.fromJson(Map<String, Object?> json)
    : timestamp = DateTime.parse(json['timestamp'] as String).toUtc(),
      cpuPercent = (json['cpu_percent'] as num?)?.toDouble(),
      ramPercent = (json['ram_percent'] as num?)?.toDouble(),
      networkWidthPercent = (json['network_width_percent'] as num?)?.toDouble(),
      pgDiskPercent = (json['pg_disk_percent'] as num?)?.toDouble(),
      ccDiskPercent = (json['cc_disk_percent'] as num?)?.toDouble();

  final DateTime timestamp;
  final double? cpuPercent;
  final double? ramPercent;
  final double? networkWidthPercent;
  final double? pgDiskPercent;
  final double? ccDiskPercent;
}

class InstanceDeviceActivityHour {
  const InstanceDeviceActivityHour({
    required this.timestamp,
    required this.requests,
    required this.bytes,
    required this.dataPipeBytes,
  });

  InstanceDeviceActivityHour.fromJson(Map<String, Object?> json)
    : timestamp = DateTime.parse(json['timestamp'] as String).toUtc(),
      requests = json['requests'] as int,
      bytes = json['bytes'] as int,
      dataPipeBytes = json['data_pipe_bytes'] as int;

  final DateTime timestamp;
  final int requests;
  final int bytes;
  final int dataPipeBytes;
}
