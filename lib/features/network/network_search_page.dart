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
import 'network_lists_page.dart';
import 'network_version_history.dart';

class NetworkSearchPage extends StatefulWidget {
  const NetworkSearchPage({
    required this.scope,
    this.initialSettings,
    super.key,
  });

  final int scope;
  final String? initialSettings;

  @override
  State<NetworkSearchPage> createState() => _NetworkSearchPageState();
}

class _NetworkSearchPageState extends State<NetworkSearchPage> {
  late var _showSettings = _opensSettings;
  (String, String?, bool)? _dashboardSession;
  String? get _dashboardUrl => _dashboardSession?.$1;
  Future<PublicInstanceDashboard>? _dashboard;
  Future<List<NetworkVersionDay>?>? _versions;
  var _avatarRefresh = 0;

  bool get _opensSettings => switch (widget.initialSettings) {
    '1' || 'allow' || 'deny' => true,
    _ => false,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final session = target != null && model.canReadInstanceOverview(target.url)
        ? (target.url, target.userUuid, model.federationApiAvailable)
        : null;
    if (_dashboardSession != session) {
      _dashboardSession = session;
      _loadOverview(model);
    }
  }

  @override
  void didUpdateWidget(NetworkSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSettings != oldWidget.initialSettings) {
      _showSettings = _opensSettings;
    }
  }

  List<PublicDashboardPeer> _rows(
    AppModel model,
    List<PublicDashboardPeer> report,
  ) {
    final rows = <String, PublicDashboardPeer>{
      for (final url in model.visibleInstances())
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
      if (model.vault.admits(url) &&
          (trust != 'Blocking' || model.canSeeBlockedPeers) &&
          model.query.matches(url, trust)) {
        rows[url] = row;
      }
    }
    return rows.values.toList();
  }

  void _refresh(AppModel model) {
    if (_dashboardUrl == null) return;
    if (model.federationApiAvailable && model.signedIn) {
      model.refreshFederation();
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
    final federation = model.federationApiAvailable && model.signedIn;
    String t(String ru, String en) => localized(language, ru, en);
    return FutureBuilder(
      future: _dashboard,
      builder: (context, snapshot) {
        final loading =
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
          if (_dashboardUrl != null)
            CatalogButton(
              label: t('Обновить сводку', 'Refresh overview'),
              icon: Icons.refresh,
              hint: 'refresh-overview',
              iconOnly: true,
              onPressed: loading || model.moderationBusy
                  ? null
                  : () => _refresh(model),
            ),
          if (model.signedIn && target?.managesPeers == true)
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
          CatalogButton(
            label: t('Настройки поиска', 'Search settings'),
            icon: Icons.settings_outlined,
            hint: 'settings',
            iconOnly: compact,
            selected: _showSettings,
            onPressed: () => setState(() => _showSettings = !_showSettings),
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
              if (federation) ...[
                if (_showSettings)
                  NetworkSearchSettings(
                    key: ValueKey(widget.initialSettings),
                    initialDeny: switch (widget.initialSettings) {
                      'allow' => false,
                      'deny' => true,
                      _ => null,
                    },
                  ),
                FederationDirectory(
                  key: ValueKey((target?.url, target?.userUuid)),
                ),
              ] else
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
                    CatalogFilterGroup(
                      label: t('Статус доверия', 'Trust status'),
                      choices: [
                        for (final status in trustStatuses)
                          if (status != 'Blocking' || model.canSeeBlockedPeers)
                            (
                              label: trustLabel(language, status),
                              selected: model.query.trust.contains(status),
                              onTap: () => model.toggleTrust(status),
                            ),
                      ],
                    ),
                  ],
                  beforeResults: _showSettings
                      ? NetworkSearchSettings(
                          key: ValueKey(widget.initialSettings),
                          initialDeny: switch (widget.initialSettings) {
                            'allow' => false,
                            'deny' => true,
                            _ => null,
                          },
                        )
                      : null,
                  results: NetworkInstancesTable(
                    language: language,
                    currentUrl: target?.url,
                    avatarRefresh: _avatarRefresh,
                    peers: _rows(model, dashboard?.instances ?? const []),
                    trustByUrl: {
                      for (final peer in model.peers.values)
                        peer.url: peer.trust,
                    },
                    open: (url) => context.push(
                      '/peers/instance?url=${Uri.encodeQueryComponent(url)}',
                    ),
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
