import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_order.dart';
import '../../hive/hex_scene.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../hex_page.dart';
import '../line_input.dart';

class NetworkAddPage extends StatefulWidget {
  const NetworkAddPage({this.track = false, super.key});

  /// True posts a peer. False reads its public profile and stores the address.
  final bool track;

  @override
  State<NetworkAddPage> createState() => _NetworkAddPageState();
}

class _NetworkAddPageState extends State<NetworkAddPage> {
  final _address = TextEditingController();
  String? _failure;
  var _open = false;
  var _busy = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final color = addColor;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final frame = hexFrame(count: 2, back: HexBack.center, wide: wide);
    final url = frame.cells.first;
    final confirm = frame.cells[1];
    final backAt = frame.back!;
    final slots = <HexSlot>[
      HexSlot(
        id: 'url',
        title: localized(language, 'Адрес инстанса', 'Instance address'),
        color: color,
        q: url.$1,
        r: url.$2,
        body: LineInput(
          controller: _address,
          hint: instancePath,
          color: color,
          issue: '',
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
      ),
      HexSlot(
        id: 'confirm',
        title: localized(language, 'Подтвердить', 'Confirm'),
        color: color,
        q: confirm.$1,
        r: confirm.$2,
        icon: 'assets/icons/actions/check.svg',
        enabled: _busy || _address.text.trim().isNotEmpty,
        tappable: !_busy,
        busy: _busy,
      ),
      backSlot(language, q: backAt.$1, r: backAt.$2),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      onTap: (id) {
        if (id == 'back') _close();
        if (id == 'confirm') _submit();
        if (id == 'error') setState(() => _open = true);
      },
    );
  }

  Future<void> _submit() async {
    final value = _address.text.trim();
    if (_busy || value.isEmpty) return;
    setState(() {
      _busy = true;
      _failure = null;
      _open = false;
    });
    try {
      final model = AppScope.of(context);
      FocusScope.of(context).unfocus();
      if (widget.track) {
        await model.trackInstance(value);
      } else {
        await model.rememberInstance(value);
      }
      if (!mounted) return;
      _close();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final target = AppScope.of(context).target;
    context.go(
      widget.track && target != null
          ? Uri(
              path: '/peers/instance',
              queryParameters: {'url': target.url, 'section': 'moderation'},
            ).toString()
          : '/peers/search',
    );
  }
}
