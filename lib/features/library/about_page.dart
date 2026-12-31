import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../client_version.dart';
import '../../library/updates.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'about_text.dart';
import 'support_page.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({this.showSupport = false, super.key});

  final bool showSupport;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final _scroll = ScrollController();
  final _supportKey = GlobalKey();
  var _checking = false;
  var _updating = false;
  UpdateCheck? _result;
  String? _failure;
  String? _note;
  var _noteOk = false;

  @override
  void initState() {
    super.initState();
    if (widget.showSupport) _scrollToSupport();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AboutPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showSupport && !oldWidget.showSupport) _scrollToSupport();
  }

  void _scrollToSupport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _supportKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final theme = Theme.of(context).textTheme;
    final portrait = DetailPortrait(
      portrait: WorkspaceSurface(
        opacity: .6,
        child: AspectRatio(
          aspectRatio: 1,
          child: Image.asset('web/icons/Icon-192.png', fit: BoxFit.contain),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text('Pepeunit', style: theme.titleLarge),
          Text(
            localized(language, 'Версия клиента', 'Client version'),
            style: const TextStyle(color: workspaceSecondary),
          ),
          const SelectableText(clientVersion),
          Semantics(
            link: true,
            child: TextButton(
              onPressed: () => model.openExternal(
                Uri.parse('${githubSource.repository}/blob/master/LICENSE'),
              ),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: theme.bodyMedium?.copyWith(
                  decoration: TextDecoration.underline,
                ),
              ),
              child: Text(
                localized(language, 'Лицензия AGPL-3.0', 'AGPL-3.0 license'),
              ),
            ),
          ),
        ],
      ),
    );
    return WorkspacePage(
      title: localized(language, 'О приложении', 'About'),
      maxWidth: 1000,
      scrollable: false,
      contentController: _scroll,
      child: DetailViewport(
        controller: _scroll,
        side: portrait,
        content: (context, _, compact) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (compact) portrait,
            _updates(language),
            DetailSection(
              title: localized(language, 'Нативные приложения', 'Native apps'),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (id, name) in _platforms)
                    CatalogButton(
                      label: name,
                      icon: Icons.download_outlined,
                      hint: id,
                      onPressed: nativePackageSuffixes.containsKey(id)
                          ? () => model.openExternal(
                              assetUri(gitlabSource, clientVersion, id),
                            )
                          : null,
                    ),
                ],
              ),
            ),
            for (final (title, links) in [
              (
                localized(language, 'Репозитории', 'Repositories'),
                _repositories,
              ),
              (localized(language, 'Сообщества', 'Communities'), _communities),
            ])
              DetailSection(
                title: title,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, name, url) in links)
                      CatalogButton(
                        label: name,
                        icon: Icons.open_in_new,
                        hint: id,
                        onPressed: () => model.openExternal(Uri.parse(url)),
                      ),
                  ],
                ),
              ),
            ProjectSupport(key: _supportKey, language: language),
          ],
        ),
      ),
    );
  }

  Widget _updates(String language) => DetailSection(
    title: localized(language, 'Обновления', 'Updates'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        CatalogButton(
          label: _checking
              ? localized(language, 'Проверяем…', 'Checking…')
              : localized(language, 'Проверить обновления', 'Check updates'),
          icon: Icons.refresh,
          hint: 'updates',
          busy: _checking,
          onPressed: _checking || _updating
              ? null
              : () => _checkUpdates(language),
        ),
        if (_failure case final failure?)
          WorkspaceStatus(
            label: failure,
            tone: WorkspaceStatusTone.error,
            live: true,
          ),
        if (_result case final result?) _updateStatus(result, language),
      ],
    ),
  );

  Widget _updateStatus(UpdateCheck result, String language) {
    final binary = result.binary;
    final summary = switch (result.state) {
      UpdateState.current => localized(
        language,
        'Установлена последняя версия: $clientVersion.',
        'The latest version is installed: $clientVersion.',
      ),
      UpdateState.noAssets => localized(
        language,
        'Вышла версия ${result.latest}. Файлы релиза ещё не опубликованы.',
        'Version ${result.latest} is out. Release files are pending.',
      ),
      UpdateState.available => localized(
        language,
        'Доступна версия ${result.latest}',
        'Version ${result.latest} is available',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        WorkspaceStatus(
          label: summary,
          tone: switch (result.state) {
            UpdateState.current => WorkspaceStatusTone.success,
            UpdateState.noAssets => WorkspaceStatusTone.warning,
            UpdateState.available => WorkspaceStatusTone.neutral,
          },
          live: true,
        ),
        if (result.notes case final notes?)
          AboutText(
            key: ValueKey(notes),
            title: localized(language, 'Описание изменений', 'Release notes'),
            source: notes,
          )
        else if (result.state == UpdateState.available)
          Text(
            localized(
              language,
              'Описание изменений недоступно.',
              'The release notes are not available.',
            ),
          ),
        if (binary != null)
          CatalogButton(
            label: _updating
                ? localized(language, 'Скачиваем…', 'Downloading…')
                : localized(
                    language,
                    'Обновиться до ${result.latest}',
                    'Update to ${result.latest}',
                  ),
            icon: Icons.download_outlined,
            hint: 'button-update',
            busy: _updating,
            onPressed: _updating ? null : () => _update(binary, language),
          ),
        if (result.state == UpdateState.available &&
            nativePlatform() != null &&
            binary == null)
          WorkspaceStatus(
            label: localized(
              language,
              'В релизе нет файла для этой платформы.',
              'The release has no file for this platform.',
            ),
            tone: WorkspaceStatusTone.warning,
          ),
        if (_note case final note?)
          WorkspaceStatus(
            label: note,
            tone: _noteOk
                ? WorkspaceStatusTone.success
                : WorkspaceStatusTone.error,
            live: true,
          ),
      ],
    );
  }

  Future<void> _checkUpdates(String language) async {
    if (_checking || _updating) return;
    final model = AppScope.of(context);
    setState(() {
      _checking = true;
      _result = null;
      _failure = null;
      _note = null;
    });
    try {
      final result = await model.checkUpdates();
      if (mounted) setState(() => _result = result);
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _failure = localized(
          language,
          'Проверка заняла больше минуты',
          'The check took longer than a minute',
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failure = localized(
          language,
          'Не удалось проверить обновления',
          'Updates could not be checked',
        );
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _update(ReleaseAsset binary, String language) async {
    if (_updating) return;
    final model = AppScope.of(context);
    setState(() {
      _updating = true;
      _note = null;
    });
    try {
      final bytes = await model
          .downloadFile(Uri.parse(binary.url))
          .timeout(const Duration(minutes: 10));
      if (!mounted) return;
      final saved = await model.saveBytes(binary.name, bytes);
      if (!mounted || !saved) return;
      setState(() {
        _noteOk = true;
        _note = localized(
          language,
          'Файл сохранён. Установите его, чтобы обновиться.',
          'The file is saved. Install it to update.',
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _noteOk = false;
        _note = localized(
          language,
          'Не удалось скачать обновление',
          'The update could not be downloaded',
        );
      });
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }
}

const _platforms = [
  ('android', 'Android'),
  ('ios', 'iOS'),
  ('linux', 'Linux'),
  ('macos', 'macOS'),
  ('windows', 'Windows'),
];

final _repositories = [
  ('gitlab', 'GitLab', gitlabSource.repository),
  ('github', 'GitHub', githubSource.repository),
];

const _communities = [
  ('discord', 'Discord', 'https://discord.gg/bTAF2mxzuN'),
  ('telegram', 'Telegram', 'https://t.me/pepeunit'),
  ('youtube', 'YouTube', 'https://www.youtube.com/@pepeunit'),
];
