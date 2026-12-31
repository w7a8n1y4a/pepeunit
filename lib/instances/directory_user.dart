import '../account/key_mark.dart';
import '../locale/fonts.dart';
import '../locale/languages.dart';
import '../locale/time_zones.dart';

class DirectoryUser {
  const DirectoryUser({
    required this.uuid,
    required this.role,
    required this.status,
    required this.publicKey,
    this.login,
    this.iconUuid,
    this.language,
    this.timeZone,
    this.font,
  });

  final String uuid;
  final String role;
  final String status;
  final String publicKey;
  final String? login;
  final String? iconUuid;
  final String? language;
  final int? timeZone;
  final String? font;

  String get label => login ?? keyMarkFromBase64(publicKey) ?? uuid;

  factory DirectoryUser.fromJson(Map<String, Object?> json) {
    final login = json['login'];
    final icon = json['icon_uuid'];
    final language = json['language'];
    final timeZone = json['time_zone'];
    final font = json['font'];
    return DirectoryUser(
      uuid: json['uuid'] as String? ?? '',
      role: json['role'] as String? ?? 'User',
      status: json['status'] as String? ?? 'Active',
      publicKey: json['public_key'] as String? ?? '',
      login: login is String && login.trim().isNotEmpty ? login.trim() : null,
      iconUuid: icon is String && icon.isNotEmpty ? icon : null,
      language: language is String && knownLanguage(language) ? language : null,
      timeZone: timeZone is int && knownTimeZone(timeZone) ? timeZone : null,
      font: font is String && appFonts.containsKey(font) ? font : null,
    );
  }
}
