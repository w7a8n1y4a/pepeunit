import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboards_chrome.dart';

class PanelCreationForm extends StatefulWidget {
  const PanelCreationForm({
    required this.dashboardUuid,
    required this.onCreated,
    this.onCancel,
    super.key,
  });

  final String dashboardUuid;
  final ValueChanged<DashboardPanel> onCreated;
  final VoidCallback? onCancel;

  @override
  State<PanelCreationForm> createState() => _PanelCreationFormState();
}

class _PanelCreationFormState extends State<PanelCreationForm> {
  final _title = TextEditingController();
  String _type = panelTypes.first.value;
  String? _failure;
  String? _issue;
  var _busy = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final name = localized(language, 'Название', 'Title');
    final type = localized(language, 'Тип', 'Type');
    return WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
          HintTarget(
            id: 'name',
            title: name,
            color: dashboardsColor,
            child: TextField(
              key: const ValueKey('panel-title'),
              controller: _title,
              enabled: !_busy,
              decoration: InputDecoration(
                isCollapsed: false,
                labelText: name,
                errorText: _issue,
                contentPadding: const EdgeInsets.all(12),
                border: const OutlineInputBorder(),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: workspaceBorder),
                ),
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.-]')),
                LengthLimitingTextInputFormatter(20),
              ],
              onChanged: (_) {
                if (_issue != null) setState(() => _issue = null);
              },
              onSubmitted: (_) => _create(),
              textInputAction: TextInputAction.done,
            ),
          ),
          HintTarget(
            id: 'type',
            title: type,
            color: dashboardsColor,
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(
                isCollapsed: false,
                labelText: type,
                contentPadding: const EdgeInsets.all(12),
                border: const OutlineInputBorder(),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: workspaceBorder),
                ),
              ),
              items: [
                for (final item in panelTypes)
                  DropdownMenuItem(
                    value: item.value,
                    child: Text(item.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _type = value);
                    },
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(language, 'Создать', 'Create'),
                icon: Icons.add,
                hint: 'create',
                primary: true,
                onPressed: _busy ? null : _create,
              ),
              if (widget.onCancel != null)
                CatalogButton(
                  label: localized(language, 'Отмена', 'Cancel'),
                  icon: Icons.close,
                  hint: 'button-close',
                  onPressed: _busy ? null : widget.onCancel,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _create() async {
    if (_busy) return;
    final model = AppScope.of(context);
    final title = _title.text.trim();
    if (!dashboardNameOk(title)) {
      setState(() {
        _issue = dashboardNameIssue(model.vault.language);
        _failure = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _issue = null;
      _failure = null;
    });
    try {
      final panel = await model.createPanel(
        dashboardUuid: widget.dashboardUuid,
        title: title,
        type: _type,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _title.clear();
      });
      widget.onCreated(panel);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
