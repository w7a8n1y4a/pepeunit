import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../account/error_reader.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

class InstanceOperations extends StatefulWidget {
  const InstanceOperations({super.key});

  @override
  State<InstanceOperations> createState() => _InstanceOperationsState();
}

class _InstanceOperationsState extends State<InstanceOperations> {
  String? _pending;
  var _submitted = false;
  String? _failure;
  var _confirmReboot = false;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final signedIn = target?.signedIn == true;
    final owner = signedIn && target?.ownsInstance == true;
    final staff = signedIn && target?.managesPeers == true;
    final portrait = model.portraitOf(target?.url ?? '');
    final permitted = operationActions(
      owner: owner,
      staff: staff,
      federation: portrait?.federation != false,
    );
    final commands = [
      (
        'tests',
        localized(language, 'Тесты', 'Tests'),
        localized(
          language,
          'Запустить API E2E на этом инстансе. Отчёт придёт в уведомлениях.',
          'Run API E2E on this instance. Check notifications for the report.',
        ),
        model.runIntegrationTests,
      ),
      (
        'scan-all',
        localized(language, 'Опросить соседей', 'Poll neighbors'),
        localized(
          language,
          'Обновить состояние известных инстансов.',
          'Refresh the status of neighboring instances.',
        ),
        model.scanAll,
      ),
      (
        'update-repos',
        localized(language, 'Обновить репозитории', 'Update repositories'),
        localized(
          language,
          'Синхронизировать все репозитории инстанса.',
          'Synchronize all repositories on the instance.',
        ),
        model.updateAllRepos,
      ),
      (
        'update-units',
        localized(language, 'Обновить все аппараты', 'Update all units'),
        localized(
          language,
          'Запросить обновление аппаратов.',
          'Request updates for units.',
        ),
        model.bulkUpdateUnits,
      ),
      (
        'reboot',
        localized(language, 'Перезапуск', 'Reboot'),
        localized(
          language,
          'Перезапустить сервер инстанса.',
          'Restart the instance server.',
        ),
        model.reboot,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        DetailSection(
          title: localized(language, 'Команды инстанса', 'Instance commands'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (id, label, description, invoke) in commands)
                if (permitted.contains(id))
                  _command(id, label, description, invoke, language),
            ],
          ),
        ),
        if (_submitted)
          Semantics(
            liveRegion: true,
            child: WorkspaceStatusText(
              label: localized(language, 'Команда отправлена', 'Command sent'),
              tone: WorkspaceStatusTone.success,
            ),
          ),
        if (_failure case final failure?)
          WorkspaceSurface(
            isError: true,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ErrorCell(
              message: describeFailure(failure, language),
              detail: LocalFailure.read(failure) == null ? failure : null,
              copyLabel: localized(language, 'Скопировать', 'Copy'),
            ),
          ),
      ],
    );
  }

  Widget _command(
    String id,
    String label,
    String description,
    Future<void> Function() invoke,
    String language,
  ) {
    final dangerous = id == 'reboot';
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(label, style: const TextStyle(fontSize: 18)),
        Text(description, style: const TextStyle(color: workspaceSecondary)),
      ],
    );
    final action = InstanceAction(
      hint: id,
      label: dangerous
          ? localized(language, 'Перезапустить', 'Restart')
          : localized(language, 'Запустить', 'Run'),
      semanticLabel: dangerous
          ? null
          : localized(language, 'Запустить: $label', 'Run: $label'),
      busy: _pending == id,
      primary: dangerous,
      danger: dangerous,
      onPressed: _pending != null
          ? null
          : dangerous
          ? () => setState(() => _confirmReboot = true)
          : () => _run(id, invoke),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: LayoutBuilder(
            builder: (_, box) {
              if (box.maxWidth < 500) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [details, action],
                );
              }
              return Row(
                children: [
                  Expanded(child: details),
                  const SizedBox(width: 14),
                  action,
                ],
              );
            },
          ),
        ),
        if (dangerous && _confirmReboot) ...[
          Text(
            localized(
              language,
              'Перезапустить инстанс?',
              'Restart this instance?',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              InstanceAction(
                hint: 'cancel',
                label: localized(language, 'Отмена', 'Cancel'),
                onPressed: () => setState(() => _confirmReboot = false),
              ),
              InstanceAction(
                hint: 'reboot',
                label: localized(language, 'Подтвердить', 'Confirm'),
                primary: true,
                danger: true,
                onPressed: () {
                  setState(() => _confirmReboot = false);
                  _run(id, invoke);
                },
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _run(String id, Future<void> Function() invoke) async {
    if (_pending != null) return;
    setState(() {
      _pending = id;
      _submitted = false;
      _failure = null;
      _confirmReboot = false;
    });
    try {
      await invoke();
      if (mounted) setState(() => _submitted = true);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }
}

class InstanceAction extends StatelessWidget {
  const InstanceAction({
    required this.hint,
    required this.label,
    required this.onPressed,
    this.semanticLabel,
    this.primary = false,
    this.danger = false,
    this.busy = false,
    super.key,
  });

  final String hint;
  final String label;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final bool primary;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) => CatalogButton(
    label: label,
    hint: hint,
    semanticLabel: semanticLabel,
    primary: primary,
    danger: danger,
    busy: busy,
    onPressed: onPressed,
  );
}
