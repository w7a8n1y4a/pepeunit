import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/sections.dart';
import '../../registry/repo.dart';
import '../workspace/app_shell.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final portrait = target == null ? null : model.portraitOf(target.url);
    final operational = menuSections.where(
      (section) =>
          const {
            'units',
            'registry',
            'dashboards',
            'alerts',
          }.contains(section.id) &&
          menuSectionEnabled(
            section.id,
            hasTarget: target != null,
            signedIn: model.signedIn,
            notifications: target?.notifications,
            grafana: target?.grafana,
          ),
    );
    final network = _HomeLink(
      id: 'peers',
      title: localized(language, 'Сеть инстансов', 'Instance network'),
      icon: sectionById('peers')!.icon,
      color: sectionById('peers')!.color,
      to: workspaceSectionPath('peers'),
    );
    return WorkspacePage(
      title: localized(language, 'Главная', 'Home'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspaceSurface(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final label = target == null
                    ? localized(
                        language,
                        'Инстанс не выбран',
                        'No instance selected',
                      )
                    : instanceHost(target.url);
                final subtitle = target == null
                    ? localized(
                        language,
                        'Выберите инстанс, чтобы работать с аппаратами и репозиториями.',
                        'Select an instance to work with units and repositories.',
                      )
                    : model.signedIn
                    ? localized(language, 'Текущий инстанс', 'Current instance')
                    : localized(
                        language,
                        'Войдите на этом инстансе, чтобы открыть рабочие разделы.',
                        'Sign in on this instance to open the workspace sections.',
                      );
                final message = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: workspaceSecondary),
                    ),
                  ],
                );
                final actionLabel = target == null
                    ? localized(language, 'Выбрать инстанс', 'Select instance')
                    : model.signedIn
                    ? localized(language, 'Открыть инстанс', 'Open instance')
                    : localized(language, 'Войти', 'Sign in');
                String instancePath([String? section]) => Uri(
                  path: '/peers/instance',
                  queryParameters: {'url': target!.url, 'section': ?section},
                ).toString();
                final action = Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (target?.ownsInstance == true && model.signedIn)
                      CatalogButton(
                        hint: 'shell-instance',
                        label: localized(
                          language,
                          'Настройки инстанса',
                          'Instance settings',
                        ),
                        icon: Icons.settings_outlined,
                        onPressed: () => context.push(instancePath('settings')),
                      ),
                    CatalogButton(
                      hint: 'shell-instance',
                      label: actionLabel,
                      icon: target == null
                          ? Icons.dns_outlined
                          : Icons.arrow_forward,
                      primary: true,
                      onPressed: () => context.push(
                        target == null
                            ? '/peers/search'
                            : model.signedIn
                            ? instancePath()
                            : '/people',
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 480) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      message,
                      const SizedBox(height: 16),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action,
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: message),
                    const SizedBox(width: 20),
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (operational.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text(
              localized(language, 'Рабочие разделы', 'Workspace'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _HomeLinks([
              for (final section in operational)
                _HomeLink(
                  id: section.id,
                  title: section.title(language),
                  icon: section.icon,
                  color: section.color,
                  to: workspaceSectionPath(section.id),
                  count: switch (section.id) {
                    'units' => portrait?.units,
                    'registry' => portrait?.repos,
                    'dashboards' => model.dashboardTotal,
                    'alerts' => model.noticeTotal,
                    _ => null,
                  },
                  language: language,
                ),
            ]),
          ],
          const SizedBox(height: 28),
          Text(
            localized(language, 'Инстансы', 'Instances'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _HomeLinks([network]),
        ],
      ),
    );
  }
}

class _HomeLinks extends StatelessWidget {
  const _HomeLinks(this.links);

  final List<_HomeLink> links;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = workspaceGridColumns(constraints.maxWidth);
      const gap = 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final link in links) SizedBox(width: width, child: link),
        ],
      );
    },
  );
}

class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.to,
    this.count,
    this.language = 'en',
  });

  final String id;
  final String title;
  final String icon;
  final Color color;
  final String to;
  final int? count;
  final String language;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: id,
    title: title,
    color: color,
    child: WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => context.push(to),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                SvgPicture.asset(
                  icon,
                  width: 26,
                  height: 26,
                  colorFilter: ColorFilter.mode(
                    color == errorColor ? workspaceSecondary : color,
                    BlendMode.srcIn,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (count case final value?)
                        Text(
                          pieceCount(language, value),
                          style: const TextStyle(color: workspaceSecondary),
                        ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: workspaceSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
