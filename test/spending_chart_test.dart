import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/account.dart';
import 'package:pepeunit_client/billing/spending.dart';
import 'package:pepeunit_client/billing/transactions.dart';
import 'package:pepeunit_client/features/billing/history.dart';
import 'package:pepeunit_client/features/billing/spending_chart.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

final _latest = DateTime.utc(2026, 3, 1, 1);

BillingDebit _debit(int age, {int bonus = 3, int main = 2}) => BillingDebit(
  hour: _latest.subtract(Duration(hours: age)),
  messages: BigInt.one,
  bytes: BigInt.zero,
  calculated: BigInt.from(1000),
  limit: BigInt.from(20),
  bonus: BigInt.from(bonus),
  main: BigInt.from(main),
);

class _Api extends PepeunitApi {
  _Api(this.rows) : super('https://billing.example');

  final List<BillingDebit> rows;
  final calls = <(int, int)>[];
  bool fail = false;

  @override
  Future<TransactionPage> billingHistory(
    String token,
    TransactionQuery query,
  ) async {
    expect(query.kind, TransactionKind.hours);
    expect(query.instance, isFalse);
    return (
      count: rows.length,
      rows: [
        for (final debit in rows.skip(query.offset).take(query.limit))
          BillingOperation(
            time: debit.hour,
            amount: debit.bonus + debit.main,
            debit: debit,
            count: 1,
          ),
      ],
    );
  }

  @override
  Future<List<BillingDebit>> billingDebits(
    String token,
    int offset,
    int limit,
  ) async {
    calls.add((offset, limit));
    if (fail) throw StateError('Unavailable');
    return rows.skip(offset).take(limit).toList();
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Api api, {
  String language = 'en',
  double width = 320,
  Widget child = const SpendingChart(),
}) async {
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  addTearDown(model.dispose);
  model.vault.language = language;
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      active: true,
      role: 'User',
      userUuid: 'user',
      token: 'token',
    ),
  );
  model.portraits[devInstanceUrl] = const InstancePortrait(
    url: devInstanceUrl,
    version: '1.8.1',
    billing: true,
    pagination: 10,
  );
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('actual debits keep UTC gaps and zero hours distinct across overlapping pages', () async {
    final history = SpendingHistory();
    final api = _Api([
      _debit(0),
      _debit(1, bonus: 0, main: 0),
      _debit(1, bonus: 0, main: 0),
      _debit(3, main: 6),
      _debit(23),
      _debit(24),
      _debit(168),
    ]);
    Future<SpendingSeries> load(SpendingPeriod period) async =>
        (await history.load(
          period,
          pageSize: 2,
          fetch: (offset, limit) => api.billingDebits('token', offset, limit),
          active: () => true,
        ))!;
    final day = await load(SpendingPeriod.day);
    expect(day.buckets.length, 24);
    expect(day.end, DateTime.utc(2026, 3, 1, 2));
    expect(day.summary.start, DateTime.utc(2026, 2, 28, 2));
    expect(day.buckets[21].hours, 0);
    expect(day.buckets[22].hours, 1);
    expect(day.buckets[22].total, BigInt.zero);
    expect(day.summary.hours, 4);
    expect(day.peak, BigInt.from(9));
    expect(day.summary.bonus, BigInt.from(9));
    expect(day.summary.main, BigInt.from(10));
    expect(day.summary.total, BigInt.from(19));
    final week = await load(SpendingPeriod.week);
    expect(week.buckets.length, 7);
    expect(week.buckets.last.total, BigInt.from(5));
    expect(week.buckets[5].total, BigInt.from(19));
    expect(week.summary.total, BigInt.from(24));
    final month = await load(SpendingPeriod.month);
    expect(month.buckets.length, 30);
    expect(month.summary.total, BigInt.from(29));
    expect((await load(SpendingPeriod.day)).summary.total, day.summary.total);
    expect(api.calls, [(0, 2), (2, 2), (4, 2), (6, 2)]);
  });

  test('small page limits allow continuing a partial result, and disposal stops paging', () async {
    final history = SpendingHistory();
    final api = _Api(List.generate(30, _debit));
    Future<SpendingSeries?> load() => history.load(
      SpendingPeriod.month,
      pageSize: 1,
      fetch: (o, l) => api.billingDebits('token', o, l),
      active: () => true,
    );
    final partial = (await load())!;
    expect(partial.partial, isTrue);
    expect(partial.summary.hours, 24);
    final full = (await load())!;
    expect(full.partial, isFalse);
    expect(full.summary.hours, 30);
    var calls = 0;
    final aborted = await SpendingHistory().load(
      SpendingPeriod.day,
      pageSize: 1,
      fetch: (offset, limit) async {
        calls++;
        return [_debit(offset)];
      },
      active: () => calls == 0,
    );
    expect(aborted, isNull);
    expect(calls, 1);
  });

  for (final language in ['ru', 'en']) {
    for (final width in [320.0, 1100.0]) {
      testWidgets(
        'hourly spending supports touch, keys and hover in $language at $width',
        (tester) async {
          final api = _Api(List.generate(29, _debit));
          await _pump(tester, api, language: language, width: width);
          expect(api.calls, [(0, 10), (10, 10), (20, 4)]);
          expect(find.text('0.00000012 Gwei'), findsOneWidget);
          expect(find.text('0.000000072 Gwei'), findsOneWidget);
          expect(find.text('0.000000048 Gwei'), findsOneWidget);
          expect(find.text('2026-03-01 01:00 UTC'), findsOneWidget);
          final plot = find.byKey(const ValueKey('spending-plot'));
          final rect = tester.getRect(plot);
          await tester.tapAt(rect.centerLeft + const Offset(2, 0));
          await tester.pumpAndSettle();
          expect(find.text('2026-02-28 02:00 UTC'), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
          expect(find.text('2026-02-28 03:00 UTC'), findsOneWidget);
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(rect.centerRight - const Offset(2, 0));
          await tester.pumpAndSettle();
          expect(find.text('2026-03-01 01:00 UTC'), findsOneWidget);
          await mouse.removePointer();
          await tester.tap(find.text(language == 'ru' ? '7 дней' : '7 days'));
          await tester.pumpAndSettle();
          expect(find.text('2026-03-01 UTC'), findsOneWidget);
          expect(find.text('0.000000145 Gwei'), findsOneWidget);
          expect(api.calls.last, (24, 10));
          await tester.tap(find.text(language == 'ru' ? '30 дней' : '30 days'));
          await tester.pumpAndSettle();
          expect(api.calls.length, 4);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('empty and failed history are distinct and retry works', (
    tester,
  ) async {
    final api = _Api([])..fail = true;
    await _pump(tester, api);
    expect(find.text('No debit records yet.'), findsNothing);
    api.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No debit records yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('spending-plot')), findsNothing);
  });

  testWidgets('zero-charge chart keeps the hour selectable', (tester) async {
    await _pump(tester, _Api([_debit(0, bonus: 0, main: 0)]));
    expect(find.text('No charges in this period.'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous interval'));
    await tester.pumpAndSettle();
    expect(find.text('No records'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('debit history expands the exact total', (tester) async {
    await _pump(tester, _Api([_debit(0)]), child: const BillingHistory());
    await tester.tap(find.text('− 0.000000005 Gwei'));
    await tester.pumpAndSettle();
    expect(find.text('0.000000005 Gwei'), findsOneWidget);
  });
}
