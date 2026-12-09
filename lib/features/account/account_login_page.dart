import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/identity.dart';
import '../../account/secret_key_file.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../file_drop.dart';
import '../workspace/workspace_page.dart';
import 'account_action_card.dart';
import 'error_reader.dart';

class AccountLoginPage extends StatefulWidget {
  const AccountLoginPage({super.key});

  @override
  State<AccountLoginPage> createState() => _AccountLoginPageState();
}

class _AccountLoginPageState extends State<AccountLoginPage> {
  String? _failure;
  var _busy = false;
  var _dragHot = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppScope.of(context).vault.hasKey) context.go('/people');
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return WorkspacePage(
      title: localized(language, 'Вход', 'Login'),
      onBack: () => popOrHome(context),
      maxWidth: 620,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          FileDrop(
            enable: !_busy,
            hot: _dragHot,
            onHot: (hot) => setState(() => _dragHot = hot),
            onDrop: (detail) => _dropped(detail, language),
            child: AccountActionCard(
              title: localized(language, 'Загрузка ключа', 'Load key'),
              description: localized(
                language,
                'Выберите файл приватного ключа или перетащите его сюда.',
                'Choose a private key file or drop it here.',
              ),
              icon: 'assets/icons/actions/key_load.svg',
              hint: 'load',
              accent: accessColor,
              onPressed: _busy ? null : () => _pick(language),
              busy: _busy,
              highlighted: _dragHot,
            ),
          ),
          if (_failure case final failure?)
            WorkspaceSurface(
              padding: const EdgeInsets.all(12),
              color: errorColor.withValues(alpha: .44),
              child: ErrorCell(
                message: failure,
                copyLabel: localized(language, 'Скопировать', 'Copy'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pick(String language) async {
    if (_busy) return;
    final model = AppScope.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await model.files.pick(
        dialogTitle: localized(language, 'Выбрать ключ', 'Choose a key'),
      );
      if (!mounted) return;
      if (bytes == null) {
        setState(() => _busy = false);
        return;
      }
      await _accept(bytes, language);
    } catch (_) {
      if (!mounted) return;
      _fail(
        localized(
          language,
          'Не удалось прочитать файл',
          'The file could not be read',
        ),
      );
    }
  }

  Future<void> _dropped(DropDoneDetails detail, String language) async {
    if (_dragHot) setState(() => _dragHot = false);
    if (_busy || detail.files.isEmpty) return;
    setState(() => _busy = true);
    try {
      final bytes = await detail.files.first.readAsBytes();
      if (!mounted) return;
      await _accept(bytes, language);
    } catch (_) {
      if (!mounted) return;
      _fail(
        localized(
          language,
          'Не удалось прочитать файл',
          'The file could not be read',
        ),
      );
    }
  }

  Future<void> _accept(Uint8List bytes, String language) async {
    final model = AppScope.of(context);
    if (bytes.isEmpty) {
      _fail(localized(language, 'Файл пустой', 'The file is empty'));
      return;
    }
    final secret = decodeSecretKeyFile(bytes);
    if (secret == null) {
      _fail(
        localized(
          language,
          'Это не приватный ключ ML-DSA-87',
          'This is not an ML-DSA-87 private key',
        ),
      );
      return;
    }
    final derived = await compute(deriveMlDsa87Public, secret);
    if (!mounted) return;
    if (derived == null) {
      _fail(
        localized(
          language,
          'Это не приватный ключ ML-DSA-87',
          'This is not an ML-DSA-87 private key',
        ),
      );
      return;
    }
    await model.adoptIdentity(
      Identity(publicKey: derived.$1, secretKey: derived.$2),
      loadProfile: true,
    );
    if (!mounted) return;
    context.go('/people');
  }

  void _fail(String message) {
    setState(() {
      _busy = false;
      _failure = message;
    });
  }
}
