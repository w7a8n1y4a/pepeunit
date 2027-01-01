import 'dart:math' as math;

import 'amounts.dart';

final _scale = BigInt.from(10).pow(12);
final _day = BigInt.from(24);
final _hour = BigInt.from(3600);
final _billion = BigInt.from(1000000000);

typedef BillingReplay = ({int users, int covered, BigInt excess});

BigInt scaledMultiplier(double k) => BigInt.from((k * 1e12).round());

double loadMultiplier(double percent) {
  final x = ((percent - 70) / 20).clamp(0, 1);
  return math.pow(32, x * x).toDouble();
}

class BillingUsage {
  const BillingUsage(this.messages, this.bytes);

  factory BillingUsage.scenario({
    required BigInt local,
    required BigInt external,
    required BigInt bytes,
  }) => BillingUsage(local + BigInt.two * external, bytes);

  final BigInt messages;
  final BigInt bytes;
}

class BillingSample {
  const BillingSample({
    required this.cpu,
    required this.ram,
    required this.speed,
    required this.forecast,
    required this.disk,
  });

  final double cpu;
  final double ram;
  final double speed;
  final double forecast;
  final double disk;
}

enum Resource { cpu, ram, network, disk }

class BillingLoad {
  BillingLoad._(this.percentages, this.channel, this.forecast);

  factory BillingLoad.fromSamples(
    List<BillingSample> samples,
    BillingPlan plan,
  ) {
    double average(double Function(BillingSample) value) => samples.isEmpty
        ? 0
        : samples.map(value).reduce((a, b) => a + b) / samples.length;
    double channel(BillingSample s) => 100 * s.speed / plan.speed.toDouble();
    double forecast(BillingSample s) =>
        100 * s.forecast / plan.traffic.toDouble();
    return BillingLoad._(
      {
        Resource.cpu: average((s) => s.cpu),
        Resource.ram: average((s) => s.ram),
        Resource.network: average((s) => math.max(channel(s), forecast(s))),
        Resource.disk: average((s) => 100 * s.disk / plan.capacity.toDouble()),
      },
      average(channel),
      average(forecast),
    );
  }

  final Map<Resource, double> percentages;
  final double channel;
  final double forecast;

  Resource get bottleneck => percentages.keys.reduce(
    (a, b) => percentages[a]! >= percentages[b]! ? a : b,
  );
  double get multiplier => loadMultiplier(percentages[bottleneck]!);
}

class BillingHour {
  const BillingHour(this.user, this.usage, this.multiplier);
  final String user;
  final BillingUsage usage;
  final BigInt multiplier;
}

class BillingPreview {
  const BillingPreview({
    required this.samples,
    required this.hours,
    required this.isCalibrating,
  });

  final List<BillingSample> samples;
  final List<BillingHour> hours;
  final bool isCalibrating;
}

class BillingPlan {
  const BillingPlan({
    required this.price,
    required this.bonus,
    required this.capacity,
    required this.ops,
    required this.speed,
    required this.traffic,
  });

  factory BillingPlan.fromSettings(Map<String, Object?> settings) {
    BigInt read(String key) => BigInt.parse('${settings[key] ?? 0}');
    return BillingPlan(
      price: read('pu_billing_resource_price'),
      bonus: read('pu_billing_daily_bonus_credits'),
      capacity:
          read('pu_instance_pg_size_limit') + read('pu_instance_cc_size_limit'),
      ops: read('pu_billing_calibrated_ops_per_second'),
      speed: read('pu_instance_network_speed_limit'),
      traffic: read('pu_instance_network_monthly_traffic_limit'),
    );
  }

  final BigInt price;
  final BigInt bonus;
  final BigInt capacity;
  final BigInt ops;
  final BigInt speed;
  final BigInt traffic;
  BigInt get messagesPerHour => ops * _hour;
  PublishedRate get hourlyPricePerPercent =>
      PublishedRate.fromRatio(price, _day);

  bool get available =>
      price > BigInt.zero &&
      ops > BigInt.zero &&
      capacity > BigInt.zero &&
      speed > BigInt.zero &&
      traffic > BigInt.zero;

  BillingRates rates(BigInt multiplier) => BillingRates(this, multiplier);

  BillingReplay replay(List<BillingHour> hours) {
    final costs = <String, BigInt>{};
    final ratesByK = <BigInt, BillingRates>{};
    for (final hour in hours) {
      final rate = ratesByK.putIfAbsent(
        hour.multiplier,
        () => rates(hour.multiplier),
      );
      costs[hour.user] =
          (costs[hour.user] ?? BigInt.zero) + rate.hourlyCost(hour.usage);
    }
    return (
      users: costs.length,
      covered: costs.values.where((cost) => cost <= bonus).length,
      excess: costs.values.fold(
        BigInt.zero,
        (sum, cost) => sum + positivePart(cost - bonus),
      ),
    );
  }
}

/// Charges in fractional wei per 3,600 weighted messages and per byte-hour.
class HourlyRates {
  HourlyRates.published(PublishedRate messages, PublishedRate storage)
    : _messagePrice = messages.numerator,
      _messages = messages.denominator,
      _storagePrice = storage.numerator,
      _storage = storage.denominator * _billion;

  HourlyRates._(BigInt price, this._messages, this._storage)
    : _messagePrice = price,
      _storagePrice = price;

  final BigInt _messagePrice;
  final BigInt _messages;
  final BigInt _storagePrice;
  final BigInt _storage;

  PublishedRate get messageRate =>
      PublishedRate.fromRatio(_messagePrice, _messages);
  PublishedRate get storageRate =>
      PublishedRate.fromRatio(_storagePrice * _billion, _storage);
  PublishedRate messagesCost(BigInt messages) =>
      PublishedRate.fromRatio(_messagePrice * messages, _messages * _hour);
  PublishedRate storageCost(BigInt bytes) =>
      PublishedRate.fromRatio(_storagePrice * bytes, _storage);

  double? messageShare(BillingUsage usage) {
    final messages = _messagePrice * usage.messages * _storage;
    final total = messages + _storagePrice * usage.bytes * _messages * _hour;
    if (total == BigInt.zero) return null;
    return (messages * BigInt.from(1000000) ~/ total).toInt() / 1000000;
  }

  BigInt hourlyCost(BillingUsage usage) {
    // Combine both unrounded charges, then round once. Exact ties round down.
    final factor = _messages * _hour;
    return _round(
      _messagePrice * usage.messages * _storage +
          _storagePrice * usage.bytes * factor,
      factor * _storage,
    );
  }

  BigInt dailyCost(BillingUsage usage) => hourlyCost(usage) * _day;

  static BigInt _round(BigInt numerator, BigInt denominator) {
    final whole = numerator ~/ denominator;
    return (numerator % denominator) * BigInt.two > denominator
        ? whole + BigInt.one
        : whole;
  }
}

class BillingRates extends HourlyRates {
  BillingRates(this.plan, BigInt multiplier)
    : super._(
        plan.price * BigInt.from(100) * multiplier,
        _day * _scale * plan.ops,
        _day * _scale * plan.capacity,
      );

  final BillingPlan plan;

  BigInt dailyExcess(BillingUsage usage) =>
      positivePart(dailyCost(usage) - plan.bonus);

  String coveredMessagesPerSecond({bool half = false}) {
    final usage =
        plan.bonus *
        _messages *
        BigInt.from(1000000) ~/
        (_day * _messagePrice * (half ? BigInt.two : BigInt.one));
    return formatDecimal(usage, 6);
  }

  BigInt get coveredBytes => plan.bonus * _storage ~/ (_day * _storagePrice);
}
