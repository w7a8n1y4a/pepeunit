import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'pepeunit.vault';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'migrates the legacy account before deleting its preferences copy',
    () async {
      final vault = _account();
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({_key: vault.encode()});
      final store = PlatformVaultStore();

      final restored = await store.read();
      expect(restored.secretKey, vault.secretKey);
      expect(restored.target?.token, vault.target?.token);
      expect(
        (await SharedPreferences.getInstance()).containsKey(_key),
        isFalse,
      );
      expect(
        await const FlutterSecureStorage().read(key: _key),
        vault.encode(),
      );
    },
  );

  test('writes account credentials only to secure storage', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final vault = _account();
    final store = PlatformVaultStore();

    await store.write(vault);

    expect((await SharedPreferences.getInstance()).containsKey(_key), isFalse);
    expect((await store.read()).secretKey, vault.secretKey);
    expect((await store.read()).target?.token, vault.target?.token);
  });

  test(
    'retains a legacy key while a migration cannot write securely',
    () async {
      final vault = _account();
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({_key: vault.encode()});
      final store = PlatformVaultStore(secure: _LockedStorage());

      expect((await store.read()).secretKey, vault.secretKey);
      expect(
        (await SharedPreferences.getInstance()).getString(_key),
        vault.encode(),
      );
      expect((await PlatformVaultStore().read()).secretKey, vault.secretKey);
      expect(
        (await SharedPreferences.getInstance()).containsKey(_key),
        isFalse,
      );
    },
  );

  test(
    'saves settings without credentials when the keystore rejects a write',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final store = PlatformVaultStore(secure: _LockedStorage());
      await store.write(_account());

      final stored = Vault.decode(
        (await SharedPreferences.getInstance()).getString(_key)!,
      );
      expect(stored.secretKey, isNull);
      expect(stored.target?.token, isNull);
      expect(stored.target?.url, devInstanceUrl);
      expect(stored.language, 'en');
    },
  );

  test('a delayed keystore recovery does not undo sign-out', () async {
    final oldAccount = _account();
    FlutterSecureStorage.setMockInitialValues({_key: oldAccount.encode()});
    SharedPreferences.setMockInitialValues({_key: oldAccount.encode()});
    final store = PlatformVaultStore(secure: _LockedStorage());

    await store.write(oldAccount.copy()..clearSession());

    final recovered = await PlatformVaultStore().read();
    expect(recovered.hasKey, isFalse);
    expect(recovered.target?.token, isNull);
    expect(recovered.language, 'en');
    expect((await PlatformVaultStore().read()).hasKey, isFalse);
  });
}

Vault _account() => Vault(
  publicKey: 'public',
  secretKey: 'private',
  language: 'en',
  instances: [
    InstanceRecord(url: devInstanceUrl, token: 'session', active: true),
  ],
);

class _LockedStorage extends FlutterSecureStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw StateError('Keystore write unavailable');
  }
}
