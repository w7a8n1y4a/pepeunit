import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/contract.dart';
import '../../federation/directory.dart';
import '../../locale/languages.dart';
import '../paged_search.dart';
import '../units/unit_connection.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_dialog.dart';
import '../workspace/workspace_page.dart';
import 'contract_panel.dart';

class LinksPage extends StatelessWidget {
  const LinksPage({this.topic, this.status, super.key});

  final String? topic, status;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final title = t('Связи', 'Links');
    if (!model.signedIn || !model.federationApiAvailable) {
      return WorkspacePage(
        title: title,
        primaryAction: !model.signedIn
            ? null
            : CatalogButton(
                label: t('Создать связь', 'Create link'),
                icon: Icons.add,
                hint: 'topic-link-add',
                primary: true,
                onPressed: () => showUnitConnection(context),
              ),
        child: Text(
          !model.signedIn
              ? model.notSignedIn
              : t(
                  'На инстансах 1.6 существующие связи доступны в карточке топика.',
                  'On 1.6 instances, existing links are listed on the topic card.',
                ),
        ),
      );
    }
    return _Links(
      key: ValueKey((model.target?.url, model.target?.userUuid, topic, status)),
      topic: topic,
      pending: status == 'Pending',
    );
  }
}

class _Links extends StatefulWidget {
  const _Links({required this.topic, required this.pending, super.key});

  final String? topic;
  final bool pending;

  @override
  State<_Links> createState() => _LinksState();
}

enum _View { all, internal, external, pending }

class _LinksState extends State<_Links> with PagedSearch<_Links> {
  late _View _view = widget.pending ? _View.pending : _View.all;
  List<Connection> _rows = const [];
  Map<String, String> _names = const {};
  int _count = 0;
  bool _saving = false;

  bool get _busy => loading || _saving;
  String get _language => AppScope.of(context).vault.language;
  String _t(String ru, String en) => localized(_language, ru, en);

  @override
  int scopeOf(_Links widget) => 0;

  @override
  Future<VoidCallback> fetch(AppModel model) async {
    final page = await model.connections(
      limit: model.cappedLimit(catalogPageSize),
      offset: offset,
      topic: widget.topic,
      type: switch (_view) {
        _View.internal => 'Internal',
        _View.external => 'External',
        _ => null,
      },
      status: _view == _View.pending ? 'Pending' : null,
    );
    final local = {
      for (final link in page.rows) ...[
        if (!link.external || !link.incoming) link.outputUnit,
        if (!link.external || link.incoming) link.inputUnit,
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
                    SelectableText('${_t('Выход', 'Output')} · ${link.output}'),
                    SelectableText('${_t('Вход', 'Input')} · ${link.input}'),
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
        offset = (offset - model.cappedLimit(catalogPageSize)).clamp(0, offset);
      }
      await load();
    } catch (error) {
      if (mounted) setState(() => failure = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final limit = model.cappedLimit(catalogPageSize);
    return CatalogPage(
      title: _t('Связи', 'Links'),
      language: _language,
      busy: _busy,
      failure: failure,
      retry: load,
      actions: [
        CatalogButton(
          label: _t('Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'links-refresh',
          onPressed: _busy ? null : load,
        ),
      ],
      primaryAction: CatalogButton(
        label: _t('Создать связь', 'Create link'),
        icon: Icons.add,
        hint: 'topic-link-add',
        primary: true,
        onPressed: _busy
            ? null
            : () async {
                if (!await showUnitConnection(context) || !context.mounted) {
                  return;
                }
                if (widget.topic != null) {
                  context.go('/links');
                } else {
                  _view = _View.all;
                  retune();
                }
              },
      ),
      pagination: CatalogPagination(
        language: _language,
        count: _count,
        limit: limit,
        offset: offset,
        busy: _busy,
        onStep: (direction) =>
            step(direction, limit: limit, count: _count, capacity: limit),
      ),
      beforeResults: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (view, label) in [
            (_View.all, _t('Все', 'All')),
            (_View.internal, _t('Внутренние', 'Internal')),
            (_View.external, _t('Внешние', 'External')),
            (_View.pending, _t('Предложения', 'Proposals')),
          ])
            CatalogButton(
              label: label,
              selected: _view == view,
              hint: 'link-type',
              onPressed: _saving
                  ? null
                  : () {
                      _view = view;
                      _rows = const [];
                      _count = 0;
                      retune();
                    },
            ),
          if (widget.topic case final topic?)
            CatalogButton(
              label: shortFingerprint(topic),
              icon: Icons.close,
              hint: 'clear-topic',
              onPressed: _saving ? null : () => context.go('/links'),
            ),
        ],
      ),
      emptyLabel: _view == _View.pending
          ? _t('Нет предложений', 'No proposals')
          : _t('Нет связей', 'No links'),
      results: _rows.isEmpty
          ? null
          : Column(
              spacing: 10,
              children: [for (final link in _rows) _row(model, link)],
            ),
    );
  }

  Widget _row(AppModel model, Connection link) {
    final contract = link.contract;
    final remote = link.incoming ? contract?.output : contract?.input;
    final peer = model.federationPeers
        .where((p) => p.keyHash == remote?.instance)
        .firstOrNull;
    final label = [
      link.external ? _t('Внешняя', 'External') : _t('Внутренняя', 'Internal'),
      if (contract != null)
        link.incoming
            ? _t('Входящая', 'Incoming')
            : _t('Исходящая', 'Outgoing'),
    ].join(' · ');
    final active = !link.external || model.federationEnabled;
    Widget endpoint(bool input) {
      final local = !link.external || input == link.incoming;
      final unit = input ? link.inputUnit : link.outputUnit;
      final io = input ? link.input : link.output;
      final name = local
          ? _names[unit] ?? shortFingerprint(unit)
          : peer?.label ?? shortFingerprint(remote!.instance);
      return CatalogButton(
        label: '$name · ${shortFingerprint(io)}',
        hint: local ? 'link-topic' : 'federation-peer',
        icon: input ? Icons.login : Icons.logout,
        onPressed: local
            ? () => context.push('/units/$unit/io/$io')
            : peer == null
            ? null
            : () => context.push('/peers/view/${peer.uuid}'),
      );
    }

    return WorkspaceSurface(
      key: ValueKey('connection:${link.uuid}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(label),
              WorkspaceStatusText(
                label: link.pending
                    ? _t('Ожидает подписи', 'Awaiting signature')
                    : _t('Активна', 'Active'),
                tone: link.pending
                    ? WorkspaceStatusTone.neutral
                    : WorkspaceStatusTone.success,
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [endpoint(false), endpoint(true)],
          ),
          if (link.error case final error?)
            CatalogError(language: _language, error: error),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (link.canAccept && active)
                CatalogButton(
                  label: _t('Проверить и принять', 'Review and accept'),
                  hint: 'accept-link',
                  icon: Icons.draw_outlined,
                  primary: true,
                  onPressed: _busy ? null : () => _act(link, 'accept'),
                )
              else if (contract != null)
                CatalogButton(
                  label: _t('Контракт', 'Contract'),
                  hint: 'view-contract',
                  icon: Icons.article_outlined,
                  onPressed: _busy ? null : () => _act(link, 'view'),
                ),
              if (link.canSend && active)
                CatalogButton(
                  label: _t('Отправить повторно', 'Resend'),
                  hint: 'resend-link',
                  icon: Icons.send_outlined,
                  onPressed: _busy ? null : () => _act(link, 'send'),
                ),
              CatalogButton(
                label: link.canAccept
                    ? _t('Отклонить', 'Decline')
                    : _t('Удалить', 'Delete'),
                icon: Icons.link_off,
                hint: 'topic-link-remove',
                danger: true,
                onPressed: _busy ? null : () => _act(link, 'remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
