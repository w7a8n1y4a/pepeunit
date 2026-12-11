import 'dart:convert';

import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'dashboard_canvas.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_tile_editor.dart';

final _invalidUrlCharacters = RegExp(r'[\s\x00-\x1f\x7f-\x9f\\]');
final _tileFragment = RegExp(
  r'^tile=([a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12})$',
);
const _emptyTileId = '00000000-0000-0000-0000-000000000000';

String? dashboardFragmentTile(Uri uri) =>
    _tileFragment.firstMatch(uri.fragment)?.group(1)?.toLowerCase();

Uri? dashboardLinkUri(String value) {
  if (value.isEmpty ||
      value.length > 2048 ||
      _invalidUrlCharacters.hasMatch(value)) {
    return null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null || utf8.encode(uri.toString()).length > 2048) return null;
  if (value.startsWith('#')) {
    final tile = dashboardFragmentTile(uri);
    return tile == null || tile == _emptyTileId
        ? null
        : Uri(fragment: 'tile=$tile');
  }
  if (value.startsWith('/') && !uri.hasAuthority && !value.startsWith('//')) {
    return uri;
  }
  if ((uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty) {
    return uri;
  }
  return null;
}

class DashboardLinkTile extends StatelessWidget {
  const DashboardLinkTile({
    required this.link,
    required this.language,
    this.open,
    super.key,
  });

  final DashboardLink link;
  final String language;
  final ValueChanged<Uri>? open;

  @override
  Widget build(BuildContext context) {
    final uri = dashboardLinkUri(link.url);
    final website = uri?.hasScheme == true ? uri : null;
    const externalIcon = Icon(Icons.open_in_new, size: 18);
    return SizedBox.expand(
      child: Tooltip(
        message: link.url,
        child: OutlinedButton.icon(
          onPressed: uri == null || open == null ? null : () => open!(uri),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            disabledForegroundColor: workspaceSecondary,
            overlayColor: dashboardEditorAccent,
            side: const BorderSide(color: workspaceBorder),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            textStyle: const TextStyle(fontSize: 15),
            shape: const BeveledRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(5)),
            ),
          ),
          icon: website == null
              ? const Icon(Icons.link, size: 18)
              : Image.network(
                  website.resolve('/favicon.ico').toString(),
                  width: 18,
                  height: 18,
                  cacheWidth: 32,
                  cacheHeight: 32,
                  webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => externalIcon,
                ),
          label: Text(
            link.label ??
                website?.host ??
                localized(language, 'Открыть ссылку', 'Open link'),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

enum _LinkDestination { website, appPath, tile }

class DashboardLinkEditor extends StatefulWidget {
  const DashboardLinkEditor({
    required this.language,
    required this.position,
    this.panel,
    this.tiles = const [],
    super.key,
  });

  final String language;
  final DashboardTileGeometry position;
  final DashboardPanel? panel;
  final List<DashboardPanel> tiles;

  @override
  State<DashboardLinkEditor> createState() => _DashboardLinkEditorState();
}

class _DashboardLinkEditorState extends State<DashboardLinkEditor> {
  late final _title = TextEditingController(text: widget.panel?.title);
  late final _label = TextEditingController(text: widget.panel?.link?.label);
  late final _website = TextEditingController(
    text: _initialDestination == _LinkDestination.website ? _initialUrl : '',
  );
  late final _appPath = TextEditingController(
    text: _initialDestination == _LinkDestination.appPath ? _initialUrl : '',
  );
  late _LinkDestination _destination = _initialDestination;
  late String? _tile = switch (dashboardLinkUri(_initialUrl)) {
    final uri? when _initialDestination == _LinkDestination.tile =>
      dashboardFragmentTile(uri),
    _ => null,
  };
  bool _showError = false;

  String get _initialUrl => widget.panel?.link?.url ?? '';

  _LinkDestination get _initialDestination {
    if (_initialUrl.startsWith('#')) return _LinkDestination.tile;
    if (_initialUrl.startsWith('/')) return _LinkDestination.appPath;
    return _LinkDestination.website;
  }

  Iterable<DashboardPanel> get _targets =>
      widget.tiles.where((tile) => tile.uuid != widget.panel?.uuid);

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void dispose() {
    _title.dispose();
    _website.dispose();
    _appPath.dispose();
    _label.dispose();
    super.dispose();
  }

  void _apply() {
    final uri = switch (_destination) {
      _LinkDestination.website => switch (dashboardLinkUri(
        _website.text.trim(),
      )) {
        final uri? when uri.hasScheme => uri,
        _ => null,
      },
      _LinkDestination.appPath => switch (dashboardLinkUri(
        _appPath.text.trim(),
      )) {
        final uri? when !uri.hasScheme && uri.path.startsWith('/') => uri,
        _ => null,
      },
      _LinkDestination.tile =>
        _targets.any((target) => target.uuid == _tile)
            ? dashboardLinkUri('#tile=$_tile')
            : null,
    };
    if (uri == null) {
      setState(() => _showError = true);
      return;
    }
    final title = _title.text.trim();
    final label = _label.text.trim();
    final position = widget.position;
    final link = DashboardLink(
      url: uri.toString(),
      label: label.isEmpty ? null : label,
    );
    Navigator.pop<DashboardTileEdit>(context, (
      tile: DashboardPanel(
        uuid: widget.panel?.uuid ?? newDashboardTileId(),
        title: title.isEmpty ? _t('Ссылка', 'Link') : title,
        type: 'link',
        x: position.x,
        y: position.y,
        w: position.w,
        h: position.h,
        link: link,
      ),
      remove: false,
    ));
  }

  void _clearError(String _) {
    if (_showError) setState(() => _showError = false);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int maxLength = 120,
    String? hint,
    String? error,
    bool address = false,
  }) => TextField(
    controller: controller,
    maxLength: maxLength,
    keyboardType: address ? TextInputType.url : TextInputType.text,
    autocorrect: !address,
    onChanged: address ? _clearError : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      counterText: '',
      errorText: _showError ? error : null,
      errorMaxLines: 3,
      isCollapsed: false,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: workspaceBorder),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: dashboardEditorAccent),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  Widget _tileDestination() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      WorkspaceSelect<String>(
        label: _t('Плитка', 'Tile'),
        placeholder: _t('Выберите плитку', 'Choose a tile'),
        value: _tile,
        accent: dashboardEditorAccent,
        options: [
          for (final tile in _targets)
            WorkspaceSelectOption(tile.uuid, tile.title),
        ],
        onChanged: (uuid) => setState(() {
          _tile = uuid;
          _showError = false;
        }),
      ),
      if (_showError)
        Text(
          _t(
            'Выберите плитку на этой панели.',
            'Choose a tile on this dashboard.',
          ),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: dashboardEditorTheme(context),
    child: Dialog(
      insetPadding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxWidth: 560),
      backgroundColor: Colors.transparent,
      child: WorkspaceSurface(
        opacity: modalFillOpacity,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                _t('Ссылка', 'Link'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              _field(_title, _t('Название плитки', 'Tile title')),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    _t('Куда ведёт ссылка', 'Link destination'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  WorkspaceSelect<_LinkDestination>(
                    label: _t('Куда ведёт ссылка', 'Link destination'),
                    value: _destination,
                    accent: dashboardEditorAccent,
                    options: [
                      WorkspaceSelectOption(
                        _LinkDestination.website,
                        _t('Веб-сайт', 'Website'),
                      ),
                      WorkspaceSelectOption(
                        _LinkDestination.appPath,
                        _t('Страница Pepeunit', 'Pepeunit page'),
                      ),
                      WorkspaceSelectOption(
                        _LinkDestination.tile,
                        _t('Плитка этой панели', 'Tile on this dashboard'),
                        enabled: _targets.isNotEmpty,
                      ),
                    ],
                    onChanged: (destination) => setState(() {
                      _destination = destination;
                      _showError = false;
                    }),
                  ),
                ],
              ),
              switch (_destination) {
                _LinkDestination.website => _field(
                  _website,
                  _t('Адрес сайта', 'Website address'),
                  hint: 'https://example.com',
                  error: _t(
                    'Укажите адрес, который начинается с https:// или http://.',
                    'Enter an address that starts with https:// or http://.',
                  ),
                  maxLength: 2048,
                  address: true,
                ),
                _LinkDestination.appPath => _field(
                  _appPath,
                  _t('Путь в Pepeunit', 'Path in Pepeunit'),
                  hint: '/dashboards/search',
                  error: _t(
                    'Укажите путь внутри приложения, который начинается с /.',
                    'Enter an application path that starts with /.',
                  ),
                  maxLength: 2048,
                  address: true,
                ),
                _LinkDestination.tile => _tileDestination(),
              },
              _field(_label, _t('Текст кнопки', 'Button text')),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (widget.panel != null)
                    CatalogButton(
                      label: _t('Удалить', 'Remove'),
                      icon: Icons.delete_outline,
                      hint: 'delete',
                      danger: true,
                      onPressed: () => Navigator.pop<DashboardTileEdit>(
                        context,
                        (tile: null, remove: true),
                      ),
                    ),
                  CatalogButton(
                    label: _t('Отмена', 'Cancel'),
                    icon: Icons.close,
                    hint: 'button-close',
                    onPressed: () => Navigator.pop(context),
                  ),
                  CatalogButton(
                    label: _t('Применить', 'Apply'),
                    icon: Icons.check,
                    hint: 'save-layout',
                    primary: true,
                    onPressed: _apply,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
