enum CurrencyUnit {
  eth('ETH', 18),
  gwei('Gwei', 9);

  const CurrencyUnit(this.symbol, this.decimals);
  final String symbol;
  final int decimals;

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

  String get eth => formatDecimal(_digits, CurrencyUnit.eth.decimals + _places);
  String get amount => '$eth ETH';

  // Only for estimates in the calculator. Debits use the full precision.
  String get estimate {
    final shift = _digits.toString().length - 5;
    if (shift <= 0) return amount;
    final scale = BigInt.from(10).pow(shift);
    final rounded = (_digits + (scale >> 1)) ~/ scale * scale;
    if (rounded == _digits) return amount;
    return '≈ ${PublishedRate._(rounded, _places).amount}';
  }

  @override
  int compareTo(PublishedRate other) =>
      (_digits * BigInt.from(10).pow(other._places)).compareTo(
        other._digits * BigInt.from(10).pow(_places),
      );
}
