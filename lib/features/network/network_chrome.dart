import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/key_mark.dart';
import '../../hive/hex_order.dart';
import '../../hive/hex_scene.dart';
import '../../instances/directory_user.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/sections.dart';
import '../workspace/slot_page.dart';
import '../workspace/workspace_page.dart';

Color get networkColor => sectionById('peers')!.color;

String instanceSearchLabel(String language) => localized(
  language,
  'Адрес, имя или часть хэша',
  'Address, name or part of a hash',
);

String integrationTestStatusLabel(String language, String status) =>
    switch (status) {
      'Running' => localized(language, 'В процессе', 'Running'),
      'Success' => localized(language, 'Пройдены', 'Passed'),
      'Warning' => localized(language, 'Предупреждения', 'Warnings'),
      'Error' => localized(language, 'Завершились с ошибкой', 'Failed'),
      _ => status,
    };

String trustLabel(String language, String trust) {
  switch (trust) {
    case 'New':
      return localized(language, 'Новый', 'New');
    case 'Trust':
      return localized(language, 'Доверенный', 'Trusted');
    case 'Pending':
      return localized(language, 'Ожидает', 'Waiting');
    case 'Blocked':
    case 'Blocking':
      return localized(language, 'Заблокирован', 'Blocked');
    default:
      return trust;
  }
}

WorkspaceStatusTone trustStatusTone(String trust) => switch (trust) {
  'Trust' => WorkspaceStatusTone.success,
  'Pending' => WorkspaceStatusTone.pending,
  'Blocked' || 'Blocking' => WorkspaceStatusTone.error,
  _ => WorkspaceStatusTone.neutral,
};

WorkspaceStatusTone memberRoleTone(String role) => switch (role) {
  'User' => WorkspaceStatusTone.success,
  'Admin' => WorkspaceStatusTone.pending,
  'Owner' => WorkspaceStatusTone.error,
  _ => WorkspaceStatusTone.neutral,
};

String memberStatusLabel(String language, String status) {
  switch (status) {
    case 'Blocked':
      return localized(language, 'Заблокирован', 'Blocked');
    default:
      return localized(language, 'Активный', 'Active');
  }
}

String memberOrderLabel(String language, String order) {
  if (order == 'asc') return localized(language, 'Старые', 'Old');
  return localized(language, 'Новые', 'New');
}

Color trustColor(String? trust, Color accent) {
  switch (trust) {
    case 'Blocked':
    case 'Blocking':
      return errorColor;
    case 'Pending':
      return hexMuted;
    default:
      return accent;
  }
}

/// The current-instance cell, the same shape on the home menu, the network
/// menu and the instance card.
HexSlot instanceMark({
  required String id,
  required String url,
  required String language,
  required int q,
  required int r,
  required Color color,
  required bool current,
  String? version,
  Color footerColor = const Color(0xFFFFFFFF),
  String? footerLeft,
  Color footerLeftColor = const Color(0xFFFFFFFF),
  Uint8List? image,
  String icon = 'assets/icons/objects/instance.svg',
  bool tappable = true,
  bool enabled = true,
  bool busy = false,
}) {
  return HexSlot(
    id: id,
    title: instanceHost(url),
    footerLeft:
        footerLeft ??
        (current ? localized(language, 'Избранный', 'Favorite') : null),
    footerLeftColor: footerLeftColor,
    footer: version,
    footerColor: footerColor,
    color: color,
    q: q,
    r: r,
    icon: image == null ? icon : null,
    image: image,
    tappable: tappable,
    enabled: enabled,
    busy: busy,
  );
}

/// Account-shaped card: login on the upper left, key mark across the bottom,
/// role on the right edge. Blocked accounts use the error border.
HexSlot userMark({
  required String id,
  required DirectoryUser user,
  required String language,
  required int q,
  required int r,
  required Color accent,
  Uint8List? image,
  bool tappable = true,
  bool busy = false,
  String? hint,
}) {
  final login = user.login ?? '';
  return HexSlot(
    id: id,
    hint: hint,
    title: login,
    footer: keyMarkFromBase64(user.publicKey),
    sideRight: roleLabel(language, user.role),
    color: user.status == 'Blocked' ? errorColor : accent,
    q: q,
    r: r,
    icon: image == null ? 'assets/icons/sections/account.svg' : null,
    image: image,
    tappable: tappable,
    busy: busy,
  );
}

HexSlot pageStepSlot({
  required String id,
  required bool left,
  required String language,
  required Color color,
  required int q,
  required int r,
  required int page,
  required int pages,
  required bool enabled,
  VoidCallback? onTap,
}) {
  return WorkspacePageStep(
    id: id,
    title: left
        ? localized(language, 'Предыдущие', 'Previous')
        : localized(language, 'Следующие', 'Next'),
    footer: pages > 1 ? '${page + 1}/$pages' : null,
    color: color,
    q: q,
    r: r,
    enabled: enabled,
    previous: left,
    activate: onTap,
  );
}

/// Wheel and pinch move [scope] by one scale tick.
///
/// The listener fills the scene, so the gesture lands on empty gaps as well
/// as on a cell. [scope] is the tick in the query key `scope`.
class ScopeFrame extends StatefulWidget {
  const ScopeFrame({
    required this.scope,
    required this.canZoomIn,
    required this.path,
    required this.child,
    this.minScope = scaleTickMin,
    this.maxScope = scaleTickMax,
    super.key,
  });

  final int scope;
  final bool canZoomIn;
  final String path;
  final Widget child;
  final int minScope;
  final int maxScope;

  @override
  State<ScopeFrame> createState() => _ScopeFrameState();
}

class _ScopeFrameState extends State<ScopeFrame> {
  var _pinched = false;

  void _step(int delta) {
    if (delta > 0 && !widget.canZoomIn) return;
    final next = (widget.scope + delta).clamp(widget.minScope, widget.maxScope);
    if (next == widget.scope) return;
    final current = Uri.parse(widget.path);
    final query = Map<String, String>.from(current.queryParameters);
    query['scope'] = '$next';
    context.replace(current.replace(queryParameters: query).toString());
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          if (event.scrollDelta.dy < 0) {
            _step(1);
          } else if (event.scrollDelta.dy > 0) {
            _step(-1);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _pinched = false,
          onScaleUpdate: (details) {
            if (details.pointerCount < 2 || _pinched) return;
            if (details.scale > 1.08) {
              _pinched = true;
              _step(1);
            } else if (details.scale < 0.92) {
              _pinched = true;
              _step(-1);
            }
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// The `scope` query value is a scale tick. [fallback] is used when it is absent.
int scaleTickOf(Uri uri, {int fallback = menuScaleTick}) {
  final raw = int.tryParse(uri.queryParameters['scope'] ?? '');
  return (raw ?? fallback).clamp(scaleTickMin, scaleTickMax);
}
