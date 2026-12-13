import 'package:url_launcher/url_launcher.dart';

import '../locale/failure.dart';

Future<void> launchExternal(Uri uri) {
  final valid = switch (uri.scheme) {
    'https' || 'http' => uri.host.isNotEmpty && uri.userInfo.isEmpty,
    'mailto' => !uri.hasAuthority && uri.path.isNotEmpty,
    _ => false,
  };
  if (!valid) {
    return Future<void>.error(
      const LocalFailure('Недопустимый адрес ссылки.', 'Invalid link address.'),
    );
  }
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
