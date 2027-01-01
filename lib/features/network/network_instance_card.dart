part of 'network_instances_table.dart';

class _PhoneInstanceCard extends StatefulWidget {
  const _PhoneInstanceCard({
    required this.row,
    required this.language,
    required this.portrait,
    required this.domainLink,
    required this.cell,
    required this.prices,
    required this.compareRates,
    required this.onOpen,
  });

  final NetworkInstanceRow row;
  final String language;
  final Widget portrait;
  final Widget Function(Widget) domainLink;
  final Widget Function(_Column) cell;
  final Iterable<_Column> prices;
  final bool compareRates;
  final VoidCallback onOpen;

  @override
  State<_PhoneInstanceCard> createState() => _PhoneInstanceCardState();
}

class _PhoneInstanceCardState extends State<_PhoneInstanceCard> {
  bool _expanded = false;

  String t(String ru, String en) => localized(widget.language, ru, en);

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final data = row.data;
    final counts = _instanceCounts(data, widget.language);
    final showRates = widget.compareRates || _expanded;
    final showCounts = !widget.compareRates || _expanded;
    final title = widget.domainLink(
      Text(
        row.title,
        style: workspaceTableTitle.copyWith(
          fontSize: 20,
          height: 1.15,
          color: row.favorite ? addColor : null,
        ),
        maxLines: _expanded ? null : 1,
        overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
      ),
    );
    final details = Row(
      children: [
        widget.portrait,
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              title,
              DefaultTextStyle.merge(
                style: const TextStyle(color: workspaceSecondary),
                child: Wrap(
                  spacing: 7,
                  children: [
                    widget.cell(_Column.trust),
                    if (row.version != null) widget.cell(_Column.version),
                    if (widget.prices.isNotEmpty && data.billing == false)
                      widget.cell(_Column.messages),
                    if (!showRates &&
                        widget.prices.isNotEmpty &&
                        data.billing == true)
                      Text(t('Платный', 'Paid')),
                  ],
                ),
              ),
            ],
          ),
        ),
        Semantics(
          expanded: _expanded,
          child: IconButton(
            key: const ValueKey('network-details'),
            constraints: const BoxConstraints.tightFor(width: 44, height: 48),
            tooltip: _expanded
                ? t('Свернуть подробности', 'Hide details')
                : t('Показать подробности', 'Show details'),
            icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ),
      ],
    );

    return WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        textStyle: DefaultTextStyle.of(context).style,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              link: true,
              child: InkWell(
                onTap: widget.onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 0, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      details,
                      if (showCounts && counts.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Wrap(
                            alignment: WrapAlignment.spaceAround,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final count in counts)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 56,
                                  ),
                                  child: count,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (showRates && data.billing == true)
              _section([
                for (final column in widget.prices)
                  _line(
                    Tooltip(
                      message: column.rateTip(widget.language),
                      child: Text(
                        t(column.labels.$1, column.labels.$2),
                        style: const TextStyle(color: workspaceSecondary),
                      ),
                    ),
                    widget.cell(column),
                  ),
              ]),
            if (_expanded)
              _section([
                _line(
                  Text(t('Доступность', 'Availability')),
                  Text(switch (row.available) {
                    true => t('Онлайн', 'Online'),
                    false => t('Офлайн', 'Offline'),
                    null => t('Нет данных', 'Unknown'),
                  }),
                ),
                for (final (key, ru, en) in _flagNames)
                  if (data.flags[key] case final enabled?)
                    _line(
                      Text(t(ru, en)),
                      Icon(
                        enabled ? Icons.check : Icons.close,
                        size: 19,
                        color: enabled ? addColor : workspaceSecondary,
                        semanticLabel: enabled
                            ? t('Включено', 'Enabled')
                            : t('Выключено', 'Disabled'),
                      ),
                    ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _section(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: workspaceBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 5,
          children: children,
        ),
      ),
    ),
  );

  Widget _line(Widget label, Widget value) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [label, value],
  );
}
