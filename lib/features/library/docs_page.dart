import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../library/doc_search.dart';
import '../../library/library.dart';
import '../../library/markdown.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/escape.dart';
import '../code/code_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_selection.dart';
import 'doc_find_bar.dart';
import 'doc_reader.dart';
import 'doc_search_panel.dart';
import 'doc_sidebar.dart';
import 'library_theme.dart';
import 'md_view.dart';

/// The address of the documentation at an article, and at a heading of it.
String docsAddress({String? doc, String? anchor}) {
  return Uri(
    path: '/library/docs',
    queryParameters: {
      'doc': ?doc,
      'anchor': ?((anchor ?? '').isEmpty ? null : anchor),
    },
  ).toString();
}

/// The address a person can send: with the host of the page on the web, with
/// the host of the instance the client works with elsewhere, and without a
/// host when there is none.
String docsLink({required String doc, String? anchor, String? instance}) {
  final path = docsAddress(doc: doc, anchor: anchor);
  Uri? base;
  if (kIsWeb) {
    base = Uri.base;
  } else if (instance != null) {
    base = Uri.tryParse(instance);
  }
  if (base == null || !base.hasScheme || base.host.isEmpty) return path;
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
  ).resolve(path).toString();
}

Uri _docsSourceLink(String doc, String language, String? instance) {
  final link = Uri.parse(
    docsLink(doc: doc, instance: instance ?? mainInstanceUrl),
  );
  return link.replace(
    queryParameters: {...link.queryParameters, 'raw': 'md', 'lang': language},
  );
}

typedef _ArticleFind = ({String? query, int at, int count});

const _docsOutlineMinWidth = 1440.0;
const _docsGap = 12.0;
const _docsArticleInset = 20.0;
const _docsCodeFont = 14.0;

// Match the maximum Markdown column including its heading marks and scrollbar.
final _docsArticleWidth =
    docFontOf(_docsCodeFont) * (mdWidth + mdGutter) +
    2 * _docsArticleInset +
    codeBarRoom;

/// The Library reader in the workspace, with its own article history.
class DocsPage extends StatefulWidget {
  const DocsPage({this.doc, this.anchor, super.key});

  /// Path of the article to open first.
  final String? doc;

  /// Heading of that article to scroll to.
  final String? anchor;

  @override
  State<DocsPage> createState() => _DocsPageState();
}

String? _clean(String? anchor) =>
    anchor == null || anchor.isEmpty ? null : anchor;

class _DocsPageState extends State<DocsPage> {
  DocsTree? _tree;
  DocReader? _reader;
  String? _failure;
  String? _language;
  var _replaceLocalizedAddress = false;
  final _open = <String>{};
  final _page = FocusNode(debugLabel: 'docs');
  var _menu = false;
  var _searching = false;
  final _findField = TextEditingController();
  final _findFocus = FocusNode(debugLabel: 'find');
  final _find = ValueNotifier<_ArticleFind>((query: null, at: 0, count: 0));

  /// The last load that was asked for; an older one that ends later is
  /// dropped.
  var _loads = 0;

  @override
  void dispose() {
    _find.dispose();
    _page.dispose();
    _findField.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = AppScope.of(context).vault.language;
    final current = ModalRoute.isCurrentOf(context) != false;
    final previous = _language;
    if (language == previous) {
      if (current && _replaceLocalizedAddress) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateLocalizedAddress();
        });
      }
      return;
    }

    final keep = _reader?.page.path;
    _language = language;
    if (previous != null) {
      _replaceLocalizedAddress = true;
      _tree = null;
      _reader = null;
      _failure = null;
      _open.clear();
      _menu = false;
      _searching = false;
    }
    final load = ++_loads;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || load != _loads) return;
      if (previous != null) _closeFind(restoreFocus: false);
      _load(keep: keep);
    });
  }

  @override
  void didUpdateWidget(DocsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tree = _tree;
    final reader = _reader;
    final doc = widget.doc;
    if (tree == null || reader == null || doc == null) return;
    if (doc == oldWidget.doc && widget.anchor == oldWidget.anchor) return;
    final article = tree.article(doc);
    if (article == null) return;
    final anchor = _clean(widget.anchor);
    if (article.path == reader.page.path) {
      // The address of the article that is open: only a heading may differ.
      if (anchor != null && anchor != _clean(reader.page.anchor)) {
        reader.controller.jump(anchor);
      }
      return;
    }
    reader.show(article, anchor: anchor);
  }

  /// Reads the tree in the user's language. When it changes, the article path
  /// is kept and any heading from the previous translation is cleared.
  Future<void> _load({String? keep}) async {
    final load = ++_loads;
    try {
      final tree = await Library.instance.docs(_language!);
      if (!mounted || load != _loads) return;
      final wanted = widget.doc ?? keep;
      final asked = wanted == null ? null : tree.article(wanted);
      final first = asked ?? tree.first;
      setState(() {
        _tree = tree;
        _failure = null;
        if (first != null) {
          _reader = DocReader(
            first: DocPage.of(
              first,
              anchor: asked == null || _replaceLocalizedAddress
                  ? null
                  : _clean(widget.anchor),
            ),
            docs: tree,
            onChange: _changed,
          );
        }
        void unfold(List<DocNode> nodes) {
          for (final node in nodes) {
            if (!node.collapsed) _open.add(node.id);
            unfold(node.items);
          }
        }

        unfold(tree.sidebar);
        _reveal();
      });
      DocSearchIndex.prepare(tree).ignore();
      // The first article of the tree stands at an address with no `doc`.
      // The web page learns which one it is, without a new history entry.
      if (_replaceLocalizedAddress) {
        _updateLocalizedAddress();
      } else if (kIsWeb && asked == null && first != null) {
        SystemNavigator.routeInformationUpdated(
          uri: Uri.parse(docsAddress(doc: first.path)),
          replace: true,
        );
      }
    } catch (error) {
      if (!mounted || load != _loads) return;
      setState(() => _failure = '$error');
    }
  }

  /// Preferences may cover the reader while its language changes.
  void _updateLocalizedAddress() {
    if (!_replaceLocalizedAddress || ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final path = _reader?.page.path;
    if (path == null) return;
    _replaceLocalizedAddress = false;
    if (path == widget.doc && _clean(widget.anchor) == null) return;
    GoRouter.of(context).go(docsAddress(doc: path));
  }

  /// The trail moved: the sidebar follows, and so does the address.
  void _changed() {
    setState(_reveal);
    final page = _reader?.page;
    final path = page?.path;
    if (page == null || path == null) return;
    if (path == widget.doc && _clean(page.anchor) == _clean(widget.anchor)) {
      return;
    }
    GoRouter.of(context).go(docsAddress(doc: path, anchor: page.anchor));
  }

  /// Unfolds the groups of the article that is open.
  void _reveal() {
    final path = _reader?.page.path;
    if (path == null) return;
    _open.addAll(_tree!.groupsOf(path));
  }

  void _openSearch() {
    if (_tree == null || _searching) return;
    setState(() {
      _searching = true;
      _menu = false;
    });
  }

  void _closeSearch() {
    if (!_searching) return;
    setState(() => _searching = false);
    _page.requestFocus();
  }

  void _openFind() {
    if (_reader == null || _searching) return;
    if (_find.value.query != null) {
      _findFocus.requestFocus();
      _findField.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _findField.text.length,
      );
      return;
    }
    _find.value = (query: '', at: 0, count: 0);
    // `autofocus` does not take the focus from the page that already holds
    // it, so the field asks for it once it is built: the person types at
    // once, with no click.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _find.value.query != null) _findFocus.requestFocus();
    });
  }

  void _closeFind({bool restoreFocus = true}) {
    if (_find.value.query == null) return;
    _findField.clear();
    _find.value = (query: null, at: 0, count: 0);
    if (restoreFocus) _page.requestFocus();
  }

  void _findTyped(String query) {
    _find.value = (
      query: query,
      at: 0,
      count: query.isEmpty ? 0 : _find.value.count,
    );
  }

  void _findStep(int step) {
    final (:query, :at, :count) = _find.value;
    if (count == 0) return;
    _find.value = (query: query, at: (at + step) % count, count: count);
  }

  /// The text counted its matches.
  void _findCounted(int count) {
    if (!mounted) return;
    final current = _find.value;
    if (current.query == null || current.count == count) return;
    _find.value = (
      query: current.query,
      at: current.at < count ? current.at : 0,
      count: count,
    );
  }

  /// A hit was chosen: the article it stands in opens as the next text, or
  /// the open one scrolls to the heading.
  void _pick(DocSection section) {
    final reader = _reader;
    _closeSearch();
    if (reader == null) return;
    final anchor = section.anchor;
    if (section.article.path == reader.page.path) {
      if (anchor != null) reader.controller.jump(anchor);
      return;
    }
    reader.show(section.article, anchor: anchor);
  }

  /// Ctrl+K and Cmd+K, and `/` with no modifier, as on VitePress; Ctrl+F and
  /// Cmd+F, for the find in the article.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _searching || _tree == null) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    final key = event.logicalKey;
    if (command && key == LogicalKeyboardKey.keyF) {
      _openFind();
      return KeyEventResult.handled;
    }
    final asked = command
        ? key == LogicalKeyboardKey.keyK
        : key == LogicalKeyboardKey.slash &&
              !keyboard.isAltPressed &&
              !keyboard.isShiftPressed;
    if (!asked) return KeyEventResult.ignored;
    _openSearch();
    return KeyEventResult.handled;
  }

  void _toggleGroup(DocNode node) {
    setState(() {
      if (!_open.remove(node.id)) _open.add(node.id);
    });
  }

  void _tapRow(DocNode node) {
    if (node.path case final path?) {
      if (_tree?.article(path) case final article?) _reader?.show(article);
    }
    if (_menu) setState(() => _menu = false);
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final tree = _tree;

    return Material(
      type: MaterialType.transparency,
      child: Focus(
        focusNode: _page,
        autofocus: true,
        onKeyEvent: _key,
        child: EscapeTarget(
          kind: EscapeKind.close,
          onEscape: () => popOrHome(context),
          child: WorkspaceSelection(
            Stack(
              fit: StackFit.expand,
              children: [
                SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  minimum: const EdgeInsets.all(12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final wide = width >= detailSideMinWidth;
                      final outlined = width >= _docsOutlineMinWidth;
                      final sideWidth = width >= 1050 ? 248.0 : 200.0;
                      final sideCount = outlined ? 2 : (wide ? 1 : 0);
                      return Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                _docsArticleWidth +
                                sideCount * (sideWidth + _docsGap),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: _docsGap,
                            children: [
                              if (wide)
                                SizedBox(
                                  width: sideWidth,
                                  child: RepaintBoundary(
                                    child: _sidebar(language, wide: true),
                                  ),
                                ),
                              Expanded(
                                child: RepaintBoundary(
                                  child: ValueListenableBuilder<_ArticleFind>(
                                    valueListenable: _find,
                                    builder: (context, find, _) => _readerPanel(
                                      model,
                                      language,
                                      find,
                                      wide: wide,
                                    ),
                                  ),
                                ),
                              ),
                              if (outlined)
                                SizedBox(
                                  width: sideWidth,
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: _outline(language),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_searching && tree != null)
                  WorkspaceSelection(
                    DocSearchPanel(
                      tree: tree,
                      language: language,
                      font: 16,
                      onOpen: _pick,
                      onClose: _closeSearch,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _exitDocs(String language) => CatalogButton(
    label: localized(language, 'В главное меню', 'Main menu'),
    hint: 'docs-home',
    leading: SvgPicture.asset(
      'assets/icons/actions/close.svg',
      width: 18,
      height: 18,
    ),
    iconOnly: true,
    onPressed: () => context.go('/'),
  );

  Widget _sidebar(String language, {required bool wide}) {
    final search = localized(language, 'Поиск', 'Search');
    final tree = _tree;

    return WorkspaceSurface(
      key: const ValueKey('docs-sections'),
      opacity: wide ? .84 : 1,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => CatalogButton(
                      label: constraints.maxWidth >= 150
                          ? '$search  ·  ${_searchKeys()}'
                          : search,
                      semanticLabel: search,
                      icon: Icons.search,
                      hint: 'doc-search',
                      fullWidth: true,
                      onPressed: tree == null ? null : _openSearch,
                    ),
                  ),
                ),
                _exitDocs(language),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
              child: Semantics(
                header: true,
                child: Text(
                  localized(
                    language,
                    'Разделы документации',
                    'Documentation sections',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (tree != null)
            Expanded(
              child: DocSidebar(
                rows: _rows(tree.sidebar).toList(),
                expanded: _open,
                article: _reader?.page.path,
                language: language,
                wide: wide,
                onOpen: _tapRow,
                onToggle: _toggleGroup,
              ),
            ),
        ],
      ),
    );
  }

  Widget? _outline(String language) {
    final reader = _reader;
    if (reader == null) return null;
    final headings = [
      for (final heading in reader.page.doc.headings)
        if (heading.level >= 2 && heading.level <= 4) heading,
    ];
    if (headings.isEmpty) return null;
    return RepaintBoundary(
      child: WorkspaceSurface(
        key: const ValueKey('docs-outline'),
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
              child: Semantics(
                header: true,
                child: Text(
                  localized(language, 'На этой странице', 'On this page'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                primary: false,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: headings.length,
                itemBuilder: (_, index) =>
                    _outlineLink(headings[index], reader),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _outlineLink(MdHeading heading, DocReader reader) => Padding(
    padding: EdgeInsetsDirectional.only(start: (heading.level - 2) * 10.0),
    child: HintTarget(
      id: 'doc-heading',
      title: heading.text,
      color: libraryColor,
      child: TextButton(
        style: TextButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
          foregroundColor: workspaceSecondary,
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () => reader.controller.jump(heading.slug),
        child: Text(
          heading.text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: docNavigationFontSize, height: 1.1),
        ),
      ),
    ),
  );

  Widget _readerPanel(
    AppModel model,
    String language,
    _ArticleFind find, {
    required bool wide,
  }) {
    final reader = _reader;
    final path = reader?.page.path;
    final title = reader?.page.title;
    final target = model.vault.target?.url;
    String linkTo(String? anchor) => docsLink(
      doc: path ?? '',
      anchor: anchor,
      instance: target ?? mainInstanceUrl,
    );
    final codeFont = wide ? _docsCodeFont : 13.0;

    final findLabel = localized(
      language,
      'Найти в статье',
      'Find in the article',
    );
    final controls = [
      if (!wide) ...[
        CatalogButton(
          label: localized(language, 'Разделы', 'Sections'),
          icon: Icons.format_list_bulleted,
          hint: 'doc-menu',
          iconOnly: true,
          selected: _menu,
          onPressed: _tree == null
              ? null
              : () => setState(() {
                  _menu = !_menu;
                  if (_menu) _reveal();
                }),
        ),
        CatalogButton(
          label: localized(language, 'Поиск', 'Search'),
          icon: Icons.search,
          hint: 'doc-search',
          iconOnly: true,
          onPressed: _tree == null ? null : _openSearch,
        ),
      ],
      if (reader?.canBack == true)
        CatalogButton(
          label: localized(language, 'Назад', 'Back'),
          leading: SvgPicture.asset(
            'assets/icons/actions/back.svg',
            width: 25,
            height: 25,
          ),
          hint: 'doc-back',
          iconOnly: true,
          onPressed: reader!.back,
        ),
      CatalogButton(
        label: '$findLabel · ${_searchKeys('F')}',
        semanticLabel: findLabel,
        icon: Icons.manage_search,
        hint: 'doc-find',
        iconOnly: true,
        selected: find.query != null,
        onPressed: reader == null ? null : _openFind,
      ),
    ];
    final articleSource = path == null
        ? null
        : CatalogButton(
            label: '.md',
            semanticLabel: localized(
              language,
              'Открыть исходник Markdown',
              'Open Markdown source',
            ),
            hint: 'doc-source',
            onPressed: () =>
                model.openExternal(_docsSourceLink(path, language, target)),
          );
    final articleTitle = Row(
      spacing: 8,
      children: [
        if (path != null)
          CopyLinkMark(
            key: ValueKey(path),
            link: () => linkTo(null),
            width: 44,
            height: 44,
            label: localized(
              language,
              'Скопировать ссылку на статью',
              'Copy article link',
            ),
            hint: 'doc-copy-title',
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title ?? '',
              key: const ValueKey('docs-article-title'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
      ],
    );

    return WorkspaceSurface(
      key: const ValueKey('docs-article'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              wide ? _docsArticleInset : 14,
              12,
              14,
              8,
            ),
            child: wide
                ? Row(
                    spacing: 6,
                    children: [
                      Expanded(child: articleTitle),
                      ?articleSource,
                      ...controls,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: controls,
                            ),
                          ),
                          _exitDocs(language),
                        ],
                      ),
                      if (path != null)
                        Row(
                          spacing: 4,
                          children: [
                            Expanded(child: articleTitle),
                            ?articleSource,
                          ],
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1, color: workspaceBorder),
          if (find.query != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: DocFindBar(
                controller: _findField,
                focusNode: _findFocus,
                language: language,
                font: 16,
                count: find.count,
                current: find.at,
                onChanged: _findTyped,
                onStep: _findStep,
                onClose: _closeFind,
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                fit: StackFit.expand,
                children: [
                  if (reader != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: DocBody(
                        reader: reader,
                        raw: false,
                        codeFont: codeFont,
                        accent: libraryColor,
                        linkOf: (anchor) => linkTo(anchor),
                        find: switch (find.query) {
                          final String query when query.isNotEmpty => MdFind(
                            query,
                            find.at,
                          ),
                          _ => null,
                        },
                        onFound: _findCounted,
                        sides: wide ? _docsArticleInset : 14,
                      ),
                    )
                  else if (_failure case final failure?)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: CatalogError(
                          language: language,
                          error: failure,
                          retry: _load,
                        ),
                      ),
                    )
                  else
                    Center(
                      child: _tree == null
                          ? CircularProgressIndicator(
                              color: libraryColor,
                              strokeWidth: 2,
                            )
                          : Text(
                              localized(language, 'Пусто', 'Empty'),
                              style: const TextStyle(color: workspaceSecondary),
                            ),
                    ),
                  if (!wide && _menu) ...[
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _menu = false),
                      child: const ColoredBox(color: Color(0x99000000)),
                    ),
                    PositionedDirectional(
                      start: 4,
                      top: 4,
                      bottom: 4,
                      width: min(320.0, constraints.maxWidth * .88),
                      child: EscapeTarget(
                        kind: EscapeKind.close,
                        onEscape: () => setState(() => _menu = false),
                        child: _sidebar(language, wide: false),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// How the person is told to open the search: the key of the platform.
  String _searchKeys([String key = 'K']) {
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return apple ? 'Cmd+$key' : 'Ctrl+$key';
  }

  /// The rows the sidebar shows: a folded group hides what is under it.
  Iterable<({DocNode node, int depth})> _rows(
    List<DocNode> nodes, [
    int depth = 0,
  ]) sync* {
    for (final node in nodes) {
      yield (node: node, depth: depth);
      if (node.isGroup && _open.contains(node.id)) {
        yield* _rows(node.items, depth + 1);
      }
    }
  }
}
