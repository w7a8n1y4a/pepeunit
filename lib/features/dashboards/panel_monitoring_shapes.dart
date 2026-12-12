part of 'panel_visualization.dart';

class _CategoryBars extends StatelessWidget {
  const _CategoryBars(this.series, this.language);

  final List<_PlotSeries> series;
  final String language;

  @override
  Widget build(BuildContext context) {
    final values = [
      for (final source in series)
        if (source.points.last.value case final num value) (source, value),
    ];
    final maximum = values.fold<num>(1, (max, row) => math.max(max, row.$2));
    return ListView.separated(
      itemCount: values.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final (source, value) = values[index];
        final label = dashboardNumberLabel(value, language: language);
        return Row(
          spacing: 10,
          children: [
            Expanded(
              flex: 3,
              child: Tooltip(
                message: source.name,
                child: Text(source.name, overflow: TextOverflow.ellipsis),
              ),
            ),
            Expanded(
              flex: 6,
              child: LinearProgressIndicator(
                value: (value / maximum).clamp(0, 1),
                minHeight: 9,
                borderRadius: BorderRadius.circular(3),
                color: source.color,
                semanticsLabel: source.name,
                semanticsValue: label,
              ),
            ),
            SizedBox(width: 38, child: Text(label, textAlign: TextAlign.end)),
          ],
        );
      },
    );
  }
}

class _SeriesHeatmap extends StatefulWidget {
  const _SeriesHeatmap(this.series, this.language);

  final List<_PlotSeries> series;
  final String language;

  @override
  State<_SeriesHeatmap> createState() => _SeriesHeatmapState();
}

class _SeriesHeatmapState extends State<_SeriesHeatmap> {
  late var _samples = _HeatmapSamples(widget.series);
  final _selected = ValueNotifier<({int row, int bucket})?>(null);

  @override
  void didUpdateWidget(_SeriesHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.series, widget.series)) {
      _samples = _HeatmapSamples(widget.series);
    }
  }

  @override
  void dispose() {
    _selected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final times = _samples.times;
      final axisWidth = math.min(constraints.maxWidth * .31, 130.0);
      final plotWidth = constraints.maxWidth - axisWidth;
      final columns = (plotWidth / 8).floor().clamp(1, times.length);
      final stride = (times.length / columns).ceil();
      final labelSize = DefaultTextStyle.of(context).style.fontSize ?? 14;
      final rowHeight = math.max(
        18.0,
        MediaQuery.textScalerOf(context).scale(labelSize) * 1.25,
      );
      return Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (_) {
                    _selected.value = null;
                    return false;
                  },
                  child: ListView.builder(
                    itemCount: widget.series.length,
                    itemExtent: rowHeight + 3,
                    scrollCacheExtent: ScrollCacheExtent.pixels(rowHeight * 2),
                    itemBuilder: (context, index) {
                      final source = widget.series[index];
                      final values = _samples.row(index, stride);
                      void select(double x) {
                        if (x >= 0 && x < plotWidth) {
                          final bucket = (x * values.length / plotWidth)
                              .floor()
                              .clamp(0, values.length - 1);
                          _selected.value = (row: index, bucket: bucket);
                        }
                      }

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: axisWidth,
                              child: Tooltip(
                                message: source.name,
                                child: Text(
                                  source.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            Expanded(
                              child: MouseRegion(
                                onHover: (event) =>
                                    select(event.localPosition.dx),
                                onExit: (_) {
                                  if (_selected.value?.row == index) {
                                    _selected.value = null;
                                  }
                                },
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapUp: (details) =>
                                      select(details.localPosition.dx),
                                  child: CustomPaint(
                                    size: const Size.fromHeight(18),
                                    painter: _HeatmapRowPainter(
                                      values,
                                      _samples.maximum,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final time in [times.first, times.last])
                    Text(
                      _localTimestamp(time),
                      style: const TextStyle(fontSize: 10),
                    ),
                ],
              ),
            ],
          ),
          ValueListenableBuilder(
            valueListenable: _selected,
            builder: (context, cell, _) {
              if (cell == null || cell.row >= widget.series.length) {
                return const SizedBox.shrink();
              }
              final values = _samples.row(cell.row, stride);
              if (cell.bucket >= values.length) return const SizedBox.shrink();
              final source = widget.series[cell.row];
              final first = cell.bucket * stride;
              final last = math.min(first + stride, times.length) - 1;
              final date = first == last
                  ? _localTimestamp(times[first])
                  : '${_localTimestamp(times[first])} – ${_localTimestamp(times[last])}';
              final value = values[cell.bucket];
              final sample = value == null
                  ? localized(widget.language, 'Нет данных', 'No data')
                  : dashboardNumberLabel(
                      value,
                      language: widget.language,
                      unit: source.unit,
                    );
              return PositionedDirectional(
                end: 8,
                top: 8,
                child: _PlotTooltip(
                  text: '${source.name}\n$date\n$sample',
                  maxWidth: math.max(30, constraints.maxWidth - 18),
                ),
              );
            },
          ),
        ],
      );
    },
  );
}

class _HeatmapSamples {
  _HeatmapSamples(this.series) {
    final timestamps = <DateTime>{};
    for (final source in series) {
      for (final point in source.points) {
        timestamps.add(point.time);
        if (point.value case final num value when value.isFinite) {
          maximum = math.max(maximum, value);
        }
      }
    }
    times = timestamps.toList()..sort();
    _timeIndex = {for (final (index, time) in times.indexed) time: index};
  }

  final List<_PlotSeries> series;
  late final List<DateTime> times;
  late final Map<DateTime, int> _timeIndex;
  final _rows = <int, List<num?>>{};
  var _stride = 0;
  num maximum = 1;

  List<num?> row(int index, int stride) {
    if (_stride != stride) {
      _stride = stride;
      _rows.clear();
    }
    return _rows.putIfAbsent(index, () => _buckets(series[index], stride));
  }

  List<num?> _buckets(_PlotSeries source, int stride) {
    final count = (times.length + stride - 1) ~/ stride;
    final values = List<num?>.filled(count, null);
    for (final point in source.points) {
      if (point.value case final num value when value.isFinite) {
        final index = _timeIndex[point.time]! ~/ stride;
        final previous = values[index];
        if (previous == null || value > previous) values[index] = value;
      }
    }
    return values;
  }
}

class _HeatmapRowPainter extends CustomPainter {
  const _HeatmapRowPainter(this.values, this.maximum);

  final List<num?> values;
  final num maximum;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / values.length;
    final gap = math.min(1.0, width * .25);
    final paint = Paint();
    for (final (index, value) in values.indexed) {
      paint.color = value == null
          ? workspaceBorder
          : _seriesColors.first.withValues(
              alpha: .13 + .87 * (value / maximum).clamp(0, 1),
            );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(index * width, 0, width - gap, size.height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HeatmapRowPainter oldDelegate) =>
      values != oldDelegate.values || maximum != oldDelegate.maximum;
}
