import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/dashboard.dart';
import '../../instances/instance.dart';
import '../../library/updates.dart' show compareVersions;
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_row_avatar.dart';

class NetworkInstancesTable extends StatefulWidget {
  const NetworkInstancesTable({
    required this.language,
    required this.currentUrl,
    required this.avatarRefresh,
    required this.peers,
    required this.trustByUrl,
    required this.open,
    super.key,
  });

  final String language;
  final String? currentUrl;
  final int avatarRefresh;
  final List<PublicDashboardPeer> peers;
  final Map<String, String> trustByUrl;
  final ValueChanged<String> open;

  @override
  State<NetworkInstancesTable> createState() => _NetworkInstancesTableState();
}

enum _Column {
  domain(186, 218, ('Домен', 'Domain')),
  up(66, 78, ('Доступен', 'Is Up'), shortLabels: ('Онлайн', 'Is Up')),
  flags(64, 64, ('Флаги', 'Flags')),
  users(66, 122, ('Пользователи', 'Users'), shortLabels: ('Люди', 'Users')),
  version(66, 78, ('Версия', 'Version')),
  repositories(
    53,
    110,
    ('Репозитории', 'Repositories'),
    shortLabels: ('Репо', 'Repos'),
  ),
  devices(
    70,
    112,
    ('Публичные аппараты', 'Public units'),
    shortLabels: ('Публ. апп.', 'Pub. units'),
  ),
  lastChecked(
    84,
    143,
    ('Последняя проверка', 'Last Checked'),
    shortLabels: ('Проверка', 'Checked'),
  ),
  firstSeen(84, 95, ('Добавлен', 'First Seen'));

  const _Column(
    this.compactWidth,
    this.fullWidth,
    this.labels, {
    this.shortLabels,
  });

  final double compactWidth;
  final double fullWidth;
  final (String, String) labels;
  final (String, String)? shortLabels;
}

const _flagNames = [
  ('pu_ff_datapipe_enable', 'DataPipe', 'DataPipe'),
  ('pu_ff_federation_enable', 'Федерация', 'Federation'),
  ('pu_ff_notification_enable', 'Уведомления', 'Notifications'),
  ('pu_ff_telegram_bot_enable', 'Телеграм бот', 'Telegram Bot'),
];

typedef _PeerRow = ({PublicDashboardPeer peer, Uri? site});

class _NetworkInstancesTableState extends State<NetworkInstancesTable> {
  static const _visibleRows = 15;
  static const _fontSize = 16.0;
  static const _lineHeight = 1.2;
  static const _verticalGutter = 10.0;
  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  var _sort = _Column.users;
  var _ascending = false;
  final _requestedAvatars = <String>{};
  final _pendingAvatars = <String>{};
  bool _avatarLoadScheduled = false;
  late List<_PeerRow> _rows = _readRows();

  List<_PeerRow> _readRows() => [
    for (final peer in widget.peers) (peer: peer, site: instanceSite(peer.url)),
  ]..sort(_comparePeers);

  @override
  void didUpdateWidget(NetworkInstancesTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.peers, widget.peers)) _rows = _readRows();
    if (oldWidget.avatarRefresh != widget.avatarRefresh) {
      _requestedAvatars.clear();
    }
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  void _queueAvatar(AppModel model, String url) {
    if (model.iconOf(url) != null || !_requestedAvatars.add(url)) return;
    _pendingAvatars.add(url);
    if (_avatarLoadScheduled) return;
    _avatarLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadAvatars(model));
    });
  }

  Future<void> _loadAvatars(AppModel model) async {
    while (mounted && _pendingAvatars.isNotEmpty) {
      final urls = _pendingAvatars.toList();
      _pendingAvatars.clear();
      await model.loadNetworkAvatars(urls);
    }
    _avatarLoadScheduled = false;
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    String t(String ru, String en) => localized(language, ru, en);
    final current = widget.currentUrl;
    return DetailSection(
      key: const ValueKey('network-instances-table'),
      title: t('Сеть инстансов', 'Instance network'),
      child: _rows.isEmpty
          ? Text(t('Нет данных об инстансах', 'No instance data'))
          : _table(_rows, current, language),
    );
  }

  Widget _table(List<_PeerRow> peers, String? current, String language) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final scrollRows = peers.length > _visibleRows;
          final gutter = scrollRows ? _verticalGutter : 0.0;
          final availableWidth = math.max(0.0, constraints.maxWidth - gutter);
          final scaledFontSize = MediaQuery.textScalerOf(context)
              .scale(_fontSize);
          final scale = math.max(1.0, scaledFontSize / _fontSize);
          final fullWidth = _Column.values.fold<double>(
            0,
            (sum, column) => sum + column.fullWidth * scale,
          );
          final compact = availableWidth < fullWidth;
          double baseWidth(_Column column) =>
              (compact ? column.compactWidth : column.fullWidth) * scale;
          final minimumWidth = _Column.values.fold<double>(
            0,
            (sum, column) => sum + baseWidth(column),
          );
          final spareWidth = math.max(0.0, availableWidth - minimumWidth);
          double width(_Column column) =>
              baseWidth(column) +
              switch (column) {
                _Column.domain => spareWidth * .7,
                _Column.lastChecked || _Column.firstSeen => spareWidth * .15,
                _ => 0,
              };
          final rowHeight = math.max(
            44.0,
            scaledFontSize * _lineHeight * (compact ? 2 : 1) + 6,
          );
          final headingHeight = math.max(
            40.0,
            scaledFontSize * _lineHeight * 2 + 6,
          );
          final widths = _Column.values.map(width).toList();
          Widget rowAt(int index) =>
              _row(peers[index], current, widths, rowHeight);
          Widget table = SizedBox(
            width: minimumWidth + spareWidth,
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                fontSize: _fontSize,
                height: _lineHeight,
                fontWeight: FontWeight.w400,
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: headingHeight,
                    child: DecoratedBox(
                      decoration: _rowDivider,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final column in _Column.values)
                            _column(
                              column,
                              widths[column.index],
                              language,
                              compact: compact,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (scrollRows)
                    SizedBox(
                      height: rowHeight * _visibleRows,
                      child: ListView.builder(
                        key: const ValueKey('network-instance-rows'),
                        controller: _vertical,
                        primary: false,
                        padding: EdgeInsets.zero,
                        itemExtent: rowHeight,
                        itemCount: peers.length,
                        itemBuilder: (context, index) => rowAt(index),
                      ),
                    )
                  else
                    for (var index = 0; index < peers.length; index++)
                      rowAt(index),
                ],
              ),
            ),
          );
          if (availableWidth < minimumWidth) {
            table = RawScrollbar(
              key: const ValueKey('network-horizontal-scrollbar'),
              controller: _horizontal,
              thumbVisibility: true,
              thickness: 5,
              radius: const Radius.circular(3),
              thumbColor: workspaceSecondary.withValues(alpha: .7),
              crossAxisMargin: 2,
              scrollbarOrientation: ScrollbarOrientation.bottom,
              padding: EdgeInsets.zero,
              notificationPredicate: (notification) =>
                  notification.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 12),
                child: table,
              ),
            );
          }
          if (scrollRows) {
            table = RawScrollbar(
              key: const ValueKey('network-vertical-scrollbar'),
              controller: _vertical,
              thumbVisibility: true,
              interactive: true,
              thickness: 6,
              radius: const Radius.circular(3),
              thumbColor: workspaceSecondary,
              crossAxisMargin: 2,
              scrollbarOrientation: ScrollbarOrientation.right,
              padding: EdgeInsets.only(top: headingHeight),
              notificationPredicate: (notification) =>
                  notification.metrics.axis == Axis.vertical,
              child: Padding(
                padding: EdgeInsets.only(right: gutter),
                child: table,
              ),
            );
          }
          return ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: Material(type: MaterialType.transparency, child: table),
          );
        },
      );

  static const _rowDivider = BoxDecoration(
    border: Border(bottom: BorderSide(color: workspaceBorder)),
  );

  Widget _column(
    _Column column,
    double width,
    String language, {
    required bool compact,
  }) {
    final (ru, en) = column.labels;
    final (shortRu, shortEn) = compact
        ? column.shortLabels ?? column.labels
        : column.labels;
    final label = localized(language, ru, en);
    final visible = localized(language, shortRu, shortEn);
    final sorted = _sort == column;
    Widget content = Row(
      spacing: 3,
      children: [
        Flexible(
          child: Text(
            visible,
            textAlign: TextAlign.start,
            maxLines: column == _Column.users ? 1 : 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (sorted)
          Icon(
            _ascending ? Icons.arrow_upward : Icons.arrow_downward,
            size: 14,
          ),
      ],
    );
    content = _cell(width, content);
    if (column != _Column.flags) {
      content = InkWell(
        onTap: () {
          if (_vertical.hasClients) _vertical.jumpTo(0);
          setState(() {
            _ascending = !sorted || !_ascending;
            _sort = column;
            _rows.sort(_comparePeers);
          });
        },
        child: content,
      );
    }
    if (visible != label) content = Tooltip(message: label, child: content);
    return Semantics(
      key: ValueKey('network-column:${column.name}'),
      header: true,
      value: sorted
          ? _ascending
                ? localized(language, 'По возрастанию', 'Ascending')
                : localized(language, 'По убыванию', 'Descending')
          : null,
      child: content,
    );
  }

  Widget _cell(double width, Widget child) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Align(alignment: AlignmentDirectional.centerStart, child: child),
    ),
  );

  Widget _row(
    _PeerRow row,
    String? current,
    List<double> widths,
    double height,
  ) {
    final language = widget.language;
    final (:peer, :site) = row;
    final domain = site?.authority ?? peer.url;
    final url = site == null ? peer.url : canonicalInstanceUrl(peer.url);
    final selected = url == current;
    final trust = widget.trustByUrl[url];
    final model = AppScope.of(context);
    if (site != null) _queueAvatar(model, url);
    Text value(Object? value, {Color? color, int lines = 1}) => Text(
      value?.toString() ?? '—',
      textAlign: TextAlign.start,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color),
    );
    String t(String ru, String en) => localized(language, ru, en);
    final cells = [
      Semantics(
        key: ValueKey('open:${peer.url}'),
        label: [
          domain,
          if (selected) t('Избранный инстанс', 'Favorite instance'),
          if (trust != null && trust != 'Trust') trustLabel(language, trust),
        ].join(' · '),
        excludeSemantics: true,
        child: Row(
          spacing: 8,
          children: [
            NetworkRowAvatar(
              image: model.iconOf(url),
              icon: 'assets/icons/objects/instance.svg',
              size: 24,
            ),
            Expanded(child: value(domain, color: selected ? addColor : null)),
          ],
        ),
      ),
      switch (peer.isUp) {
        true => value(t('Да', 'Yes'), color: addColor),
        false => value(t('Нет', 'No'), color: errorColor),
        null => value(null, color: workspaceSecondary),
      },
      _flags(peer.flags, language),
      value(peer.users),
      value(peer.version),
      value(peer.repositories),
      value(peer.devices),
      value(_date(peer.lastCheckedAt, withTime: true), lines: 2),
      value(_date(peer.firstSeenAt)),
    ];
    final open = site == null ? null : () => widget.open(url);
    final values = Row(
      children: [
        for (final (index, cell) in cells.indexed) _cell(widths[index], cell),
      ],
    );
    return SizedBox(
      key: ValueKey('network-row:${peer.url}'),
      height: height,
      child: DecoratedBox(
        decoration: _rowDivider,
        child: open == null
            ? values
            : HintTarget(
                id: 'open',
                title: domain,
                color: selected ? addColor : hexMuted,
                preferHintOnText: true,
                child: Semantics(
                  link: true,
                  onTap: open,
                  child: InkWell(
                    onTap: open,
                    excludeFromSemantics: true,
                    child: values,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _flags(Map<String, bool> flags, String language) {
    final slotWidth = MediaQuery.textScalerOf(context).scale(12);
    final entries = [
      for (final (key, ru, en) in _flagNames)
        (label: localized(language, ru, en), value: flags[key]),
    ];
    final description = entries
        .map((entry) {
          final state = switch (entry.value) {
            true => localized(language, 'включён', 'enabled'),
            false => localized(language, 'выключен', 'disabled'),
            null => localized(language, 'нет данных', 'unknown'),
          };
          return '${entry.label} · $state';
        })
        .join('\n');
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: Semantics(
        label: description,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            for (final entry in entries)
              SizedBox(
                width: slotWidth,
                child: Text(
                  switch (entry.value) {
                    true => 'T',
                    false => 'F',
                    null => '—',
                  },
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    color: switch (entry.value) {
                      true => addColor,
                      false => errorColor,
                      null => workspaceSecondary,
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  int _comparePeers(_PeerRow leftRow, _PeerRow rightRow) {
    final left = leftRow.peer;
    final right = rightRow.peer;
    int compareDomains() => (leftRow.site?.authority ?? left.url).compareTo(
      rightRow.site?.authority ?? right.url,
    );
    final order = switch (_sort) {
      _Column.domain => _ascending ? compareDomains() : -compareDomains(),
      _Column.up => _compare(_upRank(left.isUp), _upRank(right.isUp)),
      _Column.users => _compare(left.users, right.users),
      _Column.version => _compare(
        left.version,
        right.version,
        compare: (a, b) => compareVersions(a, b) ?? a.compareTo(b),
      ),
      _Column.repositories => _compare(left.repositories, right.repositories),
      _Column.devices => _compare(left.devices, right.devices),
      _Column.lastChecked => _compare(left.lastCheckedAt, right.lastCheckedAt),
      _Column.firstSeen => _compare(left.firstSeenAt, right.firstSeenAt),
      _Column.flags => 0,
    };
    if (order != 0) return order;
    final domain = compareDomains();
    return domain == 0 ? left.url.compareTo(right.url) : domain;
  }

  int _compare<T extends Comparable<T>>(
    T? left,
    T? right, {
    int Function(T, T)? compare,
  }) {
    if (left == null) return right == null ? 0 : 1;
    if (right == null) return -1;
    final order = compare == null
        ? left.compareTo(right)
        : compare(left, right);
    return _ascending ? order : -order;
  }
}

int? _upRank(bool? up) => switch (up) {
  true => 1,
  false => 0,
  null => null,
};

String? _date(DateTime? value, {bool withTime = false}) {
  if (value == null) return null;
  final local = value.toLocal();
  String pad(int part) => part.toString().padLeft(2, '0');
  final date = '${pad(local.day)}.${pad(local.month)}.${local.year}';
  return withTime ? '$date ${pad(local.hour)}:${pad(local.minute)}' : date;
}
