import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../locale/time_zones.dart';
import '../billing/balance.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'identifier_card.dart';

class ProfileOverview extends StatefulWidget {
  const ProfileOverview({
    required this.downloadKey,
    required this.publicKeyHash,
    super.key,
  });

  final Widget downloadKey;
  final String? publicKeyHash;

  @override
  State<ProfileOverview> createState() => _ProfileOverviewState();
}

typedef _Counts = ({int? units, int? repos, int? links});

class _ProfileOverviewState extends State<ProfileOverview> {
  Future<_Counts>? _counts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppScope.of(context);
      if (model.currentBillingAccount == null &&
          model.target?.userUuid != null) {
        unawaited(model.refreshBalance());
      }
    });
  }

  void _refresh() {
    final model = AppScope.of(context);
    model.syncDashboardTotal(refresh: true);
    unawaited(model.refreshBalance());
    setState(() => _counts = null);
  }

  // One unavailable endpoint should not hide the other figures.
  Future<T?> _read<T>(Future<T> Function() fetch) async {
    try {
      return await fetch();
    } on Exception {
      return null;
    }
  }

  Future<_Counts> _load(AppModel model) async {
    final (units, repos, links) = await (
      _read(() async => (await model.unitOverview()).total),
      _read(model.profileRepositoryCount),
      model.federationApiAvailable
          ? _read(
              () async => (await model.connections(
                offset: 0,
                limit: 0,
                status: 'Active',
              )).count,
            )
          : Future<int?>.value(),
    ).wait;
    return (units: units, repos: repos, links: links);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _overview);

  Widget _overview(BuildContext context, BoxConstraints bounds) {
    final model = AppScope.of(context);
    final target = model.target;
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final online =
        target != null &&
        target.signedIn &&
        target.userUuid?.isNotEmpty == true;
    final host = target == null ? null : instanceHost(target.url);
    final account = online ? model.currentBillingAccount : null;
    final hash = widget.publicKeyHash;
    final inline =
        bounds.maxWidth >= 32 + layoutTextScalerOf(context).scale(17) * 24;
    final identifiers = [
      if (hash != null)
        WorkspaceSurface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              IdentifierCard(
                value: hash,
                kind: IdentifierKind.publicKeyHash,
                label: t('Хэш публичного ключа', 'Public key hash'),
              ),
              if (!inline) widget.downloadKey,
            ],
          ),
        ),
      if (account?.address case final address?)
        WorkspaceSurface(
          padding: const EdgeInsets.all(16),
          child: IdentifierCard(
            value: address,
            kind: IdentifierKind.wallet,
            label: t('Кошелёк Ethereum · $host', 'Ethereum wallet · $host'),
          ),
        ),
    ];
    return Column(
      key: const ValueKey('profile-overview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _IdentitySummary(inline ? widget.downloadKey : null),
        if (!inline && hash == null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: widget.downloadKey,
          ),
        if (account != null) BalanceCards(account),
        if (identifiers.isNotEmpty)
          if (identifiers.length == 1 ||
              bounds.maxWidth < 540 * workspaceLabelScale(context))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: identifiers,
            )
          else
            IntrinsicHeight(
              child: Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in identifiers) Expanded(child: item),
                ],
              ),
            ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('Мои данные', 'My data'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    host == null
                        ? t(
                            'Избранный инстанс не выбран',
                            'No favorite instance selected',
                          )
                        : !online
                        ? t('Нет сессии на $host', 'Not signed in to $host')
                        : [
                            host,
                            if (target.role case final role?)
                              roleLabel(language, role),
                          ].join(' · '),
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                ],
              ),
            ),
            if (online)
              CatalogButton(
                label: t('Обновить статистику', 'Refresh statistics'),
                icon: Icons.refresh,
                iconOnly: true,
                hint: 'profile-refresh',
                onPressed: _refresh,
              ),
          ],
        ),
        FutureBuilder(
          future: online ? _counts ??= _load(model) : null,
          builder: (context, state) {
            final loading = state.connectionState == ConnectionState.waiting;
            final result = state.data;
            final incomplete =
                online &&
                !loading &&
                (result?.units == null ||
                    result?.repos == null ||
                    (model.federationApiAvailable && result?.links == null));
            String number(int? count) =>
                target == null ? '0' : count?.toString() ?? '—';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (loading) const LinearProgressIndicator(minHeight: 2),
                WorkspaceStatisticsStrip(
                  id: 'profile',
                  tiles: [
                    for (final (id, label, value, color) in [
                      (
                        'units',
                        t('Аппараты', 'Units'),
                        result?.units,
                        const Color(0xFFFF86BC),
                      ),
                      (
                        'links',
                        t('Активные связи', 'Active links'),
                        result?.links,
                        const Color(0xFF68DBC8),
                      ),
                      (
                        'repos',
                        t('Репозитории', 'Repositories'),
                        result?.repos,
                        const Color(0xFFC19AFF),
                      ),
                      if (model.dataPipeEnabled)
                        (
                          'dashboards',
                          t('Панели', 'Dashboards'),
                          online ? model.dashboardTotal : null,
                          const Color(0xFF8FCAFF),
                        ),
                    ])
                      StatisticsTile(
                        id: id,
                        label: label,
                        value: number(value),
                        color: color,
                      ),
                  ],
                ),
                if (incomplete)
                  Text(
                    t(
                      'Часть статистики недоступна. Попробуйте обновить данные.',
                      'Some statistics are unavailable. Try refreshing.',
                    ),
                    style: const TextStyle(color: workspaceSecondary),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _IdentitySummary extends StatelessWidget {
  const _IdentitySummary(this.downloadKey);

  final Widget? downloadKey;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final language = vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final title = Semantics(
      header: true,
      child: Text(
        vault.login.isEmpty ? t('Логин не задан', 'No login set') : vault.login,
        style: Theme.of(context).textTheme.titleLarge,
      ),
    );
    return WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (downloadKey case final button?)
            Row(
              spacing: 12,
              children: [
                Expanded(child: title),
                button,
              ],
            )
          else
            title,
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final (icon, value) in [
                (
                  Icons.language,
                  appLanguages
                      .firstWhere((item) => item.code == language)
                      .nativeName,
                ),
                (Icons.schedule, zoneLabel(vault.timeZone, language)),
                (Icons.text_fields, fontFamily(vault.font)),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(icon, size: 18, color: workspaceSecondary),
                    Flexible(child: Text(value)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
