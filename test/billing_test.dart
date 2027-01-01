import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/billing/account.dart';
import 'package:pepeunit_client/billing/amounts.dart';
import 'package:pepeunit_client/billing/calculator.dart';
import 'package:pepeunit_client/billing/settings.dart';
import 'package:pepeunit_client/instances/dashboard.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/locale/failure.dart';

BigInt gwei(String value) => CurrencyUnit.gwei.parse(value)!;

const _address = '0x927c760560697a1C02Ce0255103D31B098021e13';
const _settings = <String, Object?>{
  billingPrice: '2400000000000',
  billingBonus: '240000000000',
  billingFlag: true,
  billingAddress: _address,
  billingRpc: ['https://example.test/eth', 'https://second.example'],
  'pu_billing_calibrated_ops_per_second': 1000,
  calibratedAt: '2026-02-01T04:28:00Z',
  'pu_instance_pg_size_limit': 30000000000,
  'pu_instance_cc_size_limit': 70000000000,
  'pu_instance_network_speed_limit': 1000,
  'pu_instance_network_monthly_traffic_limit': 10000,
  'pu_instance_network_traffic_reset_day': 1,
  'pu_instance_network_interfaces': '',
};

void main() {
  final plan = BillingPlan.fromSettings(_settings);
  final scenario = BillingUsage(BigInt.from(1800), BigInt.from(50000000));

  test('money in ETH or Gwei never passes through a floating point number', () {
    expect(CurrencyUnit.eth.parse('0,000000000000000001'), BigInt.one);
    expect(gwei('0.000000001'), BigInt.one);
    final max = BigInt.parse('9' * 78);
    for (final unit in CurrencyUnit.values) {
      expect(unit.parse(unit.format(max)), max);
      expect(unit.parse(unit.format(max + BigInt.one)), isNull);
      expect(unit.parse('0'), BigInt.zero);
      for (final bad in [
        '',
        '-1',
        '1e3',
        '1.2.3',
        '1 2',
        '0.${'0' * unit.decimals}1',
      ]) {
        expect(unit.parse(bad), isNull, reason: bad);
      }
    }
    expect(formatDecimal(BigInt.from(5), 6), '0.000005');
    expect(formatDecimal(BigInt.from(5), 0), '5');
    expect(validEthAddress('0x${'0' * 40}'), isFalse);
  });

  test('published rates keep fractions of one wei', () {
    final tiny = PublishedRate.parse('0.0000002')!;
    expect(tiny.amount, '0.0000000000000000000000002 ETH');
    expect(tiny.compareTo(PublishedRate.parse('0.00000020')!), 0);
    expect(tiny.compareTo(PublishedRate.zero), greaterThan(0));
    expect(PublishedRate.parse('1000000000')!.amount, '0.000000001 ETH');
    expect(
      PublishedRate.parse('1234567890')!.display(CurrencyUnit.gwei),
      '≈ 1.2346 Gwei',
    );
    expect(tiny.display(CurrencyUnit.gwei), '2e-16 Gwei');
    expect(PublishedRate.parse('-1'), isNull);
    expect(PublishedRate.parse(null), isNull);
  });

  test('documented messages, storage and daily bonus scenario', () {
    final rates = plan.rates(scaledMultiplier(1));
    expect(rates.messageRate.amount, '0.00000001 ETH');
    expect(rates.storageRate.amount, '0.0000001 ETH');
    expect(rates.messagesCost(scenario.messages).amount, '0.000000005 ETH');
    expect(rates.storageCost(scenario.bytes).amount, '0.000000005 ETH');
    expect(rates.hourlyCost(scenario), gwei('10'));
    expect(rates.dailyCost(scenario), gwei('240'));
    expect(rates.dailyExcess(scenario), BigInt.zero);
    expect(plan.rates(scaledMultiplier(2)).dailyExcess(scenario), gwei('240'));
    expect(rates.coveredMessagesPerSecond(), '1');
    expect(rates.coveredMessagesPerSecond(half: true), '0.5');
    expect(rates.coveredBytes, BigInt.from(100000000));
    expect(
      plan.rates(scaledMultiplier(2)).hourlyCost(scenario) * BigInt.from(24),
      gwei('480'),
    );
    expect(plan.rates(BigInt.zero).hourlyCost(scenario), BigInt.zero);
  });

  test('public prices scale by 3,600 messages and one decimal GB per hour', () {
    final owner = plan.rates(scaledMultiplier(1));
    final published = HourlyRates.published(
      owner.messageRate,
      owner.storageRate,
    );
    final usage = BillingUsage.scenario(
      local: BigInt.from(1800),
      external: BigInt.from(900),
      bytes: BigInt.from(1000000000),
    );
    expect(published.hourlyCost(usage), gwei('110'));
    expect(published.messageShare(usage), closeTo(1 / 11, .000001));
    expect(published.messageShare(scenario), 0.5);
    expect(published.messageShare(BillingUsage(BigInt.one, BigInt.zero)), 1);
    expect(published.messageShare(BillingUsage(BigInt.zero, BigInt.one)), 0);
    expect(
      published.messageShare(BillingUsage(BigInt.zero, BigInt.zero)),
      isNull,
    );
    expect(published.dailyCost(usage), owner.dailyCost(usage));
    expect(published.hourlyCost(scenario), owner.hourlyCost(scenario));
  });

  test(
    'published sub-wei charges round only after combining both resources',
    () {
      final rates = HourlyRates.published(
        PublishedRate.parse('0.25')!,
        PublishedRate.parse('0.25001')!,
      );
      expect(
        rates.hourlyCost(BillingUsage(BigInt.from(7200), BigInt.zero)),
        BigInt.zero,
      );
      final usage = BillingUsage(BigInt.from(3600), BigInt.from(1000000000));
      expect(rates.hourlyCost(usage), BigInt.one);
      expect(rates.dailyCost(usage), BigInt.from(24));
    },
  );

  test('only final hourly sum is rounded, ties go down', () {
    final rates = BillingPlan.fromSettings({
      ..._settings,
      billingPrice: '432',
      'pu_billing_calibrated_ops_per_second': 1,
      'pu_instance_pg_size_limit': 1800,
      'pu_instance_cc_size_limit': 1800,
    }).rates(scaledMultiplier(1));
    expect(rates.messagesCost(BigInt.one).eth, '0.0000000000000000005');
    expect(rates.storageCost(BigInt.one).eth, '0.0000000000000000005');
    expect(rates.hourlyCost(BillingUsage(BigInt.one, BigInt.one)), BigInt.one);
    expect(
      rates.hourlyCost(BillingUsage(BigInt.from(11), BigInt.zero)),
      BigInt.from(5),
    );
    final slightlyOver = BillingPlan.fromSettings({
      ..._settings,
      billingPrice: '433',
      'pu_billing_calibrated_ops_per_second': 1,
    }).rates(scaledMultiplier(1));
    expect(
      slightlyOver.hourlyCost(BillingUsage(BigInt.from(11), BigInt.zero)),
      BigInt.from(6),
    );
  });

  test('each local message costs one and each external message two', () {
    final usage = BillingUsage.scenario(
      local: BigInt.from(3),
      external: BigInt.from(7),
      bytes: BigInt.from(17),
    );
    expect(usage.messages, BigInt.from(17));
    expect(usage.bytes, BigInt.from(17));
  });

  test('network max is per minute before ten-minute average', () {
    const sample = BillingSample(
      cpu: 20,
      ram: 30,
      speed: 900,
      forecast: 0,
      disk: 10000000000,
    );
    const other = BillingSample(
      cpu: 40,
      ram: 5,
      speed: 0,
      forecast: 7000,
      disk: 20000000000,
    );
    final load = BillingLoad.fromSamples([sample, other], plan);
    expect(load.percentages, {
      Resource.cpu: 30,
      Resource.ram: 17.5,
      Resource.network: 80,
      Resource.disk: 15,
    });
    expect(load.bottleneck, Resource.network);
    expect(load.channel, 45);
    expect(load.forecast, 35);
    expect(load.multiplier, closeTo(2.37841423, 1e-8));
    expect(loadMultiplier(70), 1);
    expect(loadMultiplier(90), 32);
    expect(loadMultiplier(120), 32);
    expect(BillingLoad.fromSamples([], plan).multiplier, 1);
  });

  test(
    'daily replay groups hourly costs by payer and deducts one bonus per payer',
    () {
      final replay = plan.replay([
        for (var i = 0; i < 24; i++)
          BillingHour('a', scenario, scaledMultiplier(1)),
        BillingHour('b', scenario, scaledMultiplier(32)),
        BillingHour('b', scenario, BigInt.zero),
      ]);
      expect(replay, (users: 2, covered: 1, excess: gwei('80')));
    },
  );

  test('bonus-only and main share a daily budget, disabled billing cannot pause units', () {
    BillingAccount account({
      required bool bonusOnly,
      required int spent,
      bool enabled = true,
      int bonus = 40,
    }) => BillingAccount(
      enabled: enabled,
      address: null,
      boundAt: null,
      instanceAddress: null,
      bonus: BigInt.from(bonus),
      main: BigInt.from(120),
      bonusOnly: bonusOnly,
      limit: BigInt.from(100),
      spent: BigInt.from(spent),
      dailyBonus: BigInt.from(80),
    );
    expect(account(bonusOnly: true, spent: 30).available, BigInt.from(40));
    expect(account(bonusOnly: true, spent: 0, bonus: -500).paused, isTrue);
    expect(
      account(bonusOnly: false, spent: 30, bonus: -500).available,
      BigInt.from(70),
    );
    expect(account(bonusOnly: false, spent: 30).available, BigInt.from(70));
    expect(account(bonusOnly: true, spent: 80).available, BigInt.from(20));
    expect(account(bonusOnly: false, spent: 110).remaining, BigInt.zero);
    expect(account(bonusOnly: false, spent: 100).paused, isTrue);
    expect(
      account(bonusOnly: false, spent: 100, enabled: false).paused,
      isFalse,
    );
  });

  test(
    'MiB and GiB inputs preserve original bytes of untouched legacy limits',
    () {
      final draft = BillingDraft(_settings);
      final limits = hardwareFields.where((f) => f.kind == 'int64');
      expect(limits, hasLength(4));
      for (final field in limits) {
        for (final raw in [
          '1',
          '999999',
          '16777216',
          '9007199254740993',
          '9223372036854775807',
        ]) {
          final bytes = BigInt.parse(raw);
          expect(
            field.parseInput(field.inputText(bytes), stored: bytes),
            bytes,
          );
          final legacy = BillingDraft({..._settings, field.key: bytes});
          legacy.setHardware(field, '2048');
          legacy.setHardware(field, field.inputText(bytes));
          expect(legacy.patch, isEmpty);
        }
        if (field.key.endsWith('monthly_traffic_limit')) {
          expect(field.inputText(3298534883328), '3072');
          expect(field.inputText(1073741824), '1');
          expect(field.parseInput('1,5'), BigInt.from(1610612736));
          expect(field.parseInput('8589934592'), isNull);
          expect(field.parseInput('0'), isNull);
          draft.setHardware(field, field.inputText(_settings[field.key]));
          continue;
        }
        expect(field.inputText(16777216), '16');
        expect(field.inputText(1073741824), '1024');
        expect(field.inputText(1000000000), '953.67');
        expect(field.parseInput('1024'), BigInt.from(1073741824));
        expect(field.parseInput('0,5'), BigInt.from(524288));
        expect(field.parseInput('12.5'), BigInt.from(13107200));
        expect(field.parseInput('0.01'), BigInt.from(10486));
        expect(field.inputIssue('16,5', 'ru'), isNull);
        for (final bad in [
          '',
          '0',
          '-2',
          '0.0000001',
          '1e3',
          '8796093022208',
        ]) {
          expect(field.parseInput(bad), isNull);
          expect(field.inputIssue(bad, 'en'), isNotNull);
        }
        draft.setHardware(field, field.inputText(_settings[field.key]));
      }
      expect(draft.patch, isEmpty);
      final reset = hardwareFields.singleWhere(
        (f) => f.key.endsWith('reset_day'),
      );
      expect(reset.inputText(15), '15');
      expect(reset.parseInput('15'), 15);
      expect(reset.parseInput('32'), isNull);
      final interfaces = hardwareFields.singleWhere(
        (f) => f.key.endsWith('interfaces'),
      );
      expect(interfaces.inputText(''), 'auto');
      for (final raw in ['auto', ' AUTO ', '']) {
        draft.setHardware(interfaces, raw);
        expect(draft.patch, isEmpty);
      }
      draft.setHardware(interfaces, 'eth0, eth1');
      expect(draft.patch, {interfaces.key: 'eth0,eth1'});
    },
  );

  test(
    'incomplete billing settings can be saved without activating charges',
    () {
      final draft = BillingDraft({
        ..._settings,
        billingFlag: false,
        billingBonus: '0',
      });
      for (final (field, missing, message) in [
        (billingAddress, null, 'Ethereum address'),
        (
          billingRpc,
          ['https://one.test', 'https://ONE.test:8443/b'],
          'different hosts',
        ),
        (billingPrice, '0', 'price'),
        (calibratedAt, null, 'Calibrate'),
        ('pu_billing_calibrated_ops_per_second', 0, 'Calibrate'),
      ]) {
        draft.set(field, missing);
        expect(draft.issue('en'), isNull);
        expect(draft.issue('en', forActivation: true), contains(message));
        expect(draft.enabled, isFalse);
        draft.set(field, _settings[field]);
      }
      expect(draft.issue('en', forActivation: true), isNull);
      expect(draft.patch, isEmpty);
      for (final field in hardwareFields.where((f) => f.kind == 'int64')) {
        final invalid = BillingDraft({...draft.settings, field.key: 0});
        expect(invalid.issue('en', forActivation: true), contains('limits'));
      }
      draft.set(billingAddress, 'invalid');
      expect(draft.issue('en'), contains('Ethereum address'));
    },
  );

  test('settings patch contains only edited fields and checks the combined capacity', () {
    final draft = BillingDraft(_settings);
    expect(draft.issue('ru'), isNull);
    draft.set(billingBonus, '0');
    draft.set(billingRpc, [
      'https://example.test/eth',
      'https://second.example',
    ]);
    draft.setHardware(
      hardwareFields.first,
      hardwareFields.first.inputText(30000000000),
    );
    expect(draft.patch, {billingBonus: '0'});
    draft.setHardware(hardwareFields.first, '8796093022207');
    expect(draft.issue('en'), contains('capacity'));
    draft.setHardware(hardwareFields.first, '0');
    expect(draft.plan, isNull);
    expect(draft.issue('en'), contains('limits'));
    draft.setHardware(hardwareFields.first, '20000');
    expect(draft.plan!.capacity, BigInt.from(70000000000 + 20000 * 1048576));
    draft.set(billingRpc, ['https://first.test https://second.test']);
    expect(draft.issue('en'), contains('HTTP'));
    draft.set(billingRpc, ['bad']);
    expect(draft.issue('en'), contains('HTTP'));
    draft.set(billingRpc, [
      'https://one.test/eth',
      'https://ONE.test.:444/rpc',
    ]);
    expect(draft.issue('en'), contains('different hosts'));
    draft.set(billingRpc, ['https://one.test/eth']);
    expect(draft.issue('en'), contains('different hosts'));
    draft.set(billingRpc, <String>[]);
    expect(draft.issue('en'), contains('node'));
    draft.set(billingAddress, null);
    expect(draft.issue('en'), contains('Ethereum address'));
    draft.set(billingFlag, false);
    expect(draft.issue('en'), isNull);
    expect(draft.patch.containsKey(calibratedAt), isFalse);
    final missing = BillingDraft({..._settings, calibratedAt: null});
    expect(missing.issue('en'), contains('Calibrate'));
    final free = BillingDraft({..._settings, billingPrice: '0'});
    expect(free.issue('en'), contains('price'));
    free.set(billingFlag, false);
    expect(free.issue('en'), isNull);
    free.set(billingBonus, '0');
    expect(free.plan!.bonus, BigInt.zero);
    free.set(billingBonus, null);
    expect(free.issue('ru'), contains('Проверьте'));
  });

  test(
    'feature flags and rates survive dashboard and peer portrait conversion',
    () {
      const flags = {billingFlag: true, registrationFlag: false};
      const prices = {
        'billing_message_price_wei': '123.4',
        'billing_storage_price_wei': '1000000000',
        'billing_daily_bonus_wei': '12345678901234567890',
      };
      final portrait = portraitFromJson({
        'instance': {'feature_flags': flags, 'settings': prices},
      }, url: 'https://test.example');
      expect(portrait.flagsDifferFrom(flags), isFalse);
      expect(portrait.flagsDifferFrom({billingFlag: false}), isTrue);
      expect(
        portrait.flagsDifferFrom({'pu_ff_datapipe_enable': true}),
        isFalse,
      );
      final archive = portrait.applySettings({billingFlag: false});
      expect(archive.isBillingInitialized, isTrue);
      expect(archive.messagePrice, isNull);
      expect(archive.storagePrice, isNull);
      expect(archive.dailyBonus, isNull);
      final reset = portrait.applySettings({billingBonus: '0'});
      expect(reset.dailyBonus!.numerator, BigInt.zero);
      expect(
        portrait.copyWith(ratesFrom: reset).dailyBonus!.numerator,
        BigInt.zero,
      );
      for (final unavailable in [null, '1.5', '-1', '9' * 79]) {
        final older = portraitFromJson({
          'feature_flags': flags,
          'settings': {'billing_daily_bonus_wei': unavailable},
        }, url: portrait.url);
        expect(older.dailyBonus, isNull);
        expect(portrait.copyWith(ratesFrom: older).dailyBonus, isNull);
      }
      expect(portrait.registration, isFalse);
      final update = portrait.applySettings({registrationFlag: true});
      expect(update.registration, isTrue);
      for (final item in [
        PublicDashboardPeer.fromDirectory(portrait.url, portrait: portrait),
        PublicDashboardPeer.fromJson({
          'url': portrait.url,
          'flags': flags,
          ...prices,
        }),
      ]) {
        expect(item.billing, isTrue);
        expect(item.messagePrice!.amount, '0.0000000000000001234 ETH');
        expect(item.storagePrice!.amount, '0.000000001 ETH');
        expect(item.dailyBonus!.amount, '12.34567890123456789 ETH');
      }
      expect(
        describeFailure('HTTP 403 {"error_code":933113}', 'en'),
        contains('Registration is closed'),
      );
    },
  );
}
