import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/transactions.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'controls.dart';

class BillingHistory extends StatefulWidget {
  const BillingHistory({
    super.key,
    this.instance = false,
    this.refreshRevision = 0,
  });
  final int refreshRevision;
  final bool instance;

  @override
  State<BillingHistory> createState() => _BillingHistoryState();
}

class _BillingHistoryState extends State<BillingHistory> {
  TransactionKind _kind = TransactionKind.hours;
  TransactionOrder _order = TransactionOrder.recent;
  TransactionGroup _groupBy = TransactionGroup.none;
  BillingOperation? _group;
  int _groupOffset = 0;
  int _offset = 0;
  int _request = 0;
  String _search = '';
  Timer? _debounce;
  TransactionPage? _page;
  String? _error;
  Object? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final session = (
      model,
      target?.url,
      target?.userUuid,
      target?.token,
      target?.role,
    );
    if (session == _session) return;
    _session = session;
    _reset();
  }

  @override
  void didUpdateWidget(BillingHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.instance != widget.instance) {
      _reset();
    } else if (oldWidget.refreshRevision != widget.refreshRevision) {
      _schedule(offset: _offset);
    }
  }

  void _reset() {
    _search = '';
    _group = null;
    _groupBy = TransactionGroup.none;
    _schedule();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule({int offset = 0, bool delay = false}) {
    _debounce?.cancel();
    final request = ++_request;
    _offset = offset;
    _error = null;
    _page = null;
    if (delay) {
      _debounce = Timer(
        const Duration(milliseconds: 300),
        () => _load(request),
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(request));
    }
  }

  Future<void> _load(int request) async {
    bool active() => mounted && request == _request;
    if (!active()) return;
    final model = AppScope.of(context);
    final query = TransactionQuery(
      kind: _kind,
      instance: widget.instance,
      groupBy: _groupBy,
      group: _group?.group,
      order: _order,
      search: _search,
      offset: _offset,
      limit: model.cappedLimit(catalogPageSize),
    );
    try {
      final result = await model.billingHistory(query);
      if (active()) setState(() => _page = result);
    } catch (error) {
      if (active()) setState(() => _error = '$error');
    }
  }

  void _switch(TransactionKind kind) => setState(() {
    _kind = kind;
    _search = '';
    _group = null;
    if (_groupBy == TransactionGroup.wallet) _groupBy = TransactionGroup.none;
    _schedule();
  });

  void _setGroup(BillingOperation? row) => setState(() {
    if (row != null) _groupOffset = _offset;
    _group = row;
    _schedule(offset: row == null ? _groupOffset : 0);
  });

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final limit = model.cappedLimit(catalogPageSize);
    final deposits = _kind == TransactionKind.deposits;
    final page = _page;
    final busy = page == null && _error == null;
    final filterWidth = 200 * workspaceLabelScale(context);
    void refresh() => setState(() => _schedule(offset: _offset));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < 520 * workspaceLabelScale(context);
            return Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (kind, label, icon) in [
                        (
                          TransactionKind.hours,
                          t('Списания', 'Debits'),
                          Icons.arrow_outward,
                        ),
                        (
                          TransactionKind.deposits,
                          t('Пополнения', 'Deposits'),
                          Icons.south_west,
                        ),
                        (
                          TransactionKind.bonuses,
                          t('Бонусы', 'Bonuses'),
                          Icons.redeem_outlined,
                        ),
                      ])
                        CatalogButton(
                          label: label,
                          icon: compact ? null : icon,
                          padding: compact
                              ? const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                )
                              : null,
                          hint: 'transaction-history',
                          selected: _kind == kind,
                          onPressed: () => _switch(kind),
                        ),
                    ],
                  ),
                ),
                if (!widget.instance)
                  CatalogButton(
                    label: t('Обновить историю', 'Refresh history'),
                    iconOnly: true,
                    icon: Icons.refresh,
                    hint: 'transaction-history',
                    onPressed: busy ? null : refresh,
                  ),
              ],
            );
          },
        ),
        CatalogPage(
          embedded: true,
          language: language,
          title: t('История операций', 'Transactions'),
          search: CatalogSearchField(
            label: switch ((deposits, widget.instance)) {
              (true, true) => t(
                'Хеш, адрес, пользователь',
                'Hash, address, user',
              ),
              (true, false) => t('Хеш, адрес, блок', 'Hash, address, block'),
              (false, true) => t('Пользователь, дата, wei', 'User, date, wei'),
              (false, false) => t(
                'Дата UTC, сумма в wei',
                'UTC date, amount in wei',
              ),
            },
            value: _search,
            onChanged: (value) => setState(() {
              _search = value;
              _groupOffset = 0;
              _schedule(delay: value.isNotEmpty);
            }),
          ),
          filters: [
            SizedBox(
              width: filterWidth,
              child: WorkspaceSelect<TransactionOrder>(
                label: t('Сортировка', 'Sort'),
                value: _order,
                options: [
                  WorkspaceSelectOption(
                    TransactionOrder.recent,
                    t('Сначала новые', 'Newest first'),
                  ),
                  WorkspaceSelectOption(
                    TransactionOrder.oldest,
                    t('Сначала старые', 'Oldest first'),
                  ),
                  WorkspaceSelectOption(
                    TransactionOrder.largest,
                    t('Сумма ↓', 'Amount ↓'),
                  ),
                  WorkspaceSelectOption(
                    TransactionOrder.smallest,
                    t('Сумма ↑', 'Amount ↑'),
                  ),
                ],
                onChanged: (value) => setState(() {
                  _order = value;
                  _groupOffset = 0;
                  _schedule();
                }),
              ),
            ),
            SizedBox(
              width: filterWidth,
              child: WorkspaceSelect<TransactionGroup>(
                label: t('Группировка', 'Grouping'),
                value: _groupBy,
                options: [
                  WorkspaceSelectOption(
                    TransactionGroup.none,
                    t('Без группировки', 'Ungrouped'),
                  ),
                  WorkspaceSelectOption(
                    TransactionGroup.day,
                    t('По дням UTC', 'By day (UTC)'),
                  ),
                  if (widget.instance)
                    WorkspaceSelectOption(
                      TransactionGroup.user,
                      t('По пользователям', 'By user'),
                    ),
                  if (widget.instance && deposits)
                    WorkspaceSelectOption(
                      TransactionGroup.wallet,
                      t('По кошелькам', 'By wallet'),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _groupBy = value;
                  _group = null;
                  _schedule();
                }),
              ),
            ),
          ],
          pagination: CatalogPagination(
            language: language,
            offset: _offset,
            limit: limit,
            count: page?.count ?? 0,
            busy: busy,
            onStep: (step) =>
                setState(() => _schedule(offset: _offset + step * limit)),
          ),
          beforeResults: _group == null
              ? null
              : Row(
                  spacing: 12,
                  children: [
                    CatalogButton(
                      label: t('К группам', 'Back to groups'),
                      iconOnly: true,
                      icon: Icons.arrow_back,
                      hint: 'transaction-history',
                      onPressed: () => _setGroup(null),
                    ),
                    Expanded(
                      child: SelectableText(
                        _groupLabel(_group!, _groupBy, language),
                      ),
                    ),
                  ],
                ),
          busy: busy,
          failure: _error,
          retry: refresh,
          emptyLabel: t('Нет операций', 'No transactions'),
          results: page == null || page.rows.isEmpty
              ? null
              : _table(page.rows, language),
        ),
      ],
    );
  }

  Widget _table(List<BillingOperation> rows, String language) {
    String t(String ru, String en) => localized(language, ru, en);
    Widget heading(String label) => Semantics(header: true, child: Text(label));
    final grouped = rows.first.group != null;
    final deposits = _kind == TransactionKind.deposits;
    final title = switch (grouped ? _groupBy : TransactionGroup.none) {
      TransactionGroup.none => t('Дата', 'Date'),
      TransactionGroup.day => t('День UTC', 'Day (UTC)'),
      TransactionGroup.user => t('Пользователь', 'User'),
      TransactionGroup.wallet => t('Кошелёк', 'Wallet'),
    };
    final details = [
      if (grouped) heading(t('Операций', 'Transactions')),
      if (!grouped && widget.instance) heading(t('Пользователь', 'User')),
      if (!grouped && deposits)
        heading(
          widget.instance
              ? t('Отправитель', 'From')
              : t('Транзакция', 'Transaction'),
        ),
    ];
    return WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide =
                bounds.maxWidth >=
                (440 + details.length * 120) * workspaceLabelScale(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  DefaultTextStyle.merge(
                    style: workspaceTableHeading,
                    child: _line(
                      title: heading(title),
                      details: details,
                      amount: heading(t('Сумма', 'Amount')),
                      arrow: const SizedBox(width: 18),
                      wide: true,
                    ),
                  ),
                for (final (index, row) in rows.indexed) ...[
                  if (wide || index > 0)
                    const Divider(height: 1, color: workspaceBorder),
                  _OperationRow(
                    key: ObjectKey(row),
                    row: row,
                    kind: _kind,
                    instance: widget.instance,
                    grouping: _groupBy,
                    wide: wide,
                    open: () => _setGroup(row),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

String _groupLabel(
  BillingOperation row,
  TransactionGroup group,
  String language,
) => group == TransactionGroup.user
    ? row.userLabel ?? localized(language, 'Без привязки', 'Unassigned')
    : row.group!;

Widget _line({
  required Widget title,
  required List<Widget> details,
  required Widget amount,
  required Widget arrow,
  required bool wide,
}) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  child: Row(
    spacing: 12,
    children: [
      if (wide) ...[
        Expanded(flex: 4, child: title),
        for (final detail in details) Expanded(flex: 3, child: detail),
        Expanded(
          flex: 4,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: amount,
          ),
        ),
      ] else
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [title, amount],
              ),
              if (details.length == 2)
                WorkspaceTableDetails(
                  detail: details.first,
                  status: details.last,
                )
              else if (details.isNotEmpty)
                details.first,
            ],
          ),
        ),
      arrow,
    ],
  ),
);

class _OperationRow extends StatefulWidget {
  const _OperationRow({
    required this.row,
    required this.kind,
    required this.instance,
    required this.grouping,
    required this.open,
    required this.wide,
    super.key,
  });

  final BillingOperation row;
  final TransactionKind kind;
  final bool instance;
  final TransactionGroup grouping;
  final VoidCallback open;
  final bool wide;

  @override
  State<_OperationRow> createState() => _OperationRowState();
}

class _OperationRowState extends State<_OperationRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final unit = vault.billingUnit;
    String t(String ru, String en) => localized(vault.language, ru, en);
    final row = widget.row;
    final grouped = row.group != null;
    final debit = widget.kind == TransactionKind.hours || row.amount.isNegative;
    final sign = row.amount == BigInt.zero ? '' : (debit ? '− ' : '+ ');
    final label = grouped
        ? _groupLabel(row, widget.grouping, vault.language)
        : billingDate(row.time);
    final title = Text(
      grouped && widget.grouping == TransactionGroup.wallet
          ? compactReference(label)
          : label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: workspaceTableTitle,
    );
    final linkedColor = Theme.of(context).colorScheme.primary;
    Widget user(Widget name) => row.user == null
        ? name
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(Icons.person_outline, size: 18, color: linkedColor),
              Flexible(child: name),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: grouped ? null : _expanded,
          child: InkWell(
            key: switch (row) {
              BillingOperation(debit: final charge?) => ValueKey(charge.hour),
              BillingOperation(deposit: final transfer?) => ValueKey((
                transfer.chain,
                transfer.hash,
              )),
              _ => null,
            },
            onTap: grouped
                ? widget.open
                : () => setState(() => _expanded = !_expanded),
            child: _line(
              wide: widget.wide,
              title: grouped && widget.grouping == TransactionGroup.user
                  ? user(title)
                  : title,
              details: [
                if (grouped)
                  WorkspaceStatusText(
                    label: widget.wide
                        ? '${row.count}'
                        : t(
                            'Операций · ${row.count}',
                            'Transactions · ${row.count}',
                          ),
                    compact: true,
                  ),
                if (!grouped && widget.instance)
                  user(
                    Text(
                      row.userLabel ?? t('Без привязки', 'Unassigned'),
                      style: TextStyle(
                        color: row.user == null
                            ? workspaceSecondary
                            : linkedColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (row.deposit case final transfer?)
                  WorkspaceStatusText(
                    label: compactReference(
                      widget.instance ? transfer.sender : transfer.hash,
                    ),
                    compact: true,
                  ),
              ],
              amount: Tooltip(
                message: unit.amount(row.amount),
                child: WorkspaceStatusText(
                  label: '$sign${displayAmount(row.amount.abs(), unit)}',
                  tone: debit
                      ? WorkspaceStatusTone.warning
                      : WorkspaceStatusTone.success,
                  compact: true,
                ),
              ),
              arrow: Icon(
                grouped
                    ? Icons.chevron_right
                    : _expanded
                    ? Icons.expand_less
                    : Icons.expand_more,
                size: 18,
                color: workspaceSecondary,
              ),
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 5,
              children: [
                BillingLine(t('Сумма', 'Amount'), unit.amount(row.amount)),
                if (widget.instance && row.user != null) ...[
                  BillingLine(t('Пользователь', 'User'), row.userLabel!),
                  BillingLine('UUID', row.user!),
                  if (row.keyHash case final hash?)
                    BillingLine(t('Хеш ключа', 'Key hash'), hash),
                ],
                if (row.debit case final charge?) ...[
                  BillingLine(
                    t('С бонусного', 'Bonus debit'),
                    unit.amount(charge.bonus),
                  ),
                  BillingLine(
                    t('С основного', 'Main debit'),
                    unit.amount(charge.main),
                  ),
                  BillingLine(
                    t('Сообщения с учётом веса', 'Weighted messages'),
                    '${charge.messages}',
                  ),
                  BillingLine(
                    t('Хранение, МиБ', 'Storage, MiB'),
                    SizeUnit.mib.format(charge.bytes),
                  ),
                  BillingLine(
                    t('До ограничений', 'Before limits'),
                    unit.amount(charge.calculated),
                  ),
                  BillingLine(
                    t('Лимит за сутки', 'Daily limit'),
                    unit.amount(charge.limit),
                  ),
                ],
                if (row.deposit case final deposit?) ...[
                  BillingLine(
                    t('Хеш транзакции', 'Transaction hash'),
                    deposit.hash,
                  ),
                  BillingLine(t('Отправитель', 'From'), deposit.sender),
                  BillingLine(t('Получатель', 'To'), deposit.recipient),
                  BillingLine(t('Сеть', 'Chain ID'), deposit.chain),
                  BillingLine(t('Номер блока', 'Block number'), deposit.block),
                  BillingLine(t('Хеш блока', 'Block hash'), deposit.blockHash),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
