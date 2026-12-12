class InstanceResourceSample {
  const InstanceResourceSample({
    required this.created,
    required this.cpuPercent,
    required this.ramPercent,
    required this.networkPercent,
    required this.networkBytesPerSecondLimit,
    required this.postgresPercent,
    required this.clickHousePercent,
  });

  final String created;
  final num cpuPercent;
  final num ramPercent;
  final num networkPercent;
  final num networkBytesPerSecondLimit;
  final num postgresPercent;
  final num clickHousePercent;

  factory InstanceResourceSample.fromJson(Map<String, Object?> json) {
    return InstanceResourceSample(
      created: json['create_datetime'] as String,
      cpuPercent: json['cpu_percent'] as num,
      ramPercent: json['ram_percent'] as num,
      networkPercent: json['network_width_percent'] as num,
      networkBytesPerSecondLimit:
          json['pu_instance_network_speed_limit'] as num,
      postgresPercent: json['pg_disk_percent'] as num,
      clickHousePercent: json['cc_disk_percent'] as num,
    );
  }
}

class InstanceNetworkTraffic {
  const InstanceNetworkTraffic({
    required this.periodStart,
    required this.periodEnd,
    required this.sampledMinutes,
    required this.elapsedMinutes,
    required this.estimatedBytes,
    required this.limitBytes,
    required this.limitPercent,
  });

  final String periodStart;
  final String periodEnd;
  final int sampledMinutes;
  final int elapsedMinutes;
  final num estimatedBytes;
  final num limitBytes;
  final num limitPercent;

  factory InstanceNetworkTraffic.fromJson(Map<String, Object?> json) {
    return InstanceNetworkTraffic(
      periodStart: json['period_start'] as String,
      periodEnd: json['period_end'] as String,
      sampledMinutes: json['sampled_minutes'] as int,
      elapsedMinutes: json['elapsed_minutes'] as int,
      estimatedBytes: json['estimated_bytes'] as num,
      limitBytes: json['limit_bytes'] as num,
      limitPercent: json['limit_percent'] as num,
    );
  }
}

class InstanceStorageUsage {
  const InstanceStorageUsage({
    required this.postgres,
    required this.clickhouse,
  });

  final DatabaseStorageUsage postgres;
  final DatabaseStorageUsage clickhouse;

  factory InstanceStorageUsage.fromJson(Map<String, Object?> json) {
    return InstanceStorageUsage(
      postgres: DatabaseStorageUsage.fromJson(
        json['postgres'] as Map<String, Object?>,
      ),
      clickhouse: DatabaseStorageUsage.fromJson(
        json['clickhouse'] as Map<String, Object?>,
      ),
    );
  }
}

class DatabaseStorageUsage {
  const DatabaseStorageUsage({
    required this.usedBytes,
    required this.limitBytes,
  });

  final num usedBytes;
  final num limitBytes;

  factory DatabaseStorageUsage.fromJson(Map<String, Object?> json) {
    return DatabaseStorageUsage(
      usedBytes: json['used_bytes'] as num,
      limitBytes: json['limit_bytes'] as num,
    );
  }
}

const instanceResourceLimitKeys = {
  'pu_instance_pg_size_limit',
  'pu_instance_cc_size_limit',
  'pu_instance_network_speed_limit',
  'pu_instance_network_monthly_traffic_limit',
};
