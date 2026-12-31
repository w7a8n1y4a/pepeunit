import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_mark.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/alerts/notice.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/settings.dart';
import 'package:pepeunit_client/features/account/account_profile_page.dart';
import 'package:pepeunit_client/features/billing/balance.dart';
import 'package:pepeunit_client/features/billing/controls.dart';
import 'package:pepeunit_client/features/billing/owner_actions.dart';
import 'package:pepeunit_client/features/network/instance_settings_content.dart';
import 'package:pepeunit_client/features/network/calibration_command.dart';
import 'package:pepeunit_client/features/network/network_instances_table.dart';
import 'package:pepeunit_client/features/billing/wallet.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/locale/failure.dart';

const _origin = 'https://billing.example';
const _url = '$_origin/api/v1/instance';
const _wallet = '0x927c760560697a1C02Ce0255103D31B098021e13';
const _recipient = '0x2222222222222222222222222222222222222222';
const _settings = <String, Object?>{
  billingPrice: '2400000000000',
  billingBonus: '240000000000',
  billingFlag: true,
  registrationFlag: true,
  billingAddress: _recipient,
  billingRpc: ['https://example.test/eth', 'https://second.example'],
  'pu_billing_calibrated_ops_per_second': 1000,
  calibratedAt: '2026-02-01T04:28:00Z',
  'pu_instance_pg_size_limit': 1073741824,
  'pu_instance_cc_size_limit': 1073741824,
  'pu_instance_network_speed_limit': 16777216,
  'pu_instance_network_monthly_traffic_limit': 3298534883328,
  'pu_instance_network_traffic_reset_day': 1,
  'pu_instance_network_interfaces': '',
};
const _time = '2026-02-01T04:28:00Z';

class _Model extends AppModel {
  _Model(http.Client client) : super(store: MemoryVaultStore(), client: client);

  @override
  Future<void> refreshTarget() async {}
}

class _Server {
  final settings = {..._settings};
  final requests = <http.Request>[];
  String domain = 'billing.example';
  bool linked = false;
  bool bonusOnly = true;
  String limit = '300000000000';

  Future<http.Response> call(http.Request request) async {
    expect(request.url.origin, _origin);
    expect(request.headers['x-auth-token'], 'test-token');
    expect(request.followRedirects, isFalse);
    requests.add(request);
    http.Response json(Object data) => http.Response(
      jsonEncode(data),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    switch (request.url.path) {
      case '/api/v1/instance/settings':
        if (request.method == 'PATCH') settings.addAll(body);
        return json(settings);
      case '/api/v1/billing':
        if (request.method == 'PATCH') {
          bonusOnly = body['is_billing_bonus_only'];
          limit = body['billing_daily_limit_wei'];
        }
        return json({
          'is_billing_enabled': settings[billingFlag],
          'eth_address': linked ? _wallet : null,
          'eth_bound_at': linked ? _time : null,
          'instance_eth_address': _recipient,
          'bonus_balance_wei': '40000000000',
          'main_balance_wei': '1000000000000000001',
          'is_billing_bonus_only': bonusOnly,
          'billing_daily_limit_wei': limit,
          'spent_today_wei': '200000000000',
          'daily_bonus_wei': '240000000000',
        });
      case '/api/v1/billing/wallet/challenge':
        const expiry = '2026-12-30T12:15:00.123456789Z';
        return json({
          'expires_at': expiry,
          'message': [
            'Pepeunit: permanently link my Ethereum wallet to this account for deposits.',
            'Instance: $domain',
            'Account: payer',
            'Account key hash: ${publicKeyHashFromBase64("AQID")}',
            'Wallet: ${_wallet.toLowerCase()}',
            'Chain ID: 1',
            'Nonce: ${"a" * 32}',
            'Expires: $expiry',
          ].join('\n'),
        });
      case '/api/v1/billing/wallet/bind':
        linked = true;
        return json({'eth_address': _wallet, 'eth_bound_at': _time});
      case '/api/v1/billing/hours':
        return json([
          {
            'hour_utc': '2026-02-01T04:00:00Z',
            'weighted_messages': 1800,
            'stored_bytes': 50000000,
            'calculated_wei': '10000000000',
            'effective_daily_limit_wei': '240000000000',
            'bonus_debit_wei': '6000000000',
            'main_debit_wei': '4000000000',
          },
        ]);
      case '/api/v1/billing/deposits':
        return json([
          {
            'confirmed_at': _time,
            'tx_hash': '0xabc',
            'block_hash': '0xdef',
            'chain_id': 1,
            'block_number': 121,
            'from_address': _wallet,
            'to_address': _recipient,
            'amount_wei': '171234567890123456789',
          },
        ]);
      case '/api/v1/billing/preview':
        return json({
          'is_calibrating': false,
          'samples': [
            {
              'cpu_percent': 45,
              'ram_percent': 34,
              'network_rx_bytes_per_second': 30,
              'network_tx_bytes_per_second': 70,
              'forecast_bytes': 1500,
              'pg_used_bytes': 134217728,
              'cc_used_bytes': 268435456,
            },
            {'is_calibration': true},
          ],
          'hours': [
            {
              'user_uuid': 'payer',
              'hour_utc': _time,
              'weighted_messages': 1800,
              'stored_bytes': 1048576,
              'multiplier': 1,
            },
          ],
        });
      case '/api/v1/billing/bonus':
      case '/api/v1/billing/broadcast':
        return json({'ok': true});
      case '/api/v1/billing/calibration':
        if (request.method == 'POST') return json({'operation_uuid': 'job'});
        return json({
          'is_calibrating':
              requests.any((r) => r.method == 'POST') &&
              settings['pu_billing_calibrated_ops_per_second'] != 3500,
          'calibrated_ops_per_second':
              settings['pu_billing_calibrated_ops_per_second'],
          'calibrated_at': settings[calibratedAt],
          'runs': [],
        });
      default:
        fail('Unexpected request ${request.url.path}');
    }
  }

  AppModel model({String language = 'en', String role = 'Owner'}) {
    final model = _Model(MockClient(call));
    addTearDown(model.dispose);
    model.vault.language = language;
    model.vault.publicKey = 'AQID';
    model.vault.instances.add(
      InstanceRecord(
        url: _url,
        active: true,
        role: role,
        userUuid: 'payer',
        token: 'test-token',
      ),
    );
    model.portraits[_url] = InstancePortrait(
      url: _url,
      version: '1.7.0',
      billing: settings[billingFlag] as bool,
    );
    model.targetSettings = {...settings};
    return model;
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppModel model,
  Widget panel, {
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: panel)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _tapFirstUnit(WidgetTester tester, String symbol) async {
  final unit = find.descendant(
    of: find.byType(AmountField).first,
    matching: find.text(symbol),
  );
  await tester.ensureVisible(unit);
  await tester.pumpAndSettle();
  await tester.tap(unit);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'signed-in API preserves integer wei, pagination and endpoint ownership',
    () async {
      final server = _Server();
      final model = server.model();
      expect(
        (await model.billingAccount()).main,
        BigInt.parse('1000000000000000001'),
      );
      final saved = await model.updateBilling(
        bonusOnly: false,
        limit: BigInt.parse('99999999999999999999999'),
      );
      expect(saved.available, BigInt.parse('1000000040000000001'));
      expect(server.limit, '99999999999999999999999');
      expect(server.requests.last.method, 'PATCH');
      expect(
        (await model.billingDebits(20, 10)).single.main,
        BigInt.from(4000000000),
      );
      expect(server.requests.last.url.queryParameters, {
        'offset': '20',
        'limit': '10',
      });
      expect(
        (await model.billingDeposits(0, 20)).single.amount,
        BigInt.parse('171234567890123456789'),
      );
      final preview = await model.billingPreview();
      expect(preview.samples.single.speed, 100);
      expect(preview.hours.single.user, 'payer');
      await model.broadcastNotice('Scheduled maintenance');
      expect(jsonDecode(server.requests.last.body), {
        'message': 'Scheduled maintenance',
      });
      await model.grantBonus('user', BigInt.one);
      expect(jsonDecode(server.requests.last.body), {
        'user_uuid': 'user',
        'amount_wei': '1',
      });
      await model.startCalibration();
      expect(server.requests.last.method, 'POST');
      model.target!.role = 'User';
      expect(() => model.grantBonus('user', BigInt.two), throwsStateError);
      expect(() => model.startCalibration(), throwsStateError);
      expect(() => model.broadcastNotice('x'), throwsStateError);
      expect(() => model.billingPreview(), throwsStateError);
      expect(
        noticeTypesForRole('User', billing: true),
        contains('OwnerAnnouncement'),
      );
      expect(
        noticeTypesForRole('User', billing: true),
        isNot(contains('Calibration')),
      );
      expect(
        noticeTypesForRole('Owner', billing: true),
        contains('Calibration'),
      );
    },
  );

  test(
    'checks the Ethereum proof against the local account and selected instance',
    () async {
      final server = _Server();
      final model = server.model(role: 'User');
      final proof = await model.walletChallenge(_wallet);
      expect(proof.message, contains('Instance: billing.example'));
      expect(jsonDecode(server.requests.last.body), {'eth_address': _wallet});
      final signature = '0x${'1' * 130}';
      await model.bindWallet(_wallet, signature);
      expect(jsonDecode(server.requests.last.body), {
        'eth_address': _wallet,
        'signature': signature,
      });
      expect(server.requests.last.url.query, isEmpty);
      expect((await model.billingAccount()).address, _wallet);
      server.domain = 'wrong.example';
      await expectLater(
        model.walletChallenge(_wallet),
        throwsA(isA<LocalFailure>()),
      );
    },
  );

  test('closed registration is distinguishable without a prior authenticated catalog', () {
    final failure = ApiException(403, '{"error_code":933113}');
    expect(failure.registrationClosed, isTrue);
    expect(
      describeFailure('$failure', 'ru'),
      contains('Регистрация на инстансе закрыта'),
    );
  });

  for (final (language, width) in [
    ('en', 340.0),
    ('ru', 1100.0),
    ('ru', 340.0),
    ('en', 1100.0),
  ]) {
    testWidgets(
      'owner previews a scenario locally in $language at width $width',
      (tester) async {
        final server = _Server();
        await _pump(
          tester,
          server.model(language: language),
          const InstanceSettingsContent(categoryId: 'resource-limits'),
          width: width,
        );
        expect(find.text('0.00000024 ETH'), findsOneWidget);
        final comparison = find.text(
          language == 'en' ? 'After change' : 'После изменения',
        );
        expect(comparison, findsNothing);
        expect(find.text('CPU 45% · ×1'), findsOneWidget);
        expect(find.textContaining('00:00 UTC'), findsOneWidget);
        expect(
          find.textContaining(
            language == 'en' ? 'every user’s' : 'всех пользователей',
          ),
          findsOneWidget,
        );
        expect(
          find.text(language == 'en' ? 'Covered by bonus' : 'Бонусов хватит'),
          findsOneWidget,
        );
        expect(find.textContaining('3600 + 2 ×'), findsNothing);
        expect(find.text('Start calibration'), findsNothing);
        expect(find.text('Notify all users'), findsNothing);
        Finder scenario(String key) => find.descendant(
          of: find.byKey(ValueKey('scenario-$key')),
          matching: find.byType(TextField),
        );
        await tester.enterText(scenario('external'), '1800');
        await tester.pumpAndSettle();
        expect(find.text('0.00000048 ETH'), findsOneWidget);
        final price = find.descendant(
          of: find.byType(AmountField).first,
          matching: find.byType(TextField),
        );
        await tester.enterText(price, '0.0000012');
        await tester.pumpAndSettle();
        expect(comparison, findsWidgets);
        expect(find.text('0.00000048 ETH'), findsOneWidget);
        expect(find.text('0.00000024 ETH'), findsAtLeastNWidgets(1));
        await _tap(
          tester,
          language == 'en' ? 'Cost breakdown' : 'Как получилась сумма',
        );
        expect(find.textContaining('3600 + 2 × 1800 = 7200'), findsOneWidget);
        expect(find.textContaining('(0.2%)'), findsOneWidget);
        await tester.enterText(scenario('mib'), '1024');
        await tester.pumpAndSettle();
        expect(find.textContaining('(50%)'), findsOneWidget);
        expect(find.text('0.000005 ETH'), findsOneWidget);
        expect(find.text('0.0000025 ETH'), findsOneWidget);
        expect(find.text('0.00000251 ETH'), findsOneWidget);
        await _tap(
          tester,
          language == 'en' ? 'What the bonus covers' : 'На что хватит бонуса',
        );
        expect(find.text('1 / 1'), findsWidgets);
        expect(server.requests.single.method, 'GET');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'the balance tab follows billing activation and stays read-only after disabling',
    (tester) async {
      final server = _Server();
      final model = server.model();
      model.target!.userUuid = null;
      model.portraits[_url] = portraitFromJson({
        'instance': {
          'feature_flags': {billingFlag: false},
          'settings': {'is_billing_initialized': false},
        },
      }, url: _url);
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: AccountProfilePage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Balance'), findsNothing);
      expect(server.requests, isEmpty);
      await model.loadSettings();
      await tester.pumpAndSettle();
      await _tap(tester, 'Balance');
      expect(find.text('Bonus only'), findsOneWidget);
      expect(find.byType(WalletPanel), findsOneWidget);
      server.settings[billingFlag] = false;
      await model.loadSettings();
      await tester.pumpAndSettle();
      expect(find.textContaining('read-only'), findsOneWidget);
      expect(find.text('1.000000000000000001 ETH'), findsOneWidget);
      expect(find.text('Bonus only'), findsNothing);
      expect(find.byType(WalletPanel), findsNothing);
      expect(find.byType(AmountField), findsNothing);
      expect(find.text('Debits'), findsOneWidget);
      expect(find.text('Deposits'), findsOneWidget);
      server.settings[billingFlag] = true;
      await model.loadSettings();
      await tester.pumpAndSettle();
      expect(find.byType(WalletPanel), findsOneWidget);
      expect(server.requests.every((r) => r.method == 'GET'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a previously enabled instance keeps the linked address and transactions visible only for reading',
    (tester) async {
      final server = _Server()..linked = true;
      server.settings[billingFlag] = false;
      final model = server.model(role: 'User');
      model.portraits[_url] = portraitFromJson({
        'instance': {
          'feature_flags': {billingFlag: false},
          'settings': {'is_billing_initialized': true},
        },
      }, url: _url);
      expect(model.balanceVisible, isTrue);
      expect(model.billingEnabled, isFalse);
      await _pump(tester, model, const BalancePanel());
      expect(find.text(_wallet), findsOneWidget);
      expect(find.text(_recipient), findsNothing);
      expect(find.text('Request message to sign'), findsNothing);
      await _tap(tester, 'Deposits');
      expect(find.text('171.234567890123456789 ETH'), findsOneWidget);
      await expectLater(
        model.walletChallenge(_wallet),
        throwsA(isA<LocalFailure>()),
      );
      await expectLater(
        model.bindWallet(_wallet, 'signature'),
        throwsA(isA<LocalFailure>()),
      );
      await expectLater(
        model.updateBilling(bonusOnly: true, limit: BigInt.zero),
        throwsA(isA<LocalFailure>()),
      );
      expect(server.requests.every((r) => r.method == 'GET'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  for (final language in ['ru', 'en']) {
    testWidgets('P and F stay aligned when resizing in $language', (
      tester,
    ) async {
      await _pump(
        tester,
        _Server().model(language: language),
        const InstanceSettingsContent(categoryId: 'resource-limits'),
        width: 720,
      );
      final inputs = find.descendant(
        of: find.byType(AmountField),
        matching: find.byType(TextField),
      );
      await tester.enterText(inputs.first, '0.25');
      for (final width in [720.0, 1080.0, 340.0, 640.0, 900.0]) {
        tester.view.physicalSize = Size(width, 720);
        await tester.pumpAndSettle();
        final price = tester.getRect(inputs.first);
        final bonus = tester.getRect(inputs.last);
        if (width == 340) {
          expect(bonus.top, greaterThan(price.bottom));
        } else {
          expect(bonus.left, greaterThan(price.right));
          expect(bonus.top, price.top, reason: 'width $width');
          expect(
            tester.getTopLeft(find.textContaining('P · ')).dy,
            tester.getTopLeft(find.textContaining('F · ')).dy,
          );
        }
        expect(tester.widget<TextField>(inputs.first).controller!.text, '0.25');
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets(
    'owner prepares an inactive tariff before explicitly enabling billing',
    (tester) async {
      final server = _Server();
      server.settings.addAll({
        billingFlag: false,
        billingAddress: null,
        billingPrice: '0',
        billingBonus: '0',
        calibratedAt: null,
        'pu_billing_calibrated_ops_per_second': null,
      });
      final model = server.model();
      await _pump(
        tester,
        model,
        const InstanceSettingsContent(categoryId: 'resource-limits'),
        width: 900,
      );
      Switch toggle() => tester.widget<Switch>(find.byType(Switch).last);
      final patches = server.requests.where((r) => r.method == 'PATCH');
      expect(toggle().value, isFalse);
      expect(toggle().onChanged, isNull);
      expect(find.text('Ethereum RPC nodes'), findsOneWidget);
      expect(find.text('Cost calculator'), findsOneWidget);
      final price = find.descendant(
        of: find.byType(AmountField).first,
        matching: find.byType(TextField),
      );
      await tester.enterText(price, '0.0000024');
      await tester.pumpAndSettle();
      expect(toggle().onChanged, isNull);
      await _tap(tester, 'Save settings');
      expect(find.textContaining('Billing will stay off'), findsOneWidget);
      await _tap(tester, 'Confirm');
      expect(jsonDecode(patches.single.body), {
        billingPrice: _settings[billingPrice],
      });
      expect(model.billingEnabled, isFalse);
      await tester.enterText(find.widgetWithText(TextField, '0x…'), _recipient);
      await tester.pumpAndSettle();
      expect(toggle().onChanged, isNull);
      expect(find.textContaining('Calibrate the instance'), findsOneWidget);
      server.settings[calibratedAt] = _time;
      server.settings['pu_billing_calibrated_ops_per_second'] = 1000;
      await _tap(tester, 'Refresh data');
      expect(toggle().onChanged, isNotNull);
      expect(find.textContaining('Billing is off.'), findsOneWidget);
      await _tap(tester, 'Billing');
      expect(toggle().value, isTrue);
      expect(model.billingEnabled, isFalse);
      await _tap(tester, 'Save settings');
      expect(find.textContaining('Enable billing'), findsOneWidget);
      expect(patches, hasLength(1));
      await _tap(tester, 'Confirm');
      expect(jsonDecode(patches.last.body), {
        billingFlag: true,
        billingAddress: _recipient,
      });
      expect(model.billingEnabled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('switching off leaves the tariff available to its owner', (
    tester,
  ) async {
    final server = _Server();
    final model = server.model();
    await _pump(
      tester,
      model,
      const InstanceSettingsContent(categoryId: 'resource-limits'),
      width: 900,
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(AmountField).first,
        matching: find.byType(TextField),
      ),
      '0.1',
    );
    await _tap(tester, 'Billing');
    expect(find.byType(AmountField), findsNWidgets(2));
    expect(find.text('Ethereum RPC nodes'), findsOneWidget);
    expect(find.text('Cost calculator'), findsOneWidget);
    expect(find.text('Monthly traffic (GiB)'), findsOneWidget);
    await _tap(tester, 'Save settings');
    await _tap(tester, 'Confirm');
    expect(
      jsonDecode(server.requests.singleWhere((r) => r.method == 'PATCH').body),
      {billingFlag: false, billingPrice: '100000000000000000'},
    );
    expect(find.text('Ethereum RPC nodes'), findsOneWidget);
    expect(find.text('Cost calculator'), findsOneWidget);
    await expectLater(
      model.grantBonus('other', BigInt.one),
      throwsA(isA<LocalFailure>()),
    );
    await _tap(tester, 'Billing');
    expect(find.text('Ethereum RPC nodes'), findsOneWidget);
    expect(find.text('Cost calculator'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'daily limit applies to both balances and deposits are readable on phones',
    (tester) async {
      final server = _Server();
      await _pump(tester, server.model(role: 'User'), const BalancePanel());
      expect(find.text('1.000000000000000001 ETH'), findsOneWidget);
      expect(find.text('0.00000004 ETH'), findsWidgets);
      await _tap(tester, 'Bonus only');
      final limit = find.descendant(
        of: find.byType(AmountField),
        matching: find.byType(TextField),
      );
      await tester.enterText(limit, '0');
      await tester.pumpAndSettle();
      await _tap(tester, 'Save');
      await _tap(tester, 'Confirm');
      expect(server.limit, '0');
      expect(server.bonusOnly, isFalse);
      expect(
        find.textContaining('daily limit has been reached'),
        findsOneWidget,
      );
      await _tap(tester, 'Deposits');
      expect(find.text('171.234567890123456789 ETH'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('member grants require confirmation and reset the amount', (
    tester,
  ) async {
    final server = _Server();
    await _pump(tester, server.model(), const OwnerAction(userUuid: 'other'));
    await tester.enterText(find.byType(TextField), '0.000000000000000001');
    await tester.pumpAndSettle();
    await _tap(tester, 'Grant bonus');
    expect(server.requests, isEmpty);
    await _tap(tester, 'Confirm');
    expect(jsonDecode(server.requests.single.body), {
      'user_uuid': 'other',
      'amount_wei': '1',
    });
    expect(find.text('Bonus granted'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets(
    'owner enters GiB of traffic, MiB and MiB/s, sending only edited limits',
    (tester) async {
      final server = _Server();
      final model = server.model();
      await _pump(
        tester,
        model,
        const InstanceSettingsContent(categoryId: 'resource-limits'),
        width: 900,
      );
      Finder input(String field) => find.descendant(
        of: find.byKey(ValueKey('setting-pu_instance_$field')),
        matching: find.byType(TextField),
      );
      String value(String field) =>
          tester.widget<TextField>(input(field)).controller!.text;
      expect(value('pg_size_limit'), '1024');
      expect(value('cc_size_limit'), '1024');
      expect(value('network_speed_limit'), '16');
      expect(value('network_monthly_traffic_limit'), '3072');
      expect(find.text('Monthly traffic (GiB)'), findsOneWidget);
      expect(value('network_interfaces'), 'auto');
      expect(find.text('Example: eth0,eth1'), findsOneWidget);
      expect(find.text('Bandwidth limit (MiB/s)'), findsOneWidget);
      await tester.enterText(input('pg_size_limit'), '2048');
      await tester.enterText(input('network_speed_limit'), '12,5');
      await tester.enterText(input('network_monthly_traffic_limit'), '1,5');
      await tester.enterText(input('network_interfaces'), 'eth0, eth1');
      await tester.pumpAndSettle();
      await _tap(tester, 'Cost breakdown');
      expect(find.textContaining('of 3072 MiB'), findsOneWidget);
      await _tap(tester, 'Save settings');
      await _tap(tester, 'Confirm');
      expect(
        jsonDecode(
          server.requests.singleWhere((r) => r.method == 'PATCH').body,
        ),
        {
          'pu_instance_pg_size_limit': 2147483648,
          'pu_instance_network_speed_limit': 13107200,
          'pu_instance_network_monthly_traffic_limit': 1610612736,
          'pu_instance_network_interfaces': 'eth0,eth1',
        },
      );
      expect(value('network_speed_limit'), '12.5');
      expect(value('network_monthly_traffic_limit'), '1.5');
      await tester.enterText(input('network_interfaces'), 'auto');
      await tester.pumpAndSettle();
      await _tap(tester, 'Save settings');
      await _tap(tester, 'Confirm');
      expect(
        jsonDecode(server.requests.lastWhere((r) => r.method == 'PATCH').body),
        {'pu_instance_network_interfaces': ''},
      );
      expect(value('network_interfaces'), 'auto');
      expect(tester.takeException(), isNull);
    },
  );

  for (final (language, width) in [('ru', 360.0), ('en', 980.0)]) {
    testWidgets('registration is an independent instance flag in $language', (
      tester,
    ) async {
      final server = _Server();
      server.settings.addAll({
        'pu_ff_federation_enable': false,
        billingFlag: false,
        billingAddress: null,
      });
      final model = server.model(language: language);
      await _pump(
        tester,
        model,
        const InstanceSettingsContent(categoryId: 'instance-flags'),
        width: width,
      );
      expect(
        find.text(
          language == 'ru'
              ? 'Регистрация новых аккаунтов'
              : 'New account registration',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          language == 'ru'
              ? 'Существующие аккаунты сохраняют доступ.'
              : 'Existing accounts can still sign in.',
        ),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNWidgets(2));
      final registration = find.byType(Switch).first;
      for (final next in [false, true]) {
        expect(tester.widget<Switch>(registration).value, !next);
        await tester.tap(registration);
        await tester.pumpAndSettle();
        expect(jsonDecode(server.requests.last.body), {registrationFlag: next});
        expect(model.portraitOf(_url)!.registration, next);
        expect(tester.widget<Switch>(registration).value, next);
      }
      expect(server.requests, hasLength(2));
      expect(server.requests.every((r) => r.method == 'PATCH'), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('owner saves only changed billing settings in one patch', (
    tester,
  ) async {
    final server = _Server();
    final model = server.model();
    await _pump(
      tester,
      model,
      const InstanceSettingsContent(categoryId: 'resource-limits'),
      width: 980,
    );
    expect(find.text('New account registration'), findsNothing);
    final price = find.descendant(
      of: find.byType(AmountField).first,
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(price).controller!.text, '0.0000024');
    await _tapFirstUnit(tester, 'ETH');
    expect(tester.widget<TextField>(price).controller!.text, '2400');
    await _tapFirstUnit(tester, 'Gwei');
    expect(tester.widget<TextField>(price).controller!.text, '0.0000024');
    await tester.enterText(price, '0.123456789012345678');
    await tester.pumpAndSettle();
    await _tap(tester, 'Save settings');
    expect(server.requests.where((r) => r.method == 'PATCH'), isEmpty);
    await _tap(tester, 'Confirm');
    final patch = server.requests.singleWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(patch.body), {billingPrice: '123456789012345678'});
    expect(model.portraitOf(_url)!.registration, isTrue);
    expect(find.text('Changes saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'owner saves RPC URLs as separate lines and hides them after saving',
    (tester) async {
      final server = _Server();
      await _pump(
        tester,
        server.model(),
        const InstanceSettingsContent(categoryId: 'resource-limits'),
        width: 980,
      );
      final reveal = find.byTooltip('Show value');
      final field = find.widgetWithText(TextField, 'One URL per line');
      expect(field, findsNothing);
      await tester.ensureVisible(reveal);
      await tester.pumpAndSettle();
      await tester.tap(reveal);
      await tester.pumpAndSettle();
      const first = 'https://first.example/rpc';
      const second = 'https://second.example/rpc?key=test';
      await tester.enterText(field, '$first $second');
      await tester.pumpAndSettle();
      final save = find.widgetWithText(BillingConfirm, 'Save settings');
      expect(tester.widget<BillingConfirm>(save).onConfirm, isNull);
      expect(server.requests.where((r) => r.method == 'PATCH'), isEmpty);
      await tester.enterText(field, '  $first \n \n\n $second  \n');
      await tester.pumpAndSettle();
      await _tap(tester, 'Save settings');
      await _tap(tester, 'Confirm');
      final patch = server.requests.singleWhere((r) => r.method == 'PATCH');
      expect(patch.url.path, '/api/v1/instance/settings');
      expect(jsonDecode(patch.body), {
        billingRpc: [first, second],
      });
      expect(field, findsNothing);
      expect(reveal, findsOneWidget);
      expect(find.text('2 / 32'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'owner calibration starts only when confirmed and refreshes the last Q',
    (tester) async {
      final server = _Server();
      await _pump(
        tester,
        server.model(),
        const CalibrationCommand(),
        width: 970,
      );
      await _tap(tester, 'Start calibration');
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
      await _tap(tester, 'Confirm');
      expect(
        server.requests.singleWhere((r) => r.method == 'POST').url.path,
        '/api/v1/billing/calibration',
      );
      server.settings['pu_billing_calibrated_ops_per_second'] = 3500;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('3500'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wallet signing is separate from linking and never sends private keys',
    (tester) async {
      final server = _Server();
      await _pump(tester, server.model(role: 'User'), const BalancePanel());
      final fields = find.descendant(
        of: find.byType(WalletPanel),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, _wallet);
      await tester.pumpAndSettle();
      await _tap(tester, 'Request message to sign');
      expect(find.textContaining('Chain ID: 1'), findsOneWidget);
      expect(tester.widget<TextField>(fields.last).obscureText, isTrue);
      await tester.enterText(fields.last, '0x${'1' * 130}');
      await tester.pumpAndSettle();
      await _tap(tester, 'Link wallet');
      expect(server.linked, isFalse);
      await _tap(tester, 'Confirm');
      expect(server.linked, isTrue);
      expect(find.text(_recipient), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [340.0, 1260.0]) {
    testWidgets(
      'the federation shows the two rates and distinguishes free peers at $width',
      (tester) async {
        final server = _Server();
        NetworkInstanceRow row(bool billing) {
          final url = 'https://peer-$billing.example/api/v1/instance';
          return NetworkInstanceRow.fromPeer(
            PeerHead(
              uuid: 'peer-$billing',
              url: url,
              trust: 'Trust',
              portrait: portraitFromJson({
                'instance': {
                  'feature_flags': {
                    billingFlag: billing,
                    registrationFlag: false,
                    'pu_ff_datapipe_enable': true,
                  },
                  'settings': {
                    'billing_message_price_wei': '12300000000',
                    'billing_storage_price_wei': '30500000000',
                  },
                },
              }, url: url),
            ),
          );
        }

        final paid = row(true);
        final free = row(false);
        var order = const NetworkInstanceOrder.federation();
        await _pump(
          tester,
          server.model(),
          NetworkInstancesTable(
            language: 'en',
            rows: [paid, free],
            federation: true,
            order: order,
            onSort: (next) => order = next,
          ),
          width: width,
        );
        expect(find.textContaining('0.0000000123'), findsOneWidget);
        expect(find.textContaining('0.0000000305'), findsOneWidget);
        expect(find.text('Free'), findsWidgets);
        if (width > 1000) {
          expect(tester.widget<Text>(find.text('3600 msgs · ETH')).maxLines, 1);
          await tester.tap(
            find.byKey(const ValueKey('network-column:messages')),
          );
          expect(order.compare(free, paid), lessThan(0));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
