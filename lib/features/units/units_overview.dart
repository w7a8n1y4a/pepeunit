import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app_model.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import '../../units/unit.dart';
import '../../units/unit_overview.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

class UnitsOverview extends StatelessWidget {
  const UnitsOverview({
    required this.language,
    required this.overview,
    required this.loading,
    required this.failure,
    required this.onRefresh,
    required this.onOpen,
    super.key,
  });

  final String language;
  final UnitOverview? overview;
  final bool loading;
  final String? failure;
  final VoidCallback onRefresh;
  final ValueChanged<String> onOpen;

  String _t(String ru, String en) => localized(language, ru, en);

  @override
  Widget build(BuildContext context) {
    final status = overview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  _t('Мои аппараты', 'My units'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (status != null)
              Text(
                _t('Всего ${status.total}', '${status.total} total'),
                style: const TextStyle(color: workspaceSecondary),
              ),
            CatalogButton(
              hint: 'refresh-unit-overview',
              label: _t('Обновить сводку', 'Refresh overview'),
              icon: Icons.refresh,
              iconOnly: true,
              busy: loading,
              onPressed: loading ? null : onRefresh,
            ),
          ],
        ),
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: onRefresh),
        if (status != null)
          _metrics(status)
        else if (loading)
          const LinearProgressIndicator(minHeight: 2),
        if (status?.attention case final attention? when attention.isNotEmpty)
          WorkspaceSurface(
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, item) in attention.indexed) ...[
                    if (index > 0)
                      const Divider(height: 1, color: workspaceBorder),
                    BrowserTabTarget(
                      location: '/units/${Uri.encodeComponent(item.uuid)}',
                      child: InkWell(
                        onTap: () => onOpen(item.uuid),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    if (item.updateFailed)
                                      _StatusText(
                                        UnitHealthStatus.updateFailed,
                                        language,
                                      ),
                                    if (item.lowMemory)
                                      _StatusText(
                                        UnitHealthStatus.lowMemory,
                                        language,
                                      ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                color: workspaceSecondary,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _metrics(UnitOverview status) {
    final cards = [
      _UnitMetric(
        label: _t('Требуют внимания', 'Need attention'),
        count: status.needsAttention,
        total: status.total,
        icon: Icons.warning_amber_rounded,
        tone: WorkspaceStatusTone.warning,
      ),
      _UnitMetric(
        label: _statusLabel(UnitHealthStatus.updateAvailable, language),
        count: status.updatesAvailable,
        total: status.total,
        icon: Icons.system_update_alt,
        tone: WorkspaceStatusTone.pending,
      ),
      _UnitMetric(
        label: _t('Ошибки обновления', 'Update errors'),
        count: status.updateFailed,
        total: status.total,
        icon: Icons.error_outline,
        tone: WorkspaceStatusTone.error,
      ),
      _UnitMetric(
        label: _statusLabel(UnitHealthStatus.lowMemory, language),
        count: status.memoryReporting == 0 ? null : status.lowMemory,
        total: status.memoryReporting,
        icon: Icons.memory_outlined,
        tone: WorkspaceStatusTone.warning,
        hint: status.memoryReporting == 0
            ? _t('Нет данных о памяти', 'No memory reports')
            : _t(
                'Не более 10% свободно по последней телеметрии · Данные от ${status.memoryReporting} из ${status.total}',
                '10% free or less in latest telemetry · ${status.memoryReporting} of ${status.total} reporting',
              ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 8.0;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = bounds.maxWidth >= 560 * scale
            ? 4
            : bounds.maxWidth >= 255 * scale
            ? 2
            : 1;
        return Column(
          spacing: gap,
          children: [
            for (var start = 0; start < cards.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  spacing: gap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final card in cards.skip(start).take(columns))
                      Expanded(child: card),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _UnitMetric extends StatelessWidget {
  const _UnitMetric({
    required this.label,
    required this.count,
    required this.total,
    required this.icon,
    required this.tone,
    this.hint,
  });

  final String label;
  final int? count;
  final int total;
  final IconData icon;
  final WorkspaceStatusTone tone;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final color = count != null && count > 0 ? tone.color : workspaceSecondary;
    final card = WorkspaceSurface(
      color: color.withValues(alpha: .42),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, size: 18, color: color),
              Expanded(
                child: Text(
                  count?.toString() ?? '—',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: color),
                ),
              ),
            ],
          ),
          Text(label, style: const TextStyle(color: workspaceSecondary)),
          LinearProgressIndicator(
            minHeight: 2,
            value: count == null || total == 0
                ? 0
                : (count / total).clamp(0, 1),
            backgroundColor: workspaceBorder,
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ],
      ),
    );
    return hint == null ? card : Tooltip(message: hint!, child: card);
  }
}

class UnitResults extends StatelessWidget {
  const UnitResults({
    required this.units,
    required this.model,
    required this.onOpen,
    super.key,
  });

  final List<Unit> units;
  final AppModel model;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);

    return WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide =
                bounds.maxWidth >=
                690 * MediaQuery.textScalerOf(context).scale(14) / 14;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: workspaceSecondary,
                    ),
                    child: _UnitLine(
                      name: _heading(t('Аппарат', 'Unit')),
                      version: _heading(t('Версия', 'Version')),
                      visibility: _heading(t('Доступ', 'Access')),
                      status: _heading(t('Состояние', 'Status')),
                    ),
                  ),
                for (final (index, unit) in units.indexed) ...[
                  if (wide || index > 0)
                    const Divider(height: 1, color: workspaceBorder),
                  _row(context, unit, wide, language),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _heading(String label) => Semantics(header: true, child: Text(label));

  Widget _row(BuildContext context, Unit unit, bool wide, String language) {
    final health = unitHealth(unit).toList();
    final visibility = unitVisibilityLabel(language, unit.visibility);
    final version = unit.currentTag ?? unit.state?.tagName ?? '—';
    final location = '/units/${Uri.encodeComponent(unit.uuid)}';
    final fallback = SvgPicture.asset(
      'assets/icons/sections/micro.svg',
      colorFilter: const ColorFilter.mode(hexMuted, BlendMode.srcIn),
    );
    final bytes = model.cachedIcon(unit.iconUuid);
    final name = Row(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox.square(
          dimension: 28,
          child: bytes == null
              ? fallback
              : Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                unit.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (!wide)
                Text(
                  '$version · $visibility',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: workspaceSecondary),
                ),
            ],
          ),
        ),
      ],
    );
    final status = Wrap(
      spacing: 8,
      runSpacing: 3,
      children: [
        for (final value in health) _StatusText(value, language),
        if (health.isEmpty)
          const Text('—', style: TextStyle(color: workspaceSecondary)),
      ],
    );
    void open() => onOpen(unit.uuid);
    return BrowserTabTarget(
      key: ValueKey('unit:${unit.uuid}'),
      location: location,
      child: HintTarget(
        id: 'unit',
        title: unit.name,
        color: hexMuted,
        preferHintOnText: true,
        child: Semantics(
          label: unit.name,
          value: [
            version,
            visibility,
            ...health.map((item) => _statusLabel(item, language)),
          ].join(' · '),
          onTap: open,
          link: true,
          excludeSemantics: true,
          child: InkWell(
            onTap: open,
            child: wide
                ? _UnitLine(
                    name: name,
                    version: Text(version),
                    visibility: Text(visibility),
                    status: status,
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Row(
                          children: [
                            Expanded(child: name),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: workspaceSecondary,
                            ),
                          ],
                        ),
                        if (health.isNotEmpty)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 36,
                            ),
                            child: status,
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _UnitLine extends StatelessWidget {
  const _UnitLine({
    required this.name,
    required this.version,
    required this.visibility,
    required this.status,
  });

  final Widget name;
  final Widget version;
  final Widget visibility;
  final Widget status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      spacing: 12,
      children: [
        Expanded(flex: 4, child: name),
        Expanded(flex: 2, child: version),
        Expanded(flex: 2, child: visibility),
        Expanded(flex: 4, child: status),
      ],
    ),
  );
}

String _statusLabel(UnitHealthStatus status, String language) =>
    switch (status) {
      UnitHealthStatus.updateFailed => localized(
        language,
        'Ошибка обновления',
        'Update failed',
      ),
      UnitHealthStatus.lowMemory => localized(
        language,
        'Мало памяти',
        'Low memory',
      ),
      UnitHealthStatus.updating => localized(
        language,
        'Обновляется',
        'Updating',
      ),
      UnitHealthStatus.updateAvailable => localized(
        language,
        'Доступно обновление',
        'Update available',
      ),
      UnitHealthStatus.upToDate => localized(
        language,
        'Актуальная версия',
        'Up to date',
      ),
    };

class _StatusText extends StatelessWidget {
  const _StatusText(this.status, this.language);

  final UnitHealthStatus status;
  final String language;

  @override
  Widget build(BuildContext context) {
    final tone = switch (status) {
      UnitHealthStatus.updateFailed => WorkspaceStatusTone.error,
      UnitHealthStatus.lowMemory => WorkspaceStatusTone.warning,
      UnitHealthStatus.updating ||
      UnitHealthStatus.updateAvailable => WorkspaceStatusTone.pending,
      UnitHealthStatus.upToDate => WorkspaceStatusTone.success,
    };
    return Text(
      _statusLabel(status, language),
      style: TextStyle(color: tone.color),
    );
  }
}
