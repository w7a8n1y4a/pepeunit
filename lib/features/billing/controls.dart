import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_input.dart';
import '../workspace/workspace_page.dart';

String billingDate(DateTime date) =>
    '${date.toUtc().toIso8601String().substring(0, 16).replaceAll("T", " ")} UTC';

class BillingAmount extends StatelessWidget {
  const BillingAmount(BigInt wei, {super.key}) : _wei = wei, _rate = null;
  const BillingAmount.rate(PublishedRate rate, {super.key})
    : _rate = rate,
      _wei = null;

  final BigInt? _wei;
  final PublishedRate? _rate;

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).vault.billingUnit;
    final value = _rate?.display(unit) ?? displayAmount(_wei!, unit);
    final exact = _rate?.exact(unit) ?? unit.amount(_wei!);
    final tip = value != exact
        ? exact
        : _rate?.exact(unit.other) ?? unit.other.amount(_wei!);
    return Tooltip(message: tip, child: Text(value));
  }
}

class BillingLine extends StatelessWidget {
  BillingLine(this.label, String text, {super.key})
    : value = SelectableText(text);
  BillingLine.amount(this.label, BigInt wei, {super.key})
    : value = BillingAmount(wei);
  BillingLine.rate(this.label, PublishedRate rate, {super.key})
    : value = BillingAmount.rate(rate);
  const BillingLine.custom(this.label, this.value, {super.key});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 4,
    children: [
      Text(label, style: const TextStyle(color: workspaceSecondary)),
      value,
    ],
  );
}

class BillingFeedback extends StatelessWidget {
  const BillingFeedback({this.failure, this.success, super.key});
  final String? failure;
  final String? success;
  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (failure == null && success == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: WorkspaceStatusText(
        label: failure == null ? success! : describeFailure(failure!, language),
        tone: failure == null
            ? WorkspaceStatusTone.success
            : WorkspaceStatusTone.error,
      ),
    );
  }
}

class BillingGrid extends StatelessWidget {
  const BillingGrid({required this.children, this.minWidth = 285, super.key});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final columns =
          ((box.maxWidth + gap) /
                  (minWidth * workspaceLabelScale(context) + gap))
              .floor()
              .clamp(1, children.length);
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (index, child) in children.indexed)
            SizedBox(
              width: index == children.length - 1 && index % columns == 0
                  ? box.maxWidth
                  : width,
              child: child,
            ),
        ],
      );
    },
  );
}

class BillingField extends StatelessWidget {
  const BillingField(
    this.label,
    this.controller, {
    this.enabled = true,
    this.numeric = false,
    this.inlineLabel = false,
    this.secret = false,
    this.suffix,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.error,
    this.hint,
    this.help,
    this.maxLines = 1,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final bool numeric;
  final bool inlineLabel;
  final bool secret;
  final Widget? suffix;
  final Widget? trailing;
  final String? error;
  final String? hint;
  final String? help;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final input = TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      obscureText: secret,
      enableSuggestions: false,
      autocorrect: false,
      maxLines: maxLines,
      onChanged: onChanged,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      decoration: workspaceSettingDecoration(
        suffix: suffix,
        hint: hint,
        error: error,
      ),
    );
    if (inlineLabel && trailing == null && help == null) {
      return Row(
        spacing: 12,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(color: workspaceSecondary),
            ),
          ),
          Expanded(child: input),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Wrap(
          spacing: 10,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: workspaceSecondary)),
            if (help != null)
              Text(help!, style: const TextStyle(color: workspaceSecondary)),
          ],
        ),
        if (trailing case final action?)
          LayoutBuilder(
            builder: (context, bounds) =>
                bounds.maxWidth < 245 * workspaceLabelScale(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [input, action],
                  )
                : Row(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: input),
                      action,
                    ],
                  ),
          )
        else
          input,
      ],
    );
  }
}

class AmountField extends StatefulWidget {
  const AmountField(
    this.label, {
    required this.onChanged,
    this.initial,
    this.enabled = true,
    this.trailing,
    this.onSubmitted,
    super.key,
  });
  final String label;
  final BigInt? initial;
  final bool enabled;
  final ValueChanged<BigInt?> onChanged;
  final Widget? trailing;
  final VoidCallback? onSubmitted;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  CurrencyUnit? _preference;
  late CurrencyUnit _unit;
  final _controller = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final preferred = AppScope.of(context).vault.billingUnit;
    if (_preference == preferred) return;
    final value = _preference == null
        ? widget.initial
        : _unit.parse(_controller.text);
    _preference = preferred;
    if (value == null && _controller.text.isNotEmpty) return;
    _unit = preferred;
    if (value != null) _controller.text = _unit.format(value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final amount = _unit.parse(_controller.text);
    final invalid = amount == null && _controller.text.isNotEmpty;
    final next = _unit.other;
    return BillingField(
      widget.label,
      _controller,
      numeric: true,
      enabled: widget.enabled,
      trailing: widget.trailing,
      onSubmitted: widget.onSubmitted,
      error: invalid
          ? t(
              'Укажите сумму от нуля с точностью до 1 wei',
              'Enter a nonnegative amount accurate to 1 wei',
            )
          : null,
      suffix: Tooltip(
        message: t('Перевести в ${next.symbol}', 'Convert to ${next.symbol}'),
        child: TextButton(
          onPressed: !widget.enabled || invalid
              ? null
              : () => setState(() {
                  _unit = next;
                  if (amount != null) _controller.text = next.format(amount);
                }),
          child: Text(_unit.symbol),
        ),
      ),
      onChanged: (value) {
        setState(() {});
        widget.onChanged(_unit.parse(value));
      },
    );
  }
}

class BillingConfirm extends StatefulWidget {
  const BillingConfirm({
    required this.label,
    required this.description,
    required this.onConfirm,
    this.busy = false,
    this.danger = false,
    this.icon,
    super.key,
  });
  final String label;
  final String description;
  final VoidCallback? onConfirm;
  final bool busy;
  final bool danger;
  final IconData? icon;
  @override
  State<BillingConfirm> createState() => _BillingConfirmState();
}

class _BillingConfirmState extends State<BillingConfirm> {
  bool _confirm = false;

  @override
  void didUpdateWidget(BillingConfirm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onConfirm == null ||
        oldWidget.description != widget.description) {
      _confirm = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (!_confirm)
          CatalogButton(
            label: widget.label,
            icon: widget.icon,
            busy: widget.busy,
            danger: widget.danger,
            primary: true,
            onPressed: widget.onConfirm == null
                ? null
                : () => setState(() => _confirm = true),
          )
        else ...[
          Text(widget.description),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(language, 'Отмена', 'Cancel'),
                onPressed: () => setState(() => _confirm = false),
              ),
              CatalogButton(
                label: localized(language, 'Подтвердить', 'Confirm'),
                primary: true,
                danger: widget.danger,
                onPressed: () {
                  setState(() => _confirm = false);
                  widget.onConfirm?.call();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }
}
