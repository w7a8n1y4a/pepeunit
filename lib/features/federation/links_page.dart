import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/contract.dart';
import '../../federation/directory.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_dialog.dart';
import '../workspace/workspace_page.dart';
import 'contract_panel.dart';
import 'link_creation.dart';
import 'links_table.dart';

class LinksPage extends StatelessWidget {
  const LinksPage({this.topic, this.status, super.key});

  final String? topic, status;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final title = t('Связи', 'Links');
    if (!model.signedIn) {
      return WorkspacePage(title: title, child: Text(model.notSignedIn));
    }
    return _Links(
      key: ValueKey((
        model.target?.url,
        model.target?.userUuid,
        identityHashCode(model.target?.token),
        model.federationApiAvailable,
        model.federationDisabled,
        topic,
        status,
      )),
      topic: topic,
      pending: status == 'Pending',
      legacy: !model.federationApiAvailable,
    );
  }
}

class _Links extends StatefulWidget {
  const _Links({
    required this.topic,
    required this.pending,
    required this.legacy,
    super.key,
  });

  final String? topic;
  final bool pending, legacy;

  @override
  State<_Links> createState() => _LinksState();
}

enum _View { all, internal, external, pending }

class _LinksState extends State<_Links> with PagedSearch<_Links> {
  late _View _view = widget.pending ? _View.pending : _View.all;
  List<Connection> _rows = const [];
  Map<String, String> _names = const {};
  late bool _creating = widget.legacy;
  String _search = '';
  bool? _createdProposal;
  int get _limit => AppScope.of(context).cappedLimit(25);
  int _count = 0;
  bool _saving = false;
  bool _showFilters = false;

  bool get _busy => loading || _saving;
  String get _language => AppScope.of(context).vault.language;
  String _t(String ru, String en) => localized(_language, ru, en);

  @override
  int scopeOf(_Links widget) => 0;

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    if (widget.legacy) return () {};
    final page = await model.connections(
      search: _search.trim().isEmpty ? null : _search.trim(),
      limit: _limit,
      offset: offset,
      topic: widget.topic,
      type: switch (_view) {
        _View.internal => 'Internal',
        _View.external => 'External',
        _ => null,
      },
      status: _view == _View.pending ? 'Pending' : null,
    );
    // Older 1.7 instances return IDs only. Resolve the visible devices in one batch.
    final local = {
      for (final link in page.rows) ...[
        if (link.outputUnitName == null && (!link.external || !link.incoming))
          link.outputUnit,
        if (link.inputUnitName == null && (!link.external || link.incoming))
          link.inputUnit,
      ],
    };
    Map<String, String> names = const {};
    if (mounted && local.isNotEmpty) {
      try {
        names = await model.visibleUnitNames(local);
      } catch (_) {
        // A private or removed unit can only be shown by UUID.
      }
    }
    return () {
      _rows = page.rows;
      _names = names;
      _count = page.count;
    };
  }

  Future<void> _act(Connection link, String action) async {
    if (_busy) return;
    final model = AppScope.of(context);
    final token = model.target?.token;
    final removing = action == 'remove';
    final accepting = action == 'accept';
    final contract = link.contract;
    final title = removing
        ? link.canAccept
              ? _t('Отклонить предложение?', 'Decline proposal?')
              : _t('Удалить связь?', 'Remove link?')
        : _t('Контракт связи', 'Link contract');
    if (action != 'send') {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => WorkspaceDialog(
          title: title,
          width: 790,
          content: contract != null
              ? ContractPanel(contract: contract, language: _language)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    SelectableText(
                      '${_t('Выход', 'Output')} · ${_endpoint(link, false)}',
                    ),
                    SelectableText(
                      '${_t('Вход', 'Input')} · ${_endpoint(link, true)}',
                    ),
                  ],
                ),
          actions: [
            CatalogButton(
              label: _t('Закрыть', 'Close'),
              hint: 'button-close',
              onPressed: () => Navigator.pop(context, false),
            ),
            if (removing || accepting)
              CatalogButton(
                label: accepting
                    ? _t('Подписать и принять', 'Sign and accept')
                    : link.canAccept
                    ? _t('Отклонить', 'Decline')
                    : _t('Удалить', 'Delete'),
                hint: accepting ? 'accept-link' : 'topic-link-remove',
                danger: removing,
                primary: true,
                onPressed: () => Navigator.pop(context, true),
              ),
          ],
        ),
      );
      if (!mounted || result != true || token != model.target?.token) return;
    }
    setState(() {
      _saving = true;
      failure = null;
    });
    try {
      if (accepting) {
        await model.acceptConnection(link);
      } else if (removing) {
        await model.removeConnection(link);
      } else {
        await model.sendConnection(link);
      }
      if (!mounted) return;
      if (_rows.length == 1 &&
          (removing || accepting && _view == _View.pending)) {
        offset = (offset - _limit).clamp(0, offset);
      }
      await load();
    } catch (error) {
      if (mounted) setState(() => failure = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _endpoint(Connection link, bool input) {
    final unit = input ? link.inputUnit : link.outputUnit;
    final name = input ? link.inputUnitName : link.outputUnitName;
    final topic = input ? link.inputTopicName : link.outputTopicName;
    return '${name ?? _names[unit] ?? unit} · ${topic ?? (input ? link.input : link.output)}';
  }

  void _created(bool proposal) {
    if (widget.topic != null) {
      context.go(proposal ? '/links?status=Pending' : '/links');
      return;
    }
    setState(() {
      _creating = widget.legacy;
      _createdProposal = proposal;
      _search = '';
      _view = proposal ? _View.pending : _View.all;
      _rows = const [];
      _count = 0;
    });
    if (!widget.legacy) retune();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    List<Widget> modes(bool compact) => [
      if (!widget.legacy)
        for (final create in [false, true])
          CatalogButton(
            key: ValueKey(create ? 'links-create' : 'links-list'),
            label: create
                ? (_creating
                      ? _t('Создание', 'Create')
                      : compact
                      ? _t('Создать', 'Create')
                      : _t('Создать связь', 'Create link'))
                : _t('Список', 'List'),
            hint: create ? 'topic-link-add' : 'links-list',
            icon: create ? Icons.add : Icons.view_list_outlined,
            selected: _creating == create,
            primary: create && !_creating,
            iconOnly: compact && !create,
            onPressed: _saving
                ? null
                : () => setState(() {
                    _creating = create;
                    _createdProposal = null;
                  }),
          ),
    ];
    return WorkspacePage(
      title: _t('Связи', 'Links'),
      maxWidth: 1540,
      actions: modes(false),
      compactActions: modes(true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_createdProposal case final proposal?)
            WorkspaceStatusText(
              label: proposal
                  ? _t(
                      'Предложение отправлено. Связь ожидает второй подписи.',
                      'Proposal sent. The link is awaiting a second signature.',
                    )
                  : _t('Связь создана.', 'Link created.'),
              tone: WorkspaceStatusTone.success,
              live: true,
            ),
          if (widget.legacy)
            Text(
              _t(
                'На инстансах 1.6 существующие связи доступны в карточке топика.',
                'On 1.6 instances, existing links are listed on the topic card.',
              ),
            ),
          if (_creating)
            UnitConnection(
              model: model,
              onBusy: (busy) => setState(() => _saving = busy),
              onCreated: _created,
            )
          else ...[
            _toolbar(),
            if (_showFilters) _filters(),
            if (widget.topic case final topic?)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  label: _topicLabel(topic),
                  icon: Icons.close,
                  hint: 'clear-topic',
                  onPressed: _saving ? null : () => context.go('/links'),
                ),
              ),
            if (failure case final error?)
              CatalogError(language: _language, error: error, retry: load),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (_rows.isNotEmpty)
              LinksTable(
                rows: _rows,
                names: _names,
                onAction: _busy ? null : _act,
              )
            else if (!_busy && failure == null)
              WorkspaceSurface(
                padding: const EdgeInsets.all(20),
                child: Text(
                  _search.trim().isNotEmpty
                      ? _t(
                          'Связи с таким аппаратом не найдены.',
                          'No links found for this device.',
                        )
                      : _view == _View.pending
                      ? _t('Нет предложений', 'No proposals')
                      : _t('Нет связей', 'No links'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _topicLabel(String topic) {
    for (final row in _rows) {
      if (row.output == topic && row.outputTopicName != null) {
        return _endpoint(row, false);
      }
      if (row.input == topic && row.inputTopicName != null) {
        return _endpoint(row, true);
      }
    }
    return '${_t('Топик', 'Topic')} · ${shortFingerprint(topic)}';
  }

  Widget _filters() => WorkspaceSurface(
    padding: const EdgeInsets.all(14),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (view, label) in [
          (_View.all, _t('Все', 'All')),
          (_View.internal, _t('Внутренние', 'Internal')),
          if (!AppScope.of(context).federationDisabled)
            (_View.external, _t('Внешние', 'External')),
          (_View.pending, _t('Предложения', 'Proposals')),
        ])
          CatalogButton(
            key: ValueKey('links-filter-${view.name}'),
            label: label,
            icon: _view == view ? Icons.check : Icons.circle_outlined,
            selected: _view == view,
            hint: 'link-type',
            onPressed: _saving
                ? null
                : () {
                    if (view == _view) return;
                    _view = view;
                    _createdProposal = null;
                    _rows = const [];
                    _count = 0;
                    retune();
                  },
          ),
      ],
    ),
  );

  Widget _toolbar() {
    final limit = _limit;
    List<Widget> controls(bool compact) => [
      CatalogButton(
        key: const ValueKey('links-filters'),
        label: _t('Фильтры', 'Filters'),
        icon: Icons.tune,
        hint: 'catalog-filters',
        iconOnly: compact,
        selected: _showFilters || _view != _View.all,
        onPressed: () => setState(() => _showFilters = !_showFilters),
      ),
      CatalogButton(
        key: const ValueKey('links-refresh'),
        label: _t('Обновить', 'Refresh'),
        icon: Icons.refresh,
        hint: 'links-refresh',
        iconOnly: compact,
        onPressed: _busy ? null : load,
      ),
    ];
    final search = CatalogSearchField(
      fieldKey: const ValueKey('links-search'),
      label: _t('Поиск по названию аппарата', 'Search by device name'),
      value: _search,
      onChanged: (value) {
        _search = value;
        _createdProposal = null;
        searchLater();
      },
    );
    final pagination = CatalogPagination(
      language: _language,
      count: _count,
      limit: limit,
      offset: offset,
      busy: _busy,
      onStep: (direction) =>
          step(direction, limit: limit, count: _count, capacity: limit),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final scale = layoutTextScalerOf(context).scale(16) / 16;
        return CatalogToolbar(
          search: search,
          controls: controls(bounds.maxWidth < 720 * scale),
          compactControls: controls(true),
          pagination: pagination,
        );
      },
    );
  }
}
