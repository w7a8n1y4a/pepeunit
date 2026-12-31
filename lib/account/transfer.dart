part of '../app_model.dart';

extension AccountTransfer on AppModel {
  InstanceRecord _migrationTarget() {
    if (!signedIn || !federationApiAvailable) {
      throw const LocalFailure(
        'Для переноса аккаунта войдите на инстанс версии 1.7 или новее.',
        'Sign in to an instance running version 1.7 or later to transfer your account.',
      );
    }
    return _signedTarget();
  }

  Future<bool> exportAccount() async {
    final current = _migrationTarget();
    final archive = await _clientFor(current.url).exportAccount(current.token!);
    return files.save(
      fileName: archive.filename,
      bytes: archive.bytes,
      dialogTitle: localized(
        vault.language,
        'Сохранить архив аккаунта',
        'Save account archive',
      ),
    );
  }

  Future<String> importAccount(Uint8List archive, String key) {
    final current = _migrationTarget();
    return _clientFor(current.url).importAccount(current.token!, archive, key);
  }

  Future<bool> uploadEnvironmentOverride(String uuid) async {
    final current = _migrationTarget();
    final token = current.token!;
    final file = await files.pick(
      dialogTitle: localized(
        vault.language,
        'Выберите .env с целевого инстанса',
        'Choose the .env file from the target instance',
      ),
      maxBytes: accountArchiveLimit,
    );
    if (file == null) return false;
    if (target?.url != current.url || target?.token != token) {
      throw const LocalFailure(
        'Активный инстанс или сеанс изменился.',
        'The active instance or session changed.',
      );
    }
    await _clientFor(current.url).putEnvironmentOverride(token, uuid, file);
    return true;
  }

  Future<void> cancelEnvironmentOverride(String uuid) {
    final current = _migrationTarget();
    return _clientFor(current.url)
        .cancelEnvironmentOverride(current.token!, uuid);
  }
}
