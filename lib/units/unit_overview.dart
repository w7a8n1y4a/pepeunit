import 'unit.dart';

class UnitOverview {
  const UnitOverview({
    required this.total,
    required this.updatesAvailable,
    required this.updateFailed,
    this.offline,
    this.lowMemory,
    this.memoryReporting,
    required this.statusNeedsAttention,
  });

  final int total;
  final int updatesAvailable;
  final int updateFailed;
  final int? offline;
  final int? lowMemory;
  final int? memoryReporting;
  final int? statusNeedsAttention;

  factory UnitOverview.fromJson(Map<String, Object?> json) {
    final available = json['updates_available'] as int;
    final failed = json['update_failed'] as int;
    return UnitOverview(
      total: json['total'] as int,
      updatesAvailable: available,
      updateFailed: failed,
      offline: json['offline'] as int?,
      lowMemory: json['low_memory'] as int?,
      memoryReporting: json['memory_reporting'] as int?,
      statusNeedsAttention:
          json['status_needs_attention'] as int? ??
          (available == 0 || failed == 0 ? available + failed : null),
    );
  }
}

enum UnitStatus {
  needsAttention('needs_attention'),
  updateAvailable('update_available'),
  updateFailed('update_failed'),
  offline('offline'),
  updating('updating'),
  upToDate('up_to_date'),
  unknown('unknown');

  const UnitStatus(this.wire);

  final String wire;
}

Iterable<UnitStatus> unitHealth(Unit unit) sync* {
  final failed = unit.firmwareStatus == 'Error';
  final updating = unit.firmwareStatus == 'RequestSent';
  final selected = unit.selectedTagUuid;
  final installed = unit.currentTagUuid;
  if (unit.isOffline) yield UnitStatus.offline;
  if (failed) yield UnitStatus.updateFailed;
  if (updating) {
    if (!unit.isOffline) yield UnitStatus.updating;
  } else if (installed != null && selected != null) {
    if (selected == installed && !failed) {
      yield UnitStatus.upToDate;
    } else if (selected != installed && unit.selectedAssetAvailable) {
      yield UnitStatus.updateAvailable;
    }
  }
}
