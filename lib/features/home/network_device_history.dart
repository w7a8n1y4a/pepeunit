import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

class NetworkDeviceHistory extends StatefulWidget {
  const NetworkDeviceHistory({
    required this.language,
    required this.history,
    this.now,
    super.key,
  });

  final String language;
  final List<NetworkDeviceHour>? history;
  final DateTime? now;

  @override
  State<NetworkDeviceHistory> createState() => _NetworkDeviceHistoryState();
}

class _NetworkDeviceHistoryState extends State<NetworkDeviceHistory> {
  static const _visibleHours = 24;
  static const _axisFontSize = 13.0;
  static const _axisStyle = TextStyle(
    color: workspaceSecondary,
    fontSize: _axisFontSize,
    height: 1.2,
  );

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final counts = {
      for (final sample in history ?? const <NetworkDeviceHour>[])
        if (sample.count >= 0)
          sample.timestamp.millisecondsSinceEpoch ~/
                  Duration.millisecondsPerHour:
              sample.count,
    };
    return DetailSection(
      title: _text('Публичные аппараты по часам', 'Public devices by hour'),
      child: counts.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                history == null
                    ? _text(
                        'История числа аппаратов недоступна',
                        'Device history unavailable',
                      )
                    : _text(
                        'История числа аппаратов пока пуста',
                        'No device history yet',
                      ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: workspaceSecondary),
              ),
            )
          : _plot(context, counts),
    );
  }

  Widget _plot(BuildContext context, Map<int, int> counts) {
    final currentHour =
        (widget.now ?? DateTime.now()).millisecondsSinceEpoch ~/
        Duration.millisecondsPerHour;
    final latest = counts.keys.fold(currentHour, math.max);
    final earliest = counts.keys.fold(latest - _visibleHours + 1, math.min);
    final span = latest - earliest + 1;
    final peak = counts.values.fold(1, math.max);
    final step = _countStep(peak);
    final tickCount = (peak / step).ceil();
    final maximum = step * tickCount;
    final font = MediaQuery.textScalerOf(context).scale(_axisFontSize);
    final labelHeight = font * 1.4;
    final gutter = maximum.toString().length * font * .7 + 12;
    final labelWidth = font * 5.4;
    final color = Theme.of(context).colorScheme.primary;
    final scrollBehavior = ScrollConfiguration.of(context);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = math.max(0.0, bounds.maxWidth - gutter);
        final inset = math.min(labelWidth / 2, width / 5);
        final hourWidth = (width - 2 * inset) / _visibleHours;
        final plotTop = labelHeight / 2;
        final plotHeight = (bounds.maxWidth * .22).clamp(145.0, 250.0);
        final plotBottom = plotTop + plotHeight;
        final chartHeight = plotBottom + labelHeight * 2 + 15;
        final tickHours = const [1, 2, 3, 4, 6, 8, 12, 24].firstWhere(
          (interval) => hourWidth * interval >= labelWidth + 5,
          orElse: () => 24,
        );
        return SizedBox(
          height: chartHeight,
          child: Stack(
            children: [
              for (var tick = 0; tick <= tickCount; tick++) ...[
                Positioned(
                  top: plotBottom - plotHeight * tick / tickCount,
                  left: gutter,
                  right: 0,
                  height: 1,
                  child: const ColoredBox(color: workspaceBorder),
                ),
                Positioned(
                  top:
                      plotBottom -
                      plotHeight * tick / tickCount -
                      labelHeight / 2,
                  left: 0,
                  width: gutter - 8,
                  height: labelHeight,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('${tick * step}', style: _axisStyle),
                  ),
                ),
              ],
              Positioned.fill(
                left: gutter,
                child: ScrollConfiguration(
                  behavior: scrollBehavior.copyWith(
                    scrollbars: false,
                    dragDevices: {
                      ...scrollBehavior.dragDevices,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: span > _visibleHours,
                    scrollbarOrientation: ScrollbarOrientation.bottom,
                    child: ListView.builder(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      itemCount: span,
                      itemExtent: hourWidth,
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      scrollCacheExtent: ScrollCacheExtent.pixels(
                        hourWidth * 2,
                      ),
                      itemBuilder: (context, index) {
                        final hour = latest - index;
                        final count = counts[hour];
                        final time = DateTime.fromMillisecondsSinceEpoch(
                          hour * Duration.millisecondsPerHour,
                          isUtc: true,
                        );
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (count != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                top: plotTop,
                                height: plotHeight,
                                child: Tooltip(
                                  message:
                                      '${_date(time, full: true)} ${_time(time)} UTC\n'
                                      '${_text('Аппаратов', 'Devices')} · $count',
                                  triggerMode: TooltipTriggerMode.tap,
                                  textAlign: TextAlign.start,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: SizedBox(
                                      width: math.min(30, hourWidth * .8),
                                      height: count == 0
                                          ? 1
                                          : plotHeight * count / maximum,
                                      child: ColoredBox(color: color),
                                    ),
                                  ),
                                ),
                              ),
                            if (index % tickHours == 0)
                              Positioned(
                                left: (hourWidth - labelWidth) / 2,
                                top: plotBottom + 5,
                                width: labelWidth,
                                child: Text(
                                  '${_date(time)}\n${_time(time)}',
                                  textAlign: TextAlign.center,
                                  style: _axisStyle,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _text(String ru, String en) => localized(widget.language, ru, en);

  String _date(DateTime time, {bool full = false}) {
    final day = _pad(time.day);
    final month = _pad(time.month);
    return widget.language == 'en'
        ? '$month/$day${full ? '/${time.year}' : ''}'
        : '$day.$month${full ? '.${time.year}' : ''}';
  }

  String _time(DateTime time) => '${_pad(time.hour)}:00';

  String _pad(int part) => part.toString().padLeft(2, '0');
}

int _countStep(int maximum) {
  final estimate = (maximum / 5).ceil();
  var power = 1;
  while (estimate > 10 * power) {
    power *= 10;
  }
  return const [
    1,
    2,
    5,
    10,
  ].map((step) => step * power).firstWhere((step) => step >= estimate);
}
