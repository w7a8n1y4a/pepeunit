import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../library/markdown.dart';
import '../../locale/languages.dart';
import '../library/md_view.dart';
import '../workspace/detail_layout.dart';

Uri? firmwareLink(String? source, {Uri? baseUrl}) {
  final text = source?.trim();
  if (text == null || text.isEmpty) return null;
  final link = Uri.tryParse(text);
  if (link == null) return null;
  final url = baseUrl?.resolveUri(link) ?? link;
  return (url.isScheme('https') || url.isScheme('http')) &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty
      ? url
      : null;
}

class FirmwareMarkdown extends StatefulWidget {
  const FirmwareMarkdown({
    required this.source,
    this.baseUrl,
    this.accent,
    super.key,
  });

  final String source;
  final Uri? baseUrl;
  final Color? accent;

  @override
  State<FirmwareMarkdown> createState() => _FirmwareMarkdownState();
}

class FirmwareDiagram extends StatelessWidget {
  const FirmwareDiagram({
    required this.image,
    required this.language,
    super.key,
  });

  final Uri image;
  final String language;

  @override
  Widget build(BuildContext context) {
    final title = localized(language, 'Схема', 'Diagram');
    return DetailSection(
      title: title,
      child: MdView(
        doc: MdDoc(blocks: [MdImage(title, image.toString())], meta: const {}),
        font: 16,
        accent: const Color(0xFF89C9FF),
        canOpen: (_) => false,
        onOpen: (_) {},
        inline: true,
        bevelImages: true,
      ),
    );
  }
}

class _FirmwareMarkdownState extends State<FirmwareMarkdown> {
  late var _doc = parseMarkdown(widget.source);

  @override
  void didUpdateWidget(FirmwareMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _doc = parseMarkdown(widget.source);
  }

  Uri? _link(String source) => firmwareLink(source, baseUrl: widget.baseUrl);

  @override
  Widget build(BuildContext context) => MdView(
    doc: _doc,
    font: Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14,
    accent: widget.accent ?? const Color(0xFF89C9FF),
    inline: true,
    remoteDiagrams: false,
    bevelImages: true,
    canOpen: (url) => _link(url) != null,
    onOpen: (url) {
      if (_link(url) case final link?) AppScope.of(context).openExternal(link);
    },
    resolveImage: (url) => switch (_link(url)) {
      final link? => markdownNetworkImage(link.toString()),
      null => null,
    },
  );
}
