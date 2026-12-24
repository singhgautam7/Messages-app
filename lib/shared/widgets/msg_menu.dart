import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import 'msg_ink_well.dart';
import '../../core/theme/app_theme.dart';

/// One row or quick action of [showMsgMenu], or the start of a new group.
@immutable
class MsgMenuEntry<T> {
  const MsgMenuEntry({
    required this.value,
    required this.label,
    this.icon,
    this.subtitle,
    this.destructive = false,
    this.selected = false,
  })  : divider = false,
        header = false;

  const MsgMenuEntry.divider()
      : value = null,
        label = '',
        icon = null,
        subtitle = null,
        destructive = false,
        selected = false,
        divider = true,
        header = false;

  /// Non-tappable caps label that names the group of rows below it.
  const MsgMenuEntry.header(this.label)
      : value = null,
        icon = null,
        subtitle = null,
        destructive = false,
        selected = false,
        divider = false,
        header = true;

  final T? value;
  final String label;
  final IconData? icon;
  final String? subtitle;
  final bool destructive;

  /// secondaryContainer row + trailing check. A quick action: it is on.
  final bool selected;
  final bool divider;
  final bool header;
}

// Sizes of the boards ChatMenu and ScheduledMenu.
const double _outer = 24, _inner = 8, _gap = 3, _rowPad = 18, _iconGap = 14, _width = 232, _quickWidth = 272;

/// The square the button turns into.
const double _button = 40, _buttonRadius = 14;

/// From one group's start to the next.
const _stagger = Duration(milliseconds: 25);
const _closing = Duration(milliseconds: 100);

/// The anchored menu (boards ChatMenu, ScheduledMenu, Motion): one floating panel of groups,
/// [quick] actions as round buttons on top, destructive rows in a red group of their own.
///
/// The groups grow out of the button, the nearest first, and only fade when closing. It can be
/// tapped at once and scrolls when taller than the screen. A text field lets go of the keyboard
/// first, or closing the menu would open it again. With [buttonIcon] the button that opened it
/// is shown as a filled square over the scrim.
///
/// A row closes the menu and is its result. A quick action goes to [onQuick] and the menu stays:
/// [quick] is read again each time [live] tells of a change.
Future<T?> showMsgMenu<T>({
  required BuildContext context,
  required List<MsgMenuEntry<T>> entries,
  List<MsgMenuEntry<T>> Function()? quick,
  Listenable? live,
  void Function(T)? onQuick,
  IconData? buttonIcon,
  double? minWidth,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final button = context.findRenderObject()! as RenderBox;
  final overlay = nav.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
  FocusManager.instance.primaryFocus?.unfocus();
  return nav.push(_MenuRoute<T>(
    anchor: anchor,
    entries: entries,
    quick: quick,
    live: live,
    onQuick: onQuick,
    buttonIcon: buttonIcon,
    minWidth: minWidth ?? (quick == null ? _width : _quickWidth),
    scrim: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.36),
    themes: InheritedTheme.capture(from: context, to: nav.context),
    label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    level: MsgMotion.levelOf(context),
  ));
}

class _MenuRoute<T> extends PopupRoute<T> {
  _MenuRoute({
    required this.anchor,
    required this.entries,
    required this.quick,
    required this.live,
    required this.onQuick,
    required this.buttonIcon,
    required this.minWidth,
    required this.scrim,
    required this.themes,
    required this.label,
    required this.level,
  });

  final Rect anchor;
  final List<MsgMenuEntry<T>> entries;
  final List<MsgMenuEntry<T>> Function()? quick;
  final Listenable? live;
  final void Function(T)? onQuick;
  final IconData? buttonIcon;
  final double minWidth;
  final Color scrim;
  final CapturedThemes themes;
  final String label;
  final MotionLevel level;

  /// The entries between dividers; a run of destructive rows is always a group of its own.
  late final List<List<MsgMenuEntry<T>>> _groups = () {
    final groups = <List<MsgMenuEntry<T>>>[[]];
    for (final e in entries) {
      final last = groups.last;
      if (last.isNotEmpty && (e.divider || e.destructive != last.last.destructive)) groups.add([]);
      if (!e.divider) groups.last.add(e);
    }
    return [for (final g in groups) if (g.isNotEmpty) g];
  }();

  int get _count => _groups.length + (quick == null ? 0 : 1);

  @override
  Color? get barrierColor => scrim;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => label;
  @override
  Duration get transitionDuration => switch (level) {
    MotionLevel.off => Duration.zero,
    MotionLevel.subtle => MsgMotion.fxFast,
    MotionLevel.expressive => MsgMotion.defaultCurve.settle + _stagger * (_count - 1),
  };
  @override
  Duration get reverseTransitionDuration => level == MotionLevel.off ? Duration.zero : _closing;
  @override
  Curve get barrierCurve => level == MotionLevel.expressive
      ? Interval(0, _part(MsgMotion.fxFast), curve: MsgMotion.curveEffects)
      : MsgMotion.curveEffects;

  double _part(Duration d) => (d.inMicroseconds / math.max(1, transitionDuration.inMicroseconds)).clamp(0.0, 1.0);

  /// Fades in, group [i] counted from the button, and grows when the motion is full.
  Widget _enter(BuildContext context, int i, Widget child) {
    final grow = level == MotionLevel.expressive;
    final start = grow ? _part(_stagger * i) : 0.0;
    final faded = FadeTransition(
      opacity: CurvedAnimation(
        parent: animation!,
        curve: Interval(start, grow ? math.min(1, start + _part(MsgMotion.fxFast)) : 1, curve: MsgMotion.curveEffects),
        reverseCurve: MsgMotion.curveEffects,
      ),
      child: child,
    );
    if (!grow) return faded;
    final size = MediaQuery.sizeOf(context);
    return ScaleTransition(
      // Closing keeps the size.
      scale: CurvedAnimation(
        parent: animation!,
        curve: Interval(start, math.min(1, start + _part(MsgMotion.defaultCurve.settle)), curve: MsgMotion.defaultCurve),
        reverseCurve: const Threshold(0),
      ).drive(Tween(begin: MsgMotion.menuFrom, end: 1)),
      alignment: FractionalOffset(anchor.center.dx / size.width, anchor.center.dy / size.height),
      child: faded,
    );
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondary) {
    return themes.wrap(Builder(builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final menu = CustomSingleChildLayout(
        // Not above the keyboard: it is on its way out, and the menu would move with it.
        delegate: _MenuLayout(anchor, MediaQuery.viewPaddingOf(context)),
        child: _panel(context),
      );
      if (buttonIcon == null) return menu;
      return Stack(children: [
        Positioned.fromRect(
          rect: Rect.fromCenter(center: anchor.center, width: _button, height: _button),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: CurvedAnimation(parent: animation, curve: barrierCurve),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(_buttonRadius)),
                  child: Icon(buttonIcon, size: 22, color: cs.onPrimary),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: menu),
      ]);
    }));
  }

  Widget _panel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Above its button, the last group is the nearest.
    final below = anchor.center.dy < MediaQuery.sizeOf(context).height / 2;
    final groups = <Widget>[
      if (quick case final quick?)
        ListenableBuilder(listenable: live ?? const AlwaysStoppedAnimation(0), builder: (_, _) => _QuickRow<T>(quick(), onQuick!)),
      for (final g in _groups)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: MsgSpace.xs),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final e in g) _entry(context, e)]),
        ),
    ];
    final red = Color.alphaBlend(cs.error.withValues(alpha: 0.1), cs.surfaceContainerLow);
    Widget group(int i) {
      final destructive = i >= _count - _groups.length && _groups[i - (_count - _groups.length)].first.destructive;
      return _enter(
        context,
        below ? i : _count - 1 - i,
        Material(
          color: destructive ? red : cs.surfaceContainerLow,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(i == 0 ? _outer : _inner),
            bottom: Radius.circular(i == _count - 1 ? _outer : _inner),
          ),
          clipBehavior: Clip.antiAlias,
          child: groups[i],
        ),
      );
    }

    const round = BorderRadius.all(Radius.circular(_outer));
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: MaterialLocalizations.of(context).popupMenuLabel,
      child: Material(
        key: const ValueKey('msg-menu'),
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: IntrinsicWidth(
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                // What shows between the groups, and the shadow.
                Positioned.fill(
                  child: _enter(
                    context,
                    0,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest,
                        borderRadius: round,
                        boxShadow: [BoxShadow(color: cs.shadow.withValues(alpha: 0.22), blurRadius: 24, offset: const Offset(0, 8))],
                      ),
                    ),
                  ),
                ),
                ClipRRect(
                  borderRadius: round,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: _gap,
                      children: [for (var i = 0; i < _count; i++) group(i)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, MsgMenuEntry<T> e) {
    final cs = Theme.of(context).colorScheme;
    if (e.header) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(_rowPad, MsgSpace.sm, _rowPad, MsgSpace.xs),
        child: Text(
          e.label.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium!.copyWith(letterSpacing: 0.8, color: cs.onSurfaceVariant),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: e.selected,
      child: MsgInkWell(
        borderRadius: BorderRadius.zero,
        material: true,
        onTap: () => Navigator.pop<T>(context, e.value),
        child: _MenuRow<T>(entry: e),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child) => child;
}

/// Below the anchor, else above, else as far down as fits; lined up with the
/// anchor's nearer side.
class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout(this.anchor, this.insets);
  final Rect anchor;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints.loose(c.biggest).deflate(insets + const EdgeInsets.all(MsgSpace.sm));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final minX = insets.left + MsgSpace.sm, maxX = size.width - insets.right - MsgSpace.sm - child.width;
    final minY = insets.top + MsgSpace.sm, maxY = size.height - insets.bottom - MsgSpace.sm - child.height;
    final x = anchor.center.dx >= size.width / 2 ? anchor.right - child.width : anchor.left;
    var y = anchor.bottom + MsgSpace.xs;
    if (y > maxY) {
      final above = anchor.top - MsgSpace.xs - child.height;
      y = above >= minY ? above : maxY;
    }
    return Offset(x.clamp(minX, math.max(minX, maxX)), y.clamp(minY, math.max(minY, maxY)));
  }

  @override
  bool shouldRelayout(_MenuLayout old) => old.anchor != anchor || old.insets != insets;
}

/// The four round buttons over the rows.
class _QuickRow<T> extends StatelessWidget {
  const _QuickRow(this.actions, this.onTap);
  final List<MsgMenuEntry<T>> actions;
  final void Function(T) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, MsgSpace.md, 6, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final a in actions)
            Expanded(
              child: Semantics(
                button: true,
                toggled: a.selected ? true : null,
                child: MsgInkWell(
                  borderRadius: MsgShape.mediumR,
                  material: true,
                  onTap: () => onTap(a.value as T),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: off ? Duration.zero : MsgMotion.fast,
                        curve: MsgMotion.curveEffects,
                        width: MsgSpace.tapTarget,
                        height: MsgSpace.tapTarget,
                        decoration: BoxDecoration(
                          color: a.selected ? cs.primary : cs.primaryContainer,
                          // Half the size is a circle: from "full" the corners would only move at the very end.
                          borderRadius: a.selected ? MsgShape.largeR : const BorderRadius.all(Radius.circular(MsgSpace.tapTarget / 2)),
                        ),
                        child: Icon(a.icon, size: 22, color: a.selected ? cs.onPrimary : cs.onPrimaryContainer),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.label,
                        textAlign: TextAlign.center,
                        style: MsgMotion.weightStyle(theme.textTheme.labelMedium!, 600).copyWith(fontSize: 12, height: 16 / 12, letterSpacing: 0, color: cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MenuRow<T> extends StatelessWidget {
  const _MenuRow({required this.entry});

  final MsgMenuEntry<T> entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // The board's red. On the light tint it falls short of a contrast of 4.5, so there it is a step darker.
    final red = theme.brightness == Brightness.dark ? cs.error : cs.onErrorContainer;
    final fg = entry.destructive ? red : (entry.selected ? cs.onSecondaryContainer : cs.onSurface);
    final iconColor = entry.destructive ? red : (entry.selected ? cs.onSecondaryContainer : cs.primary);
    return Container(
      constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
      padding: const EdgeInsets.symmetric(horizontal: _rowPad),
      color: entry.selected ? cs.secondaryContainer : null,
      child: Row(
        children: [
          if (entry.icon != null) ...[
            Icon(entry.icon, size: 22, color: iconColor),
            const SizedBox(width: _iconGap),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: MsgSpace.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.label, style: MsgMotion.weightStyle(theme.textTheme.labelLarge!, 500).copyWith(fontSize: 15, height: 20 / 15, letterSpacing: 0, color: fg)),
                  if (entry.subtitle != null) Text(entry.subtitle!, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ),
          if (entry.selected) ...[
            const SizedBox(width: _iconGap),
            Icon(Icons.check_rounded, size: 20, color: cs.onSecondaryContainer),
          ],
        ],
      ),
    );
  }
}
