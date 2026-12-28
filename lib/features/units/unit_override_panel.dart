import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

class UnitOverridePanel extends StatefulWidget {
  const UnitOverridePanel({
    required this.unit,
    required this.onChanged,
    super.key,
  });
  final Unit unit;
  final Future<void> Function() onChanged;
  @override
  State<UnitOverridePanel> createState() => _OverrideState();
}

class _OverrideState extends State<UnitOverridePanel> {
  String? _pending;
  String? _failure;
  bool _sent = false;

  Future<void> _run(String action) async {
    final model = AppScope.of(context);
    final uuid = widget.unit.uuid;
    if (_pending != null) return;
    setState(() {
      _pending = action;
      _failure = null;
      _sent = false;
    });
    try {
      switch (action) {
        case 'upload':
          if (!await model.uploadEnvironmentOverride(uuid)) return;
        case 'cancel':
          await model.cancelEnvironmentOverride(uuid);
        case 'send':
          await model.sendUnitCommand(uuid, 'env_update');
          if (mounted) setState(() => _sent = true);
      }
      if (mounted) await widget.onChanged();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = AppScope.of(context).vault.language;
    String text(String ru, String en) => localized(lang, ru, en);
    final waiting = widget.unit.hasEnvOverride;
    return DetailSection(
      title: text('Переход на другой инстанс', 'Move to another instance'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            waiting
                ? text(
                    'Разовый .env ожидает получения. Аппарат заберёт его при следующем запросе окружения.',
                    'A one-time .env is ready. The unit will receive it the next time it requests its environment.',
                  )
                : text(
                    'Скачайте полный .env этого аппарата на целевом инстансе. Загрузите файл здесь и отправьте EnvUpdate. Первый отчёт на целевом инстансе подтвердит переход.',
                    'Download the full .env for this unit on the target instance. Upload it here and send EnvUpdate. The first report on the target instance confirms the move.',
                  ),
            style: const TextStyle(color: workspaceSecondary),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!waiting)
                CatalogButton(
                  label: text('Загрузить .env', 'Upload .env'),
                  hint: 'upload-override',
                  icon: Icons.upload_file,
                  busy: _pending == 'upload',
                  onPressed: _pending == null ? () => _run('upload') : null,
                ),
              if (waiting) ...[
                CatalogButton(
                  label: text('Отправить EnvUpdate', 'Send EnvUpdate'),
                  hint: 'send-override',
                  icon: Icons.send,
                  busy: _pending == 'send',
                  onPressed: _pending == null ? () => _run('send') : null,
                ),
                CatalogButton(
                  label: text('Отменить выдачу', 'Cancel delivery'),
                  hint: 'cancel-override',
                  icon: Icons.clear,
                  busy: _pending == 'cancel',
                  onPressed: _pending == null ? () => _run('cancel') : null,
                ),
              ],
            ],
          ),
          if (_sent)
            Text(
              text(
                'Команда отправлена. Проверьте первый отчёт на целевом инстансе.',
                'Command sent. Check the first report on the target instance.',
              ),
            ),
          if (_failure case final error?)
            CatalogError(language: lang, error: error),
        ],
      ),
    );
  }
}
