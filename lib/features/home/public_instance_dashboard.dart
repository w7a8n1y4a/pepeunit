import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../instances/dashboard.dart';
import '../workspace/catalog_page.dart';
import '../workspace/instance_statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'network_device_history.dart';
import 'network_instances_table.dart';
import 'network_version_history.dart';

class PublicInstanceDashboardContent extends StatefulWidget {
  const PublicInstanceDashboardContent({required this.url, super.key});

  final String url;

  @override
  State<PublicInstanceDashboardContent> createState() =>
      _PublicInstanceDashboardContentState();
}

class _PublicInstanceDashboardContentState
    extends State<PublicInstanceDashboardContent> {
  Future<PublicInstanceDashboard>? _dashboard;
  Future<List<NetworkVersionDay>?>? _versions;
  Future<List<NetworkDeviceHour>?>? _devices;

  static const _loading = WorkspaceSurface(
    padding: EdgeInsets.all(16),
    child: LinearProgressIndicator(),
  );

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        FutureBuilder(
          future: _dashboard ??= model.publicInstanceDashboard(widget.url),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return CatalogError(
                language: language,
                error: '${snapshot.error}',
                retry: () => setState(() => _dashboard = null),
              );
            }
            final dashboard = snapshot.data;
            if (dashboard == null) return _loading;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                InstanceStatisticsStrip(
                  id: 'home-network',
                  language: language,
                  activeInstances: dashboard.statistics.activeInstances,
                  repositories: dashboard.statistics.repositories,
                  devices: dashboard.statistics.devices,
                  connectionsPercent: dashboard.statistics.connectionsPercent,
                  users: dashboard.statistics.users,
                  favoriteRepositories: true,
                ),
                NetworkInstancesTable(
                  language: language,
                  currentUrl: widget.url,
                  peers: dashboard.instances,
                  open: model.openExternal,
                ),
              ],
            );
          },
        ),
        FutureBuilder(
          future: _devices ??= model.publicInstanceDevices(widget.url),
          builder: (context, snapshot) =>
              snapshot.connectionState == ConnectionState.done
              ? NetworkDeviceHistory(language: language, history: snapshot.data)
              : _loading,
        ),
        FutureBuilder(
          future: _versions ??= model.publicInstanceVersions(widget.url),
          builder: (context, snapshot) =>
              snapshot.connectionState == ConnectionState.done
              ? NetworkVersionHistory(
                  language: language,
                  history: snapshot.data,
                )
              : _loading,
        ),
      ],
    );
  }
}
