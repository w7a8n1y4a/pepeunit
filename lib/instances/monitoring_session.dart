part of '../app_model.dart';

mixin _MonitoringSession on _SessionState {
  Future<List<InstanceResourceSample>> instanceResources({
    required DateTime start,
    required DateTime end,
  }) => _ownerApi.instanceResources(_token, start: start, end: end);

  bool canReadInstanceOverview(String url) {
    if (!signedIn) return false;
    if (url == target?.url) {
      return !targetProfilePending && targetProfileFailure == null;
    }
    final portrait = portraitOf(url);
    return !federationApiAvailable &&
        portrait != null &&
        !backendUsesFederationApi(portrait.version);
  }

  // The 1.6 overview endpoints are anonymous, including other instances.
  // Never send the current instance's session to another origin.
  String? _overviewToken(String url) {
    if (!canReadInstanceOverview(url)) {
      throw const LocalFailure(
        'Войдите на инстанс, чтобы увидеть статистику',
        'Sign in to this instance to see its statistics',
      );
    }
    return url == target?.url && federationApiAvailable ? _token : null;
  }

  Future<PublicInstanceDashboard> publicInstanceDashboard(String url) async =>
      _clientFor(url).publicInstanceDashboard(token: _overviewToken(url));

  Future<InstanceOverviewResources> publicInstanceResources(String url) async =>
      _clientFor(url).publicInstanceResources(token: _overviewToken(url));

  Future<List<NetworkVersionDay>?> publicInstanceVersions(String url) async =>
      _clientFor(url).publicInstanceVersions(token: _overviewToken(url));

  Future<List<NetworkDeviceHour>?> publicInstanceDevices(String url) async =>
      _clientFor(url).publicInstanceDevices(token: _overviewToken(url));

  Future<InstanceDashboard> instanceDashboard(
    String window, {
    String? group,
    Future<void>? abortTrigger,
    InstanceDashboardResponseCache? responseCache,
  }) => _staffApi.instanceDashboard(
    _token,
    window,
    group: group,
    abortTrigger: abortTrigger,
    responseCache: responseCache,
  );

  Future<InstanceDashboardLogs> instanceDashboardLogs({
    required String window,
    required String source,
    required String search,
    String? level,
    String? container,
    List<String> levels = const [],
    String? view,
    Future<void>? abortTrigger,
  }) => _ownerApi.instanceDashboardLogs(
    _token,
    window: window,
    source: source,
    search: search,
    level: level,
    container: container,
    levels: levels,
    view: view,
    abortTrigger: abortTrigger,
  );

  Future<InstanceNetworkTraffic> instanceNetworkTraffic() =>
      _ownerApi.instanceNetworkTraffic(_token);

  Future<InstanceStorageUsage> instanceStorageUsage() =>
      _ownerApi.instanceStorageUsage(_token);
}
