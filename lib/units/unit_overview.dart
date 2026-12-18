import 'unit.dart';

class UnitOverview {
  const UnitOverview({
    required this.total,
    required this.updatesAvailable,
    required this.updateFailed,
    required this.lowMemory,
    required this.memoryReporting,
    required this.needsAttention,
    this.attention = const [],
  });

  final int total;
  final int updatesAvailable;
  final int updateFailed;
  final int lowMemory;
  final int memoryReporting;
  final int needsAttention;
  final List<UnitAttention> attention;

  factory UnitOverview.fromJson(Map<String, Object?> json) => UnitOverview(
    total: json['total'] as int,
    updatesAvailable: json['updates_available'] as int,
    updateFailed: json['update_failed'] as int,
    lowMemory: json['low_memory'] as int,
    memoryReporting: json['memory_reporting'] as int,
    needsAttention: json['needs_attention'] as int,
    attention: [
      for (final item in json['attention'] as List<Object?>)
        UnitAttention.fromJson((item as Map).cast<String, Object?>()),
    ],
  );
}

class UnitAttention {
  const UnitAttention({
    required this.uuid,
    required this.name,
    required this.updateFailed,
    required this.lowMemory,
  });

  final String uuid;
  final String name;
  final bool updateFailed;
  final bool lowMemory;

  factory UnitAttention.fromJson(Map<String, Object?> json) => UnitAttention(
    uuid: json['uuid'] as String,
    name: json['name'] as String,
    updateFailed: json['update_failed'] as bool,
    lowMemory: json['low_memory'] as bool,
  );
}

enum UnitHealthStatus {
  updateFailed,
  lowMemory,
  updating,
  updateAvailable,
  upToDate,
}

Iterable<UnitHealthStatus> unitHealth(Unit unit) sync* {
  final failed = unit.firmwareStatus == 'Error';
  final updating = unit.firmwareStatus == 'RequestSent';
  final selected = unit.selectedTagUuid;
  final installed = unit.currentTagUuid;
  final memory = unit.state;
  if (failed) yield UnitHealthStatus.updateFailed;
  if (_lowMemory(memory?.ramFree, memory?.ramSize) ||
      _lowMemory(memory?.flashFree, memory?.flashSize)) {
    yield UnitHealthStatus.lowMemory;
  }
  if (updating) {
    yield UnitHealthStatus.updating;
  } else if (installed != null && selected != null) {
    if (selected == installed && !failed) {
      yield UnitHealthStatus.upToDate;
    } else if (selected != installed && unit.selectedAssetAvailable) {
      yield UnitHealthStatus.updateAvailable;
    }
  }
}

bool _lowMemory(num? free, num? size) =>
    free != null && size != null && size > 0 && free <= size / 10;
