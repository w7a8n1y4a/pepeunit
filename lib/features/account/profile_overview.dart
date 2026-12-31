import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../locale/time_zones.dart';
import '../billing/wallet.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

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
  Future<String?>? _wallet;

  void _refresh() {
    AppScope.of(context).syncDashboardTotal(refresh: true);
    setState(() {
      _counts = null;
      _wallet = null;
    });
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
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final target = model.target;
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final online =
        target != null &&
        target.signedIn &&
        target.userUuid?.isNotEmpty == true;
    final host = target == null ? null : instanceHost(target.url);
    return Column(
      key: const ValueKey('profile-overview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _IdentitySummary(
          widget.publicKeyHash,
          widget.downloadKey,
          online && model.balanceVisible
              ? _wallet ??= _read<String?>(
                  () async => (await model.billingAccount()).address,
                )
              : null,
          host,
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
  const _IdentitySummary(this.hash, this.downloadKey, this.wallet, this.host);

  final Future<String?>? wallet;
  final String? host;

  final String? hash;
  final Widget downloadKey;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final language = vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final hash = this.hash;
    final title = Semantics(
      header: true,
      child: Text(
        vault.login.isEmpty ? t('Логин не задан', 'No login set') : vault.login,
        style: Theme.of(context).textTheme.titleLarge,
      ),
    );
    return WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final inline =
              bounds.maxWidth >= layoutTextScalerOf(context).scale(17) * 24;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (inline)
                Row(
                  spacing: 12,
                  children: [
                    Expanded(child: title),
                    downloadKey,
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
              if (hash != null) ...[
                const Divider(height: 1, color: workspaceBorder),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            t('Хэш публичного ключа', 'Public key hash'),
                            style: const TextStyle(color: workspaceSecondary),
                          ),
                          SelectableText(
                            hash,
                            textScaler: codeTextScalerOf(context),
                            style: TextStyle(
                              fontFamily: codeFontOf(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CatalogButton(
                      key: const ValueKey('profile-copy-hash'),
                      label: t('Скопировать хэш', 'Copy hash'),
                      hint: 'profile-copy-hash',
                      icon: Icons.copy_outlined,
                      iconOnly: true,
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        String message;
                        try {
                          await Clipboard.setData(ClipboardData(text: hash));
                          message = t('Хэш скопирован', 'Hash copied');
                        } on PlatformException {
                          message = t(
                            'Не удалось скопировать хэш',
                            'Could not copy the hash',
                          );
                        }
                        if (!context.mounted) return;
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(content: Text(message)));
                      },
                    ),
                  ],
                ),
              ],
              if (wallet != null)
                FutureBuilder<String?>(
                  future: wallet,
                  builder: (_, state) {
                    final address = state.data;
                    if (state.connectionState != ConnectionState.done ||
                        address == null) {
                      return const SizedBox.shrink();
                    }
                    return WalletAddress(
                      address: address,
                      label: t(
                        'Кошелёк Ethereum · $host',
                        'Ethereum wallet · $host',
                      ),
                    );
                  },
                ),
              if (!inline)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: downloadKey,
                ),
            ],
          );
        },
      ),
    );
  }
}
