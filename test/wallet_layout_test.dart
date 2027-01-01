import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/account.dart';
import 'package:pepeunit_client/features/billing/balance.dart';
import 'package:pepeunit_client/features/billing/controls.dart';
import 'package:pepeunit_client/features/billing/wallet_guide.dart';
import 'package:pepeunit_client/features/workspace/statistics_strip.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/locale/fonts.dart';

const _sender = '0x1111111111111111111111111111111111111111';
const _recipient = '0x2222222222222222222222222222222222222222';

BigInt _gwei(int amount) => BigInt.from(amount) * BigInt.from(1000000000);

class _Api extends PepeunitApi {
  _Api() : super('https://billing.example');

  bool active = true;
  bool linked = true;
  String? recipient = _recipient;

  @override
  Future<BillingAccount> billingAccount(String token) async => BillingAccount(
    enabled: active,
    address: linked ? _sender : null,
    boundAt: linked ? DateTime.utc(2026, 2) : null,
    instanceAddress: recipient,
    bonus: _gwei(-18),
    main: _gwei(1000000000) + BigInt.one,
    bonusOnly: false,
    limit: _gwei(300),
    spent: _gwei(200),
    dailyBonus: _gwei(240),
  );

  @override
  Future<List<BillingDebit>> billingDebits(
    String token,
    int offset,
    int limit,
  ) async => List.generate(
    limit,
    (i) => BillingDebit(
      hour: DateTime.utc(2026, 2, 1, 23 - offset - i),
      messages: BigInt.one,
      bytes: BigInt.zero,
      calculated: _gwei(i + 5),
      limit: _gwei(300),
      bonus: _gwei(i + 1),
      main: _gwei(4),
    ),
  );
}

Future<(AppModel, _Api)> _pumpWallet(
  WidgetTester tester,
  String language,
) async {
  for (final (name, asset) in const [
    (defaultFontFamily, 'assets/fonts/OpenGostTypeB-Regular.ttf'),
    ('JetBrains Mono', 'assets/fonts/JetBrainsMono-Regular.ttf'),
  ]) {
    await (FontLoader(name)..addFont(rootBundle.load(asset))).load();
  }
  final api = _Api();
  addTearDown(api.close);
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  addTearDown(model.dispose);
  model.vault.language = language;
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      active: true,
      role: 'User',
      userUuid: 'user',
      token: 'test',
    ),
  );
  model.portraits[devInstanceUrl] = const InstancePortrait(
    url: devInstanceUrl,
    version: '1.8.1',
    billing: true,
  );
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: ClientFont(
        family: defaultFontFamily,
        child: MaterialApp(
          theme: ThemeData(
            brightness: Brightness.dark,
            fontFamily: defaultFontFamily,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: BalancePanel(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  return (model, api);
}

void main() {
  for (final language in ['ru', 'en']) {
    testWidgets(
      'the current address is separate from wallet actions and remains available in the archive in $language',
      (tester) async {
        final (model, api) = await _pumpWallet(tester, language);
        tester.view.physicalSize = const Size(820, 840);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey(WalletTab.manage)));
        await tester.pumpAndSettle();
        final current = find.byKey(const ValueKey('wallet-current-address'));
        final manage = find.byKey(const ValueKey('wallet-management'));
        final guide = find.byType(WalletGuideLink);
        final ru = language == 'ru';
        final deposit = find.text(ru ? 'Пополнить' : 'Deposit');
        final change = find.text(ru ? 'Сменить кошелёк' : 'Change wallet');
        final link = find.text(ru ? 'Привязать кошелёк' : 'Link wallet');

        void checkAddress() {
          for (final item in [
            find.text(_sender),
            find.text('2026-02-01 00:00 UTC'),
            find.byIcon(Icons.copy_outlined),
          ]) {
            expect(
              find.descendant(of: current, matching: item),
              findsOneWidget,
            );
          }
        }

        Future<void> refresh() async {
          await model.refreshBalance();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        checkAddress();
        expect(
          tester.getBottomLeft(current).dy,
          lessThan(tester.getTopLeft(manage).dy),
        );
        expect(guide, findsNothing);
        await tester.tap(deposit);
        await tester.pumpAndSettle();
        checkAddress();
        expect(
          find.descendant(of: manage, matching: find.text(_recipient)),
          findsOneWidget,
        );
        expect(
          tester.widget<WalletGuideLink>(guide).section,
          WalletGuide.deposit,
        );
        await tester.tap(change);
        await tester.pumpAndSettle();
        checkAddress();
        expect(find.text(_recipient), findsNothing);
        expect(
          tester.widget<WalletGuideLink>(guide).section,
          WalletGuide.create,
        );
        final field = find.descendant(
          of: manage,
          matching: find.byType(TextField),
        );
        await tester.enterText(field, _recipient);
        await refresh();
        expect(tester.widget<TextField>(field).controller!.text, _recipient);

        api.active = false;
        await refresh();
        checkAddress();
        expect(manage, findsNothing);
        expect(guide, findsNothing);
        api.active = true;
        api.recipient = null;
        await refresh();
        expect(change, findsOneWidget);
        expect(deposit, findsNothing);
        expect(field, findsNothing);
        api.linked = false;
        api.recipient = _recipient;
        await refresh();
        expect(find.text(_sender), findsNothing);
        expect(deposit, findsNothing);
        expect(guide, findsNothing);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(
          tester.widget<WalletGuideLink>(guide).section,
          WalletGuide.create,
        );
        api.active = false;
        await refresh();
        expect(find.byKey(const ValueKey(WalletTab.manage)), findsNothing);
        expect(manage, findsNothing);
      },
    );

    testWidgets(
      'wallet previews the limit locally and keeps deposit details in $language',
      (tester) async {
        final (model, _) = await _pumpWallet(tester, language);
        Future<void> tab(WalletTab tab) async {
          final selector = find.byType(WorkspaceSelect<WalletTab>);
          if (selector.evaluate().isNotEmpty) {
            await tester.ensureVisible(selector);
            await tester.tap(selector);
            await tester.pumpAndSettle();
            await tester.tap(
              find.widgetWithText(
                MenuItemButton,
                language == 'ru' ? tab.ru : tab.en,
              ),
            );
          } else {
            await tester.tap(find.byKey(ValueKey(tab)));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        double? progress() => tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value;
        void checkTotals(String id, String last) {
          final strip = find.byType(WorkspaceStatisticsStrip);
          expect(strip, findsOneWidget);
          expect(
            find.ancestor(of: strip, matching: find.byType(WorkspaceSurface)),
            findsNothing,
          );
          final bonus = tester.getRect(find.byKey(ValueKey('$id-stat-bonus')));
          final main = tester.getRect(find.byKey(ValueKey('$id-stat-main')));
          final total = tester.getRect(find.byKey(ValueKey('$id-stat-$last')));
          if (total.top > bonus.top) {
            expect(total.left, bonus.left);
            expect(total.right, main.right);
          } else {
            expect(total.left, greaterThan(main.right));
          }
        }

        checkTotals('wallet', 'available');
        expect(find.text('-18 Gwei'), findsOneWidget);
        expect(progress(), closeTo(2 / 3, .001));
        await tab(WalletTab.limit);
        final field = find.descendant(
          of: find.byType(AmountField),
          matching: find.byType(TextField),
        );
        await tester.enterText(field, '400');
        await tester.pumpAndSettle();
        expect(progress(), .5);
        final bonusOnly = find.text(
          language == 'ru' ? 'Только бонусы' : 'Bonus only',
        );
        await tester.tap(bonusOnly);
        await tester.pumpAndSettle();
        expect(find.textContaining('UnitIO'), findsOneWidget);
        await tester.tap(bonusOnly);
        await tester.pumpAndSettle();
        expect(find.textContaining('UnitIO'), findsNothing);
        expect(model.currentBillingAccount!.limit, _gwei(300));
        await tester.enterText(field, '0');
        await tester.pumpAndSettle();
        expect(find.textContaining('UnitIO'), findsOneWidget);
        await tab(WalletTab.manage);
        await tester.tap(find.text(language == 'ru' ? 'Пополнить' : 'Deposit'));
        await tester.pumpAndSettle();
        expect(find.textContaining('USDT'), findsOneWidget);
        expect(find.text(_sender), findsOneWidget);
        expect(find.text(_recipient), findsOneWidget);
        await tab(WalletTab.chart);
        checkTotals('spending', 'total');
        expect(find.byKey(const ValueKey('spending-plot')), findsOneWidget);
        tester.view.physicalSize = const Size(820, 840);
        await tester.pumpAndSettle();
        checkTotals('spending', 'total');
        await tab(WalletTab.manage);
        expect(find.text(_recipient), findsOneWidget);
        await tab(WalletTab.limit);
        expect(tester.widget<TextField>(field).controller!.text, '0');
        await tab(WalletTab.balance);
        checkTotals('wallet', 'available');
        expect(progress(), closeTo(2 / 3, .001));
      },
    );
  }
}
