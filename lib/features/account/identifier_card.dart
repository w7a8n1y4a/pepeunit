import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

enum IdentifierKind { publicKeyHash, wallet, recipient }

class IdentifierCard extends StatelessWidget {
  const IdentifierCard({
    required this.value,
    required this.label,
    required this.kind,
    super.key,
  });

  final String value;
  final String label;
  final IdentifierKind kind;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final hash = kind == IdentifierKind.publicKeyHash;
    final copy = switch (kind) {
      IdentifierKind.publicKeyHash => t('Скопировать хэш', 'Copy hash'),
      IdentifierKind.wallet => t(
        'Скопировать адрес кошелька',
        'Copy wallet address',
      ),
      IdentifierKind.recipient => t(
        'Скопировать адрес инстанса',
        'Copy instance address',
      ),
    };
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(label, style: const TextStyle(color: workspaceSecondary)),
              SelectableText(
                value,
                textScaler: codeTextScalerOf(context),
                style: TextStyle(
                  fontFamily: codeFontOf(context),
                  fontSize: hash ? 12 : 13,
                ),
              ),
            ],
          ),
        ),
        CatalogButton(
          key: hash ? const ValueKey('profile-copy-hash') : null,
          hint: hash ? 'profile-copy-hash' : null,
          label: copy,
          icon: Icons.copy_outlined,
          iconOnly: true,
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            String result;
            try {
              await Clipboard.setData(ClipboardData(text: value));
              result = hash
                  ? t('Хэш скопирован', 'Hash copied')
                  : t('Адрес скопирован', 'Address copied');
            } on PlatformException {
              result = hash
                  ? t('Не удалось скопировать хэш', 'Could not copy the hash')
                  : t('Не удалось скопировать адрес', 'Could not copy address');
            }
            if (context.mounted) {
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(result)));
            }
          },
        ),
      ],
    );
  }
}
