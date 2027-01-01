import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import '../../navigation/sections.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'network_chrome.dart';
import 'network_row_avatar.dart';

part 'network_instance_card.dart';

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

  bool get isRate => this == messages || this == storage || this == bonus;
  String rateLabel(String language) => switch (this) {
    messages => localized(language, '3 600 сообщ.', '3,600 msgs'),
    storage => localized(language, '1 ГБ·ч', '1 GB·h'),
    bonus => localized(language, 'Бонус/день', 'Daily bonus'),
    _ => localized(language, labels.$1, labels.$2),
  };

  String rateTip(String language) => switch (this) {
    messages => localized(
      language,
      'Цена 3 600 локальных сообщений с учётом нагрузки за последний полный час',
      'Price of 3,600 local messages at the last full hour’s load multiplier',
    ),
    storage => localized(
      language,
      'Цена хранения 1 ГБ за час с учётом нагрузки за последний полный час',
      'Price of storing 1 GB for one hour at the last full hour’s load multiplier',
    ),
    bonus => localized(
      language,
      'Сумма, до которой каждый день пополняется бонусный баланс',
      'Amount the bonus balance is topped up to each day',
    ),
    _ => localized(language, labels.$1, labels.$2),
  };
}

final _countIcons = {
  _Column.users: 'assets/icons/objects/users.svg',
  _Column.repositories: sectionById('registry')!.icon,
  _Column.units: sectionById('units')!.icon,
};

Widget _countIcon(_Column column) => SvgPicture.asset(
  _countIcons[column]!,
  key: ValueKey('network-icon:${column.name}'),
  width: 20,
  height: 20,
  excludeFromSemantics: true,
);

List<Widget> _instanceCounts(PublicDashboardPeer data, String language) {
  return [
    for (final (column, count) in [
      (_Column.users, data.users),
      (_Column.repositories, data.repositories),
      (_Column.units, data.devices),
    ])
      if (count != null)
        Tooltip(
          message: localized(language, column.labels.$1, column.labels.$2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              _countIcon(column),
              Flexible(child: Text(count.toString())),
            ],
          ),
        ),
  ];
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
  bool? _compareRates;

  bool get _showRates => _compareRates ?? widget.order._column.isRate;

  @override
  void didUpdateWidget(NetworkInstancesTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order._column != widget.order._column) {
      _compareRates = null;
    }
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
      return KeyedSubtree(
        key: const ValueKey('network-instances-table'),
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
      final prices = <_Column>[
        if (showPrices) ...[
          _Column.messages,
          _Column.storage,
          if (showBonus) _Column.bonus,
        ],
      ];
      final columns = <_Column>[
        for (final column in baseColumns) ...[
          column,
          if (column == _Column.flags) ...prices,
        ],
      ];
      final adaptive = widget.federation || widget.addressesOnly;
      final scrollRows = peers.length > _visibleRows;
      final gutter = scrollRows ? _verticalGutter : 0.0;
      const panelPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 3);
      final listWidth = math.max(0.0, constraints.maxWidth - gutter);
      final availableWidth = widget.federation
          ? math.max(0.0, listWidth - panelPadding.horizontal)
          : listWidth;
      final scaledFontSize = MediaQuery.textScalerOf(context).scale(_fontSize);
      final scale = workspaceLabelScale(context);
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
      final summary = stacked && widget.federation;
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

      final lines = compact || showPrices ? 2 : 1;
      final rowHeight = math.max(
        44.0,
        (scaledFontSize * _lineHeight).ceilToDouble() * lines + 2,
      );
      final headingHeight = math.max(
        summary ? 54.0 : 40.0,
        scaledFontSize * _lineHeight * 2 + 6,
      );
      final tableWidth = summary
          ? availableWidth
          : stacked
          ? math.max(availableWidth, 264 * scale)
          : math.max(availableWidth, minimumWidth);
      final narrow = tableWidth < 430 * scale;
      final fields = {
        if (!narrow) ...{
          _Column.version: 62 * scale,
          _Column.flags: 66 * scale,
        },
        _Column.users: 60 * scale,
        if (!narrow) ...{
          _Column.repositories: 52 * scale,
          _Column.units: 52 * scale,
        },
      };
      final widths = summary
          ? _summaryWidths(tableWidth, prices, scale)
          : stacked
          ? {
              _Column.domain:
                  tableWidth -
                  fields.values.fold<double>(0, (sum, value) => sum + value),
              ...fields,
            }
          : {for (final column in columns) column: width(column)};
      final phone = summary && widths.isEmpty;
      final priceWidths = {
        if (stacked && (!summary || widths.isEmpty))
          for (final price in prices) price: tableWidth / prices.length,
      };
      final itemHeight = stacked ? null : rowHeight;
      Widget rowAt(int index) => _row(
        peers[index],
        widths,
        priceWidths,
        itemHeight,
        shortUnits: tableWidth < 360 * scale,
      );
      Widget table = SizedBox(
        width: phone ? listWidth : tableWidth,
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            fontSize: _fontSize,
            height: _lineHeight,
            fontWeight: FontWeight.w400,
          ),
          child: Column(
            children: [
              if (summary)
                SizedBox(
                  height: headingHeight,
                  child: _summaryHeader(columns, widths),
                )
              else
                for (final headers in [
                  widths,
                  if (priceWidths.isNotEmpty) priceWidths,
                ])
                  SizedBox(
                    height: headingHeight,
                    child: DecoratedBox(
                      decoration: _rowDivider,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in headers.entries)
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
          padding: EdgeInsets.only(
            top: headingHeight * (summary || priceWidths.isEmpty ? 1 : 2),
          ),
          notificationPredicate: (notification) =>
              notification.metrics.axis == Axis.vertical,
          child: Padding(
            padding: EdgeInsets.only(right: gutter),
            child: table,
          ),
        );
      }
      final content = ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Material(type: MaterialType.transparency, child: table),
      );
      return widget.federation && !phone
          ? WorkspaceSurface(padding: panelPadding, child: content)
          : content;
    },
  );

  static const _rowDivider = BoxDecoration(
    border: Border(bottom: BorderSide(color: workspaceBorder)),
  );

  void _sort(_Column column) {
    if (_vertical.hasClients) _vertical.jumpTo(0);
    widget.onSort(widget.order._select(column));
  }

  Map<_Column, double> _summaryWidths(
    double available,
    List<_Column> prices,
    double scale,
  ) {
    if (available < 480 * scale) return {};
    final unit = AppScope.of(context).vault.billingUnit;
    final rows = widget.rows;
    final style = DefaultTextStyle.of(context).style
        .copyWith(fontSize: _fontSize, fontWeight: FontWeight.w400);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final measured = <String, double>{};
    double measure(String value) => measured.putIfAbsent(
      value,
      () =>
          TextPainter.computeWidth(
            text: TextSpan(text: value, style: style),
            textScaler: scaler,
            textDirection: direction,
          ).ceilToDouble() +
          10,
    );
    // Measure once per distinct value on this page. All rows share the
    // resulting columns, including peers without a published rate.
    final widths = <_Column, double>{
      for (final column in _countIcons.keys) column: 46 * scale,
      for (final column in prices)
        column: math.max(
          66 * scale,
          measure(column.rateLabel(widget.language)),
        ),
    };
    double versionWidth = 56 * scale;
    for (final row in rows) {
      if (row.version case final version?) {
        versionWidth = math.max(versionWidth, measure(version));
      }
      for (final column in widths.keys) {
        final label = switch (column) {
          _Column.users => row.data.users?.toString(),
          _Column.repositories => row.data.repositories?.toString(),
          _Column.units => row.data.devices?.toString(),
          _ => _price(row.data, column)?.display(unit, showUnit: false),
        };
        if (label != null) {
          widths[column] = math.max(widths[column]!, measure(label));
        }
      }
    }
    double total(Map<_Column, double> fields) =>
        fields.values.fold(0.0, (sum, width) => sum + width);
    final left = available - total(widths);
    if (left < 191 * scale) {
      // Keep rates comparable for as long as the identity and counts fit.
      widths.removeWhere((column, _) => !column.isRate);
      if (available - total(widths) < 268 * scale) return {};
    } else {
      final meta = {
        _Column.trust: 98 * scale,
        _Column.version: versionWidth,
        _Column.flags: 60 * scale,
      };
      if (left >= total(meta) + 158 * scale) {
        return _spreadColumns(available, {...meta, ...widths}, 200 * scale);
      }
    }
    return _spreadColumns(available, widths, 257 * scale);
  }

  Map<_Column, double> _spreadColumns(
    double available,
    Map<_Column, double> widths,
    double domain,
  ) {
    if (widths.isEmpty) return {};
    final spare = available - domain - widths.values.reduce((a, b) => a + b);
    if (spare <= 0) return widths;
    return widths.map(
      (column, width) => MapEntry(column, width + spare * .6 / widths.length),
    );
  }

  Widget _summaryHeader(List<_Column> columns, Map<_Column, double> widths) {
    final language = widget.language;
    String t(String ru, String en) => localized(language, ru, en);
    final order = widget.order;
    final sort = WorkspaceSelect<_Column>(
      key: const ValueKey('network-sort'),
      label: t('Сортировка', 'Sort'),
      value: order._column,
      options: [
        for (final column in columns)
          if (column != _Column.flags)
            WorkspaceSelectOption(
              column,
              column == _Column.domain
                  ? t('Инстанс', 'Instance')
                  : t(column.labels.$1, column.labels.$2),
            ),
      ],
      onChanged: _sort,
    );
    return DecoratedBox(
      decoration: widths.isEmpty ? const BoxDecoration() : _rowDivider,
      child: Row(
        children: [
          if (widths.containsKey(_Column.trust))
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) => Row(
                  children: [
                    _column(
                      _Column.up,
                      44,
                      language,
                      compact: true,
                      summary: true,
                    ),
                    _column(
                      _Column.domain,
                      bounds.maxWidth - 44,
                      language,
                      compact: true,
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: Padding(
                padding: widths.isEmpty
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(child: _columnTip(order._column, sort)),
                    CatalogButton(
                      key: const ValueKey('network-sort-direction'),
                      label: order._ascending
                          ? t('По убыванию', 'Descending')
                          : t('По возрастанию', 'Ascending'),
                      iconOnly: true,
                      icon: order._ascending
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      onPressed: () => _sort(order._column),
                    ),
                    if (widths.isEmpty &&
                        columns.any((column) => column.isRate))
                      CatalogButton(
                        key: const ValueKey('network-rates'),
                        label: t('Тарифы', 'Rates'),
                        hint: 'federation-rates',
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        selected: _showRates,
                        onPressed: () =>
                            setState(() => _compareRates = !_showRates),
                      ),
                  ],
                ),
              ),
            ),
          for (final entry in widths.entries)
            _column(
              entry.key,
              entry.value,
              language,
              compact: true,
              summary: true,
            ),
        ],
      ),
    );
  }

  Widget _column(
    _Column column,
    double width,
    String language, {
    required bool compact,
    bool summary = false,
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
    final icon =
        summary && (_countIcons.containsKey(column) || column == _Column.up);
    final arrow = Icon(
      ascending ? Icons.arrow_upward : Icons.arrow_downward,
      size: 14,
    );
    Widget content;
    if (summary && column.isRate) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(column.rateLabel(language), maxLines: 1),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: [
              Text(
                AppScope.of(context).vault.billingUnit.symbol,
                style: const TextStyle(color: workspaceSecondary),
              ),
              if (sorted) arrow,
            ],
          ),
        ],
      );
    } else if (summary && column == _Column.version && sorted) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label, maxLines: 1), arrow],
      );
    } else {
      content = Row(
        mainAxisAlignment: summary
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        spacing: 3,
        children: [
          if (icon)
            Tooltip(
              message: label,
              child: column == _Column.up
                  ? const Icon(Icons.check_circle_outline, size: 17)
                  : _countIcon(column),
            )
          else
            Flexible(
              child: Text(
                visible,
                textAlign: summary ? TextAlign.center : TextAlign.start,
                maxLines: column == _Column.users ? 1 : 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (sorted) arrow,
        ],
      );
    }
    content = _cell(width, content);
    if (column != _Column.flags) {
      content = InkWell(onTap: () => _sort(column), child: content);
    }
    content = _columnTip(
      column,
      content,
      fallback: !icon && visible != label ? label : null,
    );
    return Semantics(
      key: ValueKey('network-column:${column.name}'),
      header: true,
      label: icon ? label : null,
      value: sorted
          ? ascending
                ? localized(language, 'По возрастанию', 'Ascending')
                : localized(language, 'По убыванию', 'Descending')
          : null,
      child: content,
    );
  }

  Widget _columnTip(_Column column, Widget content, {String? fallback}) {
    final language = widget.language;
    if (widget.order._column == _Column.trust &&
        (column == _Column.trust || column == _Column.users)) {
      content = Tooltip(
        message: localized(
          language,
          'Сначала по доверию, затем по убыванию числа пользователей',
          'By trust, then by user count, highest first',
        ),
        child: content,
      );
    } else if (column.isRate) {
      content = Tooltip(message: column.rateTip(language), child: content);
    } else if (fallback != null) {
      content = Tooltip(message: fallback, child: content);
    }
    return content;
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
    Map<_Column, double> priceWidths,
    double? height, {
    required bool shortUnits,
  }) {
    final stacked = height == null;
    final summary = stacked && widget.federation;
    final inline = summary && widths.isNotEmpty;
    final phone = summary && !inline;
    final narrow = stacked && !widths.containsKey(_Column.version);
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
    Widget availability() {
      final status = summary
          ? Icon(
              switch (row.available) {
                true => Icons.check_circle,
                false => Icons.cancel,
                null => Icons.help_outline,
              },
              size: phone ? 16 : 13,
              color: switch (row.available) {
                true => addColor,
                false => errorColor,
                null => workspaceSecondary,
              },
            )
          : switch (row.available) {
              true => value(
                narrow ? t('Онлайн', 'Online') : t('Да', 'Yes'),
                color: addColor,
              ),
              false => value(
                narrow ? t('Офлайн', 'Offline') : t('Нет', 'No'),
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

    final avatar = NetworkRowAvatar(
      image: peer == null ? model.iconOf(url) : peer.image,
      icon: 'assets/icons/objects/instance.svg',
      size: phone
          ? 32
          : stacked && !summary
          ? 20
          : 24,
    );
    final portrait = summary
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                bottom: -2,
                right: -3,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: sceneBackground,
                  ),
                  child: availability(),
                ),
              ),
            ],
          )
        : avatar;
    Widget name(Widget child) => HintTarget(
      id: widget.federation ? 'federation-peer' : 'open',
      title: domain,
      color: selected ? addColor : hexMuted,
      preferHintOnText: true,
      child: Semantics(
        key: widget.federation ? null : ValueKey('open:${data.url}'),
        label: [
          domain,
          if (selected) t('Избранный инстанс', 'Favorite instance'),
          if (summary)
            switch (row.available) {
              true => t('Онлайн', 'Online'),
              false => t('Офлайн', 'Offline'),
              null => t('Нет данных о доступности', 'Availability unknown'),
            },
          if (!widget.federation && trust != null && trust != 'Trust')
            trustLabel(language, trust),
        ].join(' · '),
        excludeSemantics: true,
        child: child,
      ),
    );
    Widget domainLink(Widget child) => widget.federation
        ? Tooltip(
            message: peer != null && !peer.local && peer.keyHash.isNotEmpty
                ? '$domain · ${shortFingerprint(peer.keyHash)}'
                : domain,
            child: name(child),
          )
        : name(child);
    late final identity = domainLink(
      Row(
        spacing: stacked && !summary ? 5 : 8,
        children: [
          portrait,
          Expanded(
            child: summary && !widths.containsKey(_Column.trust)
                ? Text(
                    domain,
                    style: workspaceTableTitle.copyWith(
                      height: 1.1,
                      color: selected ? addColor : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : value(
                    domain,
                    color: selected ? addColor : null,
                    lines: narrow && !widget.federation ? 2 : 1,
                  ),
          ),
        ],
      ),
    );

    Widget priceCell(_Column column) {
      if (data.billing == false && column != _Column.bonus) {
        return value(t('Бесплатно', 'Free'), color: addColor);
      }
      final rate = _price(data, column);
      if (rate == null && data.billing == true && column != _Column.bonus) {
        return Tooltip(
          message: t(
            'Ставка появится после первого полного расчётного часа',
            'Rate available after the first full billing hour',
          ),
          child: const Icon(
            Icons.schedule,
            size: 17,
            color: workspaceSecondary,
          ),
        );
      }
      final unit = model.vault.billingUnit;
      final label = rate?.display(unit, showUnit: !inline);
      final child = summary
          ? Text(
              label ?? '—',
              textAlign: inline ? TextAlign.center : TextAlign.end,
              semanticsLabel: inline && rate != null
                  ? rate.display(unit)
                  : null,
            )
          : value(label, lines: 2);
      return rate == null ? child : Tooltip(message: rate.amount, child: child);
    }

    Widget cell(_Column column) => switch (column) {
      _Column.domain => identity,
      _Column.trust => value(
        trust != null
            ? trustLabel(language, trust)
            : selected
            ? t('Избранный', 'Favorite')
            : summary && widths.containsKey(_Column.trust)
            ? t('Сохранён', 'Saved')
            : t('Адрес клиента', 'Saved address'),
        color: trust != null
            ? trustStatusTone(trust).color
            : selected
            ? Theme.of(context).colorScheme.primary
            : workspaceSecondary,
      ),
      _Column.up => availability(),
      _Column.flags => _flags(data.flags, language, compact: summary),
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
    late final values = Row(
      children: [
        for (final entry in widths.entries) _cell(entry.value, cell(entry.key)),
      ],
    );
    final path = peer != null
        ? '/peers/view/${peer.uuid}'
        : '/peers/instance?url=${Uri.encodeQueryComponent(url)}';
    void open() => context.push(path);
    final result = phone
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _PhoneInstanceCard(
              row: row,
              language: language,
              portrait: portrait,
              domainLink: domainLink,
              cell: cell,
              prices: priceWidths.keys,
              compareRates: _showRates && priceWidths.isNotEmpty,
              onOpen: open,
            ),
          )
        : SizedBox(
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
                  child: summary
                      ? _summaryRow(row, cell, widths)
                      : stacked
                      ? _stackedRow(
                          values,
                          row,
                          cell,
                          shortUnits,
                          narrow,
                          priceWidths,
                        )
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

  Widget _summaryRow(
    NetworkInstanceRow row,
    Widget Function(_Column) cell,
    Map<_Column, double> widths,
  ) {
    final language = widget.language;
    String t(String ru, String en) => localized(language, ru, en);
    final data = row.data;
    final meta = [
      if (row.version != null) cell(_Column.version),
      if (data.flags.isNotEmpty) cell(_Column.flags),
    ];
    final single = widths.containsKey(_Column.trust);
    final separateCounts = widths.containsKey(_Column.users);
    final counts = separateCounts
        ? const <Widget>[]
        : _instanceCounts(data, language);
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: cell(_Column.domain)),
            if (!separateCounts && meta.isNotEmpty) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 134 * workspaceLabelScale(context),
                ),
                child: Wrap(spacing: 8, children: meta),
              ),
            ],
          ],
        ),
        if (!single)
          DefaultTextStyle.merge(
            style: const TextStyle(color: workspaceSecondary),
            child: Wrap(
              alignment: separateCounts
                  ? WrapAlignment.start
                  : WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: separateCounts ? 8 : 4,
              runSpacing: 2,
              children: [
                cell(_Column.trust),
                if (separateCounts) ...meta,
                if (counts.isNotEmpty) Wrap(spacing: 6, children: counts),
              ],
            ),
          ),
      ],
    );
    final priceWidth = widths.entries
        .where((entry) => entry.key.isRate)
        .fold(0.0, (width, entry) => width + entry.value);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: identity,
              ),
            ),
            for (final entry in widths.entries)
              if (data.billing == true || !entry.key.isRate)
                SizedBox(
                  width: entry.value,
                  child: Center(
                    child: _countIcons.containsKey(entry.key)
                        ? Tooltip(
                            message: t(
                              entry.key.labels.$1,
                              entry.key.labels.$2,
                            ),
                            child: cell(entry.key),
                          )
                        : cell(entry.key),
                  ),
                ),
            if (data.billing != true && priceWidth > 0)
              SizedBox(
                width: priceWidth,
                child: Center(child: cell(_Column.messages)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stackedRow(
    Widget primary,
    NetworkInstanceRow row,
    Widget Function(_Column) cell,
    bool shortUnits,
    bool showDetails,
    Map<_Column, double> prices,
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [
          primary,
          if (row.data.billing == false)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                t('Бесплатно', 'Free'),
                style: const TextStyle(color: addColor),
              ),
            )
          else if (row.data.billing == true)
            DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 15, color: workspaceSecondary),
              child: Row(
                children: [
                  for (final entry in prices.entries)
                    _cell(
                      entry.value,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: cell(entry.key),
                      ),
                    ),
                ],
              ),
            ),
          if (showDetails && details.any((entry) => entry.$2 != null))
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

  Widget _flags(
    Map<String, bool> flags,
    String language, {
    required bool compact,
  }) {
    final slotWidth = MediaQuery.textScalerOf(context).scale(compact ? 9 : 12);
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
