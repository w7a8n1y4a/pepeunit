import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../instances/overview_resources.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../locale/time_zones.dart';
import '../../units/unit_overview.dart';
import '../network/instance_overview_charts.dart';
import '../units/units_overview.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

class ProfileOverview extends StatefulWidget {
  const ProfileOverview({
    required this.monitoring,
    required this.publicKeyHash,
    super.key,
  });

  final bool monitoring;
  final String? publicKeyHash;

  @override
  State<ProfileOverview> createState() => _ProfileOverviewState();
}

typedef _Counts = ({UnitOverview? units, int? repos, int? links});

class _ProfileOverviewState extends State<ProfileOverview> {
  Future<_Counts>? _counts;
  Future<InstanceOverviewResources>? _resources;

  void _refresh() {
    if (!widget.monitoring) {
      AppScope.of(context).syncDashboardTotal(refresh: true);
    }
    setState(() {
      _counts = null;
      _resources = null;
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
      _read(model.unitOverview),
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
      key: ValueKey(
        widget.monitoring ? 'profile-monitoring' : 'profile-overview',
      ),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (!widget.monitoring) _IdentitySummary(widget.publicKeyHash),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.monitoring
                        ? t('Мои аппараты', 'My units')
                        : t('Мои данные', 'My data'),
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
            final units = result?.units;
            final incomplete =
                online &&
                !loading &&
                (units == null ||
                    (!widget.monitoring &&
                        (result?.repos == null ||
                            (model.federationApiAvailable &&
                                result?.links == null))));
            String number(int? count) =>
                target == null ? '0' : count?.toString() ?? '—';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (loading) const LinearProgressIndicator(minHeight: 2),
                if (widget.monitoring) ...[
                  if (units != null)
                    UnitsOverview(
                      language: language,
                      overview: units,
                      loading: false,
                      failure: null,
                      onRefresh: _refresh,
                    ),
                  if (units?.memoryReporting case final samples?
                      when samples > 0 && units?.lowMemory != null)
                    Text(
                      t(
                        'На ${units!.lowMemory} из $samples аппаратов свободно 10% ОЗУ или флеш-памяти и меньше.',
                        '${units.lowMemory} of $samples reporting units have 10% or less RAM or flash storage free.',
                      ),
                    ),
                ] else
                  WorkspaceStatisticsStrip(
                    id: 'profile',
                    tiles: [
                      for (final (id, label, value, color) in [
                        (
                          'units',
                          t('Аппараты', 'Units'),
                          units?.total,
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
        if (widget.monitoring &&
            online &&
            model.canReadInstanceOverview(target.url)) ...[
          Text(
            t('Весь инстанс · $host', 'Entire instance · $host'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          FutureBuilder(
            future: _resources ??= model.publicInstanceResources(target.url),
            builder: (context, state) {
              if (state.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(minHeight: 2);
              }
              if (state.hasError) {
                return CatalogError(
                  language: language,
                  error: '${state.error}',
                  retry: _refresh,
                );
              }
              return InstanceOverviewCharts(
                language: language,
                resources: state.requireData,
              );
            },
          ),
        ],
      ],
    );
  }
}

class _IdentitySummary extends StatelessWidget {
  const _IdentitySummary(this.hash);

  final String? hash;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final language = vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final hash = this.hash;
    return DetailSection(
      title: vault.login.isEmpty
          ? t('Логин не задан', 'No login set')
          : vault.login,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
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
                        style: const TextStyle(
                          fontFamily: 'JetBrains Mono',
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
        ],
      ),
    );
  }
}
