import 'package:flutter/material.dart';

import '../../federation/contract.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

/// The same two endpoints are reviewed by both signers.
class ContractPanel extends StatelessWidget {
  const ContractPanel({
    required this.contract,
    required this.language,
    super.key,
  });

  final LinkContract contract;
  final String language;

  @override
  Widget build(BuildContext context) {
    String t(String ru, String en) => localized(language, ru, en);
    Widget endpoint(String label, ContractEnd end) => WorkspaceSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          for (final (name, value) in [
            (t('Инстанс', 'Instance'), end.instance),
            (t('Владелец', 'Owner'), end.owner),
            (t('Аппарат', 'Unit'), end.unit),
            (t('Топик', 'Topic'), end.io),
          ]) ...[
            Text(name, style: const TextStyle(color: workspaceSecondary)),
            SelectableText(value),
          ],
        ],
      ),
    );
    final output = endpoint(t('Выход', 'Output'), contract.output);
    final input = endpoint(t('Вход', 'Input'), contract.input);
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableText(
          '${t('Предложение', 'Proposal')} · ${contract.proposal}',
        ),
        Text(
          contract.initiatedByInput
              ? t('Инициатор — владелец входа', 'Proposed by the input owner')
              : t(
                  'Инициатор — владелец выхода',
                  'Proposed by the output owner',
                ),
        ),
        LayoutBuilder(
          builder: (_, bounds) => bounds.maxWidth >= 600
              ? Row(
                  spacing: 10,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: output),
                    Expanded(child: input),
                  ],
                )
              : Column(spacing: 10, children: [output, input]),
        ),
      ],
    );
  }
}
