import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/spending.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';

class SpendingChart extends StatefulWidget {
  const SpendingChart({super.key});

  @override
  State<SpendingChart> createState() => _SpendingChartState();
}

class _SpendingChartState extends State<SpendingChart> {
  final _history = SpendingHistory();
  SpendingPeriod _period = SpendingPeriod.day;
  SpendingSeries? _data;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(_period);
    });
  }

  Future<void> _load(SpendingPeriod period) async {
    if (_loading) return;
    final model = AppScope.of(context);
    final target = model.target;
    final token = target?.token;
    final user = target?.userUuid;
    bool active() =>
        mounted &&
        identical(model.target, target) &&
        target?.token == token &&
        target?.userUuid == user;
    setState(() {
      _period = period;
      _loading = true;
      _error = null;
    });
    try {
      final data = await _history.load(
        period,
        pageSize: model.cappedLimit(100),
        fetch: model.billingDebits,
        active: active,
      );
      if (active()) setState(() => _data = data);
    } catch (error) {
      if (active()) setState(() => _error = '$error');
    } finally {
      if (active()) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final language = vault.language;
    final unit = vault.billingUnit;
    String t(String ru, String en) => localized(language, ru, en);
    final data = _data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        WorkspaceSurface(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final period in SpendingPeriod.values)
                        CatalogButton(
                          label: switch (period) {
                            SpendingPeriod.day => t('24 ч', '24 h'),
                            SpendingPeriod.week => t('7 дней', '7 days'),
                            SpendingPeriod.month => t('30 дней', '30 days'),
                          },
                          hint: 'spending-period',
                          selected: _period == period,
                          onPressed: _loading ? null : () => _load(period),
                        ),
                    ],
                  ),
                  if (!_loading && _error == null && data != null)
                    Wrap(
                      spacing: 6,
                      children: [
                        Text(
                          _stamp(data.summary.start),
                          style: const TextStyle(color: workspaceSecondary),
                        ),
                        Text(
                          '– ${_stamp(data.end)} UTC',
                          style: const TextStyle(color: workspaceSecondary),
                        ),
                      ],
                    ),
                ],
              ),
              if (_loading)
                const LinearProgressIndicator(minHeight: 2)
              else if (_error case final error?)
                CatalogError(
                  language: language,
                  error: error,
                  retry: () => _load(_period),
                )
              else if (data == null)
                Text(
                  t('Нет данных о списаниях.', 'No debit records yet.'),
                  style: const TextStyle(color: workspaceSecondary),
                )
              else if (data.partial)
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      t(
                        'Итог по загруженным часам',
                        'Totals cover loaded hours only',
                      ),
                    ),
                    CatalogButton(
                      label: t('Загрузить ещё', 'Load more'),
                      onPressed: () => _load(_period),
                      hint: 'spending-period',
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (!_loading && _error == null && data != null) ...[
          WorkspaceStatisticsStrip(
            id: 'spending',
            fillLastRow: true,
            tiles: [
              amountTile(
                id: 'bonus',
                label: t('С бонусного', 'From bonus'),
                wei: data.summary.bonus,
                unit: unit,
                color: bonusColor,
              ),
              amountTile(
                id: 'main',
                label: t('С основного', 'From main'),
                wei: data.summary.main,
                unit: unit,
                color: mainBalanceColor,
              ),
              amountTile(
                id: 'total',
                label: t('Всего списано', 'Total spent'),
                wei: data.summary.total,
                unit: unit,
                color: spendingColor,
              ),
            ],
          ),
          WorkspaceSurface(
            padding: const EdgeInsets.all(16),
            child: _SpendingPlot(
              key: ObjectKey(data),
              data: data,
              period: _period,
              language: language,
            ),
          ),
        ],
      ],
    );
  }
}

String _stamp(DateTime date) =>
    date.toIso8601String().substring(0, 16).replaceFirst('T', ' ');

class _SpendingPlot extends StatefulWidget {
  const _SpendingPlot({
    required this.data,
    required this.period,
    required this.language,
    super.key,
  });

  final SpendingSeries data;
  final SpendingPeriod period;
  final String language;

  @override
  State<_SpendingPlot> createState() => _SpendingPlotState();
}

class _SpendingPlotState extends State<_SpendingPlot> {
  late int _index = widget.data.buckets.length - 1;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _select(int index) {
    final next = index.clamp(0, widget.data.buckets.length - 1);
    if (_index != next) setState(() => _index = next);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _select(_index - 1);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _select(_index + 1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final unit = AppScope.of(context).vault.billingUnit;
    final bucket = data.buckets[_index];
    final hourly = widget.period.hourly;
    String t(String ru, String en) => localized(widget.language, ru, en);
    final empty = t('Нет данных', 'No records');
    String label(SpendingBucket point) {
      final stamp = _stamp(point.start);
      return hourly ? '$stamp UTC' : '${stamp.substring(0, 10)} UTC';
    }

    String describe(SpendingBucket point) =>
        '${label(point)} · ${point.hours == 0 ? empty : displayAmount(point.total, unit)}';
    final previous = _index > 0 ? () => _select(_index - 1) : null;
    final next = _index < data.buckets.length - 1
        ? () => _select(_index + 1)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (data.peak == BigInt.zero && !data.partial)
          Text(
            t('За этот период списаний не было.', 'No charges in this period.'),
          ),
        Semantics(
          label: t('Расходы по времени', 'Spending over time'),
          value: describe(bucket),
          decreasedValue: previous == null
              ? null
              : describe(data.buckets[_index - 1]),
          increasedValue: next == null
              ? null
              : describe(data.buckets[_index + 1]),
          onDecrease: previous,
          onIncrease: next,
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _key,
            onFocusChange: (_) => setState(() {}),
            child: LayoutBuilder(
              builder: (context, box) {
                final height = box.maxWidth > 600 ? 172.0 : 136.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (data.peak > BigInt.zero)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * .28,
                        ),
                        child: SizedBox(
                          height: height,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final mark in [
                                displayAmount(data.peak, unit),
                                if (data.peak.isEven)
                                  displayAmount(data.peak >> 1, unit),
                                '0',
                              ])
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(mark, style: _axisStyle),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Expanded(child: _bars(height)),
                  ],
                );
              },
            ),
          ),
        ),
        Row(
          children: [
            CatalogButton(
              label: t('Предыдущий интервал', 'Previous interval'),
              icon: Icons.chevron_left,
              iconOnly: true,
              onPressed: previous,
            ),
            Expanded(child: Text(label(bucket), textAlign: TextAlign.center)),
            CatalogButton(
              label: t('Следующий интервал', 'Next interval'),
              icon: Icons.chevron_right,
              iconOnly: true,
              onPressed: next,
            ),
          ],
        ),
        if (bucket.hours == 0)
          Text(
            empty,
            textAlign: TextAlign.center,
            style: const TextStyle(color: workspaceSecondary),
          )
        else
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final (label, amount, color) in [
                (t('Списано', 'Spent'), bucket.total, spendingColor),
                (t('Бонусный', 'Bonus'), bucket.bonus, bonusColor),
                (t('Основной', 'Main'), bucket.main, mainBalanceColor),
              ])
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(color: workspaceSecondary),
                    ),
                    DefaultTextStyle.merge(
                      style: TextStyle(color: color),
                      child: BillingAmount(amount),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Widget _bars(double height) => LayoutBuilder(
    builder: (context, box) {
      final buckets = widget.data.buckets;
      void track(Offset position) =>
          _select((position.dx / box.maxWidth * buckets.length).floor());
      final scale = workspaceLabelScale(context);
      final tickCount = (box.maxWidth / (68 * scale)).floor().clamp(2, 7);
      final ticks = List.generate(
        tickCount,
        (i) => (i * (buckets.length - 1) / (tickCount - 1)).round(),
      );
      final labelWidth = math.min(box.maxWidth / tickCount, 56 * scale);
      String tick(int i) {
        final date = buckets[i].start;
        final stamp = _stamp(date);
        if (widget.period.hourly) return stamp.substring(11);
        return widget.language == 'ru'
            ? '${stamp.substring(8, 10)}.${stamp.substring(5, 7)}'
            : stamp.substring(5, 10);
      }

      return Column(
        spacing: 4,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.precise,
            onHover: (event) => track(event.localPosition),
            child: GestureDetector(
              key: const ValueKey('spending-plot'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (event) {
                _focus.requestFocus();
                track(event.localPosition);
              },
              onHorizontalDragStart: (event) => track(event.localPosition),
              onHorizontalDragUpdate: (event) => track(event.localPosition),
              child: CustomPaint(
                size: Size(box.maxWidth, height),
                painter: _Bars(widget.data, _index, _focus.hasFocus),
              ),
            ),
          ),
          SizedBox(
            height: 20 * scale,
            child: Stack(
              children: [
                for (final i in ticks)
                  Positioned(
                    width: labelWidth,
                    left:
                        ((i + .5) * box.maxWidth / buckets.length -
                                labelWidth / 2)
                            .clamp(0.0, box.maxWidth - labelWidth),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(tick(i), style: _axisStyle),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

const _axisStyle = TextStyle(color: workspaceSecondary, fontSize: 14);

class _Bars extends CustomPainter {
  const _Bars(this.data, this.index, this.focused);

  final SpendingSeries data;
  final int index;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / data.buckets.length;
    final width = math.min(42.0, step * .72);
    final top = 9.0;
    final bottom = size.height - 9;
    final height = bottom - top;
    final paint = Paint()..color = workspaceBorder;
    for (var i = 0; i <= 4; i++) {
      final y = top + i * height / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final highlight = Rect.fromLTWH(index * step, 0, step, size.height);
    canvas.drawRect(
      highlight,
      paint..color = spendingColor.withValues(alpha: focused ? .22 : .12),
    );
    canvas.drawLine(
      highlight.bottomLeft,
      highlight.bottomRight,
      paint
        ..color = spendingColor
        ..strokeWidth = focused ? 3 : 2,
    );
    for (final (i, bucket) in data.buckets.indexed) {
      final x = step * (i + .5);
      if (bucket.total == BigInt.zero) {
        canvas.drawCircle(
          Offset(x, bottom),
          bucket.hours == 0 ? 1.2 : 2,
          paint..color = bucket.hours == 0 ? workspaceSecondary : spendingColor,
        );
        continue;
      }
      final y = bottom - height * (bucket.total / data.peak);
      final split = bottom - height * (bucket.bonus / data.peak);
      final left = x - width / 2;
      final right = x + width / 2;
      final corner = Radius.circular(math.min(3, width / 3));
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(left, y, right, bottom),
          topLeft: corner,
          topRight: corner,
        ),
      );
      if (bucket.bonus > BigInt.zero) {
        canvas.drawRect(
          Rect.fromLTRB(left, split, right, bottom),
          paint..color = bonusColor,
        );
      }
      if (bucket.main > BigInt.zero) {
        canvas.drawRect(
          Rect.fromLTRB(left, y, right, split),
          paint..color = mainBalanceColor,
        );
      }
      canvas.restore();
      if (i == index) {
        canvas.drawCircle(Offset(x, y - 4), 2.5, paint..color = spendingColor);
      }
    }
  }

  @override
  bool shouldRepaint(_Bars old) =>
      old.index != index || old.data != data || old.focused != focused;
}
