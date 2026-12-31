part of '../app_model.dart';

mixin _BillingSession on _SessionState {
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
    final epoch = _targetEpoch;
    final portrait = portraitOf(current.url);
    final account = await _api.billingAccount(_token);
    if (_activeEpoch(epoch) &&
        portrait != null &&
        identical(portrait, portraitOf(current.url)) &&
        portrait.billing != account.enabled) {
      portraits[current.url] = portrait.copyWith(billing: account.enabled);
      _notifySoon();
    }
    return account;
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
  }) => _billingWrite(
    () => _api.updateBilling(_token, bonusOnly: bonusOnly, limit: limit),
  );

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

  Future<WalletBinding> bindWallet(String address, String signature) =>
      _billingWrite(() => _api.bindWallet(_token, address, signature));

  Future<List<BillingDebit>> billingDebits(int offset, int limit) =>
      _api.billingDebits(_token, offset, limit);

  Future<List<BillingDeposit>> billingDeposits(int offset, int limit) =>
      _api.billingDeposits(_token, offset, limit);

  Future<void> grantBonus(String userUuid, BigInt amount) =>
      _billingWrite(() => _ownerApi.grantBonus(_token, userUuid, amount));
  Future<void> broadcastNotice(String message) =>
      _ownerApi.broadcastNotice(_token, message);
  Future<CalibrationReport> calibrationReport() =>
      _staffApi.calibrationReport(_token);
  Future<void> startCalibration() => _ownerApi.startCalibration(_token);
  Future<BillingPreview> billingPreview() => _ownerApi.billingPreview(_token);
}
