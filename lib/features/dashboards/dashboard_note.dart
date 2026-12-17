import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../locale/languages.dart';
import '../code/editor_text_field.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_selection.dart';
import 'dashboard_canvas.dart';
import 'dashboard_editor_chrome.dart';
import 'dashboard_tile_editor.dart' show DashboardTileEdit;

class DashboardNoteTile extends StatelessWidget {
  const DashboardNoteTile({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    child: WorkspaceSelection(Text(text)),
  );
}

class DashboardNoteEditor extends StatefulWidget {
  const DashboardNoteEditor({
    required this.language,
    required this.position,
    this.panel,
    super.key,
  });

  final String language;
  final DashboardTileGeometry position;
  final DashboardPanel? panel;

  @override
  State<DashboardNoteEditor> createState() => _DashboardNoteEditorState();
}

class _DashboardNoteEditorState extends State<DashboardNoteEditor> {
  late final _title = TextEditingController(text: widget.panel?.title);
  late final _text = TextEditingController(text: widget.panel?.note);
  String? _error;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _apply() {
    final text = _text.text;
    const limit = DashboardPanel.noteMaxLength;
    final error = text.trim().isEmpty
        ? _t('Введите текст.', 'Enter some text.')
        : text.runes.length > limit
        ? _t('Максимум $limit символов.', 'Use up to $limit characters.')
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final title = _title.text.trim();
    final position = widget.position;
    final tile =
        (widget.panel ??
                DashboardPanel(
                  uuid: newDashboardTileId(),
                  title: '',
                  type: 'note',
                  x: position.x,
                  y: position.y,
                  w: position.w,
                  h: position.h,
                ))
            .copyWith(
              title: title.isEmpty ? _t('Текстовый блок', 'Text block') : title,
              note: text,
            );
    Navigator.pop<DashboardTileEdit>(context, (tile: tile, remove: false));
  }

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
                _t('Текстовый блок', 'Text block'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: _t('Название плитки', 'Tile title'),
                  counterText: '',
                ),
              ),
              EditorTextField(
                controller: _text,
                minLines: 4,
                maxLines: 10,
                maxLength: DashboardPanel.noteMaxLength,
                autocorrect: true,
                enableSuggestions: true,
                decoration: InputDecoration(
                  labelText: _t('Текст', 'Text'),
                  errorText: _error,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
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
