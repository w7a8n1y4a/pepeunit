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

class _SeriesHeatmap extends StatelessWidget {
  const _SeriesHeatmap(this.series, this.language);

  final List<_PlotSeries> series;
  final String language;

  @override
  Widget build(BuildContext context) {
    final times = {
      for (final source in series)
        for (final point in source.points) point.time,
    }.toList()..sort();
    final maximum = series
        .expand((source) => source.points)
        .map((point) => point.value)
        .whereType<num>()
        .fold<num>(1, math.max);
    final color = _seriesColors.first;
    return LayoutBuilder(
      builder: (context, constraints) {
        final axisWidth = math.min(constraints.maxWidth * .31, 130.0);
        final cells = ((constraints.maxWidth - axisWidth) / 8).floor().clamp(
          1,
          times.length,
        );
        final stride = (times.length / cells).ceil();
        final buckets = [
          for (var index = 0; index < times.length; index += stride)
            times.skip(index).take(stride).toList(),
        ];
        return Column(
          children: [
            Expanded(
              child: ListView.separated(
                itemCount: series.length,
                separatorBuilder: (_, _) => const SizedBox(height: 3),
                itemBuilder: (context, index) {
                  final source = series[index];
                  final values = {
                    for (final point in source.points) point.time: point.value,
                  };
                  return Row(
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
                      for (final times in buckets)
                        Expanded(
                          child: _cell(times, values, maximum, source, color),
                        ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _localTimestamp(times.first),
                  style: const TextStyle(fontSize: 10),
                ),
                Text(
                  _localTimestamp(times.last),
                  style: const TextStyle(fontSize: 10),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _cell(
    List<DateTime> times,
    Map<DateTime, Object?> values,
    num maximum,
    _PlotSeries source,
    Color color,
  ) {
    final samples = [
      for (final time in times)
        if (values[time] case final num value) value,
    ];
    final value = samples.isEmpty ? null : samples.reduce(math.max);
    final sample = value == null
        ? localized(language, 'Нет данных', 'No data')
        : dashboardNumberLabel(value, language: language, unit: source.unit);
    final date = times.length == 1
        ? _localTimestamp(times.first)
        : '${_localTimestamp(times.first)} – ${_localTimestamp(times.last)}';
    return Tooltip(
      message: '${source.name}\n$date\n$sample',
      child: Container(
        height: 18,
        margin: const EdgeInsetsDirectional.only(end: 1),
        decoration: BoxDecoration(
          color: value == null
              ? workspaceBorder
              : color.withValues(
                  alpha: .13 + .87 * (value / maximum).clamp(0, 1),
                ),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
