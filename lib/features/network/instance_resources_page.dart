import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/resources.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/unit_read.dart';
import '../account/error_reader.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'instance_operations.dart';

class InstanceResourcesContent extends StatefulWidget {
  const InstanceResourcesContent({required this.onLimits, super.key});

  final VoidCallback onLimits;

  @override
  State<InstanceResourcesContent> createState() =>
      _InstanceResourcesContentState();
}

class _InstanceResourcesContentState extends State<InstanceResourcesContent> {
  (String, String?)? _session;
  Future<InstanceNetworkTraffic>? _traffic;
  Future<InstanceStorageUsage>? _storage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final session = target?.signedIn == true && target?.ownsInstance == true
        ? (target!.url, target.userUuid)
        : null;
    if (session == _session) return;
    _session = session;
    _traffic = session == null ? null : model.instanceNetworkTraffic();
    _storage = session == null ? null : model.instanceStorageUsage();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (_session == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        DetailSection(
          title: localized(language, 'Месячный трафик', 'Monthly traffic'),
          child: FutureBuilder(
            key: ValueKey(_session),
            future: _traffic,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _error(language, '${snapshot.error}');
              }
              final traffic = snapshot.data;
              if (traffic == null) {
                return const LinearProgressIndicator(color: workspaceSecondary);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(
                    '${shortStamp(traffic.periodStart)} — ${shortStamp(traffic.periodEnd)} UTC',
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                  _usage(
                    language,
                    traffic.estimatedBytes,
                    traffic.limitBytes,
                    traffic.limitPercent,
                  ),
                  Text(
                    localized(
                      language,
                      'Минут с замерами: ${traffic.sampledMinutes} из ${traffic.elapsedMinutes}',
                      'Minutes sampled: ${traffic.sampledMinutes} of ${traffic.elapsedMinutes}',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        FutureBuilder(
          key: ValueKey(_session),
          future: _storage,
          builder: (context, snapshot) {
            if (snapshot.hasError) return _error(language, '${snapshot.error}');
            final storage = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                _database('PostgreSQL', language, storage?.postgres),
                _database('ClickHouse', language, storage?.clickhouse),
              ],
            );
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: InstanceAction(
            hint: 'limits',
            label: localized(language, 'Настроить лимиты', 'Edit limits'),
            onPressed: widget.onLimits,
          ),
        ),
      ],
    );
  }

  Widget _database(
    String title,
    String language,
    DatabaseStorageUsage? usage,
  ) => DetailSection(
    title: title,
    child: usage == null
        ? const LinearProgressIndicator(color: workspaceSecondary)
        : _usage(
            language,
            usage.usedBytes,
            usage.limitBytes,
            100 * usage.usedBytes / usage.limitBytes,
          ),
  );

  Widget _usage(String language, num used, num limit, num percent) {
    final remaining = byteText((limit - used).clamp(0, limit), language);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          '${byteText(used, language)} / ${byteText(limit, language)} · '
          '${percent.toStringAsFixed(1)}%',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        LinearProgressIndicator(
          value: (percent / 100).clamp(0, 1).toDouble(),
          color: percent >= 90 ? errorColor : addColor,
        ),
        Text(
          localized(language, 'Осталось $remaining', 'Remaining $remaining'),
          style: const TextStyle(color: workspaceSecondary),
        ),
      ],
    );
  }

  Widget _error(String language, String failure) => ErrorCell(
    message: describeFailure(failure, language),
    detail: LocalFailure.read(failure) == null ? failure : null,
    copyLabel: localized(language, 'Скопировать', 'Copy'),
  );
}
