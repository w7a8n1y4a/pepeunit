import 'package:flutter/material.dart';

import '../../dashboards/dashboard_values.dart';
import '../../hive/hex_scene.dart' show modalFillOpacity;
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

String dashboardUnitChoice(String code, String language) {
  final label = dashboardUnitLabel(code, language: language);
  return label.isEmpty || label == code ? code : '$label · $code';
}

class DashboardValuePicker extends StatefulWidget {
  const DashboardValuePicker.units({
    required this.language,
    required this.targets,
    required this.selected,
    required bool Function(String) this.compatible,
    super.key,
  });

  const DashboardValuePicker.fields({
    required this.language,
    required this.targets,
    super.key,
  }) : selected = null,
       compatible = null;

  final String language;
  final List<String> targets;
  final String? selected;
  final bool Function(String)? compatible;

  @override
  State<DashboardValuePicker> createState() => _DashboardValuePickerState();
}

class _DashboardValuePickerState extends State<DashboardValuePicker> {
  String _query = '';

  bool get _units => widget.compatible != null;
  String _t(String ru, String en) => localized(widget.language, ru, en);
  String _label(String value) =>
      _units ? dashboardUnitChoice(value, widget.language) : value;

  bool _customUnit(String value) =>
      value.isNotEmpty &&
      value.length <= 32 &&
      widget.compatible?.call(value) == true;

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
    final selected = widget.selected;
    final targets = <String>{
      if (_customUnit(_query)) _query,
      if (query.isEmpty &&
          selected != null &&
          widget.compatible?.call(selected) == true)
        selected,
      for (final item in widget.targets)
        if (query.isEmpty || _label(item).toLowerCase().contains(query)) item,
    }.toList(growable: false);
    final height = MediaQuery.sizeOf(context).height;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      constraints: _units ? const BoxConstraints(maxWidth: 480) : null,
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: _units ? 480 : 440,
        height: _units ? (height * .72).clamp(240, 600) : height * .6,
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
                        _units
                            ? _t('Единица измерения', 'Measurement unit')
                            : _t('Вставить поле', 'Insert field'),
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
                enableSuggestions: !_units,
                onChanged: (value) => setState(() => _query = value.trim()),
                onSubmitted: (value) {
                  if (_units) {
                    final target = value.trim();
                    if (_customUnit(target)) Navigator.pop(context, target);
                  } else if (targets.length == 1) {
                    Navigator.pop(context, targets.single);
                  }
                },
                decoration: _units
                    ? InputDecoration(
                        labelText: _t(
                          'Название или код UCUM',
                          'Name or UCUM code',
                        ),
                        prefixIcon: const Icon(Icons.search),
                      )
                    : InputDecoration(
                        hintText: _t('Поиск полей', 'Search fields'),
                        isCollapsed: false,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(Icons.search),
                      ),
              ),
              Expanded(
                child: targets.isEmpty
                    ? Center(
                        child: Text(
                          _units
                              ? _t(
                                  'Нет подходящих единиц',
                                  'No compatible units',
                                )
                              : _t('Поля не найдены', 'No matching fields'),
                        ),
                      )
                    : ListView.builder(
                        itemCount: targets.length,
                        itemBuilder: (context, index) {
                          final target = targets[index];
                          return ListTile(
                            title: Text(
                              _label(target),
                              textScaler: _units
                                  ? null
                                  : codeTextScalerOf(context),
                              style: _units
                                  ? null
                                  : TextStyle(fontFamily: codeFontOf(context)),
                            ),
                            trailing: target == widget.selected
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, target),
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
