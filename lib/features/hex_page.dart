import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_scope.dart';
import '../hive/hex_motion.dart';
import '../hive/hex_order.dart';
import '../hive/hex_scene.dart';
import '../library/screen_tree.dart';
import '../locale/failure.dart';
import '../locale/languages.dart';
import 'account/error_reader.dart';
import 'workspace/slot_page.dart';
import 'workspace/workspace_page.dart';

/// A workspace page backed by a feature's existing action and field data.
class HexPage extends StatelessWidget {
  const HexPage({
    required this.slots,
    required this.onTap,
    this.wrap,
    this.list = false,
    this.echo,
    super.key,
  });

  final List<HexSlot> slots;
  final ValueChanged<String> onTap;
  final HexSlotWrap? wrap;

  /// Result of a command or a sync.
  final HexEcho? echo;

  final bool list;

  @override
  Widget build(BuildContext context) {
    final language =
        context
            .dependOnInheritedWidgetOfExactType<AppScope>()
            ?.notifier
            ?.vault
            .language ??
        'en';
    ScreenNode? screen;
    if (GoRouter.maybeOf(context) != null) {
      try {
        screen = screenMap.node(GoRouterState.of(context).fullPath ?? '');
      } on GoError {
        // A widget can also be hosted on a Navigator route without a GoRoute.
      }
    }
    final back = slots
        .where(
          (slot) =>
              slot.id == 'back' || slot.icon == 'assets/icons/actions/back.svg',
        )
        .firstOrNull;
    final content = slots.where((slot) => slot != back).toList();
    final card = content.where((slot) => slot.id == 'card').firstOrNull;
    final form = screen?.kind == ScreenKind.form;
    final catalog =
        list ||
        const {
          ScreenKind.list,
          ScreenKind.pick,
          ScreenKind.search,
        }.contains(screen?.kind);
    final canGoBack =
        back != null && back.enabled && back.tappable && back.body == null;
    return WorkspacePage(
      title: card != null && card.title.isNotEmpty
          ? card.title
          : screen?.title(language) ?? 'Pepeunit',
      onBack: canGoBack ? () => onTap(back.id) : null,
      maxWidth: form ? 760 : 1280,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (echo?.ok == true && !content.any((slot) => slot.busy))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  localized(language, 'Готово', 'Done'),
                  style: const TextStyle(color: addColor),
                ),
              ),
            ),
          SlotPageContent(
            slots: content,
            onTap: onTap,
            language: language,
            list: catalog,
            form: form,
            wrap: wrap,
          ),
        ],
      ),
    );
  }
}

/// Back cell. Every screen that has Back uses this slot.
HexSlot backSlot(String language, {required int q, required int r}) {
  return HexSlot(
    id: 'back',
    title: localized(language, 'Назад', 'Back'),
    color: hexMuted,
    q: q,
    r: r,
    icon: 'assets/icons/actions/back.svg',
  );
}

/// White while a file is dragged over the cell, otherwise [color].
Color dropColor(bool hot, Color color) => hot ? const Color(0xFFFFFFFF) : color;

/// Adds a localized error and keeps its raw details available to copy.
void appendError(
  List<HexSlot> slots, {
  required String? message,
  required bool open,
  required String language,
  required bool wide,
}) {
  if (message == null) return;
  final shown = describeFailure(message, language);
  final taken = [for (final slot in slots) (slot.q, slot.r)];
  final spot = _errorSpot(taken, wide: wide);
  slots.add(
    HexSlot(
      id: 'error',
      title: localized(language, 'Ошибка', 'Error'),
      color: errorColor,
      titleColor: errorColor,
      q: spot.$1,
      r: spot.$2,
      icon: 'assets/icons/status/error.svg',
      body: ErrorCell(
        message: shown,
        detail: shown == message || LocalFailure.read(message) != null
            ? null
            : message,
        copyLabel: localized(language, 'Скопировать', 'Copy'),
      ),
    ),
  );
}

(int, int) _errorSpot(List<(int, int)> taken, {required bool wide}) {
  final used = taken.toSet();
  for (final cell in hexBudget(errorBudget(taken.length), wide: wide)) {
    if (!used.contains(cell)) return cell;
  }
  return nextHex(taken, wide: wide);
}
