import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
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
    super.key,
  });

  final Unit unit;
  final String language;
  final String? algorithm;
  final Uri? schema;
  final Uri? docsBaseUrl;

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
        workspaceSecondary,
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

    final installed = deviceTag(unit);
    final selected = unit.tag?.trim() ?? '';
    final branch = unit.branch.trim();
    final asset = unit.asset?.trim() ?? '';
    final status = firmwareStatusLabel(language, unit.firmwareStatus);
    final statusError = unit.firmwareError?.trim() ?? '';
    final lastUpdate = shortStamp(unit.firmwareAt);
    final statusTone = WorkspaceStatusTone.fromResult(unit.firmwareStatus);
    final firmwareCards = [
      if (unit.hasEnvOverride)
        _FactCard(
          compact: true,
          title: text('Разовый .env', 'One-time .env'),
          icon: Icons.schedule,
          primary: text('Ожидает получения', 'Waiting for delivery'),
          lines: [
            text(
              'Управление во вкладке «Установка».',
              'Manage it on the Installation tab.',
            ),
          ],
        ),
      _FactCard(
        compact: true,
        title: text('Версии', 'Versions'),
        icon: Icons.developer_board_outlined,
        primary: selected.isEmpty
            ? null
            : '${text('Выбрано', 'Selected')} $selected',
        lines: [
          if (installed.isNotEmpty)
            '${text('Устройство', 'Device')} $installed',
          if (installed.isEmpty && selected.isEmpty)
            text('Нет данных о версиях', 'No version data'),
        ],
      ),
      _FactCard(
        compact: true,
        title: text('Ветка', 'Branch'),
        icon: Icons.account_tree_outlined,
        primary: branch.isEmpty ? null : branch,
        lines: [
          if (branch.isEmpty) text('Ветка не выбрана', 'No branch selected'),
        ],
      ),
      _FactCard(
        compact: true,
        title: text('Файл релиза', 'Release asset'),
        icon: Icons.insert_drive_file_outlined,
        primary: asset.isEmpty ? null : asset,
        lines: [if (asset.isEmpty) text('Файл не выбран', 'No asset selected')],
      ),
      _FactCard(
        compact: true,
        title: text('Обновление', 'Latest update'),
        icon: Icons.system_update_alt,
        primary: status == '—' ? null : status,
        primaryColor: statusTone == WorkspaceStatusTone.neutral
            ? null
            : statusTone.color,
        lines: [
          if (lastUpdate != '—') lastUpdate,
          if (statusError.isNotEmpty)
            _describeUpdateError(statusError, language),
          if (status == '—' && lastUpdate == '—' && statusError.isEmpty)
            text('Обновлений пока нет', 'No updates yet'),
        ],
        action: statusError.isEmpty
            ? null
            : CatalogButton(
                label: text('Скопировать ошибку', 'Copy error'),
                icon: Icons.copy,
                iconOnly: true,
                hint: 'button-copy',
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: statusError)),
              ),
      ),
    ];
    final description = algorithm?.trim() ?? '';
    final image = firmwareLink(schema?.toString());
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
        _FactGrid(
          cards: firmwareCards,
          minimumWidth: 184,
          cardHeight: _FactCard.compactHeight(
            MediaQuery.textScalerOf(context),
            hasError: statusError.isNotEmpty,
          ),
        ),
        if (description.isNotEmpty)
          DetailSection(
            title: text('Алгоритм работы', 'Operating instructions'),
            child: FirmwareMarkdown(source: description, baseUrl: docsBaseUrl),
          ),
        if (image != null) FirmwareDiagram(image: image, language: language),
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

const _gridGap = 12.0;

class _FactGrid extends StatelessWidget {
  const _FactGrid({
    required this.cards,
    required this.minimumWidth,
    this.cardHeight,
  });

  final List<Widget> cards;
  final double minimumWidth;
  final double? cardHeight;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final textScale = math.max(1.0, scaler.scale(14) / 14);
        final fit =
            (constraints.maxWidth + _gridGap) ~/
            (minimumWidth * textScale + _gridGap);
        final height = cardHeight;
        if (height == null) {
          return _UniformFactGrid(
            columns: fit.clamp(1, math.min(cards.length, 3)),
            children: cards,
          );
        }
        final columns = fit >= 4 ? 4 : (fit >= 2 ? 2 : 1);
        final width =
            (constraints.maxWidth - (columns - 1) * _gridGap) / columns;
        return Wrap(
          spacing: _gridGap,
          runSpacing: _gridGap,
          children: [
            for (final card in cards)
              SizedBox(width: width, height: height, child: card),
          ],
        );
      },
    ),
  );
}

class _UniformFactGrid extends MultiChildRenderObjectWidget {
  const _UniformFactGrid({required this.columns, required super.children});

  final int columns;

  @override
  _UniformFactLayout createRenderObject(BuildContext context) =>
      _UniformFactLayout(columns, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _UniformFactLayout renderObject,
  ) => renderObject.updateLayout(columns, Directionality.of(context));
}

class _FactCell extends ContainerBoxParentData<RenderBox> {}

class _UniformFactLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FactCell>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FactCell> {
  _UniformFactLayout(this._columns, this._direction);

  int _columns;
  TextDirection _direction;

  void updateLayout(int columns, TextDirection direction) {
    if (_columns == columns && _direction == direction) return;
    _columns = columns;
    _direction = direction;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FactCell) child.parentData = _FactCell();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final cardWidth = (width - (_columns - 1) * _gridGap) / _columns;
    final naturalSize = BoxConstraints.tightFor(width: cardWidth);
    final children = getChildrenAsList();
    var height = 0.0;
    // Measure wrapped values at the final column width before sizing the rows.
    for (final child in children) {
      child.layout(naturalSize, parentUsesSize: true);
      height = math.max(height, child.size.height);
    }

    final rows = (children.length / _columns).ceil();
    size = constraints.constrain(
      Size(width, rows * height + math.max(0, rows - 1) * _gridGap),
    );
    final cardSize = BoxConstraints(
      minWidth: cardWidth,
      maxWidth: cardWidth,
      minHeight: height,
    );
    for (final (index, child) in children.indexed) {
      child.layout(cardSize, parentUsesSize: true);
      final x = (index % _columns) * (cardWidth + _gridGap);
      final y = (index ~/ _columns) * (height + _gridGap);
      (child.parentData! as _FactCell).offset = Offset(
        _direction == TextDirection.ltr ? x : width - cardWidth - x,
        y,
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _FactCard extends StatelessWidget {
  const _FactCard({
    required this.title,
    required this.icon,
    required this.lines,
    this.accent,
    this.highlightValue = false,
    this.primary,
    this.primaryColor,
    this.action,
    this.compact = false,
  });

  final String title;
  final IconData icon;
  final List<String> lines;
  final Color? accent;
  final bool highlightValue;
  final String? primary;
  final Color? primaryColor;
  final Widget? action;
  final bool compact;

  static const _inset = 14.0;
  static const _spacing = 6.0;
  static const _primarySize = 22.0;
  static const _primaryLineHeight = 1.18;
  static const _lineHeight = 1.25;

  static double compactHeight(TextScaler scaler, {required bool hasError}) {
    final title = math.max(20, (scaler.scale(16) * _lineHeight).ceilToDouble());
    final primary = (scaler.scale(_primarySize) * _primaryLineHeight)
        .ceilToDouble();
    final detail = (scaler.scale(14) * _lineHeight).ceilToDouble();
    final body = hasError
        ? _spacing * 3 + math.max(44, 2 * primary) + 3 * detail
        : _spacing * 2 + 2 * primary + detail;
    return _inset * 2 + title + body;
  }

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    color: accent?.withValues(alpha: .48),
    padding: const EdgeInsets.all(_inset),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _spacing,
      children: [
        Row(
          spacing: 7,
          children: [
            Icon(icon, size: 20, color: accent ?? workspaceSecondary),
            Expanded(
              child: Text(
                title,
                maxLines: compact ? 1 : null,
                overflow: compact ? TextOverflow.ellipsis : null,
                style: compact
                    ? Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 16, height: _lineHeight)
                    : Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        if (primary != null || action != null)
          Row(
            spacing: _spacing,
            children: [
              if (primary case final value?)
                Expanded(
                  child: _boundedText(
                    value,
                    maxLines: 2,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: primaryColor,
                      fontSize: _primarySize,
                      height: _primaryLineHeight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ?action,
            ],
          ),
        for (final (index, line) in lines.indexed)
          if (compact)
            _boundedText(
              line,
              maxLines: action != null && index == lines.length - 1 ? 2 : 1,
              style: const TextStyle(
                color: workspaceSecondary,
                fontSize: 14,
                height: _lineHeight,
              ),
            )
          else
            Text(
              line,
              style: highlightValue && index == 0
                  ? Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: accent)
                  : null,
            ),
      ],
    ),
  );

  Widget _boundedText(
    String value, {
    required int maxLines,
    TextStyle? style,
  }) => Tooltip(
    message: value,
    excludeFromSemantics: true,
    child: Text(
      value,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}
