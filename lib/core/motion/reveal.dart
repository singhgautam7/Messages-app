import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'motion_level.dart';

/// A part of a page that comes, goes or turns into something else.
///
/// Null shrinks away and a new [child] grows in. A child with another key (or
/// type) cross-fades while the height moves; the same key just updates. Height:
/// reflow on springStandard (Subtle springSubtle), fades fx.fast. Off changes at
/// once. The leaving child takes no taps and is not read aloud. No ticker runs
/// at rest. For long lists use [MsgAnimatedRows]; for a kept child that folds,
/// ExpandCollapse.
class MsgReveal extends StatelessWidget {
  const MsgReveal({required this.child, this.alignment = Alignment.topCenter, this.axis = Axis.vertical, this.transition, super.key});

  final Widget? child;
  final Alignment alignment;

  /// Horizontal: a button or badge that comes and goes inside a row.
  final Axis axis;

  /// In place of the plain cross-fade, for a change that has a direction.
  final AnimatedSwitcherTransitionBuilder? transition;

  @override
  Widget build(BuildContext context) {
    final vertical = axis == Axis.vertical;
    final level = MsgMotion.levelOf(context);
    final next = child ?? SizedBox(key: const ValueKey('nothing'), width: vertical ? double.infinity : 0, height: 0);
    // The same tree at every level, so that a change of the setting keeps the child's state.
    final off = level == MotionLevel.off;
    return AnimatedSize(
      duration: off ? const Duration(microseconds: 1) : MsgMotion.reflow,
      curve: MsgMotion.spatialCurve(level, MsgMotion.standardCurve),
      alignment: alignment,
      child: AnimatedSwitcher(
        duration: off ? Duration.zero : MsgMotion.fast,
        reverseDuration: off ? Duration.zero : MsgMotion.instant,
        switchInCurve: MsgMotion.curveEffects,
        switchOutCurve: MsgMotion.curveEffects,
        transitionBuilder: transition ?? AnimatedSwitcher.defaultTransitionBuilder,
        layoutBuilder: (current, previous) => Stack(
          alignment: alignment,
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            // Out of the layout, so the height goes straight to that of the new child.
            for (final p in previous)
              Positioned(
                key: p.key,
                // In the middle, the stack's own alignment keeps it there.
                top: alignment.y < 0 ? 0 : null,
                bottom: alignment.y > 0 ? 0 : null,
                left: vertical || alignment.x <= 0 ? 0 : null,
                right: vertical || alignment.x > 0 ? 0 : null,
                child: IgnorePointer(child: ExcludeSemantics(child: p)),
              ),
            // The same wrappers as a leaving one, so that the child keeps its state when it leaves.
            if (current != null)
              Positioned(key: current.key, child: IgnorePointer(ignoring: false, child: ExcludeSemantics(excluding: false, child: current))),
          ],
        ),
        child: next,
      ),
    );
  }
}
