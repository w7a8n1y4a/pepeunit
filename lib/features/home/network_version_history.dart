import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

const _versionWindowDays = 90;

class NetworkVersionHistory extends StatelessWidget {
  const NetworkVersionHistory({
    required this.language,
    required this.history,
    this.now,
    super.key,
  });

  final String language;
  final List<NetworkVersionDay>? history;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final days = [...?history]..sort((a, b) => a.date.compareTo(b.date));
    final current = (now ?? DateTime.now()).toUtc();
    final latest = days.lastOrNull?.date.toUtc();
    final anchor = latest != null && latest.isAfter(current) ? latest : current;
    final end = DateTime.utc(anchor.year, anchor.month, anchor.day);
    final start = end.subtract(const Duration(days: _versionWindowDays - 1));
    days.removeWhere((day) => day.date.isBefore(start));
    final versions = {
      for (final day in days)
        for (final entry in day.counts.entries)
          if (entry.value > 0) entry.key,
    };
    final colors = {
      for (final (index, version) in versions.indexed)
        version: _versionColor(index),
    };
    final title = localized(
      language,
      'История версий инстансов',
      'Instance version history',
    );
    return DetailSection(
      title: title,
      child: days.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  history == null
                      ? localized(
                          language,
                          'История версий недоступна',
                          'Version history unavailable',
                        )
                      : localized(
                          language,
                          'История версий пока пуста',
                          'No version history yet',
                        ),
                  style: const TextStyle(color: workspaceSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _VersionPlot(
                  language: language,
                  days: days,
                  start: start,
                  colors: colors,
                ),
                if (colors.isNotEmpty)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 14,
                    runSpacing: 7,
                    children: [
                      for (final entry in colors.entries)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            SizedBox.square(
                              dimension: 10,
                              child: ColoredBox(color: entry.value),
                            ),
                            Flexible(
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  color: workspaceSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _VersionPlot extends StatelessWidget {
  const _VersionPlot({
    required this.language,
    required this.days,
    required this.start,
    required this.colors,
  });

  final String language;
  final List<NetworkVersionDay> days;
  final DateTime start;
  final Map<String, Color> colors;
  static const _axisFontSize = 13.0;

  @override
  Widget build(BuildContext context) {
    const span = _versionWindowDays;
    final peak = days.map(_total).fold(1, math.max);
    final step = _tickStep(peak);
    final ticks = (peak / step).ceil();
    final font = MediaQuery.textScalerOf(context).scale(_axisFontSize);
    final labelHeight = font * 1.4;
    final gutter = (ticks * step).toString().length * font * .7 + 11;
    const labelStyle = TextStyle(
      color: workspaceSecondary,
      fontSize: _axisFontSize,
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = math.max(0.0, bounds.maxWidth - gutter);
        final height = (bounds.maxWidth * .25).clamp(155.0, 270.0);
        final plot = Rect.fromLTWH(gutter, labelHeight / 2, width, height);
        final slot = plot.width / span;
        final labelWidth = math.min(plot.width, font * 5.8);
        final labelCount = (plot.width / (labelWidth + 8))
            .floor()
            .clamp(1, math.min(span, 10))
            .toInt();
        final labelDays = labelCount == 1
            ? [span - 1]
            : List.generate(
                labelCount,
                (index) => (index * (span - 1) / (labelCount - 1)).round(),
              );
        return SizedBox(
          height: plot.bottom + labelHeight + 5,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: plot,
                child: CustomPaint(
                  painter: _VersionBars(
                    data: days,
                    colors: colors,
                    origin: start,
                    span: span,
                    ticks: ticks,
                    maximum: step * ticks,
                  ),
                ),
              ),
              for (var tick = 0; tick <= ticks; tick++)
                Positioned(
                  left: 0,
                  top:
                      plot.bottom -
                      tick * plot.height / ticks -
                      labelHeight / 2,
                  width: gutter - 8,
                  height: labelHeight,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('${tick * step}', style: labelStyle),
                  ),
                ),
              for (final index in labelDays)
                Positioned(
                  left: (plot.left + (index + .5) * slot - labelWidth / 2)
                      .clamp(plot.left, plot.right - labelWidth),
                  top: plot.bottom + 5,
                  width: labelWidth,
                  height: labelHeight,
                  child: Text(
                    _date(start.add(Duration(days: index))),
                    style: labelStyle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                  ),
                ),
              for (final day in days)
                Positioned(
                  left: plot.left + day.date.difference(start).inDays * slot,
                  top: plot.top,
                  width: slot,
                  height: plot.height,
                  child: Tooltip(
                    message: [
                      '${_date(day.date, year: true)} UTC',
                      localized(
                        language,
                        'Всего ${_total(day)}',
                        'Total ${_total(day)}',
                      ),
                      for (final version in colors.keys)
                        if (day.counts[version] case final count?
                            when count > 0)
                          '$version · $count',
                    ].join('\n'),
                    triggerMode: TooltipTriggerMode.tap,
                    textAlign: TextAlign.start,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _date(DateTime value, {bool year = false}) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return language == 'en'
        ? '$month/$day${year ? '/${value.year}' : ''}'
        : '$day.$month${year ? '.${value.year}' : ''}';
  }
}

class _VersionBars extends CustomPainter {
  const _VersionBars({
    required this.data,
    required this.colors,
    required this.origin,
    required this.span,
    required this.ticks,
    required this.maximum,
  });

  final List<NetworkVersionDay> data;
  final Map<String, Color> colors;
  final DateTime origin;
  final int span;
  final int ticks;
  final int maximum;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = workspaceBorder;
    for (var tick = 0; tick <= ticks; tick++) {
      final y = size.height * tick / ticks;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final slot = size.width / span;
    final bar = math.min(36.0, slot * .8);
    final fill = Paint();
    for (final day in data) {
      final x = slot * (day.date.difference(origin).inDays + .5) - bar / 2;
      var lower = size.height;
      for (final entry in colors.entries) {
        final count = day.counts[entry.key] ?? 0;
        if (count <= 0) continue;
        final height = count * size.height / maximum;
        canvas.drawRect(
          Rect.fromLTWH(x, lower - height, bar, height),
          fill..color = entry.value,
        );
        lower -= height;
      }
      if (lower == size.height) {
        canvas.drawRect(
          Rect.fromLTWH(x, lower - 1, bar, 1),
          fill..color = workspaceSecondary,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_VersionBars old) =>
      old.origin != origin ||
      old.span != span ||
      old.ticks != ticks ||
      old.maximum != maximum ||
      !listEquals(old.data, data) ||
      !mapEquals(old.colors, colors);
}

int _total(NetworkVersionDay day) =>
    day.counts.values.fold(0, (sum, count) => sum + math.max(0, count));

int _tickStep(int maximum) {
  final estimate = (maximum / 5).ceil();
  var power = 1;
  while (estimate > 10 * power) {
    power *= 10;
  }
  return [
    1,
    2,
    5,
    10,
  ].map((step) => step * power).firstWhere((step) => step >= estimate);
}

Color _versionColor(int index) => HSLColor.fromAHSL(
  1,
  (index * 137.508 + 205) % 360,
  .73,
  index.isEven ? .66 : .56,
).toColor();
