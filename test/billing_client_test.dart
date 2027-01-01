import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_mark.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/alerts/notice.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/amounts.dart';
import 'package:pepeunit_client/billing/settings.dart';
import 'package:pepeunit_client/features/account/account_profile_page.dart';
import 'package:pepeunit_client/features/account/profile_overview.dart';
import 'package:pepeunit_client/features/account/profile_preferences.dart';
import 'package:pepeunit_client/features/billing/balance.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/features/billing/controls.dart';
import 'package:pepeunit_client/features/billing/owner_actions.dart';
import 'package:pepeunit_client/features/billing/rpc_endpoints.dart';
import 'package:pepeunit_client/features/billing/user_calculator.dart';
import 'package:pepeunit_client/features/library/library_modal.dart';
import 'package:pepeunit_client/features/network/instance_monetization.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/instance_sections.dart';
import 'package:pepeunit_client/features/network/instance_settings_content.dart';
import 'package:pepeunit_client/features/network/calibration_command.dart';
import 'package:pepeunit_client/features/network/network_instances_table.dart';
import 'package:pepeunit_client/features/network/users_page.dart';
import 'package:pepeunit_client/features/workspace/app_shell.dart';
import 'package:pepeunit_client/features/workspace/statistics_strip.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/billing/wallet.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/library/library.dart';
import 'package:pepeunit_client/library/markdown.dart';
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
  Completer<void>? delayAccount;
  final requests = <http.Request>[];
  String domain = 'billing.example';
  bool linked = false;
  bool includeBaseRates = false;
  bool includeBalances = false;
  String wallet = _wallet;
  bool bonusOnly = true;
  String limit = '300000000000';
  BigInt bonus = BigInt.from(40000000000);
  String mainBalance = '1000000000000000001';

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
      case '/api/v1/units/overview':
      case '/api/v1/repos':
      case '/api/v1/federation/links':
        return http.Response('', 503);
      case '/api/v1/instance':
        return json({
          'version': '1.8.1',
          'feature_flags': {billingFlag: settings[billingFlag]},
          'settings': {
            'billing_message_price_wei': '12000000000',
            'billing_storage_price_wei': '35000000000',
          },
        });
      case '/api/v1/instance/settings':
        if (request.method == 'PATCH') settings.addAll(body);
        return json(settings);
      case '/api/v1/users':
      case '/api/v1/users/payer':
        const owner = {'uuid': 'payer', 'login': 'my-login', 'role': 'Owner'};
        return json(
          request.url.path.endsWith('/users')
              ? {
                  'count': 1,
                  'users': [
                    {
                      ...owner,
                      if (includeBalances) ...{
                        'bonus_balance_wei': '$bonus',
                        'main_balance_wei': '0',
                      },
                    },
                  ],
                }
              : owner,
        );
      case '/api/v1/billing':
        if (request.method == 'GET' && delayAccount != null) {
          await delayAccount!.future;
        }
        if (request.method == 'PATCH') {
          bonusOnly = body['is_billing_bonus_only'];
          limit = body['billing_daily_limit_wei'];
        }
        return json({
          'is_billing_enabled': settings[billingFlag],
          'eth_address': linked ? wallet : null,
          'eth_bound_at': linked ? _time : null,
          'instance_eth_address': _recipient,
          if (includeBaseRates) ...{
            'base_message_price_wei': '8000000000',
            'base_storage_price_wei': '50000000000',
          },
          'bonus_balance_wei': '$bonus',
          'main_balance_wei': mainBalance,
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
            linked
                ? 'Pepeunit: replace my Ethereum deposit wallet ${wallet.toLowerCase()} for this account.'
                : 'Pepeunit: link my Ethereum wallet to this account for deposits.',
            'Instance: $domain',
            'Account: payer',
            'Account key hash: ${publicKeyHashFromBase64("AQID")}',
            'Wallet: ${body['eth_address'].toLowerCase()}',
            'Chain ID: 1',
            'Nonce: ${"a" * 32}',
            'Expires: $expiry',
          ].join('\n'),
        });
      case '/api/v1/billing/wallet/bind':
        linked = true;
        wallet = body['eth_address'];
        return json({'eth_address': wallet, 'eth_bound_at': _time});
      case '/api/v1/billing/history':
      case '/api/v1/billing/hours':
      case '/api/v1/billing/deposits':
        final kind =
            request.url.queryParameters['kind'] ??
            request.url.pathSegments.last;
        final item = kind == 'hours'
            ? {
                'amount_wei': '10000000000',
                'hour_utc': '2026-02-01T04:00:00Z',
                'weighted_messages': 1800,
                'stored_bytes': 50000000,
                'calculated_wei': '10000000000',
                'effective_daily_limit_wei': '240000000000',
                'bonus_debit_wei': '6000000000',
                'main_debit_wei': '4000000000',
              }
            : {
                'confirmed_at': _time,
                'tx_hash': '0xabc',
                'block_hash': '0xdef',
                'chain_id': 1,
                'block_number': 121,
                'from_address': _wallet,
                'to_address': _recipient,
                'amount_wei': '171234567890123456789',
              };
        if (!request.url.path.endsWith('/history')) return json([item]);
        return json({
          'total_count': 1,
          'items': [
            {
              ...item,
              'kind': kind,
              'occurred_at': _time,
              'user_uuid': 'payer',
              'login': 'payer',
              'hash_public_key': 'hash',
            },
          ],
        });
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
        if (body['user_uuid'] == 'payer') {
          bonus += BigInt.parse(body['amount_wei']);
        }
        return json({'ok': true});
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
      version: '1.8.1',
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
        home: Scaffold(
          body: panel is InstancePage
              ? panel
              : SingleChildScrollView(child: panel),
        ),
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

Future<void> _saveSetting(WidgetTester tester, String setting) async {
  final save = find.byKey(ValueKey('save-$setting'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

Future<void> _walletTab(WidgetTester tester, WalletTab tab) async {
  final selector = find.byType(WorkspaceSelect<WalletTab>);
  final compact = selector.evaluate().isNotEmpty;
  if (compact) {
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
  }
  final button = compact
      ? find.widgetWithText(
          MenuItemButton,
          AppScope.of(tester.element(selector)).vault.language == 'ru'
              ? tab.ru
              : tab.en,
        )
      : find.byKey(ValueKey(tab));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _openWalletGuide(
  WidgetTester tester,
  String language,
  String label, {
  String? anchor,
}) async {
  const path = 'user/ethereum-wallet';
  final docs = await tester.runAsync(() => Library.instance.docs(language));
  await _tap(tester, label);
  final guide = tester.widget<LibraryModal>(find.byType(LibraryModal));
  expect(guide.path, path);
  expect(guide.source, docs!.article(path)!.source);
  expect(guide.anchor, anchor);
  if (anchor != null) {
    expect(parseMarkdown(guide.source).headingRows, contains(anchor));
  }
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(find.byType(LibraryModal), findsNothing);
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

  test('balance reads share a request and a late result cannot follow a session change', () async {
    final server = _Server()..delayAccount = Completer<void>();
    final model = server.model();
    final one = model.refreshBalance();
    final two = model.refreshBalance();
    model.target!.userUuid = 'another';
    server.delayAccount!.complete();
    await Future.wait([one, two]);
    expect(server.requests, hasLength(1));
    expect(model.currentBillingAccount, isNull);
    await model.refreshBalance();
    expect(model.currentBillingAccount!.bonus, server.bonus);
    await model.signOut();
    expect(model.currentBillingAccount, isNull);
  });

  testWidgets(
    'sidebar shows bonus plus main, refreshes after a minute and clears on sign-out',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final server = _Server();
      final model = server.model();
      model.vault.secretKey = 'test';
      model.vault.login = 'my-login';
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const SizedBox.shrink(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) =>
                WorkspaceShell(router: router, child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final balance = find.byKey(const ValueKey('shell-balance'));
      String text() => tester.widget<Text>(balance).textSpan!.toPlainText();
      expect(text(), '40 + 1\u202f000\u202f000\u202f000 Gwei');
      expect(
        tester.getTopLeft(balance).dy,
        greaterThan(tester.getTopLeft(find.text('my-login')).dy),
      );
      expect(
        tester.getTopLeft(balance).dx,
        lessThanOrEqualTo(tester.getTopLeft(find.text('my-login')).dx + 1),
      );
      server.bonus = BigInt.from(37000000000);
      server.mainBalance = '0';
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(text(), '37 + 0 Gwei');
      expect(
        tester.getTopLeft(balance).dx,
        closeTo(tester.getTopLeft(find.text('my-login')).dx, 1),
      );
      expect(server.requests, hasLength(2));
      await model.signOut();
      await tester.pumpAndSettle();
      expect(balance, findsNothing);
      await tester.pump(const Duration(minutes: 1));
      expect(server.requests, hasLength(2));
      expect(tester.takeException(), isNull);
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
      'balance calculator uses published rates locally in $language at width $width',
      (tester) async {
        final server = _Server();
        final model = server.model(language: language, role: 'User');
        model.portraits[_url] = InstancePortrait(
          url: _url,
          version: '1.8.1',
          billing: true,
          messagePrice: PublishedRate.parse('10000000000'),
          storagePrice: PublishedRate.parse('100000000000'),
        );
        await _pump(tester, model, const BalancePanel(), width: width);
        Finder result(String text) => find.descendant(
          of: find.byType(UserCalculator),
          matching: find.text(text),
        );
        Finder input(String name) => find.descendant(
          of: find.byKey(ValueKey('scenario-$name')),
          matching: find.byType(TextField),
        );
        expect(
          find.text('≈ 1\u202f000\u202f000\u202f000 Gwei'),
          findsOneWidget,
        );
        expect(find.byType(UserCalculator), findsNothing);
        expect(server.requests.single.url.path, '/api/v1/billing');
        await _walletTab(tester, WalletTab.calculator);
        expect(result('240 Gwei'), findsOneWidget);
        expect(
          result(language == 'en' ? 'Covered by bonus' : 'Бонусов хватит'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('billing-forecast-stat-day')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('billing-rates-stat-storage')),
          findsNothing,
        );
        final count = server.requests.length;
        await tester.enterText(input('external'), '1800');
        await tester.pumpAndSettle();
        expect(result('20 Gwei'), findsOneWidget);
        await _walletTab(tester, WalletTab.balance);
        expect(find.byType(UserCalculator), findsNothing);
        await _walletTab(tester, WalletTab.calculator);
        expect(result('480 Gwei'), findsOneWidget);
        expect(result('240 Gwei'), findsOneWidget);
        expect(
          result(
            language == 'en'
                ? 'The daily estimate exceeds your spending limit.'
                : 'Прогноз на сутки превышает ваш лимит.',
          ),
          findsOneWidget,
        );
        await _tap(
          tester,
          language == 'en' ? 'Cost breakdown' : 'Как получилась сумма',
        );
        expect(find.byTooltip('0.0000001 ETH'), findsWidgets);
        expect(result('3600 + 2 × 1800 = 7200'), findsOneWidget);
        expect(
          result(
            language == 'en'
                ? 'Cost components'
                : 'Из чего складывается расход',
          ),
          findsOneWidget,
        );
        await tester.enterText(input('mib'), '1');
        await tester.pumpAndSettle();
        expect(result('≈ 20.105 Gwei'), findsOneWidget);
        expect(find.byTooltip('20.1048576 Gwei'), findsOneWidget);
        await tester.enterText(input('local'), '-1');
        await tester.pumpAndSettle();
        expect(result('≈ 20.105 Gwei'), findsNothing);
        expect(server.requests, hasLength(count));
        expect(
          server.requests.every(
            (r) => r.method == 'GET' && !r.url.path.endsWith('/preview'),
          ),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );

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
        expect(find.text('240 Gwei'), findsOneWidget);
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
        expect(find.text('480 Gwei'), findsOneWidget);
        final price = find.descendant(
          of: find.byType(AmountField).first,
          matching: find.byType(TextField),
        );
        await tester.enterText(price, '1200');
        await tester.pumpAndSettle();
        expect(comparison, findsWidgets);
        expect(find.text('480 Gwei'), findsOneWidget);
        expect(find.text('240 Gwei'), findsAtLeastNWidgets(1));
        await _tap(
          tester,
          language == 'en' ? 'Cost breakdown' : 'Как получилась сумма',
        );
        expect(find.textContaining('3600 + 2 × 1800 = 7200'), findsOneWidget);
        expect(
          find.text(
            language == 'en'
                ? 'Cost components'
                : 'Из чего складывается расход',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('(0.2%)'), findsOneWidget);
        await tester.enterText(scenario('mib'), '1024');
        await tester.pumpAndSettle();
        expect(find.textContaining('(50%)'), findsOneWidget);
        expect(find.text('5000 Gwei'), findsOneWidget);
        expect(find.text('2500 Gwei'), findsOneWidget);
        expect(find.text('2510 Gwei'), findsOneWidget);
        await _tap(
          tester,
          language == 'en' ? 'What the bonus covers' : 'На что хватит бонуса',
        );
        expect(find.text('1 / 1'), findsWidgets);
        expect(
          find.byKey(const ValueKey('billing-rates-stat-storage')),
          findsNothing,
        );
        expect(server.requests.single.method, 'GET');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'wallet keeps the active calculator and draft across profile layouts',
    (tester) async {
      final server = _Server()..includeBaseRates = true;
      final model = server.model();
      tester.view.physicalSize = const Size(1250, 900);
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
      await _tap(tester, 'Wallet');
      await _walletTab(tester, WalletTab.calculator);
      final storage = find.descendant(
        of: find.byKey(const ValueKey('scenario-mib')),
        matching: find.byType(TextField),
      );
      await tester.enterText(storage, '80');
      await tester.pumpAndSettle();
      final accountReads = server.requests.where(
        (r) => r.url.path == '/api/v1/billing',
      );
      final initialReads = accountReads.length;
      for (final width in [380.0, 820.0, 1250.0]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(storage).controller!.text, '80');
        expect(accountReads, hasLength(initialReads));
        final tile = find.byKey(const ValueKey('billing-forecast-stat-day'));
        expect(tile, findsOneWidget);
        expect(
          find.ancestor(
            of: tile,
            matching: find.byType(WorkspaceStatisticsStrip),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(of: tile, matching: find.byType(WorkspaceSurface)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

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
      expect(find.text('Wallet'), findsNothing);
      expect(server.requests, isEmpty);
      await model.loadSettings();
      await tester.pumpAndSettle();
      await _tap(tester, 'Wallet');
      expect(find.text('Bonus only'), findsOneWidget);
      await _walletTab(tester, WalletTab.manage);
      expect(find.byType(WalletPanel), findsOneWidget);
      server.settings[billingFlag] = false;
      await model.loadSettings();
      await tester.pumpAndSettle();
      expect(find.textContaining('read-only'), findsOneWidget);
      expect(find.byTooltip('1000000000.000000001 Gwei'), findsOneWidget);
      expect(find.text('Bonus only'), findsNothing);
      expect(find.byType(WalletPanel), findsNothing);
      expect(find.byType(AmountField), findsNothing);
      await _walletTab(tester, WalletTab.history);
      expect(find.text('Debits'), findsOneWidget);
      expect(find.text('Deposits'), findsOneWidget);
      server.settings[billingFlag] = true;
      await model.loadSettings();
      await tester.pumpAndSettle();
      await _walletTab(tester, WalletTab.manage);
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
      await _walletTab(tester, WalletTab.manage);
      expect(find.text(_wallet), findsOneWidget);
      expect(find.byType(UserCalculator), findsNothing);
      expect(find.text(_recipient), findsNothing);
      expect(find.text('Request message to sign'), findsNothing);
      await _walletTab(tester, WalletTab.history);
      await _tap(tester, 'Deposits');
      await _tap(tester, '+ ≈ 1.7123e11 Gwei');
      expect(find.text('171234567890.123456789 Gwei'), findsOneWidget);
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
    'refreshing instance history keeps the search and does not load hidden settings',
    (tester) async {
      final server = _Server();
      await _pump(
        tester,
        server.model(),
        const InstancePage(url: _url, initialSection: 'billing-history'),
        width: 1280,
      );
      expect(find.byTooltip('Refresh history'), findsNothing);
      await _tap(tester, 'Deposits');
      await tester.enterText(find.byType(TextField), '0xabc');
      await tester.pump(const Duration(milliseconds: 360));
      await tester.pumpAndSettle();
      final url = server.requests.last.url;
      expect(url.path, '/api/v1/billing/history');
      expect(url.queryParameters['kind'], 'deposits');
      expect(url.queryParameters['search_string'], '0xabc');
      final count = server.requests.length;
      await _tap(tester, 'Refresh data');
      expect(server.requests, hasLength(count + 1));
      expect(server.requests.last.url, url);
      expect(find.text('0xabc'), findsWidgets);
    },
  );

  testWidgets(
    'owner prepares an inactive tariff before explicitly enabling billing',
    (tester) async {
      final server = _Server();
      server.settings.addAll({
        billingFlag: false,
        billingAddress: null,
        billingPrice: '0',
        billingBonus: '0',
        billingRpc: <String>[],
        calibratedAt: null,
        'pu_billing_calibrated_ops_per_second': null,
      });
      final model = server.model();
      await _pump(
        tester,
        model,
        const InstancePage(url: _url, initialSection: 'billing'),
        width: 1280,
      );
      Switch toggle() => tester.widget<Switch>(find.byType(Switch).last);
      final patches = server.requests.where((r) => r.method == 'PATCH');
      expect(toggle().value, isFalse);
      expect(toggle().onChanged, isNull);
      expect(find.text('Ethereum RPC nodes'), findsNothing);
      expect(find.text('Cost calculator'), findsOneWidget);
      final price = find.descendant(
        of: find.byType(AmountField).first,
        matching: find.byType(TextField),
      );
      await tester.enterText(price, '2400');
      await tester.pumpAndSettle();
      expect(toggle().onChanged, isNull);
      await _saveSetting(tester, billingPrice);
      expect(jsonDecode(patches.single.body), {
        billingPrice: _settings[billingPrice],
      });
      expect(model.billingEnabled, isFalse);
      await _tap(tester, 'Wallet');
      expect(find.text('Cost calculator'), findsNothing);
      expect(find.text('Ethereum RPC nodes'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '0x…'), _recipient);
      await tester.pumpAndSettle();
      await _saveSetting(tester, billingAddress);
      expect(jsonDecode(patches.last.body), {billingAddress: _recipient});
      await _tap(tester, 'Billing');
      expect(toggle().onChanged, isNull);
      expect(find.textContaining('different hosts'), findsOneWidget);
      await _tap(tester, 'Wallet');
      final reveal = find.byTooltip('Show value');
      await tester.ensureVisible(reveal);
      await tester.tap(reveal);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'One URL per line'),
        (_settings[billingRpc] as List).join('\n'),
      );
      await tester.pumpAndSettle();
      await _saveSetting(tester, billingRpc);
      expect(jsonDecode(patches.last.body), {
        billingRpc: _settings[billingRpc],
      });
      await _tap(tester, 'Billing');
      expect(toggle().onChanged, isNull);
      expect(find.textContaining('Calibrate the instance'), findsOneWidget);
      server.settings[calibratedAt] = _time;
      server.settings['pu_billing_calibrated_ops_per_second'] = 1000;
      final refresh = find.byKey(const ValueKey('instance-refresh'));
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(toggle().onChanged, isNotNull);
      expect(find.textContaining('Billing is off.'), findsOneWidget);
      await _tap(tester, 'Hourly billing');
      expect(toggle().value, isTrue);
      expect(patches, hasLength(4));
      expect(jsonDecode(patches.last.body), {billingFlag: true});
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
      const InstancePage(url: _url, initialSection: 'billing'),
      width: 1280,
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(AmountField).first,
        matching: find.byType(TextField),
      ),
      '0.1',
    );
    await _tap(tester, 'Hourly billing');
    expect(find.text('Ethereum RPC nodes'), findsNothing);
    await _tap(tester, 'Wallet');
    expect(find.text('Ethereum RPC nodes'), findsOneWidget);
    expect(find.byType(AmountField), findsNothing);
    await _tap(tester, 'Billing');
    expect(find.byType(AmountField), findsNWidgets(2));
    expect(find.text('Cost calculator'), findsOneWidget);
    expect(find.text('Monthly traffic (GiB)'), findsNothing);
    final patches = server.requests.where((r) => r.method == 'PATCH');
    expect(jsonDecode(patches.single.body), {billingFlag: false});
    expect(model.billingEnabled, isFalse);
    await _saveSetting(tester, billingPrice);
    expect(jsonDecode(patches.last.body), {billingPrice: '100000000'});
    expect(find.text('Ethereum RPC nodes'), findsNothing);
    expect(find.text('Cost calculator'), findsOneWidget);
    await expectLater(
      model.grantBonus('other', BigInt.one),
      throwsA(isA<LocalFailure>()),
    );
    await _tap(tester, 'Hourly billing');
    expect(find.text('Ethereum RPC nodes'), findsNothing);
    expect(find.text('Cost calculator'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wallet starts with both base rates until both public rates arrive',
    (tester) async {
      final server = _Server()..includeBaseRates = true;
      final model = server.model(role: 'User');
      model.portraits[_url] = InstancePortrait(
        url: _url,
        version: '1.8.1',
        billing: true,
        messagePrice: PublishedRate.parse('17000000000'),
      );
      await _pump(tester, model, const BalancePanel(), width: 900);
      await _walletTab(tester, WalletTab.calculator);
      expect(find.text('Base rates · ×1'), findsOneWidget);
      expect(find.text('192 Gwei'), findsOneWidget);
      expect(find.text('50 Gwei'), findsNothing);
      await _tap(tester, 'Cost breakdown');
      expect(find.text('50 Gwei'), findsOneWidget);
      expect(find.text('17 Gwei'), findsNothing);
      expect(server.requests.single.url.path, '/api/v1/billing');
      await _tap(tester, 'Refresh');
      expect(find.text('Last full hour'), findsOneWidget);
      expect(find.text('288 Gwei'), findsOneWidget);
      expect(find.text('Base rates · ×1'), findsNothing);
      expect(find.text('50 Gwei'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (role, language, width, enabled, included) in [
    ('Owner', 'ru', 360.0, true, true),
    ('Owner', 'en', 980.0, true, true),
    ('Owner', 'en', 980.0, false, true),
    ('Owner', 'en', 980.0, true, false),
    ('Admin', 'ru', 360.0, true, true),
    ('User', 'en', 980.0, true, true),
  ]) {
    testWidgets(
      'directory money visibility $role $language $width enabled=$enabled fields=$included',
      (tester) async {
        final server = _Server()
          ..settings[billingFlag] = enabled
          ..includeBalances = included
          ..bonus = BigInt.parse('-240000240000000000');
        final model = server.model(role: role, language: language);
        await _pump(
          tester,
          model,
          const UsersPage(scope: 1, embedded: true),
          width: width,
        );
        final money = find.byKey(const ValueKey('user-balance:payer'));
        final visible = role == 'Owner' && enabled && included;
        expect(find.text('my-login'), findsOneWidget);
        expect(
          find.text('Balance'),
          visible && width > 760 ? findsOneWidget : findsNothing,
        );
        expect(money, visible ? findsOneWidget : findsNothing);
        if (visible) {
          expect(
            tester.widget<Text>(money).textSpan!.toPlainText(),
            '-240\u202f000\u202f240 + 0 Gwei',
          );
          expect(
            find.byTooltip(
              language == 'ru'
                  ? 'Бонусы -240000240 Gwei · Основной 0 Gwei'
                  : 'Bonus -240000240 Gwei · Main 0 Gwei',
            ),
            findsOneWidget,
          );
          expect(
            tester.getTopLeft(money).dy >
                tester.getTopLeft(find.text('my-login')).dy + 8,
            width < 760,
          );
        }
        expect(server.requests.map((r) => r.url.path), ['/api/v1/users']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'refresh loads newly published rates without fetching owner settings',
    (tester) async {
      final server = _Server();
      final model = server.model(role: 'User');
      await _pump(tester, model, const BalancePanel());
      await _walletTab(tester, WalletTab.calculator);
      expect(find.textContaining('publishes both rates'), findsOneWidget);
      expect(find.byKey(const ValueKey('scenario-local')), findsNothing);
      await _tap(tester, 'Refresh');
      expect(find.byKey(const ValueKey('scenario-local')), findsOneWidget);
      expect(find.text('288 Gwei'), findsOneWidget);
      expect(
        model.portraitOf(_url)?.messagePrice?.display(CurrencyUnit.gwei),
        '12 Gwei',
      );
      expect(
        server.requests.any(
          (request) => request.url.path.endsWith('/settings'),
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'daily limit applies to both balances and deposits are readable on phones',
    (tester) async {
      final server = _Server();
      await _pump(tester, server.model(role: 'User'), const BalancePanel());
      expect(find.byTooltip('1000000000.000000001 Gwei'), findsOneWidget);
      expect(find.text('40 Gwei'), findsWidgets);
      await _walletTab(tester, WalletTab.limit);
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
      await _walletTab(tester, WalletTab.history);
      await _tap(tester, 'Deposits');
      await _tap(tester, '+ ≈ 1.7123e11 Gwei');
      expect(find.text('171234567890.123456789 Gwei'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'owner can deduct more than their bonus without spending the main balance',
    (tester) async {
      final server = _Server();
      final model = server.model();
      await model.billingAccount();
      await _pump(tester, model, const UsersPage(scope: 1, embedded: true));
      await _tap(tester, 'my-login');
      expect(find.text('My bonus'), findsOneWidget);
      expect(find.text('Block'), findsNothing);
      expect(find.text('Remove admin'), findsNothing);
      await tester.enterText(find.byType(TextField), '41.000000001');
      await tester.pumpAndSettle();
      await _tap(tester, 'Deduct bonus');
      expect(find.textContaining('below zero'), findsOneWidget);
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
      await _tap(tester, 'Confirm');
      expect(
        jsonDecode(server.requests.singleWhere((r) => r.method == 'POST').body),
        {'user_uuid': 'payer', 'amount_wei': '-41000000001'},
      );
      expect(find.text('Bonus deducted'), findsOneWidget);
      expect(find.byTooltip('-1.000000001 Gwei'), findsOneWidget);
      expect(model.currentBillingAccount!.available, BigInt.zero);
      expect(
        model.currentBillingAccount!.main,
        BigInt.parse('1000000000000000001'),
      );
      await tester.enterText(find.byType(TextField), '2');
      await tester.pumpAndSettle();
      await _tap(tester, 'Grant bonus');
      await _tap(tester, 'Confirm');
      expect(model.currentBillingAccount!.bonus, BigInt.from(999999999));
    },
  );

  testWidgets('member grants require confirmation and reset the amount', (
    tester,
  ) async {
    final server = _Server();
    await _pump(tester, server.model(), const OwnerAction(userUuid: 'other'));
    await tester.enterText(find.byType(TextField), '0.000000001');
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
      var section = 'resource-limits';
      await _pump(
        tester,
        model,
        StatefulBuilder(
          builder: (context, update) => InstanceMonetization(
            tabs: MonetizationTab.values,
            section: section,
            onSelect: (tab) => update(() => section = tab),
          ),
        ),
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
      expect(find.text('Cost calculator'), findsNothing);
      await _tap(tester, 'Billing');
      expect(find.text('Monthly traffic (GiB)'), findsNothing);
      await _tap(tester, 'Cost breakdown');
      expect(find.textContaining('of 3072 MiB'), findsOneWidget);
      expect(server.requests.single.method, 'GET');
      await _tap(tester, 'Instance resources');
      expect(value('network_speed_limit'), '12,5');
      final patches = server.requests.where((r) => r.method == 'PATCH');
      await _saveSetting(tester, 'pu_instance_pg_size_limit');
      expect(value('network_speed_limit'), '12,5');
      expect(value('network_monthly_traffic_limit'), '1,5');
      expect(value('network_interfaces'), 'eth0, eth1');
      expect(jsonDecode(patches.single.body), {
        'pu_instance_pg_size_limit': 2147483648,
      });
      await _saveSetting(tester, 'pu_instance_network_speed_limit');
      await _saveSetting(tester, 'pu_instance_network_monthly_traffic_limit');
      await _saveSetting(tester, 'pu_instance_network_interfaces');
      expect(patches.skip(1).map((r) => jsonDecode(r.body)), [
        {'pu_instance_network_speed_limit': 13107200},
        {'pu_instance_network_monthly_traffic_limit': 1610612736},
        {'pu_instance_network_interfaces': 'eth0,eth1'},
      ]);
      expect(value('network_speed_limit'), '12.5');
      expect(value('network_monthly_traffic_limit'), '1.5');
      await tester.enterText(input('network_interfaces'), 'auto');
      await tester.pumpAndSettle();
      await _saveSetting(tester, 'pu_instance_network_interfaces');
      expect(jsonDecode(patches.last.body), {
        'pu_instance_network_interfaces': '',
      });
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
    expect(tester.widget<TextField>(price).controller!.text, '2400');
    await _tapFirstUnit(tester, 'Gwei');
    expect(tester.widget<TextField>(price).controller!.text, '0.0000024');
    await _tapFirstUnit(tester, 'ETH');
    expect(tester.widget<TextField>(price).controller!.text, '2400');
    await _tapFirstUnit(tester, 'Gwei');
    expect(tester.widget<TextField>(price).controller!.text, '0.0000024');
    await tester.enterText(price, '0.123456789012345678');
    await tester.pumpAndSettle();
    expect(server.requests.where((r) => r.method == 'PATCH'), isEmpty);
    await _saveSetting(tester, billingPrice);
    final patch = server.requests.singleWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(patch.body), {billingPrice: '123456789012345678'});
    expect(
      tester.widget<TextField>(price).controller!.text,
      '0.123456789012345678',
    );
    expect(model.portraitOf(_url)!.registration, isTrue);
    expect(find.text('Changes saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saving one billing input preserves invalid drafts on both tabs',
    (tester) async {
      final server = _Server();
      var section = 'billing';
      await _pump(
        tester,
        server.model(),
        StatefulBuilder(
          builder: (context, update) => InstanceMonetization(
            tabs: MonetizationTab.values,
            section: section,
            onSelect: (tab) => update(() => section = tab),
          ),
        ),
        width: 900,
      );
      final amounts = find.descendant(
        of: find.byType(AmountField),
        matching: find.byType(TextField),
      );
      final capacity = find.descendant(
        of: find.byKey(const ValueKey('setting-pu_instance_pg_size_limit')),
        matching: find.byType(TextField),
      );
      await tester.enterText(amounts.first, '1200');
      await tester.enterText(amounts.last, '-3');
      await tester.pumpAndSettle();
      await _tap(tester, 'Instance resources');
      await tester.enterText(capacity, '0');
      await tester.pumpAndSettle();
      await _tap(tester, 'Billing');
      await tester.showKeyboard(amounts.first);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final patch = server.requests.singleWhere((r) => r.method == 'PATCH');
      expect(jsonDecode(patch.body), {billingPrice: '1200000000000'});
      expect(tester.widget<TextField>(amounts.last).controller!.text, '-3');
      await _tap(tester, 'Instance resources');
      expect(tester.widget<TextField>(capacity).controller!.text, '0');
      expect(find.textContaining('positive limit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'owner saves RPC URLs as separate lines and hides them after saving',
    (tester) async {
      final server = _Server();
      await _pump(
        tester,
        server.model(),
        const InstancePage(url: _url, initialSection: 'billing-wallet'),
        width: 980,
      );
      final reveal = find.byTooltip('Show value');
      final field = find.descendant(
        of: find.byType(RpcEndpoints),
        matching: find.byType(TextField),
      );
      expect(field, findsNothing);
      await tester.ensureVisible(reveal);
      await tester.pumpAndSettle();
      await tester.tap(reveal);
      await tester.pumpAndSettle();
      expect(find.text('One URL per line'), findsOneWidget);
      const first = 'https://first.example/rpc';
      const second = 'https://second.example/rpc?key=test';
      await tester.enterText(field, '$first $second');
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP or HTTPS'), findsOneWidget);
      final save = find.descendant(
        of: find.byKey(const ValueKey('save-$billingRpc')),
        matching: find.byType(TextButton),
      );
      expect(tester.widget<TextButton>(save).onPressed, isNull);
      expect(server.requests.where((r) => r.method == 'PATCH'), isEmpty);
      await tester.enterText(field, '  $first \n \n\n $second  \n');
      await tester.pumpAndSettle();
      await _saveSetting(tester, billingRpc);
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
    'the display preference applies to fields, history, chart and cards',
    (tester) async {
      final server = _Server();
      final model = server.model(role: 'User');
      await _pump(tester, model, const ProfileApplication(), width: 600);
      await _tap(tester, 'Gwei');
      await _tap(tester, 'ETH');
      expect(model.vault.billingUnit, CurrencyUnit.eth);
      await _pump(tester, model, const BalancePanel());
      expect(find.text('0.00000004 ETH'), findsWidgets);
      await _walletTab(tester, WalletTab.history);
      expect(find.text('− 0.00000001 ETH'), findsOneWidget);
      await _walletTab(tester, WalletTab.chart);
      expect(find.text('0.000000006 ETH'), findsWidgets);
      await _walletTab(tester, WalletTab.limit);
      final limit = find.descendant(
        of: find.byType(AmountField),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(limit).controller!.text, '0.0000003');
      await tester.enterText(limit, '0.000000300000000001');
      await tester.pumpAndSettle();
      await model.setBillingUnit(CurrencyUnit.gwei);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(limit).controller!.text, '300.000000001');
      await _walletTab(tester, WalletTab.balance);
      await model.refreshBalance();
      await tester.pumpAndSettle();
      await _walletTab(tester, WalletTab.limit);
      expect(tester.widget<TextField>(limit).controller!.text, '300.000000001');
      await _walletTab(tester, WalletTab.balance);
      expect(find.text('40 Gwei'), findsWidgets);
      await _walletTab(tester, WalletTab.history);
      expect(find.text('− 10 Gwei'), findsOneWidget);
      await _walletTab(tester, WalletTab.chart);
      expect(find.text('6 Gwei'), findsWidgets);
      expect(server.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  for (final (language, width) in [('ru', 340.0), ('en', 1100.0)]) {
    testWidgets(
      'owner can read the wallet guide without losing the draft in $language',
      (tester) async {
        final server = _Server();
        await _pump(
          tester,
          server.model(language: language),
          const InstancePage(url: _url, initialSection: 'billing-wallet'),
          width: width,
        );
        final ru = language == 'ru';
        final guide = ru
            ? 'Как настроить кошелёк инстанса'
            : 'How to set up the instance wallet';
        expect(find.text(guide), findsNothing);
        final refresh = find.byKey(const ValueKey('instance-refresh'));
        final favorite = find.byKey(const ValueKey('instance-favorite'));
        expect(
          tester.getCenter(refresh).dx,
          lessThan(tester.getCenter(favorite).dx),
        );
        if (width < 400) {
          expect(find.byTooltip('Обновить данные'), findsOneWidget);
          expect(find.text('Обновить данные'), findsNothing);
        } else {
          expect(find.text('Refresh data'), findsOneWidget);
        }
        expect(tester.getCenter(refresh).dy, tester.getCenter(favorite).dy);
        expect(find.text(_recipient), findsOneWidget);
        final edit = find.byTooltip(ru ? 'Изменить адрес' : 'Edit address');
        await tester.tap(edit);
        await tester.pumpAndSettle();
        final address = find.descendant(
          of: find.widgetWithText(
            BillingField,
            ru ? 'Адрес инстанса' : 'Instance address',
          ),
          matching: find.byType(TextField),
        );
        await tester.enterText(address, _wallet);
        await tester.pumpAndSettle();
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(
          server.requests.where((r) => r.url.path.endsWith('/settings')),
          hasLength(1),
        );
        await tester.tap(find.byTooltip(ru ? 'Инструкция' : 'Guide'));
        await tester.pumpAndSettle();
        await _openWalletGuide(
          tester,
          language,
          guide,
          anchor: ru ? 'адрес-инстанса' : 'instance-address',
        );
        expect(tester.widget<TextField>(address).controller!.text, _wallet);
        await tester.tap(
          find.byTooltip(
            ru ? 'Отменить изменение адреса' : 'Cancel address change',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(_recipient), findsOneWidget);
        expect(address, findsNothing);
        expect(server.requests.every((r) => r.method == 'GET'), isTrue);
      },
    );

    testWidgets(
      'overview shows the full wallet even if statistics fail in $language',
      (tester) async {
        final server = _Server()..linked = true;
        final model = server.model(role: 'User', language: language);
        await _pump(
          tester,
          model,
          ProfileOverview(
            publicKeyHash: publicKeyHashFromBase64(model.vault.publicKey),
            downloadKey: const SizedBox.shrink(),
          ),
          width: width,
        );
        expect(find.text(_wallet), findsOneWidget);
        expect(find.text('40 Gwei'), findsOneWidget);
        expect(find.byTooltip('1000000000.000000001 Gwei'), findsOneWidget);
        expect(
          find.text(
            language == 'ru'
                ? 'Кошелёк Ethereum · billing.example'
                : 'Ethereum wallet · billing.example',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'replace a wallet only after signing and confirming in $language',
      (tester) async {
        final server = _Server()..linked = true;
        final model = server.model(role: 'User', language: language);
        await _pump(tester, model, const BalancePanel(), width: width);
        final ru = language == 'ru';
        final change = ru ? 'Сменить кошелёк' : 'Change wallet';
        expect(find.byType(BalanceCards), findsOneWidget);
        await _walletTab(tester, WalletTab.manage);
        expect(find.text(_wallet), findsOneWidget);
        await _tap(tester, change);
        final fields = find.descendant(
          of: find.byType(WalletPanel),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.first, _wallet.toLowerCase());
        await tester.pumpAndSettle();
        expect(
          find.text(
            ru ? 'Этот адрес уже привязан' : 'Already linked to this address',
          ),
          findsOneWidget,
        );
        const next = '0x4444444444444444444444444444444444444444';
        await tester.enterText(fields.first, next);
        await tester.pumpAndSettle();
        await _tap(
          tester,
          ru ? 'Запросить текст для подписи' : 'Request message to sign',
        );
        await _openWalletGuide(
          tester,
          language,
          ru ? 'Как подписать это сообщение' : 'How to sign this message',
          anchor: ru ? 'подпись-сообщения' : 'sign-the-message',
        );
        expect(
          find.textContaining(
            'replace my Ethereum deposit wallet ${_wallet.toLowerCase()}',
          ),
          findsOneWidget,
        );
        await tester.enterText(fields.last, '0x${'2' * 130}');
        await tester.pumpAndSettle();
        await _tap(tester, change);
        expect(server.wallet, _wallet);
        await _tap(tester, ru ? 'Подтвердить' : 'Confirm');
        expect(server.wallet, next);
        expect(find.text(next), findsOneWidget);
        expect(find.text(_wallet), findsNothing);
        await _walletTab(tester, WalletTab.balance);
        expect(find.text('40 Gwei'), findsWidgets);
        expect(tester.takeException(), isNull);
        await expectLater(
          model.walletChallenge(_wallet, previous: _recipient),
          throwsA(isA<LocalFailure>()),
        );
      },
    );
  }

  testWidgets(
    'wallet signing is separate from linking and never sends private keys',
    (tester) async {
      final server = _Server();
      await _pump(tester, server.model(role: 'User'), const BalancePanel());
      await _walletTab(tester, WalletTab.manage);
      const guide = 'How to create a wallet and sign a message';
      expect(find.text(guide), findsNothing);
      await _tap(tester, 'Link wallet');
      final fields = find.descendant(
        of: find.byType(WalletPanel),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, _wallet);
      await tester.pumpAndSettle();
      await _openWalletGuide(tester, 'en', guide);
      await _tap(tester, 'Request message to sign');
      expect(find.textContaining('Chain ID: 1'), findsOneWidget);
      expect(tester.widget<TextField>(fields.last).obscureText, isTrue);
      await tester.enterText(fields.last, '0x${'1' * 130}');
      await tester.pumpAndSettle();
      await _tap(tester, 'Link wallet');
      expect(server.linked, isFalse);
      await _tap(tester, 'Confirm');
      expect(server.linked, isTrue);
      await _tap(tester, 'Deposit');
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
        if (width == 340) {
          expect(find.textContaining('12.3 Gwei'), findsNothing);
          await tester.tap(find.byKey(const ValueKey('network-rates')));
          await tester.pumpAndSettle();
          expect(find.text('Daily bonus'), findsNothing);
        }
        expect(find.textContaining('12.3 Gwei'), findsOneWidget);
        expect(find.textContaining('30.5 Gwei'), findsOneWidget);
        expect(find.text('Free'), findsWidgets);
        if (width > 1000) {
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('3,600 messages'))
                .didExceedMaxLines,
            isFalse,
          );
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
