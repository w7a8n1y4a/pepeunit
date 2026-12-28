import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../locale/languages.dart';
import '../code/editor_text_field.dart';
import '../workspace/workspace_selection.dart';
import 'dashboard_editor_chrome.dart';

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
  Widget build(BuildContext context) => DashboardEditorDialog(
    language: widget.language,
    title: _t('Текстовый блок', 'Text block'),
    editing: widget.panel != null,
    onApply: _apply,
    children: [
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
    ],
  );
}
