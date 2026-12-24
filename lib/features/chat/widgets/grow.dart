import 'package:flutter/material.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';

/// One item of a row, wrap or column that grows in and shrinks out. [animateIn] is read once, when it is first
/// built. To remove: set [present] false and drop it in [onGone]. At Off drop it at once instead.
/// Nothing ticks at rest.
class Grow extends StatelessWidget {
  const Grow({required this.child, this.present = true, this.animateIn = true, this.onGone, this.axis = Axis.horizontal, super.key});
  final Widget child;
  final bool present;
  final bool animateIn;
  final VoidCallback? onGone;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final across = axis == Axis.horizontal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animateIn && !off ? 0 : 1, end: present ? 1 : 0),
      duration: off ? Duration.zero : MsgMotion.reflow,
      curve: MsgMotion.curveEffects,
      onEnd: () {
        if (!present) onGone?.call();
      },
      child: child,
      builder: (context, v, child) => IgnorePointer(
        ignoring: !present,
        child: ClipRect(
          clipBehavior: v == 1 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: across ? Alignment.centerLeft : Alignment.topCenter,
            widthFactor: across ? v : 1,
            heightFactor: across ? 1 : v,
            child: Opacity(opacity: v, child: child),
          ),
        ),
      ),
    );
  }
}
