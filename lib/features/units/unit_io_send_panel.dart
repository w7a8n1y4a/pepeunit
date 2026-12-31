import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_control_values.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../units/code_format.dart';
import '../../units/unit.dart';
import '../code/editor_text_field.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'units_chrome.dart';

class UnitIoSendPanel extends StatefulWidget {
  const UnitIoSendPanel({required this.io, required this.schema, super.key});

  final UnitIo io;
  final UnitIoSchema schema;

  @override
  State<UnitIoSendPanel> createState() => _UnitIoSendPanelState();
}

class _UnitIoSendPanelState extends State<UnitIoSendPanel> {
  final _formKey = GlobalKey();
  late final _codec = dashboardControlCodec(widget.schema, widget.io.topic);
  late final _examples = dashboardControlExamples(
    widget.schema,
    widget.io.topic,
  ).toList();
  late final _text = TextEditingController(text: _initialPayload());
  bool _hex = false;
  bool _busy = false;
  bool _sent = false;
  bool _invalid = false;
  String? _failure;

  String _initialPayload() {
    if (_examples.firstOrNull case final example?) return example.payload;
    final language = AppScope.of(context).vault.language;
    final payload = dashboardControlDefaults(
      widget.schema,
      widget.io.topic,
      language,
    ).buttons.first.payload;
    return _codec == 'json' ? prettyJson(payload) ?? payload : payload;
  }

  String _payloadHex(String payload) =>
      base64Decode(payload)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join(' ')
          .toUpperCase();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _clearResult() {
    if (!_sent && !_invalid && _failure == null) return;
    setState(() {
      _sent = false;
      _invalid = false;
      _failure = null;
    });
  }

  void _setHex(bool hex) {
    if (_hex == hex) return;
    try {
      final wire = unitInputMessagePayload(_text.text, 'raw', hex: _hex);
      _text.text = hex ? _payloadHex(wire) : wire;
    } on FormatException {
      // Keep invalid text in the editor so it can be corrected.
    }
    _clearResult();
    setState(() => _hex = hex);
  }

  Future<void> _send() async {
    if (_busy) return;
    final String payload;
    try {
      payload = unitInputMessagePayload(_text.text, _codec, hex: _hex);
    } on FormatException {
      setState(() {
        _invalid = true;
        _sent = false;
        _failure = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _sent = false;
      _invalid = false;
      _failure = null;
    });
    try {
      await AppScope.of(context).publishUnitIoMessage(widget.io.uuid, payload);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final label = switch (_codec) {
      'raw' => _hex ? 'HEX' : 'Base64',
      'utf8' => t('Текст', 'Text'),
      _ => 'JSON',
    };
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
      borderSide: BorderSide(color: workspaceBorder),
    );
    final textScale = max(1.0, MediaQuery.textScalerOf(context).scale(15) / 15);
    final minimumHeight =
        (200 +
            (_examples.isEmpty ? 0 : 56) +
            (_codec == 'raw' ? 56 : 0) +
            (_failure == null ? 0 : 145)) *
        textScale;
    final section = DetailSection(
      title: t('Сообщение на вход', 'Input message'),
      fit: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_examples.isNotEmpty)
            WorkspaceSelect<DashboardControlButton>(
              label: t('Загрузить пример', 'Load an example'),
              value: null,
              accent: unitIoTone(true),
              options: [
                for (final example in _examples)
                  WorkspaceSelectOption(example, example.label),
              ],
              onChanged: _busy
                  ? null
                  : (example) {
                      _text.text = _codec == 'raw' && _hex
                          ? _payloadHex(example.payload)
                          : example.payload;
                      _clearResult();
                    },
            ),
          if (_codec == 'raw')
            WorkspaceSelect<bool>(
              label: t('Формат байтов', 'Byte format'),
              value: _hex,
              accent: unitIoTone(true),
              options: const [
                WorkspaceSelectOption(false, 'Base64'),
                WorkspaceSelectOption(true, 'HEX'),
              ],
              onChanged: _busy ? null : _setHex,
            ),
          Flexible(
            child: withCodeTextScale(
              context,
              EditorTextField(
                controller: _text,
                enabled: !_busy,
                minLines: 1,
                textAlignVertical: TextAlignVertical.top,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                onChanged: (_) => _clearResult(),
                style: TextStyle(fontFamily: codeFontOf(context), fontSize: 15),
                decoration: InputDecoration(
                  border: border,
                  enabledBorder: border,
                  disabledBorder: border,
                  focusedBorder: border.copyWith(
                    borderSide: BorderSide(color: unitIoTone(true)),
                  ),
                  labelText: label,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  hintText: _codec == 'raw' && _hex ? '00 FF' : null,
                  errorText: _invalid
                      ? t(
                          'Проверьте формат сообщения.',
                          'Check the message format.',
                        )
                      : null,
                ),
              ),
            ),
          ),
          if (_failure case final error?)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 130 * textScale),
              child: SingleChildScrollView(
                primary: false,
                child: CatalogError(language: language, error: error),
              ),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CatalogButton(
                label: t('Отправить', 'Send'),
                icon: Icons.send_outlined,
                primary: true,
                busy: _busy,
                onPressed: _busy ? null : _send,
              ),
              if (_sent)
                Semantics(
                  liveRegion: true,
                  child: Text(t('Сообщение отправлено.', 'Message sent.')),
                ),
            ],
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : max(minimumHeight, MediaQuery.sizeOf(context).height);
        final form = ConstrainedBox(
          key: _formKey,
          constraints: BoxConstraints(maxHeight: max(available, minimumHeight)),
          child: section,
        );
        if (available >= minimumHeight) return form;
        // Keep the controls reachable when the keyboard leaves very little room.
        return SingleChildScrollView(primary: false, child: form);
      },
    );
  }
}
