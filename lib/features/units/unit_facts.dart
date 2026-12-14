import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../library/markdown.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../library/md_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'firmware_markdown.dart';

class UnitFacts extends StatelessWidget {
  const UnitFacts({
    required this.unit,
    required this.language,
    this.algorithm,
    this.schema,
    this.docsBaseUrl,
    this.updateAction,
    super.key,
  });

  final Unit unit;
  final String language;
  final String? algorithm;
  final Uri? schema;
  final Uri? docsBaseUrl;
  final Widget? updateAction;

  @override
  Widget build(BuildContext context) {
    String text(String ru, String en) => localized(language, ru, en);

    final telemetry = [
      (
        text('Сеть', 'Network'),
        Icons.lan_outlined,
        const Color(0xFF68DBC8),
        networkLines(unit, language),
      ),
      (
        text('ОЗУ', 'RAM'),
        Icons.memory_outlined,
        const Color(0xFFC5B3FF),
        ramLines(unit, language),
      ),
      (
        text('Флеш-память', 'Flash'),
        Icons.storage_outlined,
        const Color(0xFF89C9FF),
        flashLines(unit, language),
      ),
      (
        text('Время', 'Time'),
        Icons.schedule_outlined,
        const Color(0xFFF4A5C3),
        deviceTimeLines(unit.state, language),
      ),
      (
        text('Процессор', 'CPU'),
        Icons.speed_outlined,
        const Color(0xFF9ED493),
        cpuLines(unit.state, language),
      ),
    ];
    final statusCards = [
      for (final (title, icon, accent, lines) in telemetry)
        if (lines.singleOrNull != '—')
          _FactCard(
            title: title,
            icon: icon,
            lines: lines,
            accent: accent,
            highlightValue: true,
          ),
    ];

    final versions = updateLines(unit, language);
    final asset = unit.asset?.trim() ?? '';
    final status = firmwareStatusLabel(language, unit.firmwareStatus);
    final statusError = unit.firmwareError?.trim() ?? '';
    final lastUpdate = shortStamp(unit.firmwareAt);
    final statusLines = [
      if (lastUpdate != '—') lastUpdate,
      if (statusError.isNotEmpty) _describeUpdateError(statusError, language),
    ];
    final firmwareCards = [
      if (versions.isNotEmpty)
        _FactCard(
          title: text('Версии', 'Versions'),
          icon: Icons.developer_board_outlined,
          lines: versions,
        ),
      _FactCard(
        title: text('Файл релиза', 'Release asset'),
        icon: Icons.insert_drive_file_outlined,
        lines: [
          asset.isEmpty ? text('Файл не выбран', 'No asset selected') : asset,
        ],
      ),
      if (status != '—' || statusLines.isNotEmpty)
        _FactCard(
          title: text('Последнее обновление', 'Latest update'),
          icon: Icons.system_update_alt,
          lines: statusLines,
          action: statusError.isEmpty
              ? null
              : CatalogButton(
                  label: text('Скопировать ошибку', 'Copy error'),
                  icon: Icons.copy,
                  hint: 'button-copy',
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: statusError)),
                ),
          status: status == '—'
              ? null
              : WorkspaceStatus(
                  label: status,
                  tone: unit.firmwareStatus == 'RequestSent'
                      ? WorkspaceStatusTone.pending
                      : WorkspaceStatusTone.fromResult(unit.firmwareStatus),
                ),
        ),
    ];
    final description = algorithm?.trim() ?? '';
    final image = schema;
    final schemaTitle = text('Схема', 'Diagram');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _heading(context, text('Состояние аппарата', 'Unit status')),
        if (statusCards.isEmpty)
          WorkspaceSurface(
            padding: const EdgeInsets.all(14),
            child: Text(
              text(
                'Данных о состоянии пока нет.',
                'No unit status available yet.',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
          )
        else
          _FactGrid(cards: statusCards, minimumWidth: 158),
        _heading(context, text('Прошивка', 'Firmware')),
        _FactGrid(cards: firmwareCards),
        ?updateAction,
        if (description.isNotEmpty)
          DetailSection(
            title: text('Алгоритм работы', 'Operating instructions'),
            child: FirmwareMarkdown(source: description, baseUrl: docsBaseUrl),
          ),
        if (image != null &&
            (image.scheme == 'https' || image.scheme == 'http') &&
            image.host.isNotEmpty &&
            image.userInfo.isEmpty)
          DetailSection(
            title: schemaTitle,
            child: MdView(
              doc: MdDoc(
                blocks: [MdImage(schemaTitle, image.toString())],
                meta: const {},
              ),
              font: 16,
              accent: const Color(0xFF89C9FF),
              canOpen: (_) => false,
              onOpen: (_) {},
              inline: true,
            ),
          ),
      ],
    );
  }

  Widget _heading(BuildContext context, String title) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

String _describeUpdateError(String error, String language) {
  if (error.startsWith('Firmware update was not confirmed within ')) {
    return localized(
      language,
      'Аппарат не подтвердил обновление прошивки вовремя.',
      'The unit did not confirm the firmware update in time.',
    );
  }
  if (error.startsWith('MQTT Error: ')) {
    return localized(
      language,
      'Не удалось отправить команду обновления через MQTT.',
      'The firmware update command could not be sent over MQTT.',
    );
  }
  return describeFailure(error, language);
}

class _FactGrid extends StatelessWidget {
  const _FactGrid({required this.cards, this.minimumWidth = 212});

  final List<Widget> cards;
  final double minimumWidth;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final textScale = math.max(
          1.0,
          MediaQuery.textScalerOf(context).scale(14) / 14,
        );
        final columns =
            ((constraints.maxWidth + gap) ~/ (minimumWidth * textScale + gap))
                .clamp(1, math.min(cards.length, 3));
        final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    ),
  );
}

class _FactCard extends StatelessWidget {
  const _FactCard({
    required this.title,
    required this.icon,
    required this.lines,
    this.accent,
    this.highlightValue = false,
    this.status,
    this.action,
  });

  final String title;
  final IconData icon;
  final List<String> lines;
  final Color? accent;
  final bool highlightValue;
  final WorkspaceStatus? status;
  final Widget? action;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    color: accent?.withValues(alpha: .48),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          spacing: 7,
          children: [
            Icon(
              icon,
              size: 20,
              color: accent ?? status?.tone.color ?? workspaceSecondary,
            ),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        ?status,
        for (final (index, line) in lines.indexed)
          Text(
            line,
            style: highlightValue && index == 0
                ? Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: accent)
                : null,
          ),
        ?action,
      ],
    ),
  );
}
