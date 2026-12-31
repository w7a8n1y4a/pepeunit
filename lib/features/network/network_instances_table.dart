import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../federation/directory.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/dashboard.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../library/updates.dart' show compareVersions;
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_row_avatar.dart';

class NetworkInstancesTable extends StatefulWidget {
  const NetworkInstancesTable({
    required this.language,
    required this.rows,
    required this.order,
    required this.onSort,
    this.federation = false,
    this.addressesOnly = false,
    this.avatarRefresh = 0,
    super.key,
  });

  final String language;
  final List<NetworkInstanceRow> rows;
  final NetworkInstanceOrder order;
  final ValueChanged<NetworkInstanceOrder> onSort;
  final bool federation;
  final bool addressesOnly;
  final int avatarRefresh;

  @override
  State<NetworkInstancesTable> createState() => _NetworkInstancesTableState();
}

enum _Column {
  domain(186, 218, ('Домен', 'Domain')),
  trust(108, 132, ('Доверие', 'Trust')),
  up(66, 78, ('Доступен', 'Is Up'), shortLabels: ('Онлайн', 'Is Up')),
  flags(64, 64, ('Флаги', 'Flags')),
  messages(136, 152, ('3 600 сообщений', '3,600 messages')),
  storage(136, 152, ('1 ГБ за час', '1 GB for 1 hour')),
  bonus(122, 152, ('Бонус в день', 'Daily bonus')),
  users(66, 122, ('Пользователи', 'Users'), shortLabels: ('Люди', 'Users')),
  version(66, 78, ('Версия', 'Version')),
  repositories(
    53,
    110,
    ('Репозитории', 'Repositories'),
    shortLabels: ('Репо', 'Repos'),
  ),
  units(78, 105, ('Аппараты', 'Units'), shortLabels: ('Апп.', 'Units')),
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

const _federationColumns = [
  _Column.domain,
  _Column.trust,
  _Column.up,
  _Column.version,
  _Column.flags,
  _Column.users,
  _Column.repositories,
  _Column.units,
];

const _addressColumns = [
  _Column.domain,
  _Column.version,
  _Column.flags,
  _Column.users,
  _Column.repositories,
  _Column.units,
];

const _dashboardColumns = [
  _Column.domain,
  _Column.up,
  _Column.flags,
  _Column.users,
  _Column.version,
  _Column.repositories,
  _Column.devices,
  _Column.lastChecked,
  _Column.firstSeen,
];

const _flagNames = [
  ('pu_ff_datapipe_enable', 'DataPipe', 'DataPipe'),
  ('pu_ff_federation_enable', 'Федерация', 'Federation'),
  ('pu_ff_telegram_bot_enable', 'Телеграм бот', 'Telegram Bot'),
  ('pu_ff_billing_enable', 'Биллинг', 'Billing'),
  ('pu_ff_registration_enable', 'Регистрация', 'Registration'),
];

class NetworkInstanceRow {
  NetworkInstanceRow.address(
    this.url,
    this.data, {
    required this.favorite,
    this.reached = false,
  }) : title = instanceSite(url)?.authority ?? url,
       peer = null;

  NetworkInstanceRow.fromPeer(PeerHead head)
    : peer = head,
      url = head.url,
      title = head.label,
      favorite = false,
      reached = head.connected,
      data = PublicDashboardPeer.fromDirectory(
        head.url,
        peer: head,
        portrait: head.portrait,
      );

  final String url;
  final PublicDashboardPeer data;
  final PeerHead? peer;
  final bool favorite;
  final String title;
  final bool reached;

  bool? get available => reached ? true : data.isUp;
  String? get version => data.version?.isEmpty == true ? null : data.version;

  int? get _trustRank {
    if (favorite) return federationStatuses.length + 1;
    final rank = federationStatuses.indexOf(peer?.trust ?? '');
    return rank < 0 ? null : federationStatuses.length - rank;
  }
}

/// The directory orders all matching peers before selecting the visible page.
class NetworkInstanceOrder {
  const NetworkInstanceOrder.federation() : this._(_Column.trust, false);
  const NetworkInstanceOrder.dashboard() : this._(_Column.users, false);
  const NetworkInstanceOrder._(this._column, this._ascending);

  final _Column _column;
  final bool _ascending;

  NetworkInstanceOrder _select(_Column column) => NetworkInstanceOrder._(
    column,
    column == _column
        ? !_ascending
        : column != _Column.trust &&
              column != _Column.users &&
              column != _Column.bonus,
  );

  int compare(NetworkInstanceRow a, NetworkInstanceRow b) {
    final left = a.data;
    final right = b.data;
    final domain = a.title.compareTo(b.title);
    final order = switch (_column) {
      _Column.domain => _ascending ? domain : -domain,
      _Column.trust => _compare(a._trustRank, b._trustRank),
      _Column.up => _compare(_upRank(a.available), _upRank(b.available)),
      _Column.users => _compare(left.users, right.users),
      _Column.version => _compare(
        a.version,
        b.version,
        compare: (a, b) => compareVersions(a, b) ?? a.compareTo(b),
      ),
      _Column.repositories => _compare(left.repositories, right.repositories),
      _Column.units || _Column.devices => _compare(left.devices, right.devices),
      _Column.lastChecked => _compare(left.lastCheckedAt, right.lastCheckedAt),
      _Column.firstSeen => _compare(left.firstSeenAt, right.firstSeenAt),
      _Column.flags => 0,
      _Column.messages ||
      _Column.storage ||
      _Column.bonus => _compare(_price(left, _column), _price(right, _column)),
    };
    if (order != 0) return order;
    if (_column == _Column.trust) {
      final users = _compare(left.users, right.users, ascending: false);
      if (users != 0) return users;
    }
    if (domain != 0) return domain;
    return (a.peer?.uuid ?? left.url).compareTo(b.peer?.uuid ?? right.url);
  }

  int _compare<T extends Comparable<T>>(
    T? left,
    T? right, {
    int Function(T, T)? compare,
    bool? ascending,
  }) {
    if (left == null) return right == null ? 0 : 1;
    if (right == null) return -1;
    final order = compare == null
        ? left.compareTo(right)
        : compare(left, right);
    return (ascending ?? _ascending) ? order : -order;
  }
}

PublishedRate? _price(PublicDashboardPeer peer, _Column column) {
  if (column == _Column.bonus) {
    return peer.billing == true ? peer.dailyBonus : null;
  }
  if (peer.billing == false) return PublishedRate.zero;
  return column == _Column.messages ? peer.messagePrice : peer.storagePrice;
}

class _NetworkInstancesTableState extends State<NetworkInstancesTable> {
  static const _visibleRows = 15;
  static const _fontSize = 16.0;
  static const _lineHeight = 1.2;
  static const _verticalGutter = 10.0;
  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  final _requestedAvatars = <String>{};
  final _pendingAvatars = <String>{};
  bool _avatarLoadScheduled = false;

  @override
  void didUpdateWidget(NetworkInstancesTable oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    if (widget.federation) {
      return WorkspaceSurface(
        key: const ValueKey('network-instances-table'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: _table(),
      );
    }
    return DetailSection(
      key: const ValueKey('network-instances-table'),
      title: widget.addressesOnly
          ? t('Выберите инстанс', 'Choose an instance')
          : t('Сеть инстансов', 'Instance network'),
      child: widget.rows.isEmpty
          ? Text(t('Нет данных об инстансах', 'No instance data'))
          : _table(),
    );
  }

  Widget _table() => LayoutBuilder(
    builder: (context, constraints) {
      final language = widget.language;
      final peers = widget.rows;
      final baseColumns = widget.federation
          ? _federationColumns
          : widget.addressesOnly
          ? _addressColumns
          : _dashboardColumns;
      final showPrices = peers.any((row) => row.data.billing == true);
      final showBonus = peers.any(
        (row) => _price(row.data, _Column.bonus) != null,
      );
      final columns = <_Column>[
        for (final column in baseColumns) ...[
          column,
          if (column == _Column.flags && showPrices) ...[
            _Column.messages,
            _Column.storage,
            if (showBonus) _Column.bonus,
          ],
        ],
      ];
      final adaptive = widget.federation || widget.addressesOnly;
      final scrollRows = peers.length > _visibleRows;
      final gutter = scrollRows ? _verticalGutter : 0.0;
      final availableWidth = math.max(0.0, constraints.maxWidth - gutter);
      final scaledFontSize = MediaQuery.textScalerOf(context).scale(_fontSize);
      final scale = math.max(1.0, scaledFontSize / _fontSize);
      final fullWidth = columns.fold<double>(
        0,
        (sum, column) => sum + column.fullWidth * scale,
      );
      final compact = availableWidth < fullWidth;
      double baseWidth(_Column column) =>
          (compact ? column.compactWidth : column.fullWidth) * scale;
      final minimumWidth = columns.fold<double>(
        0,
        (sum, column) => sum + baseWidth(column),
      );
      final stacked = adaptive && availableWidth < minimumWidth;
      final spareWidth = math.max(0.0, availableWidth - minimumWidth);
      double width(_Column column) {
        final share = adaptive
            ? (column == _Column.domain ? .44 : .56 / (columns.length - 1))
            : switch (column) {
                _Column.domain => .7,
                _Column.lastChecked || _Column.firstSeen => .15,
                _ => 0.0,
              };
        return baseWidth(column) + share * spareWidth;
      }

      final rowHeight = math.max(
        44.0,
        scaledFontSize * _lineHeight * (compact || showPrices ? 2 : 1) + 6,
      );
      final headingHeight = math.max(
        40.0,
        scaledFontSize * _lineHeight * 2 + 6,
      );
      final tableWidth = stacked
          ? math.max(availableWidth, 264 * scale)
          : math.max(availableWidth, minimumWidth);
      final widths = stacked
          ? {
              _Column.domain:
                  tableWidth - (widget.federation ? 154 : 60) * scale,
              if (widget.federation) _Column.trust: 94 * scale,
              _Column.users: 60 * scale,
            }
          : {for (final column in columns) column: width(column)};
      final itemHeight = stacked ? null : rowHeight;
      Widget rowAt(int index) => _row(
        peers[index],
        widths,
        itemHeight,
        shortUnits: tableWidth < 360 * scale,
      );
      Widget table = SizedBox(
        width: tableWidth,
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
                      for (final entry in widths.entries)
                        _column(
                          entry.key,
                          entry.value,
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
                    itemExtent: itemHeight,
                    itemCount: peers.length,
                    itemBuilder: (context, index) => rowAt(index),
                  ),
                )
              else
                for (var index = 0; index < peers.length; index++) rowAt(index),
            ],
          ),
        ),
      );
      if (availableWidth < tableWidth) {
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
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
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
    final labels = widget.federation && column == _Column.domain
        ? ('Инстанс', 'Instance')
        : column.labels;
    final (ru, en) = labels;
    final (shortRu, shortEn) = compact ? column.shortLabels ?? labels : labels;
    final label = localized(language, ru, en);
    final visible = localized(language, shortRu, shortEn);
    final order = widget.order;
    final grouped = order._column == _Column.trust;
    final secondary = grouped && column == _Column.users;
    final sorted = order._column == column || secondary;
    final ascending = !secondary && order._ascending;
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
          Icon(ascending ? Icons.arrow_upward : Icons.arrow_downward, size: 14),
      ],
    );
    content = _cell(width, content);
    if (column != _Column.flags) {
      content = InkWell(
        onTap: () {
          if (_vertical.hasClients) _vertical.jumpTo(0);
          widget.onSort(order._select(column));
        },
        child: content,
      );
    }
    if (grouped && sorted) {
      content = Tooltip(
        message: localized(
          language,
          'Сначала по доверию, затем по убыванию числа пользователей',
          'By trust, then by user count, highest first',
        ),
        child: content,
      );
    } else if (column == _Column.messages || column == _Column.storage) {
      content = Tooltip(
        message: column == _Column.messages
            ? localized(
                language,
                'Цена 3 600 локальных сообщений с учётом нагрузки за последний полный час',
                'Price of 3,600 local messages at the last full hour’s load multiplier',
              )
            : localized(
                language,
                'Цена хранения 1 ГБ за час с учётом нагрузки за последний полный час',
                'Price of storing 1 GB for one hour at the last full hour’s load multiplier',
              ),
        child: content,
      );
    } else if (column == _Column.bonus) {
      content = Tooltip(
        message: localized(
          language,
          'Сумма, до которой каждый день пополняется бонусный баланс',
          'Amount the bonus balance is topped up to each day',
        ),
        child: content,
      );
    } else if (visible != label) {
      content = Tooltip(message: label, child: content);
    }
    return Semantics(
      key: ValueKey('network-column:${column.name}'),
      header: true,
      value: sorted
          ? ascending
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
    NetworkInstanceRow row,
    Map<_Column, double> widths,
    double? height, {
    required bool shortUnits,
  }) {
    final stacked = height == null;
    final language = widget.language;
    final peer = row.peer;
    final data = row.data;
    final domain = row.title;
    final url = row.url;
    final selected = row.favorite;
    final model = AppScope.of(context);
    final trust = widget.federation ? peer?.trust : model.peers[url]?.trust;
    if (!widget.federation &&
        !model.targetProfilePending &&
        model.vault.recordFor(url)?.signedIn == true) {
      _queueAvatar(model, url);
    }
    Text value(Object? value, {Color? color, int lines = 1}) => Text(
      value?.toString() ?? '—',
      textAlign: TextAlign.start,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color ?? (value == null ? workspaceSecondary : null),
      ),
    );
    String t(String ru, String en) => localized(language, ru, en);
    final name = HintTarget(
      id: widget.federation ? 'federation-peer' : 'open',
      title: domain,
      color: selected ? addColor : hexMuted,
      preferHintOnText: true,
      child: Semantics(
        key: widget.federation ? null : ValueKey('open:${data.url}'),
        label: [
          domain,
          if (selected) t('Избранный инстанс', 'Favorite instance'),
          if (!widget.federation && trust != null && trust != 'Trust')
            trustLabel(language, trust),
        ].join(' · '),
        excludeSemantics: true,
        child: Row(
          spacing: stacked ? 5 : 8,
          children: [
            NetworkRowAvatar(
              image: peer == null ? model.iconOf(url) : peer.image,
              icon: 'assets/icons/objects/instance.svg',
              size: stacked ? 20 : 24,
            ),
            Expanded(
              child: value(
                domain,
                color: selected ? addColor : null,
                lines: stacked ? 2 : 1,
              ),
            ),
          ],
        ),
      ),
    );

    Widget availability() {
      final status = switch (row.available) {
        true => value(
          stacked ? t('Онлайн', 'Online') : t('Да', 'Yes'),
          color: addColor,
        ),
        false => value(
          stacked ? t('Офлайн', 'Offline') : t('Нет', 'No'),
          color: errorColor,
        ),
        null => value(null),
      };
      if (!widget.federation) return status;
      return Tooltip(
        message: peer?.connected == true
            ? t('Есть прямое соединение', 'Direct connection active')
            : switch (row.available) {
                true => t(
                  'Последний обмен прошёл успешно',
                  'Last exchange succeeded',
                ),
                false => t(
                  'Последний обмен завершился ошибкой',
                  'Last exchange failed',
                ),
                null => t('Нет данных о доступности', 'Availability unknown'),
              },
        child: status,
      );
    }

    Widget priceCell(_Column column) {
      if (data.billing == false && column != _Column.bonus) {
        return value(t('Бесплатно', 'Free'), color: addColor);
      }
      final rate = _price(data, column);
      final child = value(rate?.display(model.vault.billingUnit), lines: 2);
      return rate == null ? child : Tooltip(message: rate.amount, child: child);
    }

    Widget cell(_Column column) => switch (column) {
      _Column.domain =>
        widget.federation
            ? Tooltip(
                message: peer != null && !peer.local && peer.keyHash.isNotEmpty
                    ? '$domain · ${shortFingerprint(peer.keyHash)}'
                    : domain,
                child: name,
              )
            : name,
      _Column.trust => value(
        trust != null
            ? trustLabel(language, trust)
            : selected
            ? t('Избранный', 'Favorite')
            : t('Адрес клиента', 'Saved address'),
        color: trust != null
            ? trustStatusTone(trust).color
            : selected
            ? Theme.of(context).colorScheme.primary
            : workspaceSecondary,
      ),
      _Column.up => availability(),
      _Column.flags => _flags(data.flags, language),
      _Column.messages || _Column.storage || _Column.bonus => priceCell(column),
      _Column.users => value(data.users),
      _Column.version => value(row.version),
      _Column.repositories => value(data.repositories),
      _Column.units || _Column.devices => value(data.devices),
      _Column.lastChecked => value(
        _date(data.lastCheckedAt, withTime: true),
        lines: 2,
      ),
      _Column.firstSeen => value(_date(data.firstSeenAt)),
    };
    final values = Row(
      children: [
        for (final entry in widths.entries) _cell(entry.value, cell(entry.key)),
      ],
    );
    final path = peer != null
        ? '/peers/view/${peer.uuid}'
        : '/peers/instance?url=${Uri.encodeQueryComponent(url)}';
    void open() => context.push(path);
    final result = SizedBox(
      key: widget.federation ? null : ValueKey('network-row:${data.url}'),
      height: height,
      child: DecoratedBox(
        decoration: _rowDivider,
        child: Semantics(
          link: true,
          onTap: open,
          child: InkWell(
            onTap: open,
            excludeFromSemantics: true,
            child: stacked
                ? _stackedRow(values, row, cell, shortUnits)
                : values,
          ),
        ),
      ),
    );
    if (!widget.federation) return result;
    return BrowserTabTarget(
      key: ValueKey(peer == null ? 'open:$url' : 'peer:${peer.uuid}'),
      location: path,
      child: result,
    );
  }

  Widget _stackedRow(
    Widget primary,
    NetworkInstanceRow row,
    Widget Function(_Column) cell,
    bool shortUnits,
  ) {
    String t(String ru, String en) => localized(widget.language, ru, en);
    Widget? count(String label, num? value) =>
        value == null ? null : Text('$label $value');
    final units = shortUnits ? t('Апп.', 'Units') : t('Аппараты', 'Units');
    // Reserve each column's share even if a peer omitted its value.
    final details = <(int, Widget?)>[
      (16, row.available == null ? null : cell(_Column.up)),
      (13, row.version == null ? null : cell(_Column.version)),
      (17, row.data.flags.isEmpty ? null : cell(_Column.flags)),
      (shortUnits ? 28 : 24, count(t('Репо', 'Repos'), row.data.repositories)),
      (shortUnits ? 26 : 30, count(units, row.data.devices)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          primary,
          if (row.data.billing == false)
            Text(
              t('Бесплатно', 'Free'),
              style: const TextStyle(color: addColor),
            )
          else if (row.data.billing == true)
            _stackedPrices(row.data, cell),
          if (details.any((entry) => entry.$2 != null))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: DefaultTextStyle.merge(
                style: const TextStyle(
                  fontSize: 14,
                  letterSpacing: 0,
                  color: workspaceSecondary,
                ),
                child: Row(
                  spacing: 3,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (flex, child) in details)
                      Expanded(
                        flex: flex,
                        child: child ?? const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stackedPrices(
    PublicDashboardPeer data,
    Widget Function(_Column) cell,
  ) {
    final columns = [
      _Column.messages,
      _Column.storage,
      if (data.dailyBonus != null) _Column.bonus,
    ];
    Widget label(_Column column) => Text(
      localized(widget.language, column.labels.$1, column.labels.$2),
      style: const TextStyle(color: workspaceSecondary),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale =
            MediaQuery.textScalerOf(context).scale(_fontSize) / _fontSize;
        if (constraints.maxWidth >= columns.length * 170 * scale) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              for (final column in columns)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [label(column), cell(column)],
                  ),
                ),
            ],
          );
        }
        return Column(
          spacing: 2,
          children: [
            for (final column in columns)
              Row(
                spacing: 6,
                children: [
                  Expanded(flex: 4, child: label(column)),
                  Expanded(
                    flex: 5,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: cell(column),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _flags(Map<String, bool> flags, String language) {
    final slotWidth = MediaQuery.textScalerOf(context).scale(12);
    final entries = [
      for (final (key, ru, en) in _flagNames)
        if (key != 'pu_ff_billing_enable' &&
                key != 'pu_ff_registration_enable' ||
            flags.containsKey(key))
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
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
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
      ),
    );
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
