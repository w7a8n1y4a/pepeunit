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

class BillingLine extends StatelessWidget {
  const BillingLine(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 4,
    children: [
      Text(label, style: const TextStyle(color: workspaceSecondary)),
      SelectableText(value),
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
          for (final child in children) SizedBox(width: width, child: child),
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
    this.secret = false,
    this.suffix,
    this.onChanged,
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
  final bool secret;
  final Widget? suffix;
  final String? error;
  final String? hint;
  final String? help;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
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
      TextField(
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
        decoration: workspaceInputDecoration(
          context,
          hint: hint,
        ).copyWith(suffixIcon: suffix, errorText: error, errorMaxLines: 3),
      ),
    ],
  );
}

class AmountField extends StatefulWidget {
  const AmountField(
    this.label, {
    required this.onChanged,
    this.initial,
    this.enabled = true,
    super.key,
  });
  final String label;
  final BigInt? initial;
  final bool enabled;
  final ValueChanged<BigInt?> onChanged;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  var _unit = CurrencyUnit.eth;
  late final _controller = TextEditingController(
    text: widget.initial == null ? '' : _unit.format(widget.initial!),
  );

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
    final next = _unit == CurrencyUnit.eth
        ? CurrencyUnit.gwei
        : CurrencyUnit.eth;
    return BillingField(
      widget.label,
      _controller,
      numeric: true,
      enabled: widget.enabled,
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
    super.key,
  });
  final String label;
  final String description;
  final VoidCallback? onConfirm;
  final bool busy;
  final bool danger;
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
