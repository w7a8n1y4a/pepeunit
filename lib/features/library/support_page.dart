import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../library/library.dart';
import '../../library/markdown.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'doc_reader.dart';
import 'library_theme.dart';
import 'md_view.dart';

const _bitcoinAddress = 'bc1q537kletr80tg9s3cc47920cd5qcef0dwly08qr';
const _ethereumAddress = '0xF7BF1e2C10c562679A88DB8DC73b67cc8469Ca19';
const _reportUrl = 'https://minio.pepemoss.com/public-data/csv/detail.csv';

final _spendingRules = parseMarkdown('''
Монеты будут расходоваться на улучшение проекта:
1. Привлечение профильных разработчиков для повышения качества кодовой базы или разработку новых фич
2. Оплату дополнительной инфраструктуры, если такая потребуется
3. Оплату работы дополнительных специалистов в смежных областях: аналитиков, юридических консультантов, видео-монтажёров и др.
4. Закупку IoT компонентов для тестирования библиотек и/или компонентов Pepeunit. Закупленные элементы не будут перепроданы без решения сообщества, но могут быть переданы разработчикам Pepeunit для тестов.

В случае расходования значительных средств будет объявлено голосование в https://t.me/pepeunit, по результатам которого средства будут направлены на наиболее привлекательный для сообщества вариант.

В голосовании всегда будет вариант "Никакой из предложенных", чтобы у сообщества была возможность отменить голосование и предложить другие варианты
''');

final _spendingRulesEn = parseMarkdown('''
The coins will be spent on improving the project:
1. Hiring specialist developers to raise the quality of the code base or to build new features
2. Paying for additional infrastructure, if it is needed
3. Paying for additional specialists in related fields: analysts, legal advisers, video editors and others
4. Buying IoT components to test the libraries and/or components of Pepeunit. The purchased items will not be resold without a decision of the community, but may be handed to Pepeunit developers for tests.

If a significant amount is spent, a vote will be announced in https://t.me/pepeunit, and the funds will go to the option the community finds most appealing.

The vote will always include the option "None of the above", so the community can cancel the vote and propose other options
''');

class ProjectSupport extends StatefulWidget {
  const ProjectSupport({
    required this.language,
    this.initiallyOpen = false,
    super.key,
  });

  final String language;
  final bool initiallyOpen;

  @override
  State<ProjectSupport> createState() => _ProjectSupportState();
}

class _ProjectSupportState extends State<ProjectSupport> {
  late var _expanded = widget.initiallyOpen;
  var _rulesOpen = false;
  var _downloading = false;
  String? _failure;

  @override
  void didUpdateWidget(ProjectSupport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initiallyOpen && !oldWidget.initiallyOpen) _expanded = true;
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final label = localized(
      language,
      'Поддержать проект',
      'Support the project',
    );
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: theme.titleMedium)),
            CatalogButton(
              label: _expanded
                  ? localized(language, 'Свернуть', 'Collapse')
                  : localized(language, 'Подробнее', 'Details'),
              icon: _expanded ? Icons.expand_less : Icons.expand_more,
              iconOnly: true,
              hint: 'support',
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
          ],
        ),
        if (_expanded) ...[
          _wallet('Bitcoin', _bitcoinAddress, language),
          _wallet('Ethereum', _ethereumAddress, language),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(
                  language,
                  'Правила расходов',
                  'Spending rules',
                ),
                icon: _rulesOpen ? Icons.expand_less : Icons.expand_more,
                hint: 'rules',
                selected: _rulesOpen,
                onPressed: () => setState(() => _rulesOpen = !_rulesOpen),
              ),
              CatalogButton(
                label: _downloading
                    ? localized(language, 'Скачиваем…', 'Downloading…')
                    : localized(
                        language,
                        'Скачать отчёт CSV',
                        'Download CSV report',
                      ),
                icon: Icons.download_outlined,
                hint: 'report',
                busy: _downloading,
                onPressed: _downloading ? null : () => _download(language),
              ),
            ],
          ),
          if (_failure case final failure?)
            Semantics(
              liveRegion: true,
              child: Text(failure, style: const TextStyle(color: errorColor)),
            ),
          if (_rulesOpen)
            MdView(
              doc: language == 'en' ? _spendingRulesEn : _spendingRules,
              font: docFontOf(13),
              accent: libraryColor,
              inline: true,
              canOpen: (url) => resolveDocLink(url)?.outside != null,
              onOpen: (url) {
                final outside = resolveDocLink(url)?.outside;
                if (outside != null) AppScope.of(context).openExternal(outside);
              },
            ),
        ],
      ],
    );
  }

  Widget _wallet(String title, String address, String language) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      Row(
        children: [
          Expanded(
            child: SelectableText(
              address,
              style: const TextStyle(color: workspaceSecondary),
            ),
          ),
          const SizedBox(width: 8),
          CatalogButton(
            label: localized(language, 'Скопировать', 'Copy'),
            icon: Icons.copy_outlined,
            iconOnly: true,
            hint: 'button-copy',
            onPressed: () => Clipboard.setData(ClipboardData(text: address)),
          ),
        ],
      ),
    ],
  );

  Future<void> _download(String language) async {
    if (_downloading) return;
    final model = AppScope.of(context);
    setState(() {
      _downloading = true;
      _failure = null;
    });
    try {
      final bytes = await model.downloadFile(Uri.parse(_reportUrl));
      if (!mounted) return;
      await model.saveBytes('detail.csv', bytes);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failure = localized(
          language,
          'Не удалось скачать отчётность',
          'The report could not be downloaded',
        );
      });
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }
}
