import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../secret_visibility.dart';
import '../workspace/workspace_input.dart';
import '../workspace/workspace_page.dart';

class RpcEndpoints extends StatefulWidget {
  const RpcEndpoints({
    required this.initial,
    required this.enabled,
    required this.onChanged,
    this.save,
    this.error,
    super.key,
  });

  final List<String> initial;
  final bool enabled;
  final ValueChanged<List<String>> onChanged;
  final Widget? save;
  final String? error;

  @override
  State<RpcEndpoints> createState() => _RpcEndpointsState();
}

class _RpcEndpointsState extends State<RpcEndpoints> {
  static const _limit = 32;
  late final _controller = TextEditingController(
    text: widget.initial.join('\n'),
  );
  late int _count = widget.initial.length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _change(String value) {
    final urls = LineSplitter.split(value)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (urls.length != _count) setState(() => _count = urls.length);
    widget.onChanged(urls);
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final label = t('RPC-ноды Ethereum', 'Ethereum RPC nodes');
    return SecretVisibility(
      enabled: widget.enabled,
      builder: (hidden, toggle) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text(label)),
              Text(
                '$_count / $_limit',
                style: TextStyle(
                  color: _count > _limit || widget.error != null
                      ? WorkspaceStatusTone.error.color
                      : _count < 2
                      ? WorkspaceStatusTone.warning.color
                      : workspaceSecondary,
                ),
              ),
              toggle,
            ],
          ),
          if (!hidden) ...[
            Text(
              t(
                'Раз в минуту · до 4 хостов · минимум 2 совпадения',
                'Every minute · up to 4 hosts · at least 2 matches',
              ),
              style: const TextStyle(color: workspaceSecondary, fontSize: 14),
            ),
            TextField(
              controller: _controller,
              enabled: widget.enabled,
              minLines: 3,
              maxLines: 7,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              onChanged: _change,
              decoration: workspaceSettingDecoration(hint: 'https://…')
                  .copyWith(
                    helperText: t(
                      'По одному URL на строку',
                      'One URL per line',
                    ),
                    errorText: _count > _limit
                        ? t(
                            'Допустимо до $_limit адресов.',
                            'Enter up to $_limit URLs.',
                          )
                        : widget.error,
                    errorMaxLines: 3,
                  ),
            ),
            if (widget.save case final save?)
              Align(alignment: AlignmentDirectional.centerEnd, child: save),
          ] else if (widget.error case final error?)
            WorkspaceStatusText(
              label: error,
              tone: WorkspaceStatusTone.warning,
            ),
        ],
      ),
    );
  }
}
