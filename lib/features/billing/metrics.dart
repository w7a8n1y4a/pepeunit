import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../workspace/workspace_page.dart';

const bonusColor = Color(0xFF58D9D1);
const mainBalanceColor = Color(0xFFB69AF9);
const spendingColor = Color(0xFFFFBB70);
const availableColor = Color(0xFF91DE96);

class BillingMetric extends StatelessWidget {
  const BillingMetric({
    required this.label,
    required this.icon,
    required this.color,
    required String this._value,
    this._exact,
    super.key,
  }) : _wei = null;

  const BillingMetric.amount({
    required this.label,
    required this.icon,
    required this.color,
    required BigInt this._wei,
    super.key,
  }) : _value = null,
       _exact = null;

  final String label;
  final IconData icon;
  final Color color;
  final String? _value;
  final String? _exact;
  final BigInt? _wei;

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).vault.billingUnit;
    final value = _value ?? displayAmount(_wei!, unit);
    final wei = _wei;
    final exact = wei == null ? _exact : unit.amount(wei);
    final tip = exact == value && wei != null ? unit.other.amount(wei) : exact;
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: .32)),
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: .14), color.withValues(alpha: .035)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, color: color, size: 18),
              Expanded(child: Text(label, style: workspaceTableHeading)),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 25,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return tip != null && tip != value
        ? Tooltip(message: tip, child: card)
        : card;
  }
}
