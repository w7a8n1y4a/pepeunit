import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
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
  final ValueChanged<String> onVisibility;
  final String? issue;

  @override
  Widget build(BuildContext context) => DetailSection(
    title: localized(language, 'Основное', 'General'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        TextField(
          key: const ValueKey('unit-name'),
          controller: name,
          enabled: enabled,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.-]')),
            LengthLimitingTextInputFormatter(20),
          ],
          decoration: InputDecoration(
            labelText: localized(language, 'Имя', 'Name'),
            errorText: issue,
            isCollapsed: false,
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: workspaceBorder),
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        Text(localized(language, 'Видимость', 'Visibility')),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final level in unitVisibilities)
              ChoiceChip(
                selected: fields.visibility == level,
                label: Text(unitVisibilityLabel(language, level)),
                onSelected: enabled ? (_) => onVisibility(level) : null,
                shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(5)),
                ),
              ),
          ],
        ),
      ],
    ),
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
    super.key,
  });

  final String repoUuid;
  final List<String> branches;
  final UnitFormFields fields;
  final String language;
  final bool enabled;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final branchLabel = localized(language, 'Ветка', 'Branch');
    final names = {...branches, if (fields.branch.isNotEmpty) fields.branch};
    final branch = fields.branch;
    final available = enabled && branch.isNotEmpty && repoUuid.isNotEmpty;
    final selectVersion = localized(
      language,
      'Выбрать версию',
      'Choose version',
    );
    final selectAsset = localized(
      language,
      'Выбрать файл релиза',
      'Choose release asset',
    );
    final branchField = branches.isEmpty
        ? _choice(
            label: branchLabel,
            value: branch.isEmpty ? null : branch,
            icon: Icons.account_tree_outlined,
            hint: 'branch',
            onPressed: enabled && repoUuid.isNotEmpty
                ? () => _pickBranch(context)
                : null,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(branchLabel),
              WorkspaceSurface(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: DropdownButton<String>(
                  value: branch.isEmpty ? null : branch,
                  hint: Text(
                    localized(language, 'Выбрать ветку', 'Choose branch'),
                  ),
                  underline: const SizedBox.shrink(),
                  isExpanded: true,
                  items: [
                    for (final name in names)
                      DropdownMenuItem(
                        value: name,
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: !enabled
                      ? null
                      : (name) {
                          if (name == null) return;
                          fields.takeBranch(name);
                          onChange();
                        },
                ),
              ),
            ],
          );
    final mode = WorkspaceSurface(
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(localized(language, 'Автообновление', 'Auto-update')),
        subtitle: Text(
          fields.auto
              ? localized(
                  language,
                  'Последняя версия из ветки',
                  'Latest version from branch',
                )
              : localized(
                  language,
                  'Версию выбираете вы',
                  'Choose the version manually',
                ),
        ),
        value: fields.auto,
        onChanged: !available
            ? null
            : (auto) {
                fields.auto = auto;
                fields.asset = null;
                onChange();
              },
      ),
    );
    final version = _choice(
      label: selectVersion,
      value: fields.tag,
      icon: Icons.sell_outlined,
      hint: 'versions',
      onPressed: available ? () => _pickTag(context) : null,
    );
    final asset = _choice(
      label: selectAsset,
      value: fields.asset,
      icon: Icons.insert_drive_file_outlined,
      hint: 'asset',
      onPressed: available && (fields.auto || fields.tagUuid != null)
          ? () => _pickAsset(context)
          : null,
    );
    return DetailSection(
      title: localized(language, 'Обновления', 'Updates'),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [branchField, mode, if (!fields.auto) version, asset],
            );
          }
          return Column(
            spacing: 12,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 12,
                children: [
                  Expanded(child: branchField),
                  Expanded(child: mode),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  if (!fields.auto) Expanded(child: version),
                  Expanded(child: asset),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _choice({
    required String label,
    required String? value,
    required IconData icon,
    required String hint,
    required VoidCallback? onPressed,
  }) => WorkspaceSurface(
    padding: const EdgeInsets.all(10),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CatalogButton(
          label: label,
          icon: icon,
          hint: hint,
          onPressed: onPressed,
        ),
        if (value != null)
          Text(value, style: const TextStyle(color: workspaceSecondary)),
      ],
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
