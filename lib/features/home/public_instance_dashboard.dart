import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../instances/dashboard.dart';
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
  Future<List<NetworkVersionDay>?>? _versions;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    return FutureBuilder(
      future: _versions ??= model.publicInstanceVersions(widget.url),
      builder: (context, snapshot) =>
          snapshot.connectionState == ConnectionState.done
          ? NetworkVersionHistory(language: language, history: snapshot.data)
          : const LinearProgressIndicator(minHeight: 2),
    );
  }
}
