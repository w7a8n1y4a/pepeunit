import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderSliverMultiBoxAdaptor, ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../hive/bevel.dart';
import '../../hive/hex_motion.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../hive/marks.dart';
import '../../instances/link.dart';
import '../../library/article_find.dart';
import '../../library/markdown.dart';
import '../../locale/languages.dart';
import '../code/code_highlight.dart';
import '../code/code_syntax.dart';
import '../code/code_view.dart';
import '../workspace/workspace_selection.dart';
import 'library_theme.dart';

export '../../library/article_find.dart' show MdFind;

part 'md_block_widgets.dart';
part 'md_blocks.dart';
part 'md_code_block.dart';
part 'md_media.dart';

/// Colors of the `:::` blocks.
Color admonitionColor(MdAdmonitionKind kind) {
  switch (kind) {
    case MdAdmonitionKind.info:
      return const Color(0xFF2196F3);
    case MdAdmonitionKind.tip:
      return addColor;
    case MdAdmonitionKind.warning:
      return const Color(0xFFFF9800);
    case MdAdmonitionKind.danger:
      return errorColor;
    case MdAdmonitionKind.details:
      return hexMuted;
  }
}

/// A scroll controller whose wheel does not jump. A mouse wheel on desktop
/// and the web sends a step of about fifty pixels per notch, and a plain
/// position moves the text by that step in one frame, so the page seems to
/// go block by block. This position glides to where the notches add up.
/// Touch, drag, the scroll bar and `jumpTo` are the plain ones.
class _GlideController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _GlidePosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class _GlidePosition extends ScrollPositionWithSingleContext {
  _GlidePosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// Where the glide in flight ends, so the next notch adds to it and not to
  /// the place the text has reached so far.
  double? _goal;

  @override
  void pointerScroll(double delta) {
    if (delta == 0.0) {
      goBallistic(0.0);
      return;
    }
    final goal = ((_goal ?? pixels) + delta).clamp(
      minScrollExtent,
      maxScrollExtent,
    );
    if (goal == pixels) {
      _goal = null;
      return;
    }
    _goal = goal;
    animateTo(
      goal,
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void beginActivity(ScrollActivity? newActivity) {
    // A drag, a jump or the end of the glide: the goal is no longer valid.
    if (newActivity is! DrivenScrollActivity) _goal = null;
    super.beginActivity(newActivity);
  }
}

/// Lets the owner of a [MdView] scroll it to a heading.
class MdController {
  _MdViewState? _state;

  /// Scrolls to the heading with this anchor. False when the document has
  /// none.
  bool jump(String slug) => _state?._jump(slug) ?? false;

  void _attach(_MdViewState state) => _state = state;

  void _detach(_MdViewState state) {
    if (_state == state) _state = null;
  }
}

typedef MdImageResolver = ImageProvider<Object>? Function(String url);

/// A markdown document drawn as a scrolling column. [font] is the size of
/// the running text; code is a little smaller.
///
/// A link is live only when [canOpen] says so. Any other link is drawn as a
/// plain term, so a reference to something the client does not have is not a
/// dead button.
class MdView extends StatefulWidget {
  const MdView({
    required this.doc,
    required this.font,
    required this.accent,
    required this.canOpen,
    required this.onOpen,
    this.resolveImage,
    this.controller,
    this.anchor,
    this.linkOf,
    this.find,
    this.onFound,
    this.sides = 0,
    this.lead = 0,
    this.trail = 0,
    this.inline = false,
    this.remoteDiagrams = true,
    this.bevelImages = false,
    super.key,
  });

  final MdDoc doc;
  final double font;
  final Color accent;
  final bool Function(String url) canOpen;
  final void Function(String url) onOpen;
  final MdImageResolver? resolveImage;
  final MdController? controller;

  /// Heading the view scrolls to once it is drawn.
  final String? anchor;

  /// The address of the heading with this anchor. With it, a heading of level
  /// two to four has a mark in front of it that copies the address. Without
  /// it the headings carry no mark.
  final String Function(String slug)? linkOf;

  /// The words to mark in the text. The page cannot be searched by the
  /// browser: the web build draws it on a canvas, so the text has its own
  /// find. Code blocks and the titles of `:::` blocks are not searched.
  final MdFind? find;

  /// Called with how many matches [find] has in the text, after it changed.
  final void Function(int count)? onFound;

  /// Empty room on the left and on the right of the column.
  final double sides;

  /// How far the left edge of the view stands from the left edge of the
  /// screen. A wide screen has the sidebar there. The column leans toward the
  /// center of the screen by as much as the width allows.
  final double lead;

  /// How much of the right edge another panel covers. The column stays clear
  /// of it, and its scroll bar is still at the edge of the view, so the panel
  /// leaves the last [codeBarRoom] free.
  final double trail;

  /// Draw every block so the enclosing page can scroll the whole text.
  final bool inline;
  final bool remoteDiagrams;

  /// Cut small corners from displayed Markdown images.
  final bool bevelImages;

  @override
  State<MdView> createState() => _MdViewState();
}

class _MdViewState extends State<MdView> {
  final _scroll = _GlideController();
  final _list = GlobalKey();

  /// The background mosaic redraws the whole screen thirty times a second.
  /// While the text scrolls it rests, as it does under a press effect, so its
  /// frames do not fall between the frames of the scroll.
  final _rest = MotionLease();
  Timer? _calm;
  var _keys = <String, GlobalKey>{};

  var _matchKey = GlobalKey();
  ArticleFindIndex? _findIndex;
  ArticleMatches? _matches;
  var _query = '';
  int? _reported;

  /// Index in the list of the block that holds each heading.
  late Map<String, int> _at;
  var _ticket = 0;

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
    _at = widget.doc.headingRows;
    _updateFind();
    _jumpLater(widget.anchor);
    if (widget.anchor?.isNotEmpty != true) _goToMatch();
  }

  @override
  void didUpdateWidget(MdView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
    final articleChanged = oldWidget.doc != widget.doc;
    if (articleChanged) {
      _findIndex = null;
      _query = '';
      _matches = null;
      _keys = {};
      _at = widget.doc.headingRows;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    if (articleChanged || oldWidget.find != widget.find) {
      _matchKey = GlobalKey();
      _updateFind();
      if (articleChanged && widget.anchor?.isNotEmpty == true) {
        _ticket++;
        _jumpLater(widget.anchor);
      } else {
        _goToMatch();
      }
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    _calm?.cancel();
    _rest.set(false);
    _scroll.dispose();
    super.dispose();
  }

  /// The text moves: the mosaic rests until it has been still for a moment.
  bool _scrolled(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollEndNotification) {
      _calm ??= Timer(const Duration(milliseconds: 160), () {
        _calm = null;
        _rest.set(false);
      });
    } else if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification ||
        notification is OverscrollNotification) {
      _rest.set(true);
      _calm?.cancel();
      _calm = null;
    }
    return false;
  }

  void _jumpLater(String? slug) {
    if (slug == null || slug.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jump(slug);
    });
  }

  bool _jump(String slug) {
    if (!_at.containsKey(slug)) return false;
    _reach(slug);
    return true;
  }

  /// Scrolls to a heading. The list builds only the blocks near the window,
  /// so a heading far away has no widget yet: the view moves toward its
  /// block, a window at a time, until the heading is built.
  Future<void> _reach(String slug) => _reachAt(
    _at[slug] ?? 0,
    () => _keys[slug]?.currentContext,
    alignment: 0.02,
  );

  /// The current match of the find comes into view, a third of the way down.
  void _goToMatch() {
    final ticket = ++_ticket;
    final index = _matches?.blockOf(widget.find?.current ?? -1);
    if (index == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ticket != _ticket) return;
      _reachAt(index, () => _matchKey.currentContext, alignment: 0.3);
    });
  }

  /// Scrolls to the block at [index] until [widgetOf] has a widget, then to
  /// that widget.
  Future<void> _reachAt(
    int index,
    BuildContext? Function() widgetOf, {
    required double alignment,
  }) async {
    final ticket = ++_ticket;
    for (var step = 0; step < 40; step++) {
      if (!mounted || ticket != _ticket) return;
      final heading = widgetOf();
      if (heading != null && heading.mounted) {
        Scrollable.ensureVisible(heading, alignment: alignment);
        return;
      }
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      final list = _list.currentContext?.findRenderObject();
      if (list is! RenderSliverMultiBoxAdaptor) return;
      final first = list.firstChild;
      final last = list.lastChild;
      if (first == null || last == null) return;
      final window = position.viewportDimension * 0.8;
      final guess =
          position.maxScrollExtent *
          index /
          max(1, widget.doc.blocks.length - 1);
      double target;
      if (list.indexOf(first) > index) {
        target = min(guess, position.pixels - window);
      } else if (list.indexOf(last) < index) {
        target = max(guess, position.pixels + window);
      } else {
        // Inside the built blocks, yet no widget: a closed notice holds it.
        return;
      }
      position.jumpTo(
        max(position.minScrollExtent, min(position.maxScrollExtent, target)),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  void _updateFind() {
    final query = widget.find?.query ?? '';
    if (_query != query) {
      _query = query;
      _matches = query.isEmpty
          ? null
          : (_findIndex ??= ArticleFindIndex(widget.doc)).find(query);
    }
    _report(_matches?.count ?? 0);
  }

  String _linkOf(String slug) => widget.linkOf?.call(slug) ?? '';

  Widget _row(int index) {
    final matches = _matches;
    final current = widget.find?.current ?? -1;
    final active = matches?.blockOf(current) == index;
    final first = matches?.firstIn[index];
    return _MdRow(
      block: widget.doc.blocks[index],
      font: widget.font,
      accent: widget.accent,
      canOpen: widget.canOpen,
      onOpen: widget.onOpen,
      resolveImage: widget.resolveImage,
      remoteDiagrams: widget.remoteDiagrams,
      bevelImages: widget.bevelImages,
      keys: _keys,
      linkOf: widget.linkOf == null ? null : _linkOf,
      ranges: first == null ? null : matches?.ranges,
      first: first ?? 0,
      current: active ? current : -1,
      matchKey: active ? _matchKey : null,
    );
  }

  /// Tells the owner how many matches the find has, once the frame is done:
  /// the owner redraws itself in answer.
  void _report(int count) {
    if (_reported == count) return;
    _reported = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFound?.call(count);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inline) {
      return WorkspaceSelection(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < widget.doc.blocks.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i > 0 ? _gap(i) : 0),
                child: _row(i),
              ),
          ],
        ),
      );
    }
    final font = widget.font;
    final column = font * (mdWidth + (widget.linkOf == null ? 0 : mdGutter));
    final sides = widget.sides;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The column leans toward the middle of the screen: the view stands
        // [MdView.lead] from its left edge, so the right side takes that much
        // more room, as far as the column still fits.
        final reserved = max(codeBarRoom, widget.trail);
        final delta = widget.lead - reserved;
        final room = max(
          0.0,
          constraints.maxWidth - 2 * sides - reserved - column,
        );
        // Toward the left when the right side holds the more.
        final shift = min(delta.abs(), room);
        final left = delta < 0 ? shift : 0.0;
        final right = delta < 0 ? 0.0 : shift;
        return CodeScrollbar(
          controller: _scroll,
          child: NotificationListener<ScrollNotification>(
            onNotification: _scrolled,
            child: WorkspaceSelection(
              CustomScrollView(
                controller: _scroll,
                // Leave room to lay out the next blocks without opening a
                // second full screen of tables and code fences on first paint.
                scrollCacheExtent: const ScrollCacheExtent.viewport(0.65),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      sides + left,
                      font * 0.3,
                      sides + right + reserved,
                      font * 1.5,
                    ),
                    // Blocks are built when they come near the window, not all
                    // at once, so a long article opens at once. The column is
                    // centered; every block, text or not, has the same width,
                    // so the left and right edges line up down the page.
                    sliver: SliverList.builder(
                      key: _list,
                      itemCount: widget.doc.blocks.length,
                      itemBuilder: (context, i) => Padding(
                        padding: EdgeInsets.only(top: i > 0 ? _gap(i) : 0),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: column),
                            child: SizedBox(
                              width: double.infinity,
                              child: _row(i),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// More air above a heading than under it, so a section reads as a unit.
  double _gap(int i) {
    final block = widget.doc.blocks[i];
    final font = widget.font;
    if (block is MdHeading) return font * (block.level <= 2 ? 1.9 : 1.3);
    if (widget.doc.blocks[i - 1] is MdHeading) return font * 0.7;
    return font * 1.0;
  }
}

/// Width of the reading column, in font sizes, shared by text, notices, code,
/// tables, and pictures. A line of text holds about ninety characters.
const mdWidth = 48.0;

/// Room in front of the column for the copy-link mark of a heading, in font
/// sizes. It is there only while the view has [MdView.linkOf].
const mdGutter = 1.8;

const _ink = Color(0xFFFFFFFF);

/// Running text is a shade under white, so bold and headings stand out. The
/// page has no fill and the mosaic shows under the text, so the shade is
/// close to white.
const _bodyInk = Color(0xFFF5F5F8);

/// A quote is quieter than running text, but still readable on the mosaic.
const _quoteInk = Color(0xFFCFCFD6);
const _bodyFamily = 'OpenGost Type B';
