import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/billing/amounts.dart';

void main() {
  const gwei = CurrencyUnit.gwei;
  const eth = CurrencyUnit.eth;

  test('balance unit defaults to Gwei and survives vault serialization', () {
    expect(Vault.fresh().billingUnit, gwei);
    expect(Vault.fromJson({}).billingUnit, gwei);
    expect(Vault.fromJson({'billingUnit': 1}).billingUnit, gwei);
    final saved = Vault(billingUnit: eth);
    expect(Vault.decode(saved.encode()).billingUnit, eth);
    expect(saved.copy().billingUnit, eth);
  });

  test('money keeps the selected unit across magnitudes, even at zero', () {
    for (final (input, inGwei, inEth) in [
      ('0', '0 Gwei', '0 ETH'),
      ('1', '0.000000001 Gwei', '1e-18 ETH'),
      ('1000000000', '1 Gwei', '0.000000001 ETH'),
      ('12300000000', '12.3 Gwei', '0.0000000123 ETH'),
      ('99999500000000', '≈ 100\u202f000 Gwei', '≈ 0.0001 ETH'),
      ('1000000000000000000', '1\u202f000\u202f000\u202f000 Gwei', '1 ETH'),
      (
        '1234450000000000000',
        '1\u202f234\u202f450\u202f000 Gwei',
        '≈ 1.2345 ETH',
      ),
      (
        '1234450000000000001',
        '≈ 1\u202f234\u202f500\u202f000 Gwei',
        '≈ 1.2345 ETH',
      ),
      ('9' * 78, '≈ 1e69 Gwei', '≈ 1e60 ETH'),
    ]) {
      final wei = BigInt.parse(input);
      final rate = PublishedRate.parse('$input.000')!;
      for (final (unit, display) in [(gwei, inGwei), (eth, inEth)]) {
        expect(displayAmount(wei, unit), display, reason: input);
        expect(rate.display(unit), display, reason: input);
        expect(
          '${rate.display(unit, showUnit: false)} ${unit.symbol}',
          display,
          reason: input,
        );
        expect(rate.exact(unit), unit.amount(wei));
      }
    }
    expect(displayAmount(-BigInt.one, gwei), '-0.000000001 Gwei');
  });

  test('tiny rates remain visible in either unit', () {
    final tiny = PublishedRate.parse('0.000000234567')!;
    expect(tiny.display(gwei), '≈ 2.3457e-16 Gwei');
    expect(tiny.display(eth), '≈ 2.3457e-25 ETH');
    expect(PublishedRate.parse('0.5')!.display(gwei), '5e-10 Gwei');
    expect(
      PublishedRate.fromRatio(BigInt.one, BigInt.from(3)).display(gwei),
      '≈ 3.3333e-10 Gwei',
    );
  });

  test(
    'signed balances keep exact fractions and compact labels without a unit',
    () {
      expect(gwei.amount(-BigInt.one), '-0.000000001 Gwei');
      expect(eth.amount(-BigInt.one), '-0.000000000000000001 ETH');
      expect(compactBalance(-BigInt.one, eth), '-1e-18');
      expect(compactBalance(BigInt.zero, gwei), '0');
      expect(
        compactBalance(BigInt.from(1000000000000000000), gwei),
        '1\u202f000\u202f000\u202f000',
      );
      expect(compactBalance(-BigInt.parse('9' * 78), gwei), '-1e69');
    },
  );

  test('display precision does not affect the exact rate or ordering', () {
    final rate = PublishedRate.parse('1234567890.0123')!;
    expect(rate.display(gwei), '≈ 1.2346 Gwei');
    expect(rate.numerator, BigInt.parse('12345678900123'));
    expect(rate.denominator, BigInt.from(10000));
    expect(rate.exact(gwei), '1.2345678900123 Gwei');
    expect(rate.amount, '0.0000000012345678900123 ETH');
    expect(rate.compareTo(PublishedRate.parse('1234567890.01230')!), 0);
    expect(
      rate.compareTo(PublishedRate.parse('1234567890.0122')!),
      greaterThan(0),
    );
  });
}
