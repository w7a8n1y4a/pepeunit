import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../navigation/pick.dart';
import '../../units/unit_view.dart' show tailBoard;
import '../hex_page.dart';
import '../network/network_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

/// A short named list. A tap gives the id to the opener through [givePick];
/// the opener awaits it with [openPick].
/// Long lists use the standard catalogue pagination.
class NamePickPage extends StatefulWidget {
  const NamePickPage({
    required this.title,
    required this.scope,
    required this.path,
    required this.load,
    this.icon,
    this.color,
    this.paged = false,
    super.key,
  });

  final String title;
  final int scope;
  final String path;
  final Future<List<PickItem>> Function() load;
  final String? icon;
  final Color? color;
  final bool paged;

  @override
  State<NamePickPage> createState() => _NamePickPageState();
}

class _NamePickPageState extends State<NamePickPage> {
  List<PickItem> _items = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _page = 0;
  var _offset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(NamePickPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope == widget.scope) return;
    _page = 0;
    _offset = 0;
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    if (widget.paged) {
      return _catalog(language, model.cappedLimit(catalogPageSize));
    }
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = _items.isEmpty
        ? null
        : tailBoard(
            tick: widget.scope,
            page: _page,
            ids: [for (final item in _items) item.id],
            wide: wide,
          );
    final slots = <HexSlot>[];
    if (board == null) {
      final frame = hexFrame(count: 1, back: HexBack.center, wide: wide);
      slots.add(backSlot(language, q: frame.back!.$1, r: frame.back!.$2));
      slots.add(
        HexSlot(
          id: 'empty',
          title: _loading
              ? widget.title
              : localized(language, 'Пусто', 'Empty'),
          color: widget.color ?? unitsColor,
          busy: _loading,
          tappable: false,
          q: frame.cells.first.$1,
          r: frame.cells.first.$2,
        ),
      );
    } else {
      for (final slot in board.slots) {
        if (slot.id == 'back') {
          slots.add(backSlot(language, q: slot.q, r: slot.r));
        } else if (slot.id == 'prev' || slot.id == 'next') {
          final forward = slot.id == 'next';
          slots.add(
            pageStepSlot(
              id: slot.id,
              left: !forward,
              language: language,
              color: widget.color ?? unitsColor,
              q: slot.q,
              r: slot.r,
              page: board.page,
              pages: board.pages,
              enabled: forward ? board.page < board.pages - 1 : board.page > 0,
              onTap: () =>
                  setState(() => _page = board.page + (forward ? 1 : -1)),
            ),
          );
        } else {
          final item = _items.cast<PickItem?>().firstWhere(
            (row) => row!.id == slot.id,
            orElse: () => null,
          );
          slots.add(
            HexSlot(
              id: slot.id,
              hint: 'item',
              title: item?.label ?? slot.id,
              color: widget.color ?? unitsColor,
              q: slot.q,
              r: slot.r,
              icon: widget.icon,
            ),
          );
        }
      }
    }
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
        if (id == 'back') {
          givePick(context, null);
        } else if (id == 'error') {
          setState(() => _open = true);
        } else if (_items.any((item) => item.id == id)) {
          givePick(context, id);
        }
      },
      list: true,
    );
  }

  Widget _catalog(String language, int limit) {
    final lastOffset = _items.isEmpty
        ? 0
        : (_items.length - 1) ~/ limit * limit;
    final offset = (_offset ~/ limit * limit).clamp(0, lastOffset).toInt();
    final shown = _items.skip(offset).take(limit).toList();
    return WorkspacePage(
      title: widget.title,
      maxWidth: 820,
      onBack: () => givePick(context, null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure, retry: _load),
          if (_items.length > limit)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: CatalogPagination(
                language: language,
                offset: offset,
                limit: limit,
                count: _items.length,
                onStep: (step) =>
                    setState(() => _offset = offset + step * limit),
              ),
            ),
          if (shown.isNotEmpty)
            WorkspaceSurface(
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, item) in shown.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: workspaceBorder),
                      _choice(item),
                    ],
                  ],
                ),
              ),
            )
          else if (!_loading && _failure == null)
            Text(localized(language, 'Пусто', 'Empty')),
        ],
      ),
    );
  }

  Widget _choice(PickItem item) => HintTarget(
    id: 'item',
    title: item.label,
    color: hexMuted,
    child: TextButton(
      onPressed: () => givePick(context, item.id),
      style: TextButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: const RoundedRectangleBorder(),
      ),
      child: Row(
        spacing: 12,
        children: [
          if (widget.icon case final icon?)
            SvgPicture.asset(icon, width: 21, height: 21),
          Expanded(child: Text(item.label)),
          const Icon(Icons.chevron_right, size: 19, color: workspaceSecondary),
        ],
      ),
    ),
  );

  Future<void> _load() async {
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final items = model.pickItems ?? await widget.load();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
