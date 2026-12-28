import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'unit_form_parts.dart';

class UnitIdentityFields extends StatelessWidget {
  const UnitIdentityFields({
    required this.name,
    required this.fields,
    required this.enabled,
    required this.language,
    required this.onVisibility,
    this.issue,
    super.key,
  });

  final TextEditingController name;
  final UnitFormFields fields;
  final bool enabled;
  final String language;
  final ValueChanged<String>? onVisibility;
  final String? issue;

  @override
  Widget build(BuildContext context) => DetailSection(
    title: localized(language, 'Основное', 'General'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        UnitNameField(
          name: name,
          enabled: enabled,
          language: language,
          issue: issue,
        ),
        if (onVisibility != null)
          UnitVisibilityField(
            visibility: fields.visibility,
            language: language,
            onChanged: enabled ? onVisibility : null,
          ),
      ],
    ),
  );
}

class UnitNameField extends StatelessWidget {
  const UnitNameField({
    required this.name,
    required this.enabled,
    required this.language,
    this.issue,
    this.onChanged,
    this.onSave,
    this.height,
    super.key,
  });

  final TextEditingController name;
  final bool enabled;
  final String language;
  final String? issue;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSave;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final title = localized(language, 'Имя', 'Name');
    final compact = height != null;
    return HintTarget(
      id: 'name',
      title: title,
      color: workspaceSecondary,
      child: WorkspaceSurface(
        child: SizedBox(
          height: height,
          child: TextField(
            key: const ValueKey('unit-name'),
            controller: name,
            enabled: enabled,
            textAlignVertical: compact ? TextAlignVertical.center : null,
            onChanged: onChanged,
            onSubmitted: onSave == null ? null : (_) => onSave!(),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.-]')),
              LengthLimitingTextInputFormatter(20),
            ],
            decoration: InputDecoration(
              labelText: compact ? null : title,
              hintText: compact ? title : null,
              errorText: issue,
              isCollapsed: false,
              isDense: compact,
              contentPadding: compact
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                  : const EdgeInsets.all(12),
              border: InputBorder.none,
            ),
          ),
        ),
      ),
    );
  }
}

class UnitVisibilityField extends StatelessWidget {
  const UnitVisibilityField({
    required this.visibility,
    required this.language,
    required this.onChanged,
    this.showTitle = true,
    super.key,
  });

  final String visibility;
  final String language;
  final ValueChanged<String>? onChanged;
  final bool showTitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      if (showTitle)
        Text(
          localized(language, 'Видимость', 'Visibility'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final level in unitVisibilities)
            CatalogButton(
              hint: 'visibility',
              label: unitVisibilityLabel(language, level),
              icon: visibility == level ? Icons.check : Icons.circle_outlined,
              selected: visibility == level,
              selectedColor: WorkspaceStatusTone.fromVisibility(level).color,
              onPressed: onChanged == null ? null : () => onChanged!(level),
            ),
        ],
      ),
    ],
  );
}

class UnitReleaseFields extends StatelessWidget {
  const UnitReleaseFields({
    required this.repoUuid,
    required this.branches,
    required this.fields,
    required this.language,
    required this.enabled,
    required this.onChange,
    this.footer,
    super.key,
  });

  final String repoUuid;
  final List<String> branches;
  final UnitFormFields fields;
  final String language;
  final bool enabled;
  final VoidCallback onChange;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final branchLabel = localized(language, 'Ветка', 'Branch');
    final chooseBranch = localized(language, 'Выбрать ветку', 'Choose branch');
    final names = {...branches, if (fields.branch.isNotEmpty) fields.branch};
    final branch = fields.branch;
    final available = enabled && branch.isNotEmpty && repoUuid.isNotEmpty;
    final hasAsset = fields.asset?.isNotEmpty == true;
    final branchField = _field(
      context,
      label: branchLabel,
      control: branches.isEmpty
          ? _choice(
              label: branch.isEmpty ? chooseBranch : branch,
              icon: Icons.account_tree_outlined,
              hint: 'branch',
              onPressed: enabled && repoUuid.isNotEmpty
                  ? () => _pickBranch(context)
                  : null,
            )
          : HintTarget(
              id: 'branch',
              title: branchLabel,
              color: workspaceSecondary,
              child: WorkspaceSelect<String>(
                label: branchLabel,
                value: branch.isEmpty ? null : branch,
                placeholder: chooseBranch,
                options: [
                  for (final name in names) WorkspaceSelectOption(name, name),
                ],
                onChanged: enabled
                    ? (name) {
                        fields.takeBranch(name);
                        onChange();
                      }
                    : null,
              ),
            ),
    );
    final mode = SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(localized(language, 'Автообновление', 'Auto-update')),
      subtitle: Text(
        fields.auto
            ? localized(
                language,
                'Последний релиз с выбранным файлом',
                'Latest release with the chosen file',
              )
            : localized(
                language,
                'Выбор версии вручную',
                'Manual version selection',
              ),
      ),
      value: fields.auto,
      onChanged: !enabled || repoUuid.isEmpty
          ? null
          : (auto) {
              fields.auto = auto;
              fields.asset = null;
              onChange();
            },
    );
    final version = _field(
      context,
      label: localized(language, 'Версия', 'Version'),
      control: _choice(
        label: fields.tagUuid != null && (fields.tag?.isNotEmpty ?? false)
            ? fields.tag!
            : localized(language, 'Выбрать версию', 'Choose version'),
        icon: Icons.sell_outlined,
        hint: 'versions',
        onPressed: available ? () => _pickTag(context) : null,
      ),
    );
    final asset = _field(
      context,
      label: localized(language, 'Файл релиза', 'Release asset'),
      description: !available || hasAsset
          ? null
          : fields.auto
          ? localized(
              language,
              'Выберите файл для платформы аппарата. Он нужен для автообновления.',
              'Choose a file for the unit’s platform to enable auto-update.',
            )
          : fields.tagUuid == null
          ? localized(
              language,
              'Чтобы выбрать файл, сначала укажите версию.',
              'Choose a version to see its release files.',
            )
          : localized(
              language,
              'Для ручного запуска можно оставить поле пустым.',
              'For a manual installation, you can leave this field empty.',
            ),
      control: _choice(
        label: hasAsset
            ? fields.asset!
            : localized(
                language,
                'Выбрать файл релиза',
                'Choose release asset',
              ),
        icon: Icons.insert_drive_file_outlined,
        hint: 'asset',
        onPressed: available && (fields.auto || fields.tagUuid != null)
            ? () => _pickAsset(context)
            : null,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            DetailSection(
              title: localized(language, 'Обновления', 'Updates'),
              child: _pair(branchField, mode, wide: wide),
            ),
            DetailSection(
              title: localized(language, 'Прошивка', 'Firmware'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (fields.auto) asset else _pair(version, asset, wide: wide),
                  if (footer != null) ...[
                    const Divider(height: 1, color: workspaceBorder),
                    footer!,
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _pair(Widget first, Widget second, {required bool wide}) => wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Expanded(child: first),
            Expanded(child: second),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [first, second],
        );

  Widget _field(
    BuildContext context, {
    required String label,
    required Widget control,
    String? description,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      control,
      if (description != null)
        Text(
          description,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: workspaceSecondary),
        ),
    ],
  );

  Widget _choice({
    required String label,
    required IconData icon,
    required String hint,
    required VoidCallback? onPressed,
  }) => WorkspaceSurface(
    opacity: .60,
    child: DetailLink(
      label: label,
      icon: icon,
      hint: hint,
      onPressed: onPressed,
    ),
  );

  Future<void> _pickBranch(BuildContext context) async {
    final route = Uri(
      path: '/units/new/branch',
      queryParameters: {'repo': repoUuid},
    );
    final branch = await openPick<String>(context, route.toString());
    if (branch == null || !context.mounted) return;
    fields.takeBranch(branch);
    onChange();
  }

  Future<void> _pickTag(BuildContext context) async {
    final route = Uri(
      path: '/units/new/versions',
      queryParameters: {'repo': repoUuid, 'branch': fields.branch},
    );
    final tag = await openPick<RepoTag>(context, route.toString());
    if (tag == null || !context.mounted || tag.uuid == fields.tagUuid) return;
    fields.tag = tag.tag;
    fields.tagUuid = tag.uuid;
    fields.asset = null;
    onChange();
  }

  Future<void> _pickAsset(BuildContext context) async {
    final route = Uri(
      path: '/units/new/asset',
      queryParameters: {
        'repo': repoUuid,
        'branch': fields.branch,
        if (!fields.auto && fields.tagUuid != null) 'tag_uuid': fields.tagUuid!,
      },
    );
    final asset = await openPick<String>(context, route.toString());
    if (asset == null || !context.mounted) return;
    fields.asset = asset.isEmpty ? null : asset;
    onChange();
  }
}
