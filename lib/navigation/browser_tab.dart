import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../instances/instance.dart';
import '../locale/languages.dart';

class BrowserTabTarget extends StatelessWidget {
  const BrowserTabTarget({
    required this.location,
    required this.child,
    super.key,
  });

  final String? location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final destination = location;
    if (destination == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      supportedDevices: const {PointerDeviceKind.mouse},
      excludeFromSemantics: true,
      onTertiaryTapUp: (_) => _open(context, destination),
      child: child,
    );
  }

  Future<void> _open(BuildContext context, String destination) async {
    final model = AppScope.of(context);
    final origin = kIsWeb
        ? Uri.base
        : Uri.parse(model.target?.url ?? mainInstanceUrl);
    try {
      await model.openExternal(origin.resolve(destination));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            localized(
              model.vault.language,
              'Не удалось открыть ссылку.',
              'Could not open the link.',
            ),
          ),
        ),
      );
    }
  }
}
