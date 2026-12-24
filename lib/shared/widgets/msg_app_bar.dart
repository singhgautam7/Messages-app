import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion/motion_level.dart';
import '../../core/motion/spring_curve.dart';
import '../../core/theme/app_theme.dart';
import 'app_icon_button.dart';
import 'msg_menu.dart';
import 'msg_search_pill.dart';

/// When the floating pill shows, or [off] (the header scrolls away with the
/// page).
enum FloatingHeaderMode { always, scrollUp, scrollStop, off }

/// The Floating header setting for every header below it. Place one above the
/// navigator; without one the pill is always on.
class HeaderSettings extends InheritedWidget {
  const HeaderSettings({
    super.key,
    required this.mode,
    required super.child,
  });

  final FloatingHeaderMode mode;

  static FloatingHeaderMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HeaderSettings>()?.mode ??
      FloatingHeaderMode.always;

  @override
  bool updateShouldNotify(HeaderSettings old) => mode != old.mode;
}

/// One item of a header's overflow menu.
class MsgOverflowItem {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool isDestructive;

  /// Shows a check (radio-style choices such as "Sort: Modified").
  final bool selected;

  /// Starts a new group in the menu (a divider above this item).
  final bool dividerBefore;

  const MsgOverflowItem({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
    this.isDestructive = false,
    this.selected = false,
    this.dividerBefore = false,
  });
}

/// The one header (components/header.md, board 2b).
///
/// Geometry: padding L(back ? 16 : 20) T14 R(actions ? 16 : 20) B12, a
/// 6dp gap after the leading buttons, titleLarge, one-line bodyMedium
/// subtitle. Slots: back, search, custom actions, overflow, onBack.
/// The header search button (round 4): a search glyph beside the overflow
/// that turns the header row into an inline search pill. The screen keeps
/// owning the query: [controller] holds the text and [onChanged] fires on
/// every edit, including the clear when search is closed.
class MsgHeaderSearch {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;

  const MsgHeaderSearch({
    required this.controller,
    required this.onChanged,
    this.hint = 'Search',
  });
}

/// What a [MsgHeaderPage] asks of its header.
abstract interface class MsgPageHeader implements Widget {
  /// False: fixed at rest (a selection).
  bool get floating;
  bool get tall;

  /// Below the status bar.
  double restHeight(BuildContext context);
}

class MsgAppBar extends StatefulWidget implements PreferredSizeWidget, MsgPageHeader {
  final String? title;

  /// One line under the title (bodyMedium, onSurfaceVariant).
  final String? subtitle;
  final List<Widget>? actions;
  final bool showBack;

  /// Draws the back button as a close glyph (full-screen forms).
  final bool closeIcon;
  final double? horizontalPadding;

  /// Items of the overflow (more_vert) menu; none hides the button.
  final List<MsgOverflowItem> overflow;

  /// Fill behind the header (the multi-select contextual header uses
  /// surfaceContainer). Transparent by default.
  final Color? background;

  const MsgAppBar({
    super.key,
    this.title,
    this.subtitle,
    this.actions,
    this.showBack = false,
    this.closeIcon = false,
    this.horizontalPadding,
    this.overflow = const [],
    this.onBack,
    this.background,
    this.search,
    this.onTitleLongPress,
    this.floating = true,
    this.tall = false,
    this.tallIcon,
  });

  /// One UI's tall header: [tallHeightOf], with [tallIcon] and the title in the middle of
  /// the empty part. It shrinks with the finger to the normal header and then, 32 further on, the pill.
  /// Needs a [MsgHeaderPage]. [subtitle] is left out.
  @override
  final bool tall;

  /// Above the large title of a [tall] header.
  final Widget? tallIcon;

  /// Inside a [MsgHeaderPage]: false keeps this header fixed at rest (no
  /// pill, no hiding, never scrolls away), for contextual (selection)
  /// headers and edit modes (v7c.F8 "Left out"). No effect elsewhere.
  @override
  final bool floating;

  /// Adds the search button; see [MsgHeaderSearch].
  final MsgHeaderSearch? search;

  /// Holding the title (Home opens its timings with it).
  final VoidCallback? onTitleLongPress;

  /// Overrides the default back behavior (pop). Used e.g. to clear a
  /// multi-select instead of leaving the screen.
  final VoidCallback? onBack;

  static const double _height = 14 + 48 + 12;

  /// Samsung's `AppBarLayout`: 0.39 of the screen, status bar included; 0.25 on one 960 or higher,
  /// and none on one too low for it (a phone on its side).
  static double tallHeightOf(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).height;
    if (screen < 480) return _height;
    return math.max(_height, screen * (screen < 960 ? 0.39 : 0.25) - MediaQuery.paddingOf(context).top);
  }

  @override
  Size get preferredSize => Size.fromHeight(subtitle == null || tall ? _height : _height + 12);

  /// Exact height of the header at rest below the status bar: 14 + 48 + 12,
  /// or with a subtitle 14 + 48 + its one line + 8 (measured, so it holds at
  /// every text size and script).
  @override
  double restHeight(BuildContext context) {
    if (tall) return tallHeightOf(context);
    final sub = subtitle;
    if (sub == null) return _height;
    final tp = TextPainter(
      text: TextSpan(text: sub, style: Theme.of(context).textTheme.bodyMedium),
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final h = tp.height;
    tp.dispose();
    return 14 + 48 + h + MsgSpace.sm;
  }

  @override
  State<MsgAppBar> createState() => _MsgAppBarState();
}

class _MsgAppBarState extends State<MsgAppBar> {
  /// Key of the pill's transition, so the switcher can keep it on top.
  static const _pillTransition = ValueKey<String>('search-pill');

  // Starts open when the screen comes back with a query still applied.
  late bool _searching = widget.search?.controller.text.isNotEmpty ?? false;

  void _closeSearch() {
    final s = widget.search!;
    FocusScope.of(context).unfocus();
    if (s.controller.text.isNotEmpty) {
      s.controller.clear();
      s.onChanged('');
    }
    setState(() => _searching = false);
    _FloatScope.maybeOf(context, listen: false)?.onSearch(false);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final title = w.title;
    final subtitle = w.tall ? null : w.subtitle;
    final showBack = w.showBack;
    final horizontalPadding = w.horizontalPadding;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final overflowItems = [
      ...w.overflow.where((i) => !i.isDestructive),
      ...w.overflow.where((i) => i.isDestructive),
    ];

    final hasLeading = showBack;
    final trailing = <Widget>[
      if (w.search != null)
        AppIconButton(
          icon: Icons.search_rounded,
          semanticLabel: w.search!.hint,
          onPressed: () {
            setState(() => _searching = true);
            _FloatScope.maybeOf(context, listen: false)?.onSearch(true);
          },
        ),
      ...?w.actions,
      if (overflowItems.isNotEmpty) _OverflowButton(items: overflowItems),
    ];

    Widget? titleWidget;
    if (title != null) {
      final off = MsgMotion.levelOf(context) == MotionLevel.off;
      // "Messages" turns into "2 selected".
      titleWidget = AnimatedSwitcher(
        duration: off ? Duration.zero : MsgMotion.fast,
        reverseDuration: off ? Duration.zero : MsgMotion.instant,
        switchInCurve: MsgMotion.curveEffects,
        switchOutCurve: MsgMotion.curveEffects,
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          fit: StackFit.passthrough,
          children: [
            for (final p in previous) ExcludeSemantics(child: p),
            ?current,
          ],
        ),
        child: _FitTitle(title, theme.textTheme.titleLarge!.copyWith(color: cs.onSurface), key: ValueKey(title)),
      );
    }

    final left =
        horizontalPadding ??
        (hasLeading ? MsgSpace.lg : MsgSpace.screenMargin);
    final right =
        horizontalPadding ??
        (trailing.isNotEmpty ? MsgSpace.lg : MsgSpace.screenMargin);

    final reduced = MsgMotion.reduced(context);
    final searchOpen = _searching && w.search != null;
    final scope = _FloatScope.maybeOf(context);
    assert(!w.tall || scope != null, 'the tall header needs a MsgHeaderPage');
    final floating = scope != null && scope.floating;
    final range = scope?.tallRange ?? 0;
    if (range > 0 && titleWidget != null) {
      titleWidget = _shrinkFade(scope!, range, const Interval(0.6, 1), titleWidget);
    }
    if (w.onTitleLongPress != null && titleWidget != null) {
      // tap-exempt: a hidden shortcut with no visible press state
      titleWidget = GestureDetector(excludeFromSemantics: true, onLongPress: w.onTitleLongPress, child: titleWidget);
    }
    Widget titleSlot = Align(
      alignment: AlignmentDirectional.centerStart,
      child: titleWidget ?? const SizedBox.shrink(),
    );
    if (floating) {
      titleSlot = _PillTitle(
        progress: scope.progress,
        leadShift: hasLeading ? 0 : _Fh.noButtonShift,
        trailShift: trailing.isEmpty ? _Fh.noButtonShift : 0,
        // Largest font (v7c.F4): text scale >= 1.5 or under 96 dp for the
        // title in the pill drops the title; its semantics stay.
        dropBelow: MediaQuery.textScalerOf(context).scale(1) >= 1.5
            ? double.infinity
            : _Fh.minTitle,
        child: titleSlot,
      );
    }
    final content = Padding(
          padding: EdgeInsets.fromLTRB(
            left,
            14,
            right,
            subtitle == null ? MsgSpace.md : MsgSpace.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: AnimatedSwitcher(
                  duration: reduced
                      ? MsgMotion.reducedFade
                      : const Duration(milliseconds: 250),
                  // Same curve both ways: closing plays the opening backwards.
                  switchInCurve: reduced ? Curves.linear : Curves.easeOutCubic,
                  switchOutCurve: reduced ? Curves.linear : Curves.easeOutCubic,
                  // The pill grows out of the trailing edge (the search icon)
                  // and collapses back into it. It always paints above the
                  // title row, so closing uncovers the row instead of the row
                  // fading in over the pill (which read as no animation).
                  layoutBuilder: (current, previous) {
                    final all = [...previous, ?current];
                    bool pill(Widget w) =>
                        w.key == const ValueKey<Object>(_pillTransition);
                    return Stack(
                      alignment: AlignmentDirectional.centerEnd,
                      children: [
                        ...all.where((w) => !pill(w)),
                        ...all.where(pill),
                      ],
                    );
                  },
                  transitionBuilder: (child, a) {
                    final fade = FadeTransition(opacity: a, child: child);
                    if (reduced || child.key != const ValueKey('search')) {
                      return fade;
                    }
                    // Opaque for most of the move (fades only in the last
                    // 30%), so the title row never shows through it.
                    return SizeTransition(
                      key: _pillTransition,
                      sizeFactor: a,
                      axis: Axis.horizontal,
                      alignment: AlignmentDirectional.centerEnd,
                      child: FadeTransition(
                        opacity: CurvedAnimation(
                          parent: a,
                          curve: const Interval(0, 0.3),
                        ),
                        child: child,
                      ),
                    );
                  },
                  child: searchOpen
                      ? MsgSearchPill(
                          key: const ValueKey('search'),
                          controller: w.search!.controller,
                          hint: w.search!.hint,
                          onChanged: w.search!.onChanged,
                          onClose: _closeSearch,
                          autofocus: w.search!.controller.text.isEmpty,
                        )
                      : Row(
                          // A selection's header cross-fades with the page's.
                          key: ValueKey(('bar', w.closeIcon)),
                          children: [
                            if (showBack)
                              AppIconButton(
                                  icon: w.closeIcon
                                      ? Icons.close_rounded
                                      : Icons.arrow_back_rounded,
                                  semanticLabel: w.closeIcon ? 'Close' : 'Back',
                                  onPressed:
                                      w.onBack ?? () {
                                        // Opened straight from a link or
                                        // shortcut: nothing below, go Home
                                        // instead of a blank screen.
                                        final nav = Navigator.of(context);
                                        if (nav.canPop()) {
                                          nav.pop();
                                        } else {
                                          context.go('/');
                                        }
                                      },
                              ),
                            if (hasLeading) const SizedBox(width: 6),
                            Expanded(child: titleSlot),
                            ...trailing,
                          ],
                        ),
                ),
              ),
              if (subtitle != null)
                _maybeFade(
                  floating ? scope.progress : null,
                  _Fh.subtitleFadeEnd,
                  Padding(
                    // Under the title, past the leading buttons and their gap.
                    padding: EdgeInsetsDirectional.only(
                      start: hasLeading
                          ? MsgSpace.tapTarget + 6
                          : 0,
                    ),
                    child: Transform.translate(
                      offset: const Offset(0, -10),
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
    Widget sized = content;
    if (range > 0) sized = _tall(context, scope!, range, content);
    if (floating) {
      return _FloatingHeaderSurface(
        scope: scope,
        background: w.background,
        child: sized,
      );
    }
    if (scope != null) {
      // Fixed inside a floating page (contextual header, edit mode): it is
      // an overlay there, so it needs its own opaque fill.
      return ValueListenableBuilder<double>(
        valueListenable: scope.shrink,
        child: Padding(
          padding: EdgeInsets.only(top: scope.statusBar),
          child: SizedBox(height: scope.restHeight, child: sized),
        ),
        builder: (_, s, child) => Stack(
          children: [
            Positioned.fill(
              bottom: math.min(s, range),
              // While it is open only the empty top of the list is behind it: dragging it scrolls.
              child: IgnorePointer(
                ignoring: s < range,
                child: ColoredBox(color: w.background ?? theme.scaffoldBackgroundColor),
              ),
            ),
            child!,
          ],
        ),
      );
    }
    return ColoredBox(
      color: w.background ?? Colors.transparent,
      child: SafeArea(bottom: false, child: content),
    );
  }

  /// How far the tall header has shrunk, 0 to [range], as laid out: the finger's, held at the end while
  /// it is the pill.
  static double _shrinkOf(_FloatScope scope, double range) {
    final s = math.min(scope.shrink.value, range);
    final p = scope.floating ? scope.progress.value.clamp(0.0, 1.0) : 0.0;
    return s + (range - s) * p;
  }

  /// Fades [child] in as the tall header shrinks, or [out].
  static Widget _shrinkFade(_FloatScope scope, double range, Curve curve, Widget child, {bool out = false}) => AnimatedBuilder(
        animation: Listenable.merge([scope.shrink, scope.progress]),
        child: child,
        builder: (_, c) {
          final t = curve.transform(_shrinkOf(scope, range) / range);
          return Opacity(opacity: out ? 1 - t : t, child: c);
        },
      );

  /// [content] at the bottom of a box that goes from the tall height to the normal one, and the large
  /// title in the middle of what is empty above it.
  Widget _tall(BuildContext context, _FloatScope scope, double range, Widget content) {
    final large = _largeTitle(context, scope, range);
    return AnimatedBuilder(
      animation: Listenable.merge([scope.shrink, scope.progress]),
      builder: (_, _) {
        final s = _shrinkOf(scope, range);
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: scope.restHeight - s,
            child: Stack(
              children: [
                Positioned.fill(left: MsgSpace.screenMargin, right: MsgSpace.screenMargin, bottom: 14 + 48, child: large),
                // 12 under the row when small, 14 at rest.
                Positioned(left: 0, right: 0, bottom: 2 * (1 - s / range), child: content),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _largeTitle(BuildContext context, _FloatScope scope, double range) {
    final theme = Theme.of(context);
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final title = widget.title ?? '';
    return _shrinkFade(
      scope,
      range,
      const Interval(0, 0.5),
      out: true,
      AnimatedSwitcher(
        duration: off ? Duration.zero : MsgMotion.fast,
        child: FittedBox(
          key: ValueKey(title),
          fit: BoxFit.scaleDown,
          // tap-exempt: the title's hidden shortcut. It lets drags through to the list.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onLongPress: widget.onTitleLongPress,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: MsgSpace.md,
                children: [
                  ?widget.tallIcon,
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                      style: theme.textTheme.titleLarge!.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 34,
                        height: 48 / 34,
                        letterSpacing: -0.8,
                        fontWeight: FontWeight.w700,
                        fontVariations: const [FontVariation('wght', 700)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _maybeFade(Animation<double>? p, double end, Widget child) {
    if (p == null) return child;
    return _ProgressFade(progress: p, end: end, child: child);
  }
}

/// The screen title: shrinks to 17 to stay on one line, then takes two, and only then is cut.
class _FitTitle extends StatelessWidget {
  const _FitTitle(this.title, this.style, {super.key});
  final String title;
  final TextStyle style;

  static const double _min = 17;

  /// Two lines may use the header's padding above and below the 48 row.
  static const double _maxHeight = 72;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          final painter = TextPainter(textDirection: Directionality.of(context), textScaler: scaler, maxLines: 1);
          var size = style.fontSize!;
          bool fits() {
            painter
              ..text = TextSpan(text: title, style: style.copyWith(fontSize: size))
              ..layout();
            return painter.width <= box.maxWidth;
          }

          while (!fits() && size > _min) {
            size = size - 1 < _min ? _min : size - 1;
          }
          final one = fits();
          painter.dispose();
          final text = Text(
            title,
            maxLines: one ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            textScaler: one ? null : scaler.clamp(maxScaleFactor: 1.5),
            style: style.copyWith(fontSize: size),
          );
          // At large text even one line is taller than the 48 row.
          return OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            minWidth: 0,
            minHeight: 0,
            maxHeight: _maxHeight,
            child: text,
          );
        },
      );
}

/// The overflow (more_vert) button.
class _OverflowButton extends StatelessWidget {
  final List<MsgOverflowItem> items;
  const _OverflowButton({required this.items});

  Future<void> _show(BuildContext anchor) async {
    final picked = await showMsgMenu<MsgOverflowItem>(
      context: anchor,
      buttonIcon: Icons.more_vert_rounded,
      entries: [
        for (final i in items) ...[
          if (i.dividerBefore) const MsgMenuEntry<MsgOverflowItem>.divider(),
          MsgMenuEntry(value: i, label: i.label, subtitle: i.subtitle, icon: i.icon, destructive: i.isDestructive, selected: i.selected),
        ],
      ],
    );
    picked?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (anchor) => AppIconButton(icon: Icons.more_vert_rounded, semanticLabel: 'More options', onPressed: () => _show(anchor)),
    );
  }
}

// ---------------------------------------------------------------------------
// Floating header (v7.0.0-c, handoff v7c.F1 to F8, motion.md).
// ---------------------------------------------------------------------------

/// Geometry and scroll positions from the handoff (dp).
abstract final class _Fh {
  /// Header becomes the pill at this scroll offset...
  static const double toPill = 32;

  /// ...and the header again at or below this one. Between them it keeps
  /// its state (the gap), so stopping on a line never flickers.
  static const double toHeader = 8;
  static const double margin = 12;
  static const double top = 8;
  static const double pillHeight = 56;
  static const double radius = 28;
  static const double hideDistance = 72;

  /// When scrolling up: hide after this much continuous downward scroll,
  /// show after [showAfter] upward. When scrolling stops: hide after this
  /// much movement, show [stopDelay] after the page stops.
  static const double hideAfter = 16;
  static const double showAfter = 8;
  static const Duration stopDelay = Duration(milliseconds: 300);

  /// After search closes, wait this long before turning back into the pill.
  static const Duration searchFoldDelay = Duration(milliseconds: 160);

  /// titleLarge 22 → 16 dp in the pill.
  static const double titleScale = 16 / 22;
  static const double minTitle = 96;

  /// Title x 20 → 28 (and the right edge 20 → 28) when there is no button.
  static const double noButtonShift = 8;

  /// Subtitle fades over the first 40 % of the morph, a dropped title over
  /// the first 60 %.
  static const double subtitleFadeEnd = 0.4;
  static const double titleDropEnd = 0.6;
}

/// What a [MsgHeaderPage] tells its header and islands. Animations are
/// stable objects; the scope only notifies when a flag changes.
class _FloatScope extends InheritedWidget {
  const _FloatScope({
    required this.progress,
    required this.restAlpha,
    required this.pillAlpha,
    required this.contentAlpha,
    required this.hide,
    required this.away,
    required this.shrink,
    required this.level,
    required this.floating,
    required this.statusBar,
    required this.restHeight,
    required this.tallRange,
    required this.inset,
    required this.onSearch,
    required this.end,
    required super.child,
  });

  /// p: 0 header, 1 pill (may overshoot at Expressive).
  final Animation<double> progress;

  /// Subtle only: opacity of the header layer and of the pill layer.
  final Animation<double> restAlpha;
  final Animation<double> pillAlpha;

  /// Opacity of the buttons and title (1 except during a Subtle swap).
  final Animation<double> contentAlpha;

  /// 0 shown, 1 hidden (show modes 2 and 3).
  final Animation<double> hide;

  /// Floating header off: how far the page has scrolled (0 .. header).
  final ValueListenable<double> away;

  /// How far a tall header has shrunk (0 otherwise).
  final ValueListenable<double> shrink;
  final MotionLevel level;

  /// The header morphs (setting on and the header wants to float).
  final bool floating;

  final double statusBar;
  final double restHeight;

  /// What a tall header loses before it is the normal one, 0 for any other.
  final double tallRange;
  final double inset;
  final ValueChanged<bool> onSearch;
  final GlobalKey end;

  static _FloatScope? maybeOf(BuildContext context, {bool listen = true}) =>
      listen
          ? context.dependOnInheritedWidgetOfExactType<_FloatScope>()
          : context.getInheritedWidgetOfExactType<_FloatScope>();

  @override
  bool updateShouldNotify(_FloatScope old) =>
      level != old.level ||
      floating != old.floating ||
      statusBar != old.statusBar ||
      restHeight != old.restHeight ||
      tallRange != old.tallRange ||
      inset != old.inset;
}

/// A page with the common header (handoff v7c "Component"). The [header]
/// is pinned over the [body] as an overlay; past 32 dp of scroll it morphs
/// into the floating pill and back within 8 dp of the top, following the
/// Floating header setting and the Motion level. With the setting off it
/// scrolls away with the content. One scroll listener for the page lives
/// here; it updates the header only when a threshold is crossed or the
/// direction changes, and the body never rebuilds because of it.
///
/// The [body]'s scrollable starts with [gap] (box) or [sliverGap] (sliver)
/// so its first item sits fully below the header at rest, exactly as when
/// the header scrolled with the content. Only the header is sticky
/// (owner, v7.0.0-c): rows like tabs and chips scroll with the body.
class MsgHeaderPage extends StatefulWidget {
  const MsgHeaderPage({
    super.key,
    required this.header,
    required this.body,
    this.mode,
    this.nested = false,
  });

  final MsgPageHeader header;
  final Widget body;

  /// Overrides the setting (the settings previews).
  final FloatingHeaderMode? mode;

  /// The [body] is a [NestedScrollView] whose outer part (starting with
  /// [sliverGap]) scrolls away before the inner lists move. Inner lists
  /// (notification depth > 0) only scroll once the outer part is gone, so
  /// they never take the pill back to the header; they still drive the
  /// When scrolling up / stops hide.
  final bool nested;

  /// Top padding for the body's scrollable: status bar + header at rest.
  /// 0 outside a [MsgHeaderPage].
  static double insetOf(BuildContext context) =>
      _FloatScope.maybeOf(context)?.inset ?? 0;

  /// [Scrollable.ensureVisible] for a page under this header: the plain
  /// call aligns [target] to the top edge, which is under the overlay
  /// header. This lands it just below the header at rest.
  static Future<void> ensureVisible(BuildContext target,
      {Duration duration = Duration.zero, Curve curve = Curves.ease}) {
    final inset = _FloatScope.maybeOf(target, listen: false)?.inset ?? 0;
    final viewport = Scrollable.maybeOf(target)?.position.viewportDimension ?? 0;
    final alignment =
        viewport > 0 ? ((inset + MsgSpace.sm) / viewport).clamp(0.0, 0.6) : 0.0;
    return Scrollable.ensureVisible(target,
        alignment: alignment, duration: duration, curve: curve);
  }

  /// For the last sliver of a reversed list, in place of [sliverGap]: tells the header where the content ends.
  static Key? endKeyOf(BuildContext context) => _FloatScope.maybeOf(context, listen: false)?.end;

  /// A box the height of [insetOf]: the first child of a box scrollable.
  static Widget gap() => Builder(
        builder: (c) => SizedBox(height: insetOf(c)),
      );

  /// A sliver the height of [insetOf]: the first sliver of a
  /// CustomScrollView.
  static Widget sliverGap() => Builder(
        builder: (c) => SliverToBoxAdapter(child: SizedBox(height: insetOf(c))),
      );

  /// The last sliver of a page with a tall header: a list too short to scroll that far still lets the
  /// header become the normal one.
  static Widget sliverRoom() => Builder(
        builder: (c) {
          final range = _FloatScope.maybeOf(c)?.tallRange ?? 0;
          return SliverLayoutBuilder(
            builder: (_, box) => SliverToBoxAdapter(
              child: SizedBox(
                height: range == 0 ? 0 : math.max(0, box.viewportMainAxisExtent + range - box.precedingScrollExtent),
              ),
            ),
          );
        },
      );

  @override
  State<MsgHeaderPage> createState() => _MsgHeaderPageState();
}

class _MsgHeaderPageState extends State<MsgHeaderPage>
    with TickerProviderStateMixin {
  late final AnimationController _p = AnimationController.unbounded(vsync: this);
  late final AnimationController _a0 = AnimationController(vsync: this, value: 1);
  late final AnimationController _a1 = AnimationController(vsync: this);
  late final AnimationController _h = AnimationController.unbounded(vsync: this);
  late final AnimationController _scrim = AnimationController(vsync: this);
  final ProxyAnimation _contentAlpha = ProxyAnimation(kAlwaysCompleteAnimation);
  final ValueNotifier<double> _away = ValueNotifier(0);
  final ValueNotifier<bool> _hiddenN = ValueNotifier(false);
  // How far a tall header has shrunk under the finger.
  final ValueNotifier<double> _shrink = ValueNotifier(0);

  bool _pill = false;
  bool _scrolled = false;

  /// A reversed list (a chat) has been laid out once.
  bool _placed = false;
  final GlobalKey _end = GlobalKey();

  /// How much of a reversed list's scroll extent has nothing in it.
  double _spare = 0;
  bool _searching = false;
  double _pixels = 0;
  double _down = 0, _up = 0, _moved = 0;
  Timer? _showTimer, _foldTimer;
  MotionLevel _level = MotionLevel.expressive;
  FloatingHeaderMode _mode = FloatingHeaderMode.always;
  double _headerExtent = 0;
  Size? _screen;

  double get _range => widget.header.tall ? widget.header.restHeight(context) - MsgAppBar._height : 0;

  /// The scroll offset where the header becomes the pill.
  double get _toPill => _range + _Fh.toPill;

  bool get _floats =>
      _mode != FloatingHeaderMode.off && widget.header.floating;

  @override
  void didUpdateWidget(MsgHeaderPage old) {
    super.didUpdateWidget(old);
    if (old.header.floating != widget.header.floating) {
      // Selection / edit mode started or ended: back to rest, or to the pill
      // if the page is still scrolled.
      _setHidden(false);
      _setPill(_floats && _pixels >= _toPill);
      _shrink.value = _shrunk;
    }
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    _foldTimer?.cancel();
    for (final c in [_p, _a0, _a1, _h, _scrim]) {
      c.dispose();
    }
    _away.dispose();
    _hiddenN.dispose();
    _shrink.dispose();
    super.dispose();
  }

  // ---- State changes (only on thresholds / direction) ----

  void _setPill(bool pill, {bool slow = false}) {
    if (pill == _pill) return;
    _pill = pill;
    final t = pill ? 1.0 : 0.0;
    switch (_level) {
      case MotionLevel.expressive:
        _p.springTo(
          t,
          pill
              ? MsgMotion.springDefault
              : (slow ? MsgMotion.springSlow : MsgMotion.springStandard),
        );
      case MotionLevel.subtle:
        // Two layers at their exact bounds: the outgoing one fades out
        // quickly, the incoming one fades in. No bounds morph.
        _p.value = t;
        _a0.animateTo(1 - t,
            duration: pill ? MsgMotion.fxInstant : MsgMotion.fxFast,
            curve: MsgMotion.curveEffects);
        _a1.animateTo(t,
            duration: pill ? MsgMotion.fxFast : MsgMotion.fxInstant,
            curve: MsgMotion.curveEffects);
        _contentAlpha.parent = pill ? _a1 : _a0;
        _scrim.animateTo(t,
            duration: pill ? MsgMotion.fxDefault : MsgMotion.fxFast,
            curve: MsgMotion.curveEffects);
      case MotionLevel.off:
        _p.value = t;
        _scrim.value = t;
    }
  }

  void _setHidden(bool hidden) {
    if (hidden == _hiddenN.value) return;
    _hiddenN.value = hidden;
    final t = hidden ? 1.0 : 0.0;
    switch (_level) {
      case MotionLevel.expressive:
        _h.springTo(
            t, hidden ? MsgMotion.springStandard : MsgMotion.springDefault);
      case MotionLevel.subtle:
        _h.animateTo(t,
            duration: MsgMotion.fxFast, curve: MsgMotion.curveEffects);
      case MotionLevel.off:
        _h.animateTo(t, duration: MsgMotion.fxInstant);
    }
  }

  void _setScrolled(bool scrolled) {
    if (scrolled == _scrolled) return;
    _scrolled = scrolled;
    if (_level == MotionLevel.off) {
      _scrim.value = scrolled ? 1 : 0;
    } else {
      _scrim.animateTo(scrolled ? 1 : 0,
          duration: MsgMotion.fxDefault, curve: MsgMotion.curveEffects);
    }
  }

  /// Snap every value to the current state (level or setting changed).
  void _snap() {
    _showTimer?.cancel();
    _down = _up = _moved = 0;
    final off = _mode == FloatingHeaderMode.off;
    _pill = _floats && !_searching && _pixels >= _toPill;
    final t = _pill ? 1.0 : 0.0;
    _p.value = t;
    _a0.value = 1 - t;
    _a1.value = t;
    _contentAlpha.parent =
        _level == MotionLevel.subtle ? (_pill ? _a1 : _a0) : kAlwaysCompleteAnimation;
    _hiddenN.value = false;
    _h.value = 0;
    _scrolled = _pixels > 0;
    _scrim.value = off ? (_scrolled ? 1 : 0) : t;
    _away.value = off ? _pixels.clamp(0, _headerExtent) : 0;
    _shrink.value = _shrunk;
  }

  void _onSearch(bool open) {
    _foldTimer?.cancel();
    _searching = open;
    if (open) {
      _showTimer?.cancel();
      _setHidden(false);
      _setPill(false, slow: true);
      return;
    }
    _foldTimer = Timer(
      _level == MotionLevel.off ? Duration.zero : _Fh.searchFoldDelay,
      () {
        if (mounted && !_searching && _floats && _pixels >= _toPill) {
          _setPill(true);
        }
      },
    );
  }

  /// Floating header off: the header goes away whole, but a selection's stays and shrinks.
  double get _shrunk => _mode == FloatingHeaderMode.off && widget.header.floating ? 0 : _pixels.clamp(0.0, _range);

  /// As in One UI a tall header comes to rest open or small, never half way.
  void _settleTall(ScrollNotification n) {
    final open = math.min(_range, n.metrics.maxScrollExtent);
    if (n is! ScrollEndNotification || _shrunk < 1 || _shrunk > open - 1) return;
    final position = Scrollable.maybeOf(n.context!)?.position;
    final to = _shrunk < open / 2 ? 0.0 : open;
    scheduleMicrotask(() {
      if (!mounted || position == null || !position.hasPixels || position.isScrollingNotifier.value) return;
      if (_level == MotionLevel.off) return position.jumpTo(to);
      position.animateTo(to, duration: MsgMotion.reflow, curve: MsgMotion.curveEffects);
    });
  }

  bool _keyboardOpen() => View.of(context).viewInsets.bottom > 0;

  /// How far the content has gone up behind the header. A reversed list (a chat) opens at its other end.
  static bool _reversed(ScrollMetrics m) => m.axisDirection == AxisDirection.up;
  double _behind(ScrollMetrics m) => _reversed(m) ? m.maxScrollExtent - m.pixels - _spare : m.pixels - m.minScrollExtent;

  /// A reversed list is behind the header before anyone scrolls, and what is behind it changes as messages come.
  bool _onMetrics(ScrollMetricsNotification n) {
    final m = n.metrics;
    if (!_reversed(m)) return false;
    // What such a list has below its centre can be scrolled to even while all of it fits.
    final end = _end.currentContext?.findRenderObject() as RenderBox?;
    _spare = m.maxScrollExtent > 0 || end == null
        ? 0
        : math.max(0, m.maxScrollExtent - m.pixels + end.localToGlobal(Offset.zero, ancestor: n.context.findRenderObject()).dy);
    if (_placed) return _onScroll(n.asScrollUpdate());
    _placed = true;
    _pixels = _behind(m);
    _snap();
    return false;
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final inner = widget.nested && n.depth > 0;
    if (inner && (!_pill || _mode == FloatingHeaderMode.off)) return false;
    final reversed = _reversed(n.metrics);
    final px = _behind(n.metrics);
    if (!inner) {
      _pixels = px;
      _shrink.value = _shrunk;
      _settleTall(n);
    }
    if (_mode == FloatingHeaderMode.off && widget.header.floating) {
      final a = px.clamp(0.0, _headerExtent);
      if (a != _away.value) _away.value = a;
      _setScrolled(px > 0);
      return false;
    }
    if (!_floats || _searching) return false;
    if (inner) {
      // Past the outer part: thresholds belong to the outer offset.
    } else if (!_pill && px >= _toPill) {
      _setPill(true);
    } else if (_pill && px <= _Fh.toHeader) {
      _setPill(false);
      _setHidden(false);
      _showTimer?.cancel();
      _down = _up = _moved = 0;
    }
    if (!_pill) return false;
    final along = n is ScrollUpdateNotification ? (n.scrollDelta ?? 0) : 0.0;
    final delta = reversed ? -along : along;
    switch (_mode) {
      case FloatingHeaderMode.scrollUp:
        if (delta > 0) {
          _down += delta;
          _up = 0;
          if (_down > _Fh.hideAfter && !_keyboardOpen()) _setHidden(true);
        } else if (delta < 0) {
          _up -= delta;
          _down = 0;
          if (_up > _Fh.showAfter) _setHidden(false);
        }
      case FloatingHeaderMode.scrollStop:
        if (delta != 0) {
          _showTimer?.cancel();
          _moved += delta.abs();
          if (_moved > _Fh.hideAfter && !_keyboardOpen()) _setHidden(true);
        } else if (n is ScrollEndNotification) {
          _moved = 0;
          _showTimer?.cancel();
          _showTimer = Timer(_Fh.stopDelay, () {
            if (mounted) _setHidden(false);
          });
        }
      case FloatingHeaderMode.always:
      case FloatingHeaderMode.off:
        break;
    }
    // A chat goes to its newest message by itself: that never leaves it without a header.
    if (reversed && n.metrics.extentBefore <= _Fh.toHeader) {
      _down = _moved = 0;
      _setHidden(false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final FloatingHeaderMode setting = HeaderSettings.of(context);
    final mode = widget.mode ?? setting;
    final level = MsgMotion.levelOf(context);
    final sb = MediaQuery.paddingOf(context).top;
    final restH = widget.header.restHeight(context);
    final first = _headerExtent == 0;
    _headerExtent = sb + restH;
    final screen = MediaQuery.sizeOf(context);
    if (first || mode != _mode || level != _level || screen != _screen) {
      _screen = screen;
      _mode = mode;
      _level = level;
      _snap();
    }
    final inset = sb + restH;
    final off = mode == FloatingHeaderMode.off;
    final scrollsAway = off && widget.header.floating;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    final scrim = Positioned(
      key: const ValueKey('fh-scrim'),
      top: 0,
      left: 0,
      right: 0,
      height: sb + 16,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: !off && level == MotionLevel.expressive
              ? _ClampedAnimation(_p)
              : _scrim,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, sb * 0.5 / (sb + 16), 1],
                colors: [
                  bg.withValues(alpha: 0.94),
                  bg.withValues(alpha: 0.94),
                  bg.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Widget header = SizedBox(height: sb + restH, child: widget.header);
    header = ValueListenableBuilder<bool>(
      valueListenable: _hiddenN,
      child: header,
      // A hidden pill is not focusable and takes no taps.
      builder: (_, hidden, child) => IgnorePointer(
        ignoring: hidden,
        child: ExcludeSemantics(excluding: hidden, child: child),
      ),
    );
    header = _HideTransform(
      hide: _h,
      away: scrollsAway ? _away : null,
      awayMax: sb + restH,
      level: level,
      child: header,
    );

    return _FloatScope(
      progress: _p,
      restAlpha: _a0,
      pillAlpha: _a1,
      contentAlpha: _contentAlpha,
      hide: _h,
      away: _away,
      shrink: _shrink,
      level: level,
      floating: !off && widget.header.floating,
      statusBar: sb,
      restHeight: restH,
      tallRange: _range,
      inset: inset,
      onSearch: _onSearch,
      end: _end,
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            key: const ValueKey('fh-body'),
            onNotification: _onScroll,
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _onMetrics,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: widget.body,
              ),
            ),
          ),
          if (!off) scrim,
          Positioned(
            key: const ValueKey('fh-header'),
            top: 0,
            left: 0,
            right: 0,
            child: RepaintBoundary(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: header,
              ),
            ),
          ),
          if (off) scrim,
        ],
      ),
    );
  }
}

/// Hidden (modes 2 and 3) and the Subtle settle, or Floating header off's
/// scroll-away: transform and opacity only.
class _HideTransform extends StatelessWidget {
  const _HideTransform({
    required this.hide,
    required this.away,
    required this.awayMax,
    required this.level,
    required this.child,
  });

  final Animation<double> hide;
  final ValueListenable<double>? away;
  final double awayMax;
  final MotionLevel level;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = away;
    if (a != null) {
      return ValueListenableBuilder<double>(
        valueListenable: a,
        child: child,
        builder: (_, v, c) => Transform.translate(
          offset: Offset(0, -math.min(v, awayMax)),
          child: c,
        ),
      );
    }
    final dist = switch (level) {
      MotionLevel.expressive => _Fh.hideDistance,
      MotionLevel.subtle => 4.0,
      MotionLevel.off => 0.0,
    };
    final fade = level == MotionLevel.expressive ? 1.25 : 1.0;
    return AnimatedBuilder(
      animation: hide,
      child: child,
      builder: (_, c) {
        final h = hide.value;
        final o = (1 - h * fade).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, -h * dist),
          child: Opacity(opacity: o, alwaysIncludeSemantics: true, child: c),
        );
      },
    );
  }
}

/// The header's surface: the full-width rest header (opaque page colour,
/// over the status bar) lerped into the pill (12 dp margins, 8 dp under the
/// status bar, 56 dp, r28, surfaceContainer + 1 dp outlineVariant +
/// shadow.float). Paint only; margins and radius clamp at 0 so an overshoot
/// can never leave a gap at the edges. Hit-tests only inside the surface, so
/// the page around the pill stays tappable.
class _SurfacePainter extends CustomPainter {
  _SurfacePainter({
    required this.progress,
    required this.restAlpha,
    required this.pillAlpha,
    required this.subtle,
    required this.restTop,
    required this.restBottom,
    required this.pillTop,
    required this.pillBottom,
    required this.pillRadius,
    required this.rest,
    required this.pill,
    required this.border,
    required this.shadows,
    required this.floating,
    required this.shrink,
    required this.tallRange,
  }) : super(repaint: Listenable.merge([progress, restAlpha, pillAlpha, shrink]));

  final ValueListenable<double> shrink;
  final double tallRange;

  final Animation<double> progress;
  final Animation<double> restAlpha;
  final Animation<double> pillAlpha;
  final bool subtle;
  final double restTop, restBottom, pillTop, pillBottom, pillRadius;
  final Color rest, pill, border;
  final List<BoxShadow> shadows;
  final bool floating;

  double get geometryP => floating ? progress.value : 0;

  double topAt(double p) => restTop + (pillTop - restTop) * math.max(0, p);

  RRect rrectAt(Size size, double p) {
    final pp = math.max(0.0, p);
    final cq = p.clamp(0.0, 1.0);
    final m = _Fh.margin * pp;
    final top = topAt(p);
    final open = restBottom - shrink.value;
    final bottom = open + (pillBottom - open) * p;
    return RRect.fromLTRBR(
        m, top, size.width - m, math.max(top, bottom), Radius.circular(pillRadius * cq));
  }

  void _paintAt(Canvas canvas, Size size, double p, double alpha) {
    if (alpha <= 0) return;
    final cq = p.clamp(0.0, 1.0);
    final r = rrectAt(size, p);
    final a = cq * alpha;
    if (a > 0) {
      for (final s in shadows) {
        canvas.drawRRect(
          r.shift(s.offset).inflate(s.spreadRadius),
          Paint()
            ..color = s.color.withValues(alpha: s.color.a * a)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurSigma),
        );
      }
    }
    final fill = Color.lerp(rest, pill, cq)!;
    canvas.drawRRect(r, Paint()..color = fill.withValues(alpha: fill.a * alpha));
    if (a > 0) {
      canvas.drawRRect(
        r.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = border.withValues(alpha: border.a * a),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _lastSize = size;
    if (!floating) {
      _paintAt(canvas, size, 0, 1);
    } else if (subtle) {
      _paintAt(canvas, size, 0, restAlpha.value);
      _paintAt(canvas, size, 1, pillAlpha.value);
    } else {
      _paintAt(canvas, size, progress.value, 1);
    }
  }

  @override
  bool? hitTest(Offset position) {
    // While it is open only the empty top of the list is behind it: dragging it scrolls.
    if (shrink.value < tallRange && geometryP < 0.5) return false;
    return rrectAt(_lastSize, geometryP).contains(position);
  }

  Size _lastSize = Size.zero;

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.rest != rest ||
      old.pill != pill ||
      old.border != border ||
      old.subtle != subtle ||
      old.floating != floating ||
      old.tallRange != tallRange ||
      old.restBottom != restBottom ||
      old.pillTop != pillTop ||
      old.pillBottom != pillBottom ||
      old.progress != progress;
}

/// A header with content of its own, one row [height] high: a chat's, or a search field. Inside a
/// [MsgHeaderPage] it turns into the pill like every other.
class MsgCustomHeader extends StatelessWidget implements MsgPageHeader {
  const MsgCustomHeader({super.key, required this.child, this.height = 64, this.floating = true, this.background});
  final Widget child;
  final double height;
  @override
  final bool floating;
  final Color? background;

  @override
  bool get tall => false;
  @override
  double restHeight(BuildContext context) => height;

  @override
  Widget build(BuildContext context) {
    final scope = _FloatScope.maybeOf(context)!;
    // The same tree when it is fixed, so that a change of the content is animated: the progress then goes to rest.
    return _FloatingHeaderSurface(
      scope: scope,
      background: background,
      // From the middle of the row to the middle of the pill.
      shift: _Fh.top + _Fh.pillHeight / 2 - height / 2,
      child: AnimatedBuilder(
        animation: scope.progress,
        child: Center(child: child),
        // The pill's round ends need a little more room beside the buttons.
        builder: (_, c) => Padding(padding: EdgeInsets.symmetric(horizontal: MsgSpace.xs * scope.progress.value.clamp(0.0, 1.0)), child: c),
      ),
    );
  }
}

/// The header's surface and content inside a [MsgHeaderPage].
class _FloatingHeaderSurface extends StatelessWidget {
  const _FloatingHeaderSurface({
    required this.scope,
    required this.background,
    required this.child,
    this.shift = -2,
  });

  /// How far the content moves down on its way into the pill.
  final double shift;

  final _FloatScope scope;
  final Color? background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sb = scope.statusBar;
    final painter = _SurfacePainter(
      progress: scope.progress,
      restAlpha: scope.restAlpha,
      pillAlpha: scope.pillAlpha,
      subtle: scope.level == MotionLevel.subtle,
      restTop: 0,
      restBottom: sb + scope.restHeight,
      pillTop: sb + _Fh.top,
      pillBottom: sb + _Fh.top + _Fh.pillHeight,
      pillRadius: _Fh.radius,
      rest: background ?? theme.scaffoldBackgroundColor,
      pill: cs.surfaceContainer,
      border: cs.outlineVariant,
      shadows: MsgElevation.float(cs),
      floating: true,
      shrink: scope.shrink,
      tallRange: scope.tallRange,
    );
    return CustomPaint(
      painter: painter,
      child: Padding(
        padding: EdgeInsets.only(top: sb),
        child: SizedBox(
          height: scope.restHeight,
          child: FadeTransition(
            opacity: scope.contentAlpha,
            child: AnimatedBuilder(
              animation: scope.progress,
              child: child,
              // Buttons keep their design; those of the common header move 2 dp up (y 14 → 12).
              builder: (_, c) => Transform.translate(
                offset: Offset(0, shift * scope.progress.value.clamp(0.0, 1.0)),
                child: c,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The title in the pill: titleLarge scaled to 16 dp from its left edge,
/// x 20 → 28 with no leading button, and the clip width growing as it scales
/// so more of a long title fits. Fades out when the pill has no room for it
/// (largest font), keeping its semantics.
class _PillTitle extends StatelessWidget {
  const _PillTitle({
    required this.progress,
    required this.leadShift,
    required this.trailShift,
    required this.dropBelow,
    required this.child,
  });

  final Animation<double> progress;
  final double leadShift;
  final double trailShift;
  final double dropBelow;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => AnimatedBuilder(
          animation: progress,
          child: child,
          builder: (_, c) {
            final cq = progress.value.clamp(0.0, 1.0);
            final s = 1 - (1 - _Fh.titleScale) * cq;
            final lead = leadShift * cq;
            final visual =
                math.max(0.0, box.maxWidth - lead - trailShift * cq);
            final drop = visual < dropBelow;
            Widget t = OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: 0,
              maxWidth: visual / s,
              child: c,
            );
            t = Transform(
              alignment: AlignmentDirectional.centerStart,
              transform: Matrix4.translationValues(lead, 0, 0)
                ..scaleByDouble(s, s, 1, 1),
              child: t,
            );
            // Always present (opacity 1 costs nothing), so the title's
            // element never remounts mid-morph.
            return Opacity(
              opacity: drop ? (1 - cq / _Fh.titleDropEnd).clamp(0.0, 1.0) : 1,
              alwaysIncludeSemantics: true,
              child: t,
            );
          },
        ),
      );
}

/// Opacity 1 → 0 over p 0 → [end], semantics kept.
class _ProgressFade extends StatelessWidget {
  const _ProgressFade({
    required this.progress,
    required this.end,
    required this.child,
  });

  final Animation<double> progress;
  final double end;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (_, c) => Opacity(
          opacity: (1 - progress.value.clamp(0.0, 1.0) / end).clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: c,
        ),
      );
}

/// [parent] clamped to 0..1 (opacity of the status scrim follows p).
class _ClampedAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _ClampedAnimation(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => parent.value.clamp(0.0, 1.0);
}

/// A page whose [header] scrolls away with its content. Only for the reorder
/// editors the floating header leaves out (v7c.F8: reorder auto-scrolls at
/// the top edge); every other page uses [MsgHeaderPage]. The [body]'s
/// scrollable must use the primary scroll controller.
class MsgScrollAwayHeader extends StatelessWidget {
  final Widget header;
  final Widget body;

  const MsgScrollAwayHeader({
    super.key,
    required this.header,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return NestedScrollView(
      headerSliverBuilder: (_, _) => [SliverToBoxAdapter(child: header)],
      body: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: body,
      ),
    );
  }
}
