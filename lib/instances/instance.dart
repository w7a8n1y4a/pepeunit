import '../locale/failure.dart';

class InstanceRecord {
  InstanceRecord({
    required this.url,
    this.token,
    this.userUuid,
    this.role,
    this.notifications,
    this.telegram,
    this.active = false,
  });

  final String url;
  String? token;
  String? userUuid;
  String? role;
  bool? notifications;
  bool? telegram;
  bool active;

  bool get signedIn => token != null && token!.isNotEmpty;

  bool get managesPeers => role == 'Admin' || role == 'Owner';

  bool get ownsInstance => role == 'Owner';

  InstanceRecord copy() {
    return InstanceRecord(
      url: url,
      token: token,
      userUuid: userUuid,
      role: role,
      notifications: notifications,
      telegram: telegram,
      active: active,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'url': url,
      'token': token,
      'userUuid': userUuid,
      'role': role,
      'notifications': notifications,
      'telegram': telegram,
      'active': active,
    };
  }

  factory InstanceRecord.fromJson(Map<String, Object?> json) {
    return InstanceRecord(
      url: json['url']! as String,
      token: json['token'] as String?,
      userUuid: json['userUuid'] as String?,
      role: json['role'] as String?,
      notifications: json['notifications'] as bool?,
      telegram: json['telegram'] as bool?,
      active: json['active'] as bool? ?? false,
    );
  }
}

const apiV1Path = '/api/v1';
const instancePath = '$apiV1Path/instance';

const mainInstanceUrl = 'https://pepeunit.com$instancePath';

const devInstanceUrl = 'https://devunit.pepeunit.com$instancePath';

/// Instances the client knows out of the box. They are listed in the instance
/// search even when no favorite is set, so a native client can pick one and
/// then pull the wider directory from that live instance. The list is
/// extended with releases; nothing here is a favorite or a fallback.
const defaultInstanceUrls = <String>[mainInstanceUrl, devInstanceUrl];

/// The single settings row. Uploading the instance picture addresses this uuid.
const instanceSettingsUuid = '00000000-0000-4000-8000-000000000001';

/// A peer address is stored as the public profile link.
String canonicalInstanceUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const LocalFailure(
      'Пустой адрес инстанса',
      'The instance address is empty',
    );
  }
  final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
  final uri = Uri.parse(withScheme);
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const LocalFailure(
      'Адрес должен начинаться с http или https',
      'The address must start with http or https',
    );
  }
  if (uri.host.isEmpty) {
    throw const LocalFailure('В адресе нет хоста', 'The address has no host');
  }
  if (uri.userInfo.isNotEmpty) {
    throw const LocalFailure(
      'В адресе не должно быть логина',
      'The address must have no login',
    );
  }
  if (uri.query.isNotEmpty || uri.fragment.isNotEmpty) {
    throw const LocalFailure(
      'В адресе не должно быть параметров',
      'The address must have no parameters',
    );
  }
  var path = uri.path;
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path.isNotEmpty && path != '/' && path != instancePath) {
    throw const LocalFailure(
      'Введите домен инстанса, например https://instance.example',
      'Enter the instance domain, for example https://instance.example',
    );
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: instancePath,
  ).toString();
}

String originOf(String currentUrl) {
  final uri = Uri.parse(currentUrl);
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  ).toString();
}

Uri? instanceSite(String raw) {
  try {
    return Uri.parse(originOf(canonicalInstanceUrl(raw)));
  } on Exception {
    return null;
  }
}

String instanceHost(String currentUrl) {
  final host = Uri.parse(currentUrl).host;
  return host.isEmpty ? currentUrl : host;
}
