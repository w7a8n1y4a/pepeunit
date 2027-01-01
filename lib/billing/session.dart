part of '../app_model.dart';

typedef _BillingKey = (int, String?, String?, String?);

mixin _BillingSession on _SessionState {
  _BillingKey get _billingKey =>
      (_targetEpoch, target?.url, target?.userUuid, target?.token);
  (_BillingKey, BillingAccount)? _balance;
  (_BillingKey, Future<BillingAccount>)? _pendingAccount;

  BillingAccount? get currentBillingAccount =>
      balanceVisible && _balance?.$1 == _billingKey ? _balance?.$2 : null;

  void _resetBalance() {
    _balance = null;
    _pendingAccount = null;
  }

  Future<void> refreshBalance() async {
    if (!balanceVisible || _disposed) return;
    final key = _billingKey;
    final previous = _balance;
    try {
      await billingAccount();
    } catch (_) {
      if (key == _billingKey && previous?.$1 == key && _balance == previous) {
        _balance = null;
        _notifySoon();
      }
    }
  }

  void _publishBalance(_BillingKey key, BillingAccount account) {
    if (_disposed || key != _billingKey) return;
    _pendingAccount = null;
    _balance = (key, account);
    _notifySoon();
  }

  Future<void> refreshBillingRates() async {
    final current = _signedTarget();
    final epoch = _targetEpoch;
    final previous = portraitOf(current.url);
    if (previous == null || previous.billing != true) return;
    final latest = await _fetchPortrait(current.url, _token);
    if (_activeEpoch(epoch) && identical(previous, portraitOf(current.url))) {
      portraits[current.url] = previous.copyWith(ratesFrom: latest);
      _notifySoon();
    }
  }

  Future<BillingAccount> billingAccount() async {
    final current = _signedTarget();
    final key = _billingKey;
    final pending = _pendingAccount;
    if (pending != null && pending.$1 == key) return pending.$2;
    final portrait = portraitOf(current.url);
    final request = _api.billingAccount(_token);
    _pendingAccount = (key, request);
    try {
      final account = await request;
      if (!_disposed && key == _billingKey && _pendingAccount?.$2 == request) {
        if (portrait != null &&
            identical(portrait, portraitOf(current.url)) &&
            portrait.billing != account.enabled) {
          portraits[current.url] = portrait.copyWith(billing: account.enabled);
        }
        _publishBalance(key, account);
      }
      return account;
    } finally {
      if (_pendingAccount?.$2 == request) _pendingAccount = null;
    }
  }

  Future<T> _billingWrite<T>(Future<T> Function() send) async {
    final current = _signedTarget();
    final epoch = _targetEpoch;
    final portrait = portraitOf(current.url);
    if (portrait?.billing != true) {
      throw const LocalFailure('Биллинг отключён.', 'Billing is off.');
    }
    try {
      return await send();
    } on ApiException catch (error) {
      if (backendErrorCode(error.body) == 342100 &&
          _activeEpoch(epoch) &&
          identical(portrait, portraitOf(current.url))) {
        portraits[current.url] = portrait!.copyWith(billing: false);
        _notifySoon();
      }
      rethrow;
    }
  }

  Future<BillingAccount> updateBilling({
    required bool bonusOnly,
    required BigInt limit,
  }) async {
    final key = _billingKey;
    final account = await _billingWrite(
      () => _api.updateBilling(_token, bonusOnly: bonusOnly, limit: limit),
    );
    _publishBalance(key, account);
    return account;
  }

  Future<WalletChallenge> walletChallenge(
    String address, {
    String? previous,
  }) async {
    final current = _signedTarget();
    final epoch = _targetEpoch;
    final hash = publicKeyHashFromBase64(vault.publicKey);
    final challenge = await _billingWrite(
      () => _api.walletChallenge(_token, address),
    );
    if (!_activeEpoch(epoch) ||
        hash == null ||
        current.userUuid == null ||
        !challenge.matches(
          domain: Uri.parse(current.url).authority,
          user: current.userUuid!,
          hash: hash,
          address: address,
          previous: previous,
        )) {
      throw const LocalFailure(
        'Проверьте адрес инстанса и аккаунт. Запрос подписи не соответствует им.',
        'Check the instance address and account. The signing request does not match.',
      );
    }
    return challenge;
  }

  Future<WalletBinding> bindWallet(String address, String signature) async {
    final key = _billingKey;
    final wallet = await _billingWrite(
      () => _api.bindWallet(_token, address, signature),
    );
    if (currentBillingAccount case final account?) {
      _publishBalance(key, account.withWallet(wallet));
    }
    return wallet;
  }

  Future<TransactionPage> billingHistory(TransactionQuery query) async {
    final key = _billingKey;
    final result = await (query.instance ? _staffApi : _api).billingHistory(
      _token,
      query,
    );
    if (_disposed || _billingKey != key) {
      throw const LocalFailure('Сессия изменилась.', 'Session changed.');
    }
    return result;
  }

  Future<List<BillingDebit>> billingDebits(int offset, int limit) =>
      _api.billingDebits(_token, offset, limit);

  Future<List<BillingDeposit>> billingDeposits(int offset, int limit) =>
      _api.billingDeposits(_token, offset, limit);

  Future<void> grantBonus(String userUuid, BigInt amount) async {
    final key = _billingKey;
    await _billingWrite(() => _ownerApi.grantBonus(_token, userUuid, amount));
    if (key == _billingKey && userUuid == target?.userUuid) {
      _pendingAccount = null;
      await refreshBalance();
    }
  }

  Future<void> broadcastNotice(String message) =>
      _ownerApi.broadcastNotice(_token, message);
  Future<CalibrationReport> calibrationReport() =>
      _staffApi.calibrationReport(_token);
  Future<void> startCalibration() => _ownerApi.startCalibration(_token);
  Future<BillingPreview> billingPreview() => _ownerApi.billingPreview(_token);
}
