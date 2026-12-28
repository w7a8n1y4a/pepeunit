import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../api/pepeunit_api.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_input.dart';
import 'account_action_card.dart';

class AccountTransferPanel extends StatefulWidget {
  const AccountTransferPanel({super.key});
  @override
  State<AccountTransferPanel> createState() => _TransferState();
}

class _TransferState extends State<AccountTransferPanel> {
  final _key = TextEditingController();
  final _form = GlobalKey();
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
                'Архив сохранён. Откройте уведомление «Account Export Key» и нажмите «Скопировать ключ».',
                'Archive saved. Open the “Account Export Key” notification and select “Copy key”.',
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
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_form.currentContext case final form?) {
                Scrollable.ensureVisible(
                  form,
                  alignmentPolicy:
                      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                );
              }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        AccountActionPair(
          AccountActionCard(
            title: text('Скачать архив', 'Export archive'),
            description: notifications
                ? text(
                    'Сохранить зашифрованный архив с этого инстанса. Ключ придёт в личном уведомлении.',
                    'Save an encrypted archive from this instance. You’ll receive the key in a private notification.',
                  )
                : text(
                    'Для экспорта включите личные уведомления на инстансе.',
                    'Enable private notifications on this instance to export your account.',
                  ),
            hint: 'export-account',
            icon: 'assets/icons/actions/download.svg',
            accent: accessColor,
            busy: _working == 'export',
            onPressed: busy || !notifications ? null : () => _run('export'),
          ),
          AccountActionCard(
            title: text('Выбрать архив', 'Choose archive'),
            description: text(
              'Выбрать файл .cms до 10 МиБ для переноса данных на этот инстанс. Понадобится ключ из уведомления.',
              'Choose a .cms file up to 10 MiB to transfer data to this instance. You’ll need the key from the notification.',
            ),
            hint: 'choose-archive',
            icon: 'assets/icons/objects/archive.svg',
            accent: addColor,
            busy: _working == 'pick',
            onPressed: busy ? null : () => _run('pick'),
          ),
        ),
        if (_file != null)
          DetailSection(
            key: _form,
            title: text('Импорт аккаунта', 'Account import'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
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
                    decoration: workspaceInputDecoration(
                      context,
                      hint: text(
                        'Ключ из уведомления',
                        'Key from notification',
                      ),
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
            ),
          ),
        if (_error case final error?)
          CatalogError(language: lang, error: error),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
      ],
    );
  }
}
