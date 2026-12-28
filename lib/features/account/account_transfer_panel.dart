import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../api/pepeunit_api.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'profile_preferences.dart';

class AccountTransferPanel extends StatefulWidget {
  const AccountTransferPanel({super.key});
  @override
  State<AccountTransferPanel> createState() => _TransferState();
}

class _TransferState extends State<AccountTransferPanel> {
  final _key = TextEditingController();
  Uint8List? _file;
  String? _working;
  String? _error;
  String? _message;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _run(String action) async {
    if (_working != null) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    setState(() {
      _working = action;
      _error = null;
      _message = null;
    });
    try {
      switch (action) {
        case 'export':
          if (await model.exportAccount() && mounted) {
            setState(
              () => _message = localized(
                language,
                'Архив сохранён. Ключ придёт в личном уведомлении.',
                'Archive saved. A private notification will contain the key.',
              ),
            );
          }
        case 'pick':
          final bytes = await model.files.pick(
            dialogTitle: localized(
              language,
              'Выбрать архив аккаунта',
              'Choose account archive',
            ),
            extensions: const ['cms'],
            maxBytes: accountArchiveLimit,
          );
          if (mounted && bytes != null) {
            setState(() {
              _file = bytes;
              _key.clear();
            });
          }
        case 'import':
          await model.importAccount(_file!, _key.text.trim());
          if (mounted) {
            setState(() {
              _key.clear();
              _file = null;
              _message = localized(
                language,
                'Импорт запущен. Результат придёт в уведомлениях.',
                'Import started. Check notifications for the result.',
              );
            });
          }
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final lang = model.vault.language;
    String text(String ru, String en) => localized(lang, ru, en);
    final notifications = model.target?.notifications != false;
    final busy = _working != null;
    final valid = RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(_key.text.trim());
    return DetailSection(
      title: text('Перенос аккаунта', 'Account transfer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            notifications
                ? text(
                    'Скачайте зашифрованный архив с исходного инстанса. Ключ придёт в личном уведомлении. На целевом инстансе выберите архив и введите ключ. Лимит — 10 МиБ.',
                    'Download the encrypted archive from the source instance. Find the key in your private notifications. On the target instance, choose the archive and enter the key. The limit is 10 MiB.',
                  )
                : text(
                    'Для экспорта включите личные уведомления на инстансе.',
                    'Enable private notifications on this instance to export your account.',
                  ),
            style: const TextStyle(color: workspaceSecondary),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              CatalogButton(
                label: text('Скачать архив', 'Export archive'),
                hint: 'export-account',
                icon: Icons.download_outlined,
                busy: _working == 'export',
                onPressed: busy || !notifications ? null : () => _run('export'),
              ),
              CatalogButton(
                label: text('Выбрать архив', 'Choose archive'),
                hint: 'choose-archive',
                icon: Icons.folder_open_outlined,
                busy: _working == 'pick',
                onPressed: busy ? null : () => _run('pick'),
              ),
            ],
          ),
          if (_file != null) ...[
            Text(
              text(
                'Загрузите архив только на доверенный инстанс. Импорт обновит профиль и настройки, добавит аппараты и дашборды. История и настройки DataPipe останутся на исходном инстансе.',
                'Only upload your archive to a trusted instance. Import updates your profile and settings and adds units and dashboards. DataPipe history and settings stay on the source instance.',
              ),
            ),
            SecretVisibility(
              key: ObjectKey(_file),
              enabled: !busy,
              builder: (obscure, toggle) => TextField(
                controller: _key,
                obscureText: obscure,
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                decoration: profileInputDecoration(
                  context,
                  hint: text('Ключ из уведомления', 'Key from notification'),
                ).copyWith(suffixIcon: toggle),
                onChanged: (_) => setState(() => _error = null),
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                CatalogButton(
                  label: text('Импортировать', 'Import account'),
                  hint: 'import-account',
                  icon: Icons.upload_outlined,
                  primary: true,
                  busy: _working == 'import',
                  onPressed: busy || !valid ? null : () => _run('import'),
                ),
                CatalogButton(
                  label: text('Отмена', 'Cancel'),
                  hint: 'cancel-import',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          _file = null;
                          _key.clear();
                          _error = null;
                        }),
                ),
              ],
            ),
          ],
          if (_error case final error?)
            CatalogError(language: lang, error: error),
          if (_message case final message?)
            Semantics(liveRegion: true, child: Text(message)),
        ],
      ),
    );
  }
}
