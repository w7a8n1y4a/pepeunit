import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/unit_view.dart';
import '../hex_page.dart';
import 'unit_control_page.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

/// First screen of the units section.
class UnitsMenuPage extends StatelessWidget {
  const UnitsMenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final count = model.target == null
        ? null
        : model.portraitOf(model.target!.url)?.units;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = unitsMenuBoard(wide: wide);
    return HexPage(
      slots: [for (final slot in board.slots) _slot(slot, language, count)],
      onTap: (id) {
        switch (id) {
          case 'back':
            popOrHome(context);
          case 'add':
            context.push('/units/new');
          case 'search':
            context.push('/units/search');
          case 'control':
            context.push(unitControlPath());
        }
      },
    );
  }

  HexSlot _slot(BoardSlot slot, String language, int? count) {
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'add':
        return HexSlot(
          id: 'add',
          title: localized(language, 'Создать аппарат', 'Create unit'),
          color: unitAddColor,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/unit_add.svg',
        );
      case 'control':
        return HexSlot(
          id: 'control',
          title: localized(language, 'Управление', 'Control'),
          color: unitsColor,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/terminal.svg',
        );
      default:
        return HexSlot(
          id: 'search',
          title: localized(language, 'Поиск', 'Search'),
          footer: count == null ? null : pieceCount(language, count),
          color: unitsColor,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/search.svg',
        );
    }
  }
}
