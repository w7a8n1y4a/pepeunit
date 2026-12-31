part of 'dashboard_control_editor.dart';

InputDecoration _controlFieldDecoration(
  String label, {
  String? hint,
  String? error,
}) {
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
    borderSide: BorderSide(color: workspaceBorder),
  );
  return InputDecoration(
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    floatingLabelBehavior: FloatingLabelBehavior.always,
    hintText: hint,
    errorText: error,
    errorMaxLines: 3,
    counterText: '',
    isCollapsed: false,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: const BorderSide(color: dashboardEditorAccent),
    ),
    errorBorder: border.copyWith(
      borderSide: const BorderSide(color: errorColor),
    ),
    focusedErrorBorder: border.copyWith(
      borderSide: const BorderSide(color: errorColor, width: 1.5),
    ),
  );
}

class _PayloadField extends StatefulWidget {
  const _PayloadField({
    required this.row,
    required this.codec,
    required this.enabled,
    required this.language,
    required this.onChanged,
  });

  final _DraftButton row;
  final String codec;
  final bool enabled;
  final String language;
  final VoidCallback onChanged;

  @override
  State<_PayloadField> createState() => _PayloadFieldState();
}

class _PayloadFieldState extends State<_PayloadField> {
  late final _text = TextEditingController(text: widget.row.payload);
  bool _edited = false;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _setHex(bool useHex) {
    final row = widget.row;
    final oldWire = row.wirePayload('raw');
    setState(() {
      row.hex = useHex;
      if (oldWire != null) {
        row.payload = useHex
            ? base64Decode(oldWire)
                  .map(
                    (byte) =>
                        byte.toRadixString(16).padLeft(2, '0').toUpperCase(),
                  )
                  .join(' ')
            : oldWire;
        _text.text = row.payload;
      }
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final raw = widget.codec == 'raw';
    final label = switch (widget.codec) {
      'raw' => row.hex ? 'HEX' : 'Base64',
      'utf8' => _t('Текст', 'Text'),
      _ => 'JSON',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (raw)
          WorkspaceSelect<bool>(
            label: _t('Формат байтов', 'Byte format'),
            value: row.hex,
            accent: dashboardEditorAccent,
            options: [
              WorkspaceSelectOption(
                false,
                _t('Байты · Base64', 'Bytes · Base64'),
              ),
              WorkspaceSelectOption(true, _t('Байты · HEX', 'Bytes · HEX')),
            ],
            onChanged: widget.enabled ? _setHex : null,
          ),
        withCodeTextScale(
          context,
          EditorTextField(
            controller: _text,
            enabled: widget.enabled,
            minLines: 1,
            maxLines: 5,
            autocorrect: false,
            enableSuggestions: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            style: TextStyle(fontFamily: codeFontOf(context), fontSize: 15),
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                dashboardControlMaxPayloadBytes * 3,
              ),
            ],
            decoration: _controlFieldDecoration(
              label,
              hint: raw && row.hex ? 'BE EF' : null,
              error: _edited && row.wirePayload(widget.codec) == null
                  ? switch (widget.codec) {
                      'raw' when row.hex => _t(
                        'Введите пары шестнадцатеричных цифр и проверьте длину.',
                        'Enter pairs of hexadecimal digits and check the length.',
                      ),
                      'raw' => _t(
                        'Проверьте формат Base64 и длину.',
                        'Check the Base64 format and length.',
                      ),
                      'utf8' => _t(
                        'Сообщение слишком длинное.',
                        'The message is too long.',
                      ),
                      _ => _t(
                        'Проверьте формат JSON и длину.',
                        'Check the JSON format and length.',
                      ),
                    }
                  : null,
            ),
            onChanged: (value) {
              setState(() {
                row.payload = value;
                _edited = true;
              });
              widget.onChanged();
            },
          ),
        ),
      ],
    );
  }
}

bool _controlCharacter(int code) => code < 32 || code >= 127 && code <= 159;

const _commandColorPresets = [
  (hex: '#89C9FF', ru: 'Голубой', en: 'Blue'),
  (hex: '#7EDAB4', ru: 'Мятный', en: 'Mint'),
  (hex: '#B2D18C', ru: 'Зелёный', en: 'Green'),
  (hex: '#FFC678', ru: 'Оранжевый', en: 'Orange'),
  (hex: '#FFAC91', ru: 'Коралловый', en: 'Coral'),
  (hex: '#C5B3FF', ru: 'Фиолетовый', en: 'Purple'),
];

// Start with the swatches shown in Settings. Extra shades cover all 16 buttons.
String _nextCommandColor(List<_DraftButton> buttons) {
  final used = buttons.map((button) => button.colorHex).toSet();
  final choices = [
    for (final preset in _commandColorPresets)
      if (!used.contains(preset.hex)) preset.hex,
  ];
  if (choices.isEmpty) {
    const extra = [
      '#F4A5C3',
      '#FFDF70',
      '#65D8E9',
      '#D6B693',
      '#B4C4D8',
      '#527CC5',
      '#289D89',
      '#A86FC8',
      '#BE596A',
      '#C77B36',
    ];
    choices.addAll(extra.where((color) => !used.contains(color)));
  }
  return (choices..shuffle()).first;
}

class _ControlColorField extends StatefulWidget {
  const _ControlColorField({
    required this.row,
    required this.label,
    required this.enabled,
    required this.language,
    required this.onChanged,
    super.key,
  });

  final _DraftButton row;
  final String label;
  final bool enabled;
  final String language;
  final VoidCallback onChanged;

  @override
  State<_ControlColorField> createState() => _ControlColorFieldState();
}

class _ControlColorFieldState extends State<_ControlColorField> {
  late final _controller = TextEditingController(text: widget.row.color);

  String _t(String ru, String en) => localized(widget.language, ru, en);

  void _select(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _change(value);
  }

  void _change(String value) {
    widget.row.color = value;
    widget.onChanged();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        TextField(
          controller: _controller,
          enabled: widget.enabled,
          maxLength: 7,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          decoration:
              _controlFieldDecoration(
                widget.label,
                hint: '#RRGGBB',
                error: widget.row.invalidColor
                    ? _t(
                        'Укажите цвет в формате #RRGGBB.',
                        'Enter a #RRGGBB color.',
                      )
                    : null,
              ).copyWith(
                suffixIcon: widget.row.color.isEmpty
                    ? null
                    : IconButton(
                        tooltip: _t('Цвет по умолчанию', 'Default color'),
                        onPressed: widget.enabled ? () => _select('') : null,
                        icon: const Icon(Icons.restart_alt),
                      ),
              ),
          onChanged: _change,
        ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final preset in _commandColorPresets)
              Semantics(
                selected: widget.row.colorHex == preset.hex,
                child: IconButton(
                  tooltip: '${_t(preset.ru, preset.en)} · ${preset.hex}',
                  onPressed: widget.enabled ? () => _select(preset.hex) : null,
                  icon: Container(
                    alignment: Alignment.center,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: dashboardCommandColor(preset.hex),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: widget.row.colorHex == preset.hex
                        ? const Icon(Icons.check, color: Colors.black, size: 15)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _DraftButton {
  _DraftButton([
    this.label = '',
    this.payload = '',
    this.linkedCommands = const [],
  ]);

  factory _DraftButton.fromControl(DashboardControlButton button) =>
      _DraftButton(button.label, button.payload, button.linkedCommands)
        ..color = button.color ?? '';

  String label;
  String payload;
  final List<DashboardControlCommand> linkedCommands;
  String shortcut = '';
  String color = '';
  bool hex = false;

  String? get colorHex {
    final value = color.trim().toUpperCase();
    if (value.isEmpty) return null;
    final hex = value.startsWith('#') ? value : '#$value';
    return dashboardColorValid(hex) ? hex : null;
  }

  bool get invalidColor => color.trim().isNotEmpty && colorHex == null;

  String? wirePayload(String codec) {
    try {
      return dashboardControlMessagePayload(payload, codec, hex: hex);
    } on FormatException {
      return null;
    }
  }
}
