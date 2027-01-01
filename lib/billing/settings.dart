import '../instances/settings_catalog.dart';
import '../locale/languages.dart';
import 'amounts.dart';
import 'calculator.dart';

const billingFlag = 'pu_ff_billing_enable';
const billingPrice = 'pu_billing_resource_price';
const billingBonus = 'pu_billing_daily_bonus_credits';
const billingAddress = 'pu_billing_eth_address';
const billingRpc = 'pu_billing_eth_rpc_urls';
const calibratedAt = 'pu_billing_calibrated_at';

List<SettingField> get hardwareFields =>
    settingCategory('resource-limits')!.fields;

class BillingDraft {
  BillingDraft(this.settings);
  final Map<String, Object?> settings;
  final Map<String, Object?> patch = {};

  bool get enabled => read(billingFlag) == true;
  Object? read(String key) =>
      patch.containsKey(key) ? patch[key] : settings[key];

  void set(String key, Object? value) {
    final initial = settings[key];
    final same = key == billingRpc
        ? (initial as List).join('\n') == (value as List).join('\n')
        : '${initial ?? ''}' == '${value ?? ''}';
    if (same) {
      patch.remove(key);
    } else {
      patch[key] = value;
    }
  }

  void setHardware(SettingField field, String text) =>
      set(field.key, field.parseInput(text, stored: settings[field.key]));

  BillingPlan? get plan {
    if (read(billingPrice) == null ||
        read(billingBonus) == null ||
        hardwareFields.any(
          (field) =>
              read(field.key) == null &&
              field.key != instanceNetworkInterfacesSetting,
        )) {
      return null;
    }
    return BillingPlan.fromSettings({...settings, ...patch});
  }

  String? issue(String language, {bool forActivation = false}) {
    String t(String ru, String en) => localized(language, ru, en);
    final requireReady = enabled || forActivation;
    final proposed = plan;
    if (proposed == null) {
      return t('Проверьте суммы и лимиты.', 'Check amounts and limits.');
    }
    if (proposed.capacity > BigInt.parse('9223372036854775807')) {
      return t(
        'Суммарный лимит БД должен быть меньше 8 796 093 022 208 МиБ.',
        'Combined database capacity must be below 8,796,093,022,208 MiB.',
      );
    }
    final address = read(billingAddress) as String?;
    if ((address != null || requireReady) && !validEthAddress(address ?? '')) {
      return t(
        'Укажите адрес Ethereum инстанса на вкладке «Кошелёк».',
        'Enter the Ethereum address of the instance under Wallet.',
      );
    }
    final endpoints = (read(billingRpc) as List).cast<String>();
    final hosts = <String>{};
    final rpcError = t(
      'Укажите до 32 адресов HTTP или HTTPS, по одному в строке.',
      'Enter up to 32 HTTP or HTTPS addresses, one per line.',
    );
    if (endpoints.length > 32) return rpcError;
    for (final url in endpoints) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          url.length > 2048 ||
          RegExp(r'\s').hasMatch(url)) {
        return rpcError;
      }
      final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.+$'), '');
      if (host.isEmpty) return rpcError;
      hosts.add(host);
    }
    if (!requireReady) return null;
    if (hosts.length < 2) {
      return t(
        'На вкладке «Кошелёк» укажите хотя бы две RPC-ноды с разными хостами.',
        'Enter at least two Ethereum RPC nodes with different hosts under Wallet.',
      );
    }
    if (proposed.price <= BigInt.zero) {
      return t(
        'Укажите базовую цену P больше нуля.',
        'Enter a base price P greater than zero.',
      );
    }
    if (proposed.ops <= BigInt.zero ||
        DateTime.tryParse('${read(calibratedAt)}') == null) {
      if (read('pu_ff_datapipe_enable') == false) {
        return t(
          'Для первой калибровки включите DataPipe, затем откройте «Калибровку».',
          'Enable DataPipe, then open Calibration to run the first test.',
        );
      }
      return t(
        'Перед включением биллинга выполните замер в разделе «Калибровка».',
        'Calibrate the instance before enabling billing.',
      );
    }
    if (!proposed.available ||
        BigInt.parse('${read('pu_instance_pg_size_limit')}') <= BigInt.zero ||
        BigInt.parse('${read('pu_instance_cc_size_limit')}') <= BigInt.zero) {
      return t(
        'Укажите положительные лимиты для каждой базы и сети.',
        'Set positive limits for both databases and the network.',
      );
    }
    return null;
  }
}
