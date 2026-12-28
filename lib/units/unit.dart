import '../locale/languages.dart';

/// `4..20` of letters, digits, `_`, `.` and `-`. Unique per user on the instance.
final unitNamePattern = RegExp(r'^[A-Za-z0-9_.-]{4,20}$');

bool unitNameOk(String name) => unitNamePattern.hasMatch(name.trim());

const unitVisibilities = ['Public', 'Internal', 'Private'];

const pipePolicies = ['LastValue', 'NRecords', 'TimeWindow', 'Aggregation'];

const logLevels = ['Debug', 'Info', 'Warning', 'Error', 'Critical'];

/// One row of `GET /units`.
class Unit {
  const Unit({
    required this.uuid,
    required this.iconUuid,
    required this.visibility,
    required this.name,
    required this.created,
    required this.auto,
    required this.branch,
    required this.updated,
    required this.creatorUuid,
    required this.repoUuid,
    this.asset,
    this.tag,
    this.currentTag,
    this.targetTagUuid,
    this.selectedTagUuid,
    this.currentTagUuid,
    this.selectedAssetAvailable = false,
    this.isOffline = false,
    this.hasEnvOverride = false,
    this.firmwareStatus,
    this.firmwareError,
    this.firmwareAt,
    this.state,
    this.ios = const [],
  });

  final String uuid;
  final String iconUuid;
  final String visibility;
  final String name;
  final String created;
  final bool auto;
  final String? asset;
  final String branch;
  final String? tag;
  final String? currentTag;
  final String? targetTagUuid;
  final String? selectedTagUuid;
  final String? currentTagUuid;
  final bool selectedAssetAvailable;
  final bool isOffline;
  final bool hasEnvOverride;
  final String updated;
  final String creatorUuid;
  final String repoUuid;
  final String? firmwareStatus;
  final String? firmwareError;
  final String? firmwareAt;
  final UnitLive? state;
  final List<UnitIo> ios;

  factory Unit.fromJson(Map<String, Object?> json) {
    final icon = json['icon_uuid'];
    final state = json['unit_state'];
    return Unit(
      uuid: json['uuid'] as String? ?? '',
      iconUuid: icon is String ? icon : '',
      visibility: json['visibility_level'] as String? ?? '',
      name: json['name'] as String? ?? '',
      created: json['create_datetime'] as String? ?? '',
      auto: json['is_auto_update_unit'] == true,
      asset: _text(json['target_firmware_asset']),
      branch: json['target_branch'] as String? ?? '',
      tag: _text(json['selected_tag_name']),
      currentTag: _text(json['current_tag_name']),
      targetTagUuid: _text(json['target_repository_tag_uuid']),
      selectedTagUuid: _text(json['selected_repository_tag_uuid']),
      currentTagUuid: _text(json['current_repository_tag_uuid']),
      selectedAssetAvailable: json['selected_asset_available'] == true,
      isOffline: json['is_offline'] == true,
      hasEnvOverride: json['has_env_override'] == true,
      updated: json['last_update_datetime'] as String? ?? '',
      creatorUuid: json['creator_uuid'] as String? ?? '',
      repoUuid: json['repo_uuid'] as String? ?? '',
      firmwareStatus: _text(json['firmware_update_status']),
      firmwareError: _text(json['firmware_update_error']),
      firmwareAt: _text(json['last_firmware_update_datetime']),
      state: state is Map
          ? UnitLive.fromJson(state.cast<String, Object?>())
          : null,
      ios: [
        for (final item in json['unit_ios'] as List<Object?>? ?? const [])
          if (item is Map) UnitIo.fromJson(item.cast<String, Object?>()),
      ],
    );
  }
}

class UnitDocumentation {
  const UnitDocumentation({
    this.tagUuid,
    this.revision,
    this.installation,
    this.algorithm,
    this.schemaUrl,
  });

  final String? tagUuid;
  final String? revision;
  final String? installation;
  final String? algorithm;
  final String? schemaUrl;

  factory UnitDocumentation.fromJson(Map<String, Object?> json) =>
      UnitDocumentation(
        tagUuid: _text(json['repository_tag_uuid']),
        revision: _text(json['revision']),
        installation: _text(json['installation']),
        algorithm: _text(json['algorithm']),
        schemaUrl: _text(json['schema_url']),
      );
}

class UnitUpdatePreview {
  const UnitUpdatePreview({
    required this.selectedTag,
    required this.targetTag,
    required this.warnings,
  });

  final String? selectedTag;
  final String targetTag;
  final List<UnitSchemaWarning> warnings;

  factory UnitUpdatePreview.fromJson(Map<String, Object?> json) {
    return UnitUpdatePreview(
      selectedTag: _text(json['selected_tag_name']),
      targetTag: json['target_tag_name'] as String,
      warnings: [
        for (final row in json['warnings'] as List)
          UnitSchemaWarning.fromJson((row as Map).cast<String, Object?>()),
      ],
    );
  }
}

class UnitSchemaWarning {
  const UnitSchemaWarning({
    required this.kind,
    required this.path,
    this.beforeType,
    this.afterType,
  });

  final String kind;
  final List<String> path;
  final String? beforeType;
  final String? afterType;

  factory UnitSchemaWarning.fromJson(Map<String, Object?> json) {
    return UnitSchemaWarning(
      kind: json['kind'] as String,
      path: (json['path'] as List).cast<String>(),
      beforeType: json['before_type'] as String?,
      afterType: json['after_type'] as String?,
    );
  }
}

class UnitLive {
  const UnitLive({
    this.tagName,
    this.uptimeMs,
    this.currentDatetime,
    this.ramFree,
    this.ramSize,
    this.flashFree,
    this.flashSize,
    this.ip,
    this.netmask,
    this.gateway,
    this.frequency,
    this.cores,
  });

  final String? tagName;
  final num? uptimeMs;
  final DateTime? currentDatetime;
  final num? ramFree;
  final num? ramSize;
  final num? flashFree;
  final num? flashSize;
  final String? ip;
  final String? netmask;
  final String? gateway;
  final num? frequency;
  final int? cores;

  factory UnitLive.fromJson(Map<String, Object?> json) {
    final time = _object(json['time']);
    final memory = _object(json['memory']);
    final network = _object(json['network']);
    final cpu = _object(json['cpu']);
    final cores = cpu?['cores'];
    final unixMillis = time?['current_datetime'];
    return UnitLive(
      tagName: _text(json['pu_tag_version']),
      uptimeMs: _measurement(time?['uptime']),
      currentDatetime:
          unixMillis is int && unixMillis >= 0 && unixMillis <= 8640000000000000
          ? DateTime.fromMillisecondsSinceEpoch(unixMillis, isUtc: true)
          : null,
      ramFree: _measurement(memory?['ram_free']),
      ramSize: _measurement(memory?['ram_size']),
      flashFree: _measurement(memory?['flash_free']),
      flashSize: _measurement(memory?['flash_size']),
      ip: _text(network?['ip']),
      netmask: _text(network?['netmask']),
      gateway: _text(network?['gateway']),
      frequency: _measurement(cpu?['frequency']),
      cores: cores is int && cores > 0 ? cores : null,
    );
  }
}

class UnitIo {
  const UnitIo({
    required this.uuid,
    required this.type,
    required this.visibility,
    required this.rewritable,
    required this.topic,
    required this.updated,
    required this.pipeActive,
    required this.created,
    required this.unitUuid,
    required this.creatorUuid,
    this.pipeYml,
    this.pipeStatus,
    this.pipeError,
    this.state,
    this.lastMessageError,
  });

  final String uuid;
  final String type;
  final String visibility;
  final bool rewritable;
  final String topic;
  final String updated;
  final bool pipeActive;
  final String? pipeYml;
  final String? pipeStatus;
  final String? pipeError;
  final String created;
  final String? state;
  final String? lastMessageError;
  final String unitUuid;
  final String creatorUuid;

  bool get input => type == 'Input';

  factory UnitIo.fromJson(Map<String, Object?> json) {
    return UnitIo(
      uuid: json['uuid'] as String? ?? '',
      type: json['type'] as String? ?? '',
      visibility: json['visibility_level'] as String? ?? '',
      rewritable: json['is_rewritable_input'] == true,
      topic: json['topic_name'] as String? ?? json['name'] as String? ?? '',
      updated: json['last_update_datetime'] as String? ?? '',
      pipeActive: json['is_data_pipe_active'] == true,
      pipeYml: _text(json['data_pipe_yml']),
      pipeStatus: _text(json['data_pipe_status']),
      pipeError: _text(json['data_pipe_error']),
      created: json['create_datetime'] as String? ?? '',
      state: _text(json['state']),
      lastMessageError: _text(json['last_message_error']),
      unitUuid: json['unit_uuid'] as String? ?? '',
      creatorUuid: json['creator_uuid'] as String? ?? '',
    );
  }
}

class UnitIoSchema {
  const UnitIoSchema({
    required this.yaml,
    required this.valueTypeYaml,
    this.valueType,
    this.examplePayloads,
  });

  final String yaml;
  final String valueTypeYaml;
  final Object? valueType;
  final Map<String, String>? examplePayloads;

  factory UnitIoSchema.fromJson(Map<String, Object?> json) => UnitIoSchema(
    yaml: json['yaml'] as String,
    valueTypeYaml: json['value_type_yaml'] as String,
    valueType: json['value_type'],
    examplePayloads: (json['example_payloads'] as Map?)?.cast<String, String>(),
  );
}

class IoLinkCompatibility {
  const IoLinkCompatibility({
    required this.compatible,
    required this.dependsOnValue,
    required this.path,
    this.issue,
  });

  final bool compatible;
  final bool dependsOnValue;
  final List<String> path;
  final String? issue;

  factory IoLinkCompatibility.fromJson(Map<String, Object?> json) {
    return IoLinkCompatibility(
      compatible: json['compatible'] as bool,
      dependsOnValue: json['depends_on_value'] as bool,
      path: (json['path'] as List).cast<String>(),
      issue: json['issue'] as String?,
    );
  }
}

class AccessGrant {
  const AccessGrant({
    required this.uuid,
    required this.agentUuid,
    required this.agentType,
    required this.resourceUuid,
    required this.resourceType,
  });

  final String uuid;
  final String agentUuid;
  final String agentType;
  final String resourceUuid;
  final String resourceType;

  factory AccessGrant.fromJson(Map<String, Object?> json) {
    return AccessGrant(
      uuid: json['uuid'] as String? ?? '',
      agentUuid: json['agent_uuid'] as String? ?? '',
      agentType: json['agent_type'] as String? ?? '',
      resourceUuid: json['resource_uuid'] as String? ?? '',
      resourceType: json['resource_type'] as String? ?? '',
    );
  }
}

class RepoTag {
  const RepoTag({
    required this.uuid,
    required this.tag,
    this.releasePublishDatetime,
    required this.branches,
    required this.hasRelease,
    required this.assetCount,
  });

  final String uuid;
  final String tag;
  final DateTime? releasePublishDatetime;
  final List<String> branches;
  final bool hasRelease;
  final int assetCount;

  factory RepoTag.fromJson(Map<String, Object?> json) => RepoTag(
    uuid: json['uuid'] as String,
    tag: json['tag_name'] as String,
    releasePublishDatetime: DateTime.tryParse(
      _text(json['release_publish_datetime']) ?? '',
    ),
    branches: (json['available_branches'] as List).cast<String>(),
    hasRelease: json['has_release'] == true,
    assetCount: json['asset_count'] as int,
  );
}

class UnitLog {
  const UnitLog({
    required this.uuid,
    required this.level,
    required this.unitUuid,
    required this.text,
    required this.created,
  });

  final String uuid;
  final String level;
  final String unitUuid;
  final String text;
  final String created;

  factory UnitLog.fromJson(Map<String, Object?> json) {
    return UnitLog(
      uuid: json['uuid'] as String? ?? '',
      level: json['level'] as String? ?? '',
      unitUuid: json['unit_uuid'] as String? ?? '',
      text: json['text'] as String? ?? '',
      created: json['create_datetime'] as String? ?? '',
    );
  }
}

class PipeIssue {
  const PipeIssue({
    required this.stage,
    required this.message,
    required this.code,
  });

  final String stage;
  final String message;
  final int code;

  factory PipeIssue.fromJson(Map<String, Object?> json) {
    final code = json['error_code'];
    return PipeIssue(
      stage: json['stage'] as String? ?? '',
      message: json['message'] as String? ?? '',
      code: code is num ? code.round() : 0,
    );
  }
}

class PipeRow {
  const PipeRow({required this.text, required this.time});

  final String text;
  final String time;

  factory PipeRow.fromJson(Map<String, Object?> json) {
    final state = json['state'];
    final agg = json['aggregation_type'];
    final time =
        json['create_datetime'] ??
        json['start_window_datetime'] ??
        json['last_update_datetime'];
    final label = agg == null ? '$state' : '$agg $state';
    return PipeRow(text: label, time: time as String? ?? '');
  }
}

bool unitOwnedBy(String creator, String? userUuid) {
  final user = userUuid?.trim() ?? '';
  if (creator.trim().isEmpty || user.isEmpty) return false;
  return creator.toLowerCase() == user.toLowerCase();
}

String unitVisibilityLabel(String language, String visibility) {
  switch (visibility) {
    case 'Public':
      return localized(language, 'Публичный', 'Public');
    case 'Internal':
      return localized(language, 'Внутренний', 'Internal');
    case 'Private':
      return localized(language, 'Приватный', 'Private');
    default:
      return visibility;
  }
}

/// Direction of a node as the backend names it: `Input` or `Output`.
String unitIoTypeLabel(String language, String type) {
  switch (type) {
    case 'Input':
      return localized(language, 'Вход', 'Input');
    case 'Output':
      return localized(language, 'Выход', 'Output');
    default:
      return type;
  }
}

const firmwareUpdateInputTopic = 'update';

const unitInputCommands = {
  'reset': 'Reset',
  'log_sync': 'LogSync',
  'env_update': 'EnvUpdate',
  'io_topics_update': 'IOTopicsUpdate',
};

String unitCommandLabel(String language, String command) {
  switch (command) {
    case 'Update':
      return localized(language, 'Обновить прошивку', 'Update firmware');
    case 'EnvUpdate':
      return localized(language, 'Обновить окружение', 'Update environment');
    case 'IOTopicsUpdate':
      return localized(language, 'Обновить топики', 'Update topics');
    case 'LogSync':
      return localized(language, 'Синхронизировать логи', 'Sync logs');
    case 'Reset':
      return localized(language, 'Перезапустить аппарат', 'Restart unit');
    default:
      return command;
  }
}

String firmwareStatusLabel(String language, String? status) {
  switch (status) {
    case 'RequestSent':
      return localized(language, 'Запрошено', 'Requested');
    case 'Success':
      return localized(language, 'Готово', 'Done');
    case 'Error':
      return localized(language, 'Ошибка', 'Error');
    default:
      return '—';
  }
}

/// First seven characters of an identifier.
String shortId(String? value) {
  final text = value?.trim() ?? '';
  return text.length <= 7 ? text : text.substring(0, 7);
}

String? _text(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return value;
}

num? _measurement(Object? value) =>
    value is num && value.isFinite && value >= 0 ? value : null;

Map<String, Object?>? _object(Object? value) =>
    value is Map ? value.cast<String, Object?>() : null;
