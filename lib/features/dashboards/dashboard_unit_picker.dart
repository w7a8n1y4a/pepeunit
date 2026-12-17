import 'package:flutter/material.dart';

import '../../dashboards/dashboard_values.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

String dashboardUnitChoice(String code, String language) {
  final label = dashboardUnitLabel(code, language: language);
  return label.isEmpty || label == code ? code : '$label · $code';
}

class DashboardUnitPicker extends StatefulWidget {
  const DashboardUnitPicker({
    required this.language,
    required this.targets,
    required this.selected,
    required this.compatible,
    super.key,
  });

  final String language;
  final List<String> targets;
  final String? selected;
  final bool Function(String) compatible;

  @override
  State<DashboardUnitPicker> createState() => _DashboardUnitPickerState();
}

class _DashboardUnitPickerState extends State<DashboardUnitPicker> {
  String _query = '';

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
    final selected = widget.selected;
    final targets = <String>{
      if (_query.isNotEmpty && _query.length <= 32 && widget.compatible(_query))
        _query,
      if (query.isEmpty && selected != null && widget.compatible(selected))
        selected,
      for (final unit in widget.targets)
        if (query.isEmpty ||
            dashboardUnitChoice(
              unit,
              widget.language,
            ).toLowerCase().contains(query))
          unit,
    }.toList(growable: false);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxWidth: 480),
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: 480,
        height: (MediaQuery.sizeOf(context).height * .72).clamp(240, 600),
        child: WorkspaceSurface(
          opacity: modalFillOpacity,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        _t('Единица измерения', 'Measurement unit'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: _t('Закрыть', 'Close'),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              TextField(
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (value) => setState(() => _query = value.trim()),
                onSubmitted: (value) {
                  final target = value.trim();
                  if (target.isNotEmpty &&
                      target.length <= 32 &&
                      widget.compatible(target)) {
                    Navigator.pop(context, target);
                  }
                },
                decoration: InputDecoration(
                  labelText: _t('Название или код UCUM', 'Name or UCUM code'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              Expanded(
                child: targets.isEmpty
                    ? Center(
                        child: Text(
                          _t('Нет подходящих единиц', 'No compatible units'),
                        ),
                      )
                    : ListView.builder(
                        itemCount: targets.length,
                        itemBuilder: (context, index) {
                          final unit = targets[index];
                          return ListTile(
                            title: Text(
                              dashboardUnitChoice(unit, widget.language),
                            ),
                            trailing: unit == widget.selected
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, unit),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
