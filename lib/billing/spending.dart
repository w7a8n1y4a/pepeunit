import 'dart:math' as math;

import 'account.dart';

enum SpendingPeriod {
  day(24),
  week(7),
  month(30);

  const SpendingPeriod(this.count);
  final int count;

  bool get hourly => this == day;
  Duration get step =>
      hourly ? const Duration(hours: 1) : const Duration(days: 1);

  DateTime start(DateTime latest) {
    final last = hourly
        ? latest
        : DateTime.utc(latest.year, latest.month, latest.day);
    return last.subtract(step * (count - 1));
  }
}

class SpendingBucket {
  SpendingBucket(this.start);

  final DateTime start;
  BigInt _bonus = BigInt.zero;
  BigInt _main = BigInt.zero;
  int _hours = 0;

  BigInt get bonus => _bonus;
  BigInt get main => _main;
  BigInt get total => bonus + main;
  int get hours => _hours;

  void _add(BillingDebit row) {
    _bonus += row.bonus;
    _main += row.main;
    _hours++;
  }
}

class SpendingSeries {
  SpendingSeries._(this.end, this.partial, this.buckets)
    : summary = SpendingBucket(buckets.first.start);

  final DateTime end;
  final bool partial;
  final List<SpendingBucket> buckets;
  final SpendingBucket summary;
  late final BigInt peak = buckets
      .map((bucket) => bucket.total)
      .reduce((a, b) => a > b ? a : b);
}

/// The API pages backwards through settled hours, with no count or time filter.
/// Keep the same end time when changing periods, even if a new hour settles.
class SpendingHistory {
  final _hours = <BillingDebit>[];
  int _offset = 0;
  bool _exhausted = false;

  int _needed(SpendingPeriod period) {
    if (_exhausted) return 0;
    if (_hours.isEmpty) return period.count * period.step.inHours;
    final start = period.start(_hours.first.hour.toUtc());
    return math.max(0, _hours.last.hour.difference(start).inHours);
  }

  Future<SpendingSeries?> load(
    SpendingPeriod period, {
    required int pageSize,
    required Future<List<BillingDebit>> Function(int, int) fetch,
    required bool Function() active,
  }) async {
    // Small server limits must not cause hundreds of requests on one tap.
    for (var page = 0; page < 24; page++) {
      final limit = math.min(pageSize, _needed(period));
      if (limit <= 0 || !active()) break;
      final rows = await fetch(_offset, limit);
      if (!active()) return null;
      _offset += rows.length;
      _exhausted = rows.length < limit;
      for (final row in rows) {
        if (_hours.isEmpty || row.hour.isBefore(_hours.last.hour)) {
          _hours.add(row);
        }
      }
    }
    if (_hours.isEmpty) return null;
    final latest = _hours.first.hour.toUtc();
    final start = period.start(latest);
    final result = SpendingSeries._(
      latest.add(const Duration(hours: 1)),
      _needed(period) > 0,
      List.generate(
        period.count,
        (i) => SpendingBucket(start.add(period.step * i)),
      ),
    );
    for (final row in _hours) {
      if (row.hour.isBefore(start)) break;
      final index = row.hour.difference(start).inHours ~/ period.step.inHours;
      result.buckets[index]._add(row);
      result.summary._add(row);
    }
    return result;
  }
}
