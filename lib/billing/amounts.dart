enum CurrencyUnit {
  eth('ETH', 18),
  gwei('Gwei', 9);

  const CurrencyUnit(this.symbol, this.decimals);
  final String symbol;
  final int decimals;
  CurrencyUnit get other => this == gwei ? eth : gwei;

  BigInt? parse(String text) {
    final value = parseDecimal(text, decimals);
    return value != null && value.toString().length <= 78 ? value : null;
  }

  String format(BigInt wei) => formatDecimal(wei, decimals);
  String amount(BigInt wei) => '${format(wei)} $symbol';
}

BigInt? parseDecimal(String text, int decimals) {
  final raw = text.trim().replaceAll(',', '.');
  if (raw.isEmpty ||
      raw.length > 100 ||
      !RegExp(r'^\d+(?:\.\d+)?$').hasMatch(raw)) {
    return null;
  }
  final parts = raw.split('.');
  final fraction = parts.length == 1 ? '' : parts.last;
  if (fraction.length > decimals) return null;
  return BigInt.parse(parts.first + fraction.padRight(decimals, '0'));
}

String formatDecimal(BigInt value, int decimals) {
  if (decimals == 0) return '$value';
  final digits = value.toString().padLeft(decimals + 1, '0');
  final stop = digits.length - decimals;
  final fraction = digits.substring(stop).replaceFirst(RegExp(r'0+$'), '');
  return digits.substring(0, stop) + (fraction.isEmpty ? '' : '.$fraction');
}

String displayAmount(BigInt wei, CurrencyUnit unit) =>
    _displayAmount(wei, 0, unit);

BigInt _roundToFiveDigits(BigInt value) {
  final shift = value.toString().length - 5;
  if (shift <= 0) return value;
  final scale = BigInt.from(10).pow(shift);
  return (value + (scale >> 1)) ~/ scale * scale;
}

String _displayAmount(BigInt digits, int places, CurrencyUnit unit) {
  if (digits == BigInt.zero) return unit.amount(BigInt.zero);
  final magnitude = digits.abs();
  final rounded = _roundToFiveDigits(magnitude);
  final leadingPower = rounded.toString().length - 1;
  final decimals = unit.decimals;
  final power = leadingPower - places - decimals;
  var value = power < -9 || power > 9
      ? '${formatDecimal(rounded, leadingPower)}e$power'
      : formatDecimal(rounded, places + decimals);
  // Group large balances only in the compact label. The exact value and
  // editable fields remain plain decimals that can be copied and parsed.
  if (power >= 4 && power <= 9) {
    for (var i = power + 1 - 3; i > 0; i -= 3) {
      value = value.replaceRange(i, i, '\u202f');
    }
  }
  final prefix = magnitude == rounded ? '' : '≈ ';
  final sign = digits.isNegative ? '-' : '';
  return '$prefix$sign$value ${unit.symbol}';
}

BigInt positivePart(BigInt value) => value.isNegative ? BigInt.zero : value;

enum SizeUnit {
  mib(20, 7),
  gib(30, 10);

  const SizeUnit(this.bits, this.places);
  final int bits;
  // Precision sufficient to distinguish adjacent bytes on every platform.
  final int places;
  BigInt get _scale => BigInt.from(10).pow(places);

  BigInt? parse(String text) {
    final units = parseDecimal(text, places);
    if (units == null) return null;
    final scale = _scale;
    return ((units << bits) + (scale >> 1)) ~/ scale;
  }

  String format(BigInt bytes) {
    final half = BigInt.one << (bits - 1);
    final hundredths = (bytes * BigInt.from(100) + half) >> bits;
    if (hundredths == BigInt.zero && bytes > BigInt.zero) {
      return formatDecimal((bytes * _scale + half) >> bits, places);
    }
    return formatDecimal(hundredths, 2);
  }
}

bool validEthAddress(String value) =>
    RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(value) &&
    !RegExp(r'^0x0+$').hasMatch(value);

class PublishedRate implements Comparable<PublishedRate> {
  const PublishedRate._(this._digits, this._places);
  final BigInt _digits;
  final int _places;
  static final zero = PublishedRate._(BigInt.zero, 0);

  static PublishedRate? parse(Object? raw) {
    final text = '$raw';
    if (text.length > 200 || !RegExp(r'^\d+(?:\.\d+)?$').hasMatch(text)) {
      return null;
    }
    final digits = text.split('.');
    return PublishedRate._(
      BigInt.parse(digits.join()),
      digits.length == 1 ? 0 : digits.last.length,
    );
  }

  factory PublishedRate.fromRatio(BigInt numerator, BigInt denominator) {
    final precision = BigInt.from(10).pow(21);
    return PublishedRate._(numerator * precision ~/ denominator, 21);
  }

  BigInt get numerator => _digits;
  BigInt get denominator => BigInt.from(10).pow(_places);
  String display(CurrencyUnit unit) => _displayAmount(_digits, _places, unit);
  String exact(CurrencyUnit unit) =>
      '${formatDecimal(_digits, unit.decimals + _places)} ${unit.symbol}';
  String get eth => formatDecimal(_digits, CurrencyUnit.eth.decimals + _places);
  String get amount => '$eth ETH';

  @override
  int compareTo(PublishedRate other) =>
      (numerator * other.denominator).compareTo(other.numerator * denominator);
}
