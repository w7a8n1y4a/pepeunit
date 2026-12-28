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
    super.key,
  });

  final String language;
  final UnitOverview? overview;
  final bool loading;
  final String? failure;
  final VoidCallback onRefresh;

  String _t(String ru, String en) => localized(language, ru, en);

  @override
  Widget build(BuildContext context) {
    final status = overview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: onRefresh),
        if (status != null)
          _metrics(status)
        else if (loading)
          const LinearProgressIndicator(minHeight: 2),
      ],
    );
  }

  Widget _metrics(UnitOverview status) {
    final cards = [
      _UnitMetric(
        label: _t('Требуют внимания', 'Need attention'),
        count: status.statusNeedsAttention,
        total: status.total,
        icon: Icons.warning_amber_rounded,
        tone: WorkspaceStatusTone.warning,
      ),
      _UnitMetric(
        label: unitStatusLabel(UnitStatus.updateAvailable, language),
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
        label: unitStatusLabel(UnitStatus.offline, language),
        count: status.offline,
        total: status.total,
        icon: Icons.cloud_off_outlined,
        tone: WorkspaceStatusTone.warning,
      ),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 8.0;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = bounds.maxWidth >= 560 * scale
            ? cards.length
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
  });

  final String label;
  final int? count;
  final int total;
  final IconData icon;
  final WorkspaceStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final color = count != null && count > 0 ? tone.color : workspaceSecondary;
    return WorkspaceSurface(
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
                      visibility: model.federationApiAvailable
                          ? null
                          : _heading(t('Доступ', 'Access')),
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
    final visibilityColor = WorkspaceStatusTone.fromVisibility(unit.visibility)
        .color;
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
          dimension: 36,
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
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: model.federationApiAvailable
                            ? version
                            : '$version · ',
                      ),
                      if (!model.federationApiAvailable)
                        TextSpan(
                          text: visibility,
                          style: TextStyle(color: visibilityColor),
                        ),
                    ],
                  ),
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
            if (!model.federationApiAvailable) visibility,
            ...health.map((item) => unitStatusLabel(item, language)),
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
                    visibility: model.federationApiAvailable
                        ? null
                        : Text(
                            visibility,
                            style: TextStyle(color: visibilityColor),
                          ),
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
                              start: 44,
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
  final Widget? visibility;
  final Widget status;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      spacing: 12,
      children: [
        Expanded(flex: 4, child: name),
        Expanded(flex: 2, child: version),
        if (visibility case final access?) Expanded(flex: 2, child: access),
        Expanded(flex: 4, child: status),
      ],
    ),
  );
}

String unitStatusLabel(UnitStatus status, String language) => switch (status) {
  UnitStatus.updateFailed => localized(
    language,
    'Ошибка обновления',
    'Update failed',
  ),
  UnitStatus.offline => localized(language, 'Офлайн', 'Offline'),
  UnitStatus.needsAttention => localized(
    language,
    'Требуют внимания',
    'Need attention',
  ),
  UnitStatus.unknown => localized(language, 'Нет данных', 'No status'),
  UnitStatus.updating => localized(language, 'Обновляется', 'Updating'),
  UnitStatus.updateAvailable => localized(
    language,
    'Доступно обновление',
    'Update available',
  ),
  UnitStatus.upToDate => localized(language, 'Актуальная версия', 'Up to date'),
};

class _StatusText extends StatelessWidget {
  const _StatusText(this.status, this.language);

  final UnitStatus status;
  final String language;

  @override
  Widget build(BuildContext context) {
    final tone = switch (status) {
      UnitStatus.updateFailed => WorkspaceStatusTone.error,
      UnitStatus.offline => WorkspaceStatusTone.warning,
      UnitStatus.needsAttention => WorkspaceStatusTone.warning,
      UnitStatus.unknown => WorkspaceStatusTone.neutral,
      UnitStatus.updating ||
      UnitStatus.updateAvailable => WorkspaceStatusTone.pending,
      UnitStatus.upToDate => WorkspaceStatusTone.success,
    };
    return Text(
      unitStatusLabel(status, language),
      style: TextStyle(color: tone.color),
    );
  }
}
