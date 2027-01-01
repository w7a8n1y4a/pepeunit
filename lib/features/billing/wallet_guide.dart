import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../library/library.dart';
import '../../locale/languages.dart';
import '../library/docs_page.dart';
import '../library/library_modal.dart';
import '../library/library_theme.dart';
import '../workspace/detail_layout.dart';

enum WalletGuide { create, sign, deposit, instance }

class WalletGuideLink extends StatelessWidget {
  const WalletGuideLink(this.section, {super.key});

  static const _path = 'user/ethereum-wallet';
  final WalletGuide section;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final (label, anchor) = switch (section) {
      WalletGuide.create => (
        t(
          'Как создать кошелёк и подписать сообщение',
          'How to create a wallet and sign a message',
        ),
        null,
      ),
      WalletGuide.sign => (
        t('Как подписать это сообщение', 'How to sign this message'),
        t('подпись-сообщения', 'sign-the-message'),
      ),
      WalletGuide.deposit => (
        t('Как перевести ETH', 'How to send ETH'),
        t('перевод-eth', 'send-eth'),
      ),
      WalletGuide.instance => (
        t(
          'Как настроить кошелёк инстанса',
          'How to set up the instance wallet',
        ),
        t('адрес-инстанса', 'instance-address'),
      ),
    };
    return DetailLink(
      label: label,
      icon: Icons.menu_book_outlined,
      hint: 'wallet-guide',
      location: docsAddress(doc: _path, anchor: anchor),
      onPressed: () {
        // Keep the draft and active signing challenge mounted while reading.
        late final docs = Library.instance.docs(language);
        showGeneralDialog<void>(
          context: context,
          barrierColor: Colors.transparent,
          transitionDuration: Duration.zero,
          pageBuilder: (dialog, _, _) => Material(
            type: MaterialType.transparency,
            child: FutureBuilder<DocsTree>(
              future: docs,
              builder: (_, state) {
                if (state.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final article = state.data?.article(_path);
                return LibraryModal(
                  color: libraryColor,
                  title: label,
                  source:
                      article?.source ??
                      t(
                        'Не удалось открыть инструкцию.',
                        'Could not open the guide.',
                      ),
                  path: _path,
                  docs: state.data,
                  anchor: anchor,
                  onClose: () => Navigator.of(dialog).pop(),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
