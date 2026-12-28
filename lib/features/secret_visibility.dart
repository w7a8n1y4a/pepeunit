import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../hive/hex_scene.dart' show hexMuted;
import '../hive/hint.dart';
import '../locale/languages.dart';

/// Keep one instance per field. Change its key when replacing the secret.
class SecretVisibility extends StatefulWidget {
  const SecretVisibility({
    super.key,
    required this.builder,
    this.enabled = true,
  });

  final Widget Function(bool obscureText, Widget toggle) builder;
  final bool enabled;

  @override
  State<SecretVisibility> createState() => _SecretVisibilityState();
}

class _SecretVisibilityState extends State<SecretVisibility> {
  bool _obscure = true;

  @override
  void didUpdateWidget(SecretVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _obscure = true;
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final label = _obscure
        ? localized(language, 'Показать значение', 'Show value')
        : localized(language, 'Скрыть значение', 'Hide value');
    return widget.builder(
      _obscure,
      HintTarget(
        id: 'secret-visibility',
        title: label,
        color: hexMuted,
        child: IconButton(
          tooltip: label,
          icon: Semantics(
            toggled: !_obscure,
            child: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
          ),
          onPressed: widget.enabled
              ? () => setState(() => _obscure = !_obscure)
              : null,
        ),
      ),
    );
  }
}
