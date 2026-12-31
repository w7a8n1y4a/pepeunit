import 'dart:typed_data';

import '../billing/amounts.dart';
import '../federation/directory.dart' show federationImage;
import 'instance.dart';

PublishedRate? publishedDailyBonus(Object? value) =>
    value is String && RegExp(r'^(0|[1-9][0-9]{0,77})$').hasMatch(value)
    ? PublishedRate.parse(value)
    : null;

class InstancePortrait {
  const InstancePortrait({
    required this.url,
    this.name = '',
    this.version = '',
    this.description = '',
    this.license = '',
    this.swagger = '',
    this.telegramBot = '',
    this.iconUuid,
    this.image,
    this.datapipe,
    this.telegram,
    this.federation,
    this.billing,
    this.isBillingInitialized = false,
    this.registration,
    this.messagePrice,
    this.storagePrice,
    this.dailyBonus,
    this.users,
    this.units,
    this.repos,
    this.unitIos,
    this.links,
    this.externalLinks,
    this.internalLinks,
    this.trustedPeers,
    this.email = '',
    this.telegramContact = '',
    this.latitude,
    this.longitude,
    this.pagination = 100,
    this.mqttMaxPayloadKb,
    this.panelNodeLimit,
    this.mqttHost,
    this.mqttPort,
    this.mqttSecure,
    this.instanceDatetime,
    this.lastStartDatetime,
    this.testsDatetime,
    this.testsStatus,
    this.testsPercent,
  });

  final String url;
  final String name;
  final String version;
  final String description;
  final String license;
  final String swagger;
  final String telegramBot;
  final String? iconUuid;
  final Uint8List? image;
  final bool? datapipe;
  final bool? telegram;
  final bool? federation;
  final bool? billing;
  final bool isBillingInitialized;
  final bool? registration;
  final PublishedRate? messagePrice;
  final PublishedRate? storagePrice;
  final PublishedRate? dailyBonus;
  final int? users;
  final int? units;
  final int? repos;
  final int? unitIos;
  final int? links;
  final int? externalLinks;
  final int? internalLinks;
  final int? trustedPeers;
  final String email;
  final String telegramContact;
  final double? latitude;
  final double? longitude;
  final int pagination;

  /// `pu_mqtt_max_payload_size`, in kilobytes: the largest message a node takes.
  final int? mqttMaxPayloadKb;

  /// `pu_datapipe_limit_unit_io_per_one_panel`: nodes one dashboard panel holds.
  final int? panelNodeLimit;
  final String? mqttHost;
  final int? mqttPort;
  final bool? mqttSecure;
  final String? instanceDatetime;
  final String? lastStartDatetime;
  final String? testsDatetime;
  final String? testsStatus;
  final double? testsPercent;

  double? get connectionsPercent {
    final connections = links;
    final devices = units;
    if (connections == null || devices == null || devices <= 0) return null;
    return connections / devices * 100;
  }

  InstancePortrait copyWith({
    String? iconUuid,
    Uint8List? image,
    bool? datapipe,
    bool? telegram,
    bool? federation,
    bool? billing,
    InstancePortrait? ratesFrom,
    PublishedRate? dailyBonus,
    bool? registration,
    String? email,
    String? telegramContact,
    String? telegramBot,
    double? latitude,
    double? longitude,
    int? pagination,
    int? mqttMaxPayloadKb,
    int? panelNodeLimit,
  }) {
    return InstancePortrait(
      url: url,
      name: name,
      version: version,
      description: description,
      license: license,
      swagger: swagger,
      telegramBot: telegramBot ?? this.telegramBot,
      iconUuid: iconUuid ?? this.iconUuid,
      image:
          image ??
          (iconUuid == null || iconUuid == this.iconUuid ? this.image : null),
      datapipe: datapipe ?? this.datapipe,
      telegram: telegram ?? this.telegram,
      federation: federation ?? this.federation,
      billing: billing ?? this.billing,
      isBillingInitialized:
          isBillingInitialized || this.billing == true || billing == true,
      registration: registration ?? this.registration,
      messagePrice: billing == false ? null : (ratesFrom ?? this).messagePrice,
      storagePrice: billing == false ? null : (ratesFrom ?? this).storagePrice,
      dailyBonus: (billing ?? this.billing) == true
          ? dailyBonus ?? (ratesFrom ?? this).dailyBonus
          : null,
      users: users,
      units: units,
      repos: repos,
      unitIos: unitIos,
      links: links,
      externalLinks: externalLinks,
      internalLinks: internalLinks,
      trustedPeers: trustedPeers,
      email: email ?? this.email,
      telegramContact: telegramContact ?? this.telegramContact,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      pagination: pagination ?? this.pagination,
      mqttMaxPayloadKb: mqttMaxPayloadKb ?? this.mqttMaxPayloadKb,
      panelNodeLimit: panelNodeLimit ?? this.panelNodeLimit,
      mqttHost: mqttHost,
      mqttPort: mqttPort,
      mqttSecure: mqttSecure,
      instanceDatetime: instanceDatetime,
      lastStartDatetime: lastStartDatetime,
      testsDatetime: testsDatetime,
      testsStatus: testsStatus,
      testsPercent: testsPercent,
    );
  }

  bool flagsDifferFrom(Map<String, Object?> settings) {
    final flags = {
      'pu_ff_datapipe_enable': datapipe,
      'pu_ff_telegram_bot_enable': telegram,
      'pu_ff_federation_enable': federation,
      'pu_ff_billing_enable': billing,
      'pu_ff_registration_enable': registration,
    };
    return flags.entries.any(
      (entry) =>
          entry.value != null &&
          settings.containsKey(entry.key) &&
          settings[entry.key] != entry.value,
    );
  }

  InstancePortrait applySettings(Map<String, Object?> settings) {
    return copyWith(
      iconUuid: settings['icon_uuid'] as String? ?? iconUuid,
      datapipe: settings['pu_ff_datapipe_enable'] as bool? ?? datapipe,
      telegram: settings['pu_ff_telegram_bot_enable'] as bool? ?? telegram,
      federation: settings['pu_ff_federation_enable'] as bool? ?? federation,
      billing: settings['pu_ff_billing_enable'] as bool?,
      dailyBonus: publishedDailyBonus(
        settings['pu_billing_daily_bonus_credits'],
      ),
      registration: settings['pu_ff_registration_enable'] as bool?,
      email: settings['pu_instance_owner_email'] as String? ?? email,
      telegramContact:
          settings['pu_instance_owner_tg'] as String? ?? telegramContact,
      telegramBot: settings['pu_telegram_bot_link'] as String? ?? telegramBot,
      latitude: settings.containsKey('pu_instance_lat')
          ? _double(settings['pu_instance_lat'])
          : latitude,
      longitude: settings.containsKey('pu_instance_lon')
          ? _double(settings['pu_instance_lon'])
          : longitude,
      pagination:
          _int(settings['pu_instance_max_pagination_size']) ?? pagination,
      mqttMaxPayloadKb:
          _int(settings['pu_mqtt_max_payload_size']) ?? mqttMaxPayloadKb,
      panelNodeLimit:
          _int(settings['pu_datapipe_limit_unit_io_per_one_panel']) ??
          panelNodeLimit,
    );
  }
}

class PeerHead {
  const PeerHead({
    required this.uuid,
    required this.url,
    required this.trust,
    this.keyHash = '',
    this.relays = const [],
    this.connected = false,
    this.blockReason,
    this.image,
    this.lastPing,
    this.collectionStatus,
    this.collectionError,
    this.consecutiveSuccessCount = 0,
    this.lastSuccessDatetime,
    this.lastAttemptDatetime,
    this.portrait,
  });

  final String uuid;
  final String url;
  final String trust;
  final String keyHash;
  final List<String> relays;
  final bool connected;
  final String? blockReason;
  final Uint8List? image;

  bool get local => url.isEmpty;
  bool get trusted => trust == 'Trust' && keyHash.isNotEmpty;
  bool get blocked => trust == 'Blocked' || trust == 'Blocking';
  String get label => local
      ? 'Local · ${keyHash.length >= 12 ? keyHash.substring(0, 12) : uuid}'
      : instanceSite(url)?.authority ?? url;
  final double? lastPing;
  final String? collectionStatus;
  final String? collectionError;
  final int consecutiveSuccessCount;
  final String? lastSuccessDatetime;
  final String? lastAttemptDatetime;
  final InstancePortrait? portrait;
}

const federationStatuses = ['Trust', 'New', 'Pending', 'Blocked'];
const trustStatuses = ['Trust', 'Pending', 'Blocking'];

InstancePortrait portraitFromJson(
  Map<String, Object?> json, {
  required String url,
}) {
  final envelope = json;
  if (json['instance'] is Map) json = _map(json['instance']);
  final flags = _map(json['feature_flags']);
  final metrics = _map(envelope['metrics'] ?? envelope['state']);
  final internal = _int(metrics['internal_link_count']);
  final external = _int(metrics['external_link_count']);
  final settings = _map(json['settings']);
  final state = _map(envelope['time'] ?? envelope['state']);
  final contacts = _map(json['contacts']);
  final pagination = settings['pu_instance_max_pagination_size'];
  return InstancePortrait(
    url: url,
    name: json['name'] as String? ?? '',
    version: json['version'] as String? ?? '',
    description: json['description'] as String? ?? '',
    license: json['license'] as String? ?? '',
    swagger: json['swagger'] as String? ?? '',
    telegramBot: json['telegram_bot'] as String? ?? '',
    iconUuid: json['icon_uuid'] as String?,
    image: federationImage(json['image_bin']),
    datapipe: flags['pu_ff_datapipe_enable'] as bool?,
    telegram: flags['pu_ff_telegram_bot_enable'] as bool?,
    federation: flags['pu_ff_federation_enable'] as bool?,
    billing: flags['pu_ff_billing_enable'] as bool?,
    isBillingInitialized:
        settings['is_billing_initialized'] == true ||
        flags['pu_ff_billing_enable'] == true,
    registration: flags['pu_ff_registration_enable'] as bool?,
    messagePrice: PublishedRate.parse(settings['billing_message_price_wei']),
    storagePrice: PublishedRate.parse(settings['billing_storage_price_wei']),
    dailyBonus: flags['pu_ff_billing_enable'] == true
        ? publishedDailyBonus(settings['billing_daily_bonus_wei'])
        : null,
    users: _int(metrics['user_count']),
    units: _int(metrics['unit_count']),
    repos: _int(metrics['repo_count']),
    unitIos: _int(metrics['unit_io_count']),
    links:
        _int(metrics['link_count']) ??
        (internal == null || external == null ? null : internal + external),
    internalLinks: internal,
    externalLinks: external,
    trustedPeers: _int(metrics['trust_peer_count']),
    email: contacts['email'] as String? ?? '',
    telegramContact: contacts['telegram'] as String? ?? '',
    latitude: _double(json['latitude']),
    longitude: _double(json['longitude']),
    pagination: _int(pagination) ?? 100,
    mqttMaxPayloadKb: _int(settings['pu_mqtt_max_payload_size']),
    panelNodeLimit: _int(settings['pu_datapipe_limit_unit_io_per_one_panel']),
    mqttHost: settings['pu_mqtt_host'] as String?,
    mqttPort: _int(settings['pu_mqtt_port']),
    mqttSecure: settings['pu_mqtt_secure'] as bool?,
    instanceDatetime: state['instance_datetime'] as String?,
    lastStartDatetime: state['last_successful_start_datetime'] as String?,
    testsDatetime: state['integration_tests_datetime'] as String?,
    testsStatus: state['integration_tests_status'] as String?,
    testsPercent: _double(state['integration_tests_success_percentage']),
  );
}

Map<String, Object?> _map(Object? value) {
  if (value is Map) return value.cast<String, Object?>();
  return const {};
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return null;
}

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  return null;
}
