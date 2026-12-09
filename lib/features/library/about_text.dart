import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'doc_reader.dart';
import 'library_theme.dart';

/// Rich release notes and project rules embedded in the About page.
class AboutText extends StatefulWidget {
  const AboutText({required this.title, required this.source, super.key});

  final String title;
  final String source;

  @override
  State<AboutText> createState() => _AboutTextState();
}

class _AboutTextState extends State<AboutText> {
  late final _reader = DocReader(
    first: _page(),
    onChange: () => setState(() {}),
  );

  DocPage _page() => DocPage(title: widget.title, source: widget.source);

  @override
  void didUpdateWidget(AboutText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source || widget.title != oldWidget.title) {
      _reader.reset(_page());
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final raw = model.vault.libraryRaw;
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            _reader.page.title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: raw
                    ? localized(language, 'Рендер', 'Render')
                    : localized(language, 'Исходник', 'Source'),
                icon: raw ? Icons.article_outlined : Icons.code,
                hint: raw ? 'button-render' : 'button-source',
                onPressed: () => model.setLibraryRaw(!raw),
              ),
              CatalogButton(
                label: localized(language, 'Скопировать', 'Copy'),
                icon: Icons.copy_outlined,
                hint: 'button-copy',
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: _reader.page.source)),
              ),
            ],
          ),
          SizedBox(
            height: 190,
            child: DocBody(
              reader: _reader,
              raw: raw,
              codeFont: 13,
              accent: libraryColor,
            ),
          ),
        ],
      ),
    );
  }
}
