import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../locale/failure.dart';

typedef GitHubTokenInfo = ({String login, int? remaining, int? limit});

Future<GitHubTokenInfo> checkGitHubToken(http.Client client, String raw) async {
  final token = raw.trim();
  if (token.isEmpty || token.contains(RegExp(r'[^!-~]'))) {
    throw const LocalFailure(
      'Введите GitHub PAT без пробелов.',
      'Enter a GitHub PAT without spaces.',
    );
  }
  final request = http.Request('GET', Uri.https('api.github.com', '/user'))
    ..followRedirects = false
    ..headers['Accept'] = 'application/vnd.github+json'
    ..headers['Authorization'] = 'Bearer $token';
  final http.Response response;
  try {
    response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
  } on TimeoutException {
    throw const LocalFailure(
      'GitHub не ответил вовремя. Повторите проверку.',
      'GitHub timed out. Try again.',
    );
  } catch (_) {
    throw const LocalFailure(
      'Не удалось подключиться к GitHub. Проверьте соединение.',
      'Could not reach GitHub. Check your connection.',
    );
  }
  final remaining = int.tryParse(
    response.headers['x-ratelimit-remaining'] ?? '',
  );
  if (response.statusCode == 401) {
    throw const LocalFailure(
      'GitHub отклонил токен. Проверьте значение и срок действия PAT.',
      'GitHub rejected the token. Check its value and expiration date.',
    );
  }
  if (response.statusCode == 429 ||
      (response.statusCode == 403 &&
          (remaining == 0 || response.headers.containsKey('retry-after')))) {
    throw const LocalFailure(
      'Исчерпан лимит запросов GitHub. Повторите проверку позже.',
      'GitHub rate limit reached. Try again later.',
    );
  }
  if (response.statusCode == 403) {
    throw const LocalFailure(
      'GitHub запретил доступ. Проверьте разрешения токена.',
      'GitHub denied access. Check the token permissions.',
    );
  }
  if (response.statusCode == 200) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data case {'login': final String login} when login.isNotEmpty) {
        return (
          login: login,
          remaining: remaining,
          limit: int.tryParse(response.headers['x-ratelimit-limit'] ?? ''),
        );
      }
    } on FormatException {
      throw const LocalFailure(
        'GitHub вернул некорректный ответ.',
        'GitHub returned an invalid response.',
      );
    }
  }
  throw const LocalFailure(
    'Не удалось проверить токен GitHub. Повторите проверку позже.',
    'Could not verify the GitHub token. Try again later.',
  );
}
