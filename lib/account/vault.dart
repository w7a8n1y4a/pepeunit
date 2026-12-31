import 'dart:convert';

import '../billing/amounts.dart';
import '../dashboards/dashboard_shortcut.dart';
import '../desktop/shortcut.dart';
import '../instances/instance.dart';
import '../locale/fonts.dart';
import '../locale/languages.dart';
import '../locale/time_zones.dart';
import 'alerts.dart';

class Vault {
  Vault({
    this.publicKey,
    this.secretKey,
    this.login = '',
    this.iconPng,
    this.alerts = const AlertPrefs(),
    this.profileSentAt,
    this.registeredAt,
    this.language = 'ru',
    this.docsLanguage,
    this.timeZone = '0',
    this.font = defaultFont,
    this.billingUnit = CurrencyUnit.gwei,
    this.libraryRaw = false,
    this.controlShortcut,
    Map<String, List<DashboardShortcutBinding>>? dashboardShortcuts,
    List<String>? pinned,
    List<InstanceRecord>? instances,
  }) : dashboardShortcuts = dashboardShortcuts ?? {},
       pinned = pinned ?? [],
       instances = instances ?? [];

  String? publicKey;
  String? secretKey;
  String login;
  String? iconPng;
  AlertPrefs alerts;

  /// Epoch milliseconds of the last profile send. Limits the next one.
  int? profileSentAt;

  /// Epoch milliseconds of the last registration press. Sign out keeps it.
  int? registeredAt;
  String language;

  /// Language of the documentation, chosen on its own screen. Null follows
  /// [language].
  String? docsLanguage;
  String timeZone;
  String font;
  CurrencyUnit billingUnit;

  /// Library texts open as source, not rendered.
  bool libraryRaw;
  String? controlShortcut;
  final Map<String, List<DashboardShortcutBinding>> dashboardShortcuts;

  final List<String> pinned;
  final List<InstanceRecord> instances;

  bool get hasKey =>
      publicKey != null &&
      secretKey != null &&
      publicKey!.isNotEmpty &&
      secretKey!.isNotEmpty;

  /// Drops the global account: keys, profile fields, and instance sessions.
  void clearSession() {
    publicKey = null;
    secretKey = null;
    login = '';
    iconPng = null;
    alerts = const AlertPrefs();
    profileSentAt = null;
    for (final instance in instances) {
      instance.token = null;
      instance.userUuid = null;
      instance.role = null;
    }
  }

  InstanceRecord? get target {
    for (final instance in instances) {
      if (instance.active) return instance;
    }
    return null;
  }

  InstanceRecord? recordFor(String url) {
    for (final instance in instances) {
      if (instance.url == url) return instance;
    }
    return null;
  }

  factory Vault.fresh() => Vault();

  Vault copy() {
    return Vault(
      publicKey: publicKey,
      secretKey: secretKey,
      login: login,
      iconPng: iconPng,
      alerts: alerts,
      profileSentAt: profileSentAt,
      registeredAt: registeredAt,
      language: language,
      docsLanguage: docsLanguage,
      timeZone: timeZone,
      font: font,
      billingUnit: billingUnit,
      libraryRaw: libraryRaw,
      controlShortcut: controlShortcut,
      dashboardShortcuts: Map.of(dashboardShortcuts),
      pinned: [...pinned],
      instances: [for (final instance in instances) instance.copy()],
    );
  }

  String encode() => jsonEncode(toJson());

  Map<String, Object?> toJson() {
    return {
      'publicKey': publicKey,
      'secretKey': secretKey,
      'login': login,
      'iconPng': iconPng,
      'alerts': alerts.toJson(),
      'profileSentAt': profileSentAt,
      'registeredAt': registeredAt,
      'language': language,
      'docsLanguage': docsLanguage,
      'timeZone': timeZone,
      'font': font,
      'billingUnit': billingUnit.name,
      'libraryRaw': libraryRaw,
      'controlShortcut': controlShortcut,
      if (dashboardShortcuts.isNotEmpty)
        'dashboardShortcuts': {
          for (final entry in dashboardShortcuts.entries)
            entry.key: [for (final binding in entry.value) binding.toJson()],
        },
      'pinned': pinned,
      'instances': [for (final instance in instances) instance.toJson()],
    };
  }

  factory Vault.decode(String raw) =>
      Vault.fromJson(jsonDecode(raw) as Map<String, Object?>);

  factory Vault.fromJson(Map<String, Object?> json) {
    final rawInstances = json['instances'] as List<Object?>? ?? const [];
    return Vault(
      publicKey: json['publicKey'] as String?,
      secretKey: json['secretKey'] as String?,
      login: json['login'] as String? ?? '',
      iconPng: json['iconPng'] as String?,
      alerts: AlertPrefs.fromJson(json['alerts']),
      profileSentAt: json['profileSentAt'] as int?,
      registeredAt: json['registeredAt'] as int?,
      language: _language(json['language'] as String?),
      docsLanguage: _docsLanguage(json['docsLanguage'] as String?),
      timeZone: _timeZone(json['timeZone'] as String?),
      font: switch (json['font']) {
        String value => fontCode(value),
        _ => defaultFont,
      },
      billingUnit: json['billingUnit'] == CurrencyUnit.eth.name
          ? CurrencyUnit.eth
          : CurrencyUnit.gwei,
      libraryRaw: json['libraryRaw'] == true,
      controlShortcut: switch (json['controlShortcut']) {
        String value => normalizeShortcut(value),
        _ => null,
      },
      dashboardShortcuts: _dashboardShortcuts(json['dashboardShortcuts']),
      pinned: _urls(json['pinned']),
      instances: [
        for (final item in rawInstances)
          InstanceRecord.fromJson((item as Map).cast<String, Object?>()),
      ],
    );
  }
}

Map<String, List<DashboardShortcutBinding>> _dashboardShortcuts(Object? raw) {
  if (raw is! Map) return {};
  return {
    for (final entry in raw.entries)
      if (entry.key is String && entry.value is List)
        entry.key as String: List.unmodifiable([
          for (final value in entry.value as List)
            ?DashboardShortcutBinding.decode(value),
        ]),
  };
}

String _language(String? raw) {
  if (raw != null && knownLanguage(raw)) return raw;
  return 'ru';
}

String? _docsLanguage(String? raw) =>
    raw != null && knownLanguage(raw) ? raw : null;

String _timeZone(String? raw) => zoneMinutes(raw ?? '0').toString();

List<String> _urls(Object? raw) {
  if (raw is! List) return [];
  return raw.whereType<String>().where((url) => url.isNotEmpty).toList();
}
