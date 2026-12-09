import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

/// Firmware tags, network, memory and clock of a unit.
class UnitInfoPage extends StatefulWidget {
  const UnitInfoPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitInfoPage> createState() => _UnitInfoPageState();
}

class _UnitInfoPageState extends State<UnitInfoPage> {
  Unit? _unit;
  String? _failure;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final unit = _unit;
    return WorkspacePage(
      title: localized(language, 'Информация', 'Information'),
      onBack: () => popOrHome(context),
      child: _loading
          ? const LinearProgressIndicator(minHeight: 2)
          : unit != null
          ? UnitFacts(unit: unit, language: language)
          : CatalogError(language: language, error: _failure!, retry: _load),
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final unit = await model.readUnit(widget.uuid);
      if (mounted) setState(() => _unit = unit);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

class UnitFacts extends StatelessWidget {
  const UnitFacts({required this.unit, required this.language, super.key});

  final Unit unit;
  final String language;

  @override
  Widget build(BuildContext context) {
    final sections = [
      ('Обновления', 'Updates', updateLines(unit, language)),
      ('Сеть', 'Network', networkLines(unit, language)),
      ('RAM', 'RAM', ramLines(unit, language)),
      ('Flash', 'Flash', flashLines(unit, language)),
      ('Время', 'Time', deviceTimeLines(unit.state, language)),
      ('Процессор', 'CPU', cpuLines(unit.state, language)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth >= 540
            ? (constraints.maxWidth - gap) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (ru, en, lines) in sections)
              SizedBox(
                width: width,
                child: DetailSection(
                  title: localized(language, ru, en),
                  child: SelectionArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [for (final line in lines) Text(line)],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
