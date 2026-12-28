part of 'pepeunit_api.dart';

const accountArchiveLimit = 10 * 1024 * 1024;

extension MigrationApi on PepeunitApi {
  Future<({String filename, Uint8List bytes})> exportAccount(
    String token,
  ) async {
    final response = await _send(
      'POST',
      '/account/export',
      token: token,
      bytes: true,
      timeout: const Duration(minutes: 5),
    );
    final filename = RegExp(
      r'filename="(pepeunit-[0-9a-f-]{36}\.tar\.gz\.cms)"',
    ).firstMatch(response.headers['content-disposition'] ?? '')?.group(1);
    final bytes = response.bodyBytes;
    if (bytes.isEmpty ||
        bytes.length > accountArchiveLimit ||
        bytes.first != 0x30) {
      throw ApiException.local(
        'Инстанс не вернул архив аккаунта.',
        'The instance did not return an account archive.',
      );
    }
    return (filename: filename ?? 'pepeunit.tar.gz.cms', bytes: bytes);
  }

  Future<String> importAccount(String token, Uint8List file, String key) async {
    if (file.isEmpty ||
        file.length > accountArchiveLimit ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(key)) {
      throw ApiException.local(
        'Выберите архив до 10 МиБ и введите ключ из уведомления.',
        'Choose an archive up to 10 MiB and enter the key from the notification.',
      );
    }
    final request = http.MultipartRequest('POST', _uri('/account/import'))
      ..followRedirects = false
      ..headers['x-auth-token'] = token
      ..fields['key'] = key
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          file,
          filename: 'account.tar.gz.cms',
        ),
      );
    final response = await _request(request)
        .timeout(const Duration(minutes: 5));
    _ensureOk(response);
    return _object(response)['task_uuid'] as String;
  }

  Future<void> putEnvironmentOverride(
    String token,
    String uuid,
    Uint8List file,
  ) async {
    validateEnvironmentUpload(file);
    final request = http.Request('POST', _uri('/units/$uuid/env/override'))
      ..followRedirects = false
      ..headers['x-auth-token'] = token
      ..headers['content-type'] = 'text/plain; charset=utf-8'
      ..bodyBytes = file;
    _ensureOk(await _request(request).timeout(const Duration(minutes: 2)));
  }

  Future<void> cancelEnvironmentOverride(String token, String uuid) async {
    await _send('DELETE', '/units/$uuid/env/override', token: token);
  }
}
