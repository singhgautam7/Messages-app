import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import 'msg_ink_well.dart';
import '../../core/theme/app_theme.dart';

/// One row of [showMsgMenu], or a divider.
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

  /// secondaryContainer row + trailing check.
  final bool selected;
  final bool divider;
  final bool header;
}

/// The anchored menu (components/overflow-menu.md): surfaceContainer, radius 20,
/// 1dp outlineVariant, no shadow, padding 8, 200 to 320 wide; rows min 48.
///
/// One panel in one route: a 150 ms fade and an 8 dp drop. (`showMenu` fades
/// every row on its own layer, Part N4.) It scrolls when taller than the screen.
Future<T?> showMsgMenu<T>({
  required BuildContext context,
  required List<MsgMenuEntry<T>> entries,
  double minWidth = 200,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final button = context.findRenderObject()! as RenderBox;
  final overlay = nav.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
  return nav.push(_MenuRoute<T>(
    anchor: anchor,
    entries: entries,
    minWidth: minWidth,
    themes: InheritedTheme.capture(from: context, to: nav.context),
    label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    off: MsgMotion.levelOf(context) == MotionLevel.off,
  ));
}

class _MenuRoute<T> extends PopupRoute<T> {
  _MenuRoute({
    required this.anchor,
    required this.entries,
    required this.minWidth,
    required this.themes,
    required this.label,
    required this.off,
  });

  final Rect anchor;
  final List<MsgMenuEntry<T>> entries;
  final double minWidth;
  final CapturedThemes themes;
  final String label;
  final bool off;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => label;
  @override
  Duration get transitionDuration => off ? MsgMotion.fxInstant : MsgMotion.fxFast;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondary) {
    final media = MediaQuery.of(context);
    return CustomSingleChildLayout(
      delegate: _MenuLayout(anchor, media.viewPadding + media.viewInsets),
      child: themes.wrap(Builder(builder: (context) => _panel(context))),
    );
  }

  Widget _panel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: MaterialLocalizations.of(context).popupMenuLabel,
      child: Material(
        key: const ValueKey('msg-menu'),
        color: cs.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: MsgShape.cardR,
          side: BorderSide(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth, maxWidth: math.max(minWidth, 320)),
          child: IntrinsicWidth(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(MsgSpace.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final e in entries) _entry(context, e)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, MsgMenuEntry<T> e) {
    final cs = Theme.of(context).colorScheme;
    if (e.divider) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
        child: Divider(color: cs.outlineVariant, height: 1),
      );
    }
    if (e.header) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(MsgSpace.md, MsgSpace.sm, MsgSpace.md, MsgSpace.xs),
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
        borderRadius: MsgShape.mediumR,
        material: true,
        onTap: () => Navigator.pop<T>(context, e.value),
        child: _MenuRow<T>(entry: e),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child) {
    final a = CurvedAnimation(parent: animation, curve: MsgMotion.curveEffects);
    return FadeTransition(
      opacity: a,
      child: off
          ? child
          : AnimatedBuilder(
              animation: a,
              child: child,
              builder: (_, c) => Transform.translate(offset: Offset(0, -8 * (1 - a.value)), child: c),
            ),
    );
  }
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
    final x = anchor.center.dx > size.width / 2 ? anchor.right - child.width : anchor.left;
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

class _MenuRow<T> extends StatelessWidget {
  const _MenuRow({required this.entry});

  final MsgMenuEntry<T> entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fg = entry.destructive
        ? cs.error
        : (entry.selected ? cs.onSecondaryContainer : cs.onSurface);
    final iconColor = entry.destructive
        ? cs.error
        : (entry.selected ? cs.onSecondaryContainer : cs.onSurfaceVariant);
    return Container(
      constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md),
      decoration: BoxDecoration(
        color: entry.selected ? cs.secondaryContainer : Colors.transparent,
        borderRadius: MsgShape.mediumR,
      ),
      child: Row(
        children: [
          if (entry.icon != null) ...[
            Icon(entry.icon, size: 20, color: iconColor),
            const SizedBox(width: MsgSpace.md),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: MsgSpace.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.label,
                      style: theme.textTheme.labelLarge!.copyWith(color: fg)),
                  if (entry.subtitle != null)
                    Text(
                      entry.subtitle!,
                      style: theme.textTheme.bodySmall!
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
          if (entry.selected) ...[
            const SizedBox(width: MsgSpace.md),
            Icon(Icons.check_rounded, size: 20, color: cs.onSecondaryContainer),
          ],
        ],
      ),
    );
  }
}
