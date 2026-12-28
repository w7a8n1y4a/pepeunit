import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../hive/bevel.dart';
import '../../hive/hint.dart';
import '../workspace/workspace_page.dart';

class AccountActionPair extends StatelessWidget {
  const AccountActionPair(this.first, this.second, {super.key});

  final AccountActionCard first;
  final AccountActionCard second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 560) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [first, second],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Expanded(child: first),
            Expanded(child: second),
          ],
        ),
      );
    },
  );
}

class AccountActionCard extends StatelessWidget {
  const AccountActionCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.hint,
    required this.accent,
    required this.onPressed,
    this.semanticLabel,
    this.cooldown,
    this.busy = false,
    this.highlighted = false,
    super.key,
  });

  final String title;
  final String? semanticLabel;
  final String description;
  final String icon;
  final String hint;
  final Color accent;
  final VoidCallback? onPressed;
  final String? cooldown;
  final bool busy;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final enabled = onPressed != null;
    final border = highlighted
        ? accent
        : enabled
        ? accent.withValues(alpha: .44)
        : workspaceBorder;
    final markColor = enabled || busy
        ? Color.lerp(accent, Colors.white, .35)!
        : workspaceSecondary;
    return HintTarget(
      id: hint,
      title: title,
      color: border,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: semanticLabel ?? title,
        hint: description,
        value: cooldown,
        onTap: onPressed,
        excludeSemantics: true,
        child: WorkspaceSurface(
          color: border,
          fit: StackFit.passthrough,
          child: Material(
            type: MaterialType.transparency,
            child: TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(204),
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.all(20),
                shape: const RoundedRectangleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                overlayColor: markColor,
                visualDensity: VisualDensity.standard,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  BevelFrame(
                    color: border,
                    radius: 8,
                    width: 1,
                    fill: accent.withValues(alpha: enabled ? .12 : .04),
                    child: SizedBox.square(
                      dimension: 64,
                      child: Center(
                        child: SvgPicture.asset(
                          icon,
                          width: 36,
                          height: 36,
                          colorFilter: ColorFilter.mode(
                            markColor,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.headlineSmall?.copyWith(
                            color: enabled || busy
                                ? Colors.white
                                : workspaceSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (busy)
                        SizedBox.square(
                          dimension: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: markColor,
                          ),
                        )
                      else if (enabled)
                        Icon(Icons.chevron_right, color: markColor, size: 23),
                    ],
                  ),
                  Text(
                    description,
                    style: theme.bodyMedium?.copyWith(
                      color: workspaceSecondary,
                    ),
                  ),
                  if (cooldown case final remaining?)
                    Row(
                      spacing: 6,
                      children: [
                        const Icon(
                          Icons.schedule_outlined,
                          size: 17,
                          color: workspaceSecondary,
                        ),
                        Text(
                          remaining,
                          style: theme.bodyMedium?.copyWith(
                            color: workspaceSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
