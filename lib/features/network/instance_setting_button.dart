import 'package:flutter/material.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../workspace/workspace_page.dart';

class InstanceSettingButton extends StatelessWidget {
  const InstanceSettingButton({
    required this.label,
    required this.hint,
    required this.onPressed,
    this.primary = false,
    this.busy = false,
    super.key,
  });

  final String label;
  final String hint;
  final VoidCallback? onPressed;
  final bool primary;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 6),
              Text(label),
            ],
          )
        : Text(label);
    return HintTarget(
      id: hint,
      title: label,
      color: primary ? addColor : hexMuted,
      child: primary
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: addColor,
                foregroundColor: sceneBackground,
                shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              onPressed: onPressed,
              child: child,
            )
          : TextButton(
              style: TextButton.styleFrom(foregroundColor: workspaceSecondary),
              onPressed: onPressed,
              child: child,
            ),
    );
  }
}
