import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/dashboard.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../federation/federation_directory.dart';
import '../workspace/catalog_page.dart';
import '../workspace/instance_statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_instances_table.dart';
import 'network_version_history.dart';

class NetworkSearchPage extends StatefulWidget {
  const NetworkSearchPage({required this.scope, super.key});

  final int scope;

  @override
  State<NetworkSearchPage> createState() => _NetworkSearchPageState();
}

class _NetworkSearchPageState extends State<NetworkSearchPage> {
  (String, String?, bool)? _dashboardSession;
  String? get _dashboardUrl => _dashboardSession?.$1;
  Future<PublicInstanceDashboard>? _dashboard;
  Future<List<NetworkVersionDay>?>? _versions;
  var _avatarRefresh = 0;
  bool _refreshing = false;
  var _order = const NetworkInstanceOrder.dashboard();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final session =
        target != null &&
            !model.federationDisabled &&
            model.canReadInstanceOverview(target.url)
        ? (target.url, target.userUuid, model.federationApiAvailable)
        : null;
    if (_dashboardSession != session) {
      _dashboardSession = session;
      _loadOverview(model);
      if (session?.$3 == true &&
          model.ready &&
          !model.networkBusy &&
          !model.moderationBusy) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              session == _dashboardSession &&
              !model.moderationBusy) {
            model.refreshFederation();
          }
        });
      }
    }
  }

  List<NetworkInstanceRow> _rows(
    AppModel model,
    List<PublicDashboardPeer> report,
  ) {
    final rows = <String, PublicDashboardPeer>{
      for (final url in model.visibleInstances(searched: _dashboardUrl != null))
        if (_dashboardUrl != null ||
            url.toLowerCase().contains(model.query.text.trim().toLowerCase()))
          url: PublicDashboardPeer.fromDirectory(
            url,
            peer: model.peers[url],
            portrait: model.portraitOf(url),
          ),
    };
    for (final row in report) {
      final String url;
      try {
        url = canonicalInstanceUrl(row.url);
      } on Exception {
        continue;
      }
      final trust = model.peers[url]?.trust;
      if ((trust != 'Blocking' || model.canSeeBlockedPeers) &&
          model.query.matches(url, trust)) {
        rows[url] = row;
      }
    }
    return [
      for (final entry in rows.entries)
        NetworkInstanceRow.address(
          entry.key,
          entry.value,
          favorite: entry.key == model.target?.url,
        ),
    ]..sort(_order.compare);
  }

  Future<void> _refresh(AppModel model) async {
    if (_refreshing) return;
    if (_dashboardUrl == null) {
      setState(() => _refreshing = true);
      try {
        await model.refreshKnownInstances();
      } finally {
        if (mounted) setState(() => _refreshing = false);
      }
      return;
    }
    if (model.federationApiAvailable && model.signedIn) {
      model.refreshTarget();
    }
    setState(() {
      _avatarRefresh++;
      _loadOverview(model);
    });
  }

  void _loadOverview(AppModel model) {
    final url = _dashboardUrl;
    _dashboard = url == null || model.federationApiAvailable
        ? null
        : model.publicInstanceDashboard(url);
    _versions = url == null ? null : model.publicInstanceVersions(url);
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final profileFailure = model.targetProfileFailure;
    final federation =
        model.federationApiAvailable &&
        model.signedIn &&
        !model.federationDisabled;
    String t(String ru, String en) => localized(language, ru, en);
    return FutureBuilder(
      future: _dashboard,
      builder: (context, snapshot) {
        final loading =
            _refreshing ||
            model.targetProfilePending ||
            snapshot.connectionState == ConnectionState.waiting;
        // A FutureBuilder keeps the previous instance's result when replaced.
        final ready = snapshot.connectionState == ConnectionState.done;
        final dashboard = ready ? snapshot.data : null;
        final statistics = dashboard?.statistics;
        CatalogButton addInstance({bool compact = false}) => CatalogButton(
          label: t('Добавить инстанс', 'Add instance'),
          icon: Icons.add,
          hint: 'catalog-create',
          primary: true,
          iconOnly: compact,
          onPressed: () => context.push('/peers/add'),
        );
        List<Widget> actions({bool compact = false}) => [
          CatalogButton(
            label: _dashboardUrl == null
                ? t('Обновить инстансы', 'Refresh instances')
                : t('Обновить сводку', 'Refresh overview'),
            icon: Icons.refresh,
            hint: 'refresh-overview',
            iconOnly: true,
            onPressed: loading || model.moderationBusy || model.networkBusy
                ? null
                : () => _refresh(model),
          ),
          if (model.signedIn &&
              !model.federationDisabled &&
              target?.managesPeers == true)
            CatalogButton(
              label: t('Модерация', 'Moderation'),
              icon: Icons.admin_panel_settings_outlined,
              hint: 'moderation',
              iconOnly: compact,
              onPressed: () => context.push(
                '/peers/instance?url=${Uri.encodeQueryComponent(target!.url)}'
                '&section=moderation',
              ),
            ),
        ];
        return WorkspacePage(
          title: t('Инстансы', 'Instances'),
          primaryAction: addInstance(),
          actions: actions(),
          compactActions: [
            ...actions(compact: true),
            addInstance(compact: true),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (profileFailure != null)
                CatalogError(
                  key: const ValueKey('network-profile-error'),
                  language: language,
                  error: profileFailure,
                  retry: model.refreshTarget,
                )
              else if (federation && model.federationSummary != null)
                FederationStatisticsStrip(model.federationSummary!)
              else if (statistics != null)
                InstanceStatisticsStrip(
                  id: 'network-overview',
                  language: language,
                  activeInstances: statistics.activeInstances,
                  repositories: statistics.repositories,
                  devices: statistics.devices,
                  connectionsPercent: statistics.connectionsPercent,
                  users: statistics.users,
                  favoriteRepositories: true,
                )
              else if (loading)
                const LinearProgressIndicator(minHeight: 2)
              else if (ready && snapshot.hasError)
                CatalogError(
                  language: language,
                  error: '${snapshot.error}',
                  retry: () => _refresh(model),
                ),
              if (federation)
                FederationDirectory(
                  key: ValueKey((target?.url, target?.userUuid)),
                )
              else
                CatalogPage(
                  embedded: true,
                  language: language,
                  title: t('Инстансы', 'Instances'),
                  search: CatalogSearchField(
                    label: t('Поиск по адресу', 'Search by address'),
                    value: model.query.text,
                    fieldKey: const ValueKey('network-search'),
                    onChanged: model.setSearch,
                  ),
                  filters: [
                    if (_dashboardUrl != null)
                      CatalogFilterGroup(
                        label: t('Статус доверия', 'Trust status'),
                        choices: [
                          for (final status in trustStatuses)
                            if (status != 'Blocking' ||
                                model.canSeeBlockedPeers)
                              (
                                label: trustLabel(language, status),
                                selected: model.query.trust.contains(status),
                                onTap: () => model.toggleTrust(status),
                              ),
                        ],
                      ),
                  ],
                  results: NetworkInstancesTable(
                    key: ValueKey(target?.url),
                    language: language,
                    avatarRefresh: _avatarRefresh,
                    addressesOnly: _dashboardUrl == null,
                    rows: _rows(model, dashboard?.instances ?? const []),
                    order: _order,
                    onSort: (order) => setState(() => _order = order),
                  ),
                ),
              if (_versions case final future?)
                FutureBuilder(
                  future: future,
                  builder: (context, snapshot) =>
                      snapshot.connectionState == ConnectionState.done
                      ? NetworkVersionHistory(
                          language: language,
                          history: snapshot.data,
                        )
                      : const LinearProgressIndicator(minHeight: 2),
                ),
            ],
          ),
        );
      },
    );
  }
}
