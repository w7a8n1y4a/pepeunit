import 'package:flutter/material.dart';

import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../workspace/workspace_page.dart';

class RepoFirmware extends StatelessWidget {
  const RepoFirmware({required this.repo, required this.language, super.key});

  final RegistryRepo repo;
  final String language;

  @override
  Widget build(BuildContext context) {
    String text(String ru, String en) => localized(language, ru, en);
    final theme = Theme.of(context).textTheme;
    final manifest = repo.manifest;

    Widget fact(String label, IconData icon, Color accent, String value) =>
        WorkspaceSurface(
          color: accent.withValues(alpha: .48),
          padding: const EdgeInsets.all(14),
          child: _Field(
            label: label,
            icon: icon,
            accent: accent,
            child: Text(
              value.trim().isEmpty ? '—' : value,
              style: theme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                height: 1.18,
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Semantics(
          header: true,
          child: Text(text('Прошивка', 'Firmware'), style: theme.titleLarge),
        ),
        if (manifest == null)
          WorkspaceSurface(
            padding: const EdgeInsets.all(14),
            child: Text(
              repo.hasManifest
                  ? text(
                      'Нет сведений для поиска',
                      'Search information unavailable',
                    )
                  : text('Манифест не найден', 'Manifest not found'),
              style: const TextStyle(color: workspaceSecondary),
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, bounds) {
              final name = fact(
                text('Название', 'Name'),
                Icons.developer_board_outlined,
                const Color(0xFF89C9FF),
                manifest.name,
              );
              final type = fact(
                text('Тип', 'Type'),
                Icons.category_outlined,
                const Color(0xFFC5B3FF),
                manifest.type,
              );
              final scale = MediaQuery.textScalerOf(context).scale(22) / 22;
              if (bounds.maxWidth < 460 * scale) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [name, type],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Expanded(flex: 3, child: name),
                    Expanded(flex: 2, child: type),
                  ],
                ),
              );
            },
          ),
          if (manifest.description.trim().isNotEmpty ||
              manifest.platforms.isNotEmpty)
            WorkspaceSurface(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  if (manifest.description.trim().isNotEmpty)
                    _Field(
                      label: text('Описание', 'Description'),
                      icon: Icons.notes_outlined,
                      child: Text(
                        manifest.description,
                        style: theme.bodyMedium,
                      ),
                    ),
                  if (manifest.platforms.isNotEmpty)
                    _Field(
                      label: text('Платформы', 'Platforms'),
                      icon: Icons.devices_other_outlined,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final platform in manifest.platforms)
                            WorkspaceStatus(label: platform),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.icon,
    required this.child,
    this.accent = workspaceSecondary,
  });

  final String label;
  final IconData icon;
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Row(
        spacing: 7,
        children: [
          Icon(icon, size: 20, color: accent),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 16,
                height: 1.25,
                color: workspaceSecondary,
              ),
            ),
          ),
        ],
      ),
      child,
    ],
  );
}
