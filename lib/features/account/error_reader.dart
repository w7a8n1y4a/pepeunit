import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../workspace/workspace_page.dart';

/// The localized error and a way to copy its diagnostic details.
///
/// [detail] is the raw text of the failure behind the message: the status and
/// the body. It is not drawn, and the copy button adds it for a bug report.
class ErrorCell extends StatefulWidget implements WorkspaceFieldContent {
  const ErrorCell({
    required this.message,
    required this.copyLabel,
    this.detail,
    super.key,
  });

  final String message;
  final String? detail;
  final String copyLabel;

  @override
  State<ErrorCell> createState() => _ErrorCellState();
}

class _ErrorCellState extends State<ErrorCell> {
  Timer? _copiedReset;
  var _copied = false;

  @override
  void dispose() {
    _copiedReset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final detail = widget.detail;
    final text = detail == null
        ? widget.message
        : '${widget.message}\n\n$detail';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedReset?.cancel();
    _copiedReset = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Expanded(child: SelectableText(widget.message)),
          const SizedBox(width: 8),
          HintTarget(
            id: 'button-copy',
            title: widget.copyLabel,
            color: errorColor,
            child: Semantics(
              button: true,
              label: widget.copyLabel,
              child: IconButton(
                tooltip: widget.copyLabel,
                onPressed: _copy,
                icon: Icon(
                  _copied ? Icons.check : Icons.copy_outlined,
                  size: 19,
                  color: _copied ? addColor : workspaceSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
