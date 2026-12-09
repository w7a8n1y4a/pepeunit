import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../../navigation/sections.dart';
import '../../registry/repo.dart';
import '../library/docs_page.dart' show docsAddress;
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
    final network = sectionById('peers')!;
    final library = sectionById('library')!;
    final operations = [
      for (final section in menuSections)
        if (!openSections.contains(section.id) &&
            menuSectionEnabled(
              section.id,
              hasTarget: target != null,
              signedIn: model.signedIn,
              notifications: target?.notifications,
              grafana: target?.grafana,
            ))
          _HomeLink(
            id: section.id,
            title: section.title(language),
            description: _sectionDescription(language, section.id),
            icon: section.icon,
            color: section.color,
            to: workspaceSectionPath(section.id),
            metric: switch (section.id) {
              'units' => _count(language, portrait?.units),
              'registry' => _count(language, portrait?.repos),
              'dashboards' => _count(language, model.dashboardTotal),
              'alerts' => _count(language, model.noticeTotal),
              _ => null,
            },
          ),
    ];
    return WorkspacePage(
      title: localized(language, 'Главная', 'Home'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 26,
        children: [
          _HomeWelcome(
            language: language,
            target: target,
            portrait: portrait,
            image: target == null ? null : model.iconOf(target.url),
            accent: network.color,
          ),
          if (operations.isNotEmpty)
            _HomeSection(
              title: localized(language, 'Рабочие разделы', 'Workspace'),
              links: operations,
            ),
          _HomeSection(
            title: model.signedIn
                ? localized(language, 'Справка и сеть', 'Help and network')
                : localized(language, 'Начало работы', 'Getting started'),
            links: [
              if (target != null)
                _HomeLink(
                  id: 'peers',
                  title: localized(
                    language,
                    'Сеть инстансов',
                    'Instance network',
                  ),
                  description: localized(
                    language,
                    'Найти, добавить или сменить инстанс',
                    'Find, add, or switch instances',
                  ),
                  icon: network.icon,
                  color: network.color,
                  to: workspaceSectionPath(network.id),
                ),
              _HomeLink(
                id: 'quick-start',
                title: localized(language, 'Быстрый старт', 'Quick start'),
                description: localized(
                  language,
                  'Выбор инстанса, вход и первые шаги',
                  'Choosing an instance, signing in, and getting started',
                ),
                icon: library.icon,
                color: library.color,
                to: docsAddress(doc: 'user/start'),
              ),
              _HomeLink(
                id: 'about',
                title: localized(language, 'О Pepeunit', 'About Pepeunit'),
                description: localized(
                  language,
                  'Версия клиента, нативные приложения и поддержка',
                  'Client version, native apps, and support',
                ),
                icon: 'assets/icons/status/info.svg',
                color: workspaceSecondary,
                to: '/library/about',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String? _count(String language, int? count) =>
    count == null ? null : pieceCount(language, count);

String _sectionDescription(String language, String section) =>
    switch (section) {
      'units' => localized(
        language,
        'Аппараты, прошивки и топики',
        'Devices, firmware, and topics',
      ),
      'registry' => localized(
        language,
        'Ветки и версии прошивок',
        'Firmware branches and versions',
      ),
      'dashboards' => localized(
        language,
        'Панели и графики',
        'Dashboards and charts',
      ),
      'alerts' => localized(
        language,
        'События и результаты команд',
        'Events and command results',
      ),
      _ => '',
    };

class _HomeWelcome extends StatelessWidget {
  const _HomeWelcome({
    required this.language,
    required this.target,
    required this.portrait,
    required this.image,
    required this.accent,
  });

  final String language;
  final InstanceRecord? target;
  final InstancePortrait? portrait;
  final Uint8List? image;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final active = target;
    final signedIn = active?.signedIn == true;
    final host = active == null ? null : instanceHost(active.url);
    final name = portrait?.name.trim() ?? '';
    final version = portrait?.version.trim() ?? '';
    final title = host == null ? 'Pepeunit' : (name.isEmpty ? host : name);
    final description = portrait?.description.trim() ?? '';
    final details = [
      if (host != null && host != title) host,
      if (version.isNotEmpty) version,
    ].join(' · ');
    final summary = host == null
        ? localized(
            language,
            'Подключитесь к инстансу, чтобы управлять аппаратами, прошивками и их данными.',
            'Connect to an instance to manage devices, firmware, and their data.',
          )
        : description;
    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.displaySmall
                ?.copyWith(fontWeight: FontWeight.w700, height: 1.08),
          ),
        ),
        if (details.isNotEmpty)
          Text(
            details,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: workspaceSecondary),
          ),
        if (!signedIn)
          WorkspaceStatus(
            label: host == null
                ? localized(
                    language,
                    'Инстанс не выбран',
                    'No instance selected',
                  )
                : localized(language, 'Гостевой доступ', 'Guest access'),
          ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (active == null)
          CatalogButton(
            label: localized(language, 'Сеть инстансов', 'Instance network'),
            hint: 'peers',
            icon: Icons.dns_outlined,
            primary: true,
            onPressed: () => context.push(workspaceSectionPath('peers')),
          )
        else ...[
          if (!signedIn)
            CatalogButton(
              label: localized(language, 'Войти', 'Sign in'),
              hint: 'sign-in',
              icon: Icons.login,
              primary: true,
              onPressed: () => context.push('/people'),
            ),
          CatalogButton(
            label: localized(language, 'Обзор инстанса', 'Instance overview'),
            hint: 'instance-overview',
            icon: Icons.arrow_forward,
            primary: signedIn,
            onPressed: () => context.push(_instancePath(active.url)),
          ),
          if (signedIn && active.ownsInstance)
            CatalogButton(
              label: localized(
                language,
                'Настройки инстанса',
                'Instance settings',
              ),
              hint: 'instance-settings',
              icon: Icons.settings_outlined,
              onPressed: () =>
                  context.push(_instancePath(active.url, 'settings')),
            ),
        ],
      ],
    );
    return WorkspaceSurface(
      color: accent.withValues(alpha: .44),
      opacity: .94,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          final picture = _HomeEmblem(accent: accent, image: image);
          final content = Padding(
            padding: EdgeInsets.all(wide ? 26 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                if (wide)
                  intro
                else
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(child: intro),
                      SizedBox.square(
                        dimension: constraints.maxWidth < 320 ? 66 : 88,
                        child: picture,
                      ),
                    ],
                  ),
                if (summary.isNotEmpty)
                  Text(
                    summary,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(color: workspaceSecondary),
                  ),
                actions,
              ],
            ),
          );
          if (!wide) return content;
          return Row(
            children: [
              Expanded(child: content),
              SizedBox(width: 254, height: 218, child: picture),
            ],
          );
        },
      ),
    );
  }

  String _instancePath(String url, [String? section]) => Uri(
    path: '/peers/instance',
    queryParameters: {'url': url, 'section': ?section},
  ).toString();
}

class _HomeEmblem extends StatelessWidget {
  const _HomeEmblem({required this.accent, required this.image});

  final Color accent;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = math.min(constraints.maxWidth, constraints.maxHeight);
          const logo = Image(
            image: AssetImage('web/icons/Icon-192.png'),
            fit: BoxFit.cover,
          );
          final avatar = image;
          return CustomPaint(
            painter: _EmblemRings(accent),
            child: Center(
              child: SizedBox.square(
                dimension: side * .62,
                child: WorkspaceSurface(
                  color: accent.withValues(alpha: .48),
                  child: avatar == null
                      ? logo
                      : Image.memory(
                          avatar,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => logo,
                        ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _EmblemRings extends CustomPainter {
  const _EmblemRings(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [accent.withValues(alpha: .17), accent.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, glow);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (scale, opacity) in [(0.96, .18), (.82, .35)]) {
      final ring = Path();
      for (var index = 0; index < 6; index++) {
        final vertex =
            center +
            Offset.fromDirection((index - 1.5) * math.pi / 3, radius * scale);
        if (index == 0) {
          ring.moveTo(vertex.dx, vertex.dy);
        } else {
          ring.lineTo(vertex.dx, vertex.dy);
        }
      }
      canvas.drawPath(
        ring..close(),
        outline..color = accent.withValues(alpha: opacity),
      );
    }
    final node = Paint()..color = accent.withValues(alpha: .72);
    for (final index in [0, 2, 4]) {
      canvas.drawCircle(
        center +
            Offset.fromDirection((index - 1.5) * math.pi / 3, radius * .82),
        radius < 50 ? 1.6 : 2.8,
        node,
      );
    }
  }

  @override
  bool shouldRepaint(_EmblemRings oldDelegate) => oldDelegate.accent != accent;
}

class _HomeSection extends StatelessWidget {
  const _HomeSection({required this.title, required this.links});

  final String title;
  final List<_HomeLink> links;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = switch ((links.length, constraints.maxWidth)) {
            (4, >= 1050) => 4,
            (3, >= 750) => 3,
            (2 || 4, >= 510) => 2,
            _ => 1,
          };
          const gap = 12.0;
          if (columns == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: links,
            );
          }
          return Column(
            spacing: gap,
            children: [
              for (var start = 0; start < links.length; start += columns)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: [
                      for (final link in links.skip(start).take(columns))
                        Expanded(child: link),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.to,
    this.metric,
  });

  final String id;
  final String title;
  final String description;
  final String icon;
  final Color color;
  final String to;
  final String? metric;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: id,
    title: title,
    color: color,
    child: WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('home-$id'),
          onTap: () => context.push(to),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                WorkspaceSurface(
                  color: color.withValues(alpha: .5),
                  child: SizedBox.square(
                    dimension: 46,
                    child: Center(
                      child: SvgPicture.asset(
                        icon,
                        width: 23,
                        height: 23,
                        colorFilter: ColorFilter.mode(
                          Color.lerp(color, Colors.white, .26)!,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        description,
                        style: const TextStyle(color: workspaceSecondary),
                      ),
                      if (metric case final text?)
                        Text(
                          text,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: workspaceSecondary),
                        ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: workspaceSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
