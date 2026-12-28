import 'dashboard.dart';

/// One completed dashboard read. Its time range and source selection belong
/// to the returned samples even while another request is in flight.
class DashboardChartData {
  DashboardChartData({
    required Iterable<DashboardPanel> tiles,
    required this.series,
    required this.timeRangeSeconds,
    required this.from,
    required this.to,
  }) : _tiles = {for (final tile in tiles) tile.uuid: tile};

  final Map<String, DashboardPanel> _tiles;
  final Map<String, List<DashboardSeries>> series;
  final int timeRangeSeconds;
  final DateTime from;
  final DateTime to;

  bool _matches(DashboardPanel tile, int? range) =>
      timeRangeSeconds == range && tile.readsSameData(_tiles[tile.uuid]);

  ({List<DashboardSeries> series, DateTime? start, DateTime? end})? forTile(
    DashboardPanel tile,
    int? range,
  ) {
    if (!_matches(tile, range)) return null;
    final samples = series[tile.uuid] ?? const <DashboardSeries>[];
    final timed = tile.usesTimeBounds(samples);
    return (
      series: samples,
      start: timed ? from : null,
      end: timed ? to : null,
    );
  }

  /// Samples with unchanged content retain their list identity after a read.
  /// Moving the window still affects plots with a time axis.
  bool _unchanged(DashboardChartData previous, String uuid) {
    final tile = _tiles[uuid];
    return tile != null &&
        previous._matches(tile, timeRangeSeconds) &&
        identical(previous.series[uuid], series[uuid]) &&
        ((previous.from == from && previous.to == to) ||
            !tile.usesTimeBounds(series[uuid]));
  }

  bool canSkipRefresh(DashboardChartData previous) =>
      identical(series, previous.series) &&
      _tiles.length == previous._tiles.length &&
      _tiles.keys.every((uuid) => _unchanged(previous, uuid));

  bool invalidates(DashboardChartData previous, String uuid) =>
      previous._tiles.containsKey(uuid) && !_unchanged(previous, uuid);
}

extension DashboardChartRequest on DashboardPanel {
  bool get readsData => pendingBindings.isEmpty && sources.isNotEmpty;

  bool readsSameData(DashboardPanel? other) =>
      other != null &&
      statistic == other.statistic &&
      matchesSources(other.sources);

  bool usesTimeBounds(List<DashboardSeries>? data) =>
      data != null &&
      data.any((series) => series.points.isNotEmpty) &&
      !const {
        'stat',
        'text',
        'table',
        'logs',
        'image',
        'gauge',
        'bargauge',
        'piechart',
        'xychart',
        'histogram',
        'trend',
      }.contains(type);
}
