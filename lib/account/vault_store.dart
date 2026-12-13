import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault.dart';

abstract class VaultStore {
  Future<Vault> read();

  Future<void> write(Vault vault);
}

class MemoryVaultStore implements VaultStore {
  Vault vault = Vault.fresh();

  @override
  Future<Vault> read() async => vault.copy();

  @override
  Future<void> write(Vault vault) async {
    this.vault = vault.copy();
  }
}

/// Stores the account in the platform keystore. Preferences can carry local
/// settings while the keystore is unavailable.
class PlatformVaultStore implements VaultStore {
  PlatformVaultStore({FlutterSecureStorage? secure})
    : _secure =
          secure ??
          const FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );

  static const _key = 'pepeunit.vault';
  static const _localSignOut = 'pepeunit.vault.signed-out';

  /// A keystore that never answers must not hold the start of the app.
  static const _secureWait = Duration(seconds: 4);

  final FlutterSecureStorage _secure;
  var _writingSecure = false;

  @override
  Future<Vault> read() async {
    Vault? secured;
    var secureAvailable = false;
    try {
      final raw = await _secure.read(key: _key).timeout(_secureWait);
      secured = _decode(raw);
      secureAvailable = true;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    final signedOut = prefs.getBool(_localSignOut) == true;
    if (secured != null && !signedOut) {
      await _clearFallback(prefs);
      return secured;
    }
    final fallback = _decode(prefs.getString(_key));
    if (fallback == null) return Vault.fresh();
    if (signedOut) fallback.clearSession();
    // Keep the old key available until its secure copy is confirmed.
    if (secureAvailable && await _writeSecure(fallback, confirm: true)) {
      await _clearFallback(prefs);
    }
    return fallback;
  }

  @override
  Future<void> write(Vault vault) async {
    final stored = await _writeSecure(vault);
    final prefs = await SharedPreferences.getInstance();
    if (stored) {
      await _clearFallback(prefs);
      return;
    }
    final legacy = _decode(prefs.getString(_key));
    if (vault.hasKey && legacy?.secretKey == vault.secretKey) return;
    // A failed sign-out write must not restore the previous secure session
    // if the keystore becomes readable later.
    if (!vault.hasKey) await prefs.setBool(_localSignOut, true);
    final fallback = vault.copy()..clearSession();
    await prefs.setString(_key, fallback.encode());
  }

  Vault? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return Vault.decode(raw);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<bool> _writeSecure(Vault vault, {bool confirm = false}) {
    // A timed-out platform operation can still finish later. Keep it from
    // overwriting a newer successful write.
    if (_writingSecure) return Future.value(false);
    _writingSecure = true;
    return _storeSecure(
      vault,
      confirm,
    ).timeout(_secureWait, onTimeout: () => false);
  }

  Future<bool> _storeSecure(Vault vault, bool confirm) async {
    try {
      final raw = vault.encode();
      await _secure.write(key: _key, value: raw);
      return !confirm || await _secure.read(key: _key) == raw;
    } catch (_) {
      return false;
    } finally {
      _writingSecure = false;
    }
  }

  Future<void> _clearFallback(SharedPreferences prefs) async {
    if (prefs.containsKey(_localSignOut)) await prefs.remove(_localSignOut);
    if (prefs.containsKey(_key)) await prefs.remove(_key);
  }
}
