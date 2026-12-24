import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/motion/motion.dart';
import '../core/theme/app_theme.dart';

final double _offShare = MsgMotion.instant.inMilliseconds /
    MsgMotion.containerTransform.inMilliseconds;

/// The page slide for a pushed page, 240 ms. Expressive: the incoming page
/// fades and scales up from 96% on the spring. Subtle: a fade with a small
/// rise on a curve that never overshoots. Off: a 90 ms fade.
///
/// [edge]: the page draws behind the status bar itself.
CustomTransitionPage<T> msgPage<T>(
    {required Widget child, required GoRouterState state, bool edge = false}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: edge ? child : BelowStatusBar(child: child),
    transitionDuration: MsgMotion.containerTransform,
    reverseTransitionDuration: MsgMotion.containerTransform,
    transitionsBuilder: _slide,
  );
}

/// The same transition for a page pushed on the navigator, one that hands back a result.
Route<T> msgRoute<T>(Widget child) => PageRouteBuilder<T>(
  pageBuilder: (context, _, _) => BelowStatusBar(child: child),
  transitionDuration: MsgMotion.containerTransform,
  reverseTransitionDuration: MsgMotion.containerTransform,
  transitionsBuilder: _slide,
);

/// A page's content starts under the status bar, on the page's own colour. Sheets, menus and what they dim cover it.
class BelowStatusBar extends StatelessWidget {
  const BelowStatusBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(bottom: false, left: false, right: false, child: child),
  );
}

Widget _slide(BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child) {
  final level = MsgMotion.levelOf(context);
  final curved = CurvedAnimation(
    parent: animation,
    curve: level == MotionLevel.off ? Curves.linear : MsgMotion.decelerate,
    reverseCurve:
        level == MotionLevel.off ? Curves.linear : Curves.easeInCubic,
  );
  final faded = FadeTransition(opacity: curved, child: child);
  return switch (level) {
    // The route runs 240 ms; the fade takes its first (or last) 90.
    MotionLevel.off => FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Interval(0, _offShare),
          reverseCurve: Interval(1 - _offShare, 1),
        ),
        child: child,
      ),
    MotionLevel.subtle => SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero)
            .animate(curved),
        child: faded,
      ),
    MotionLevel.expressive => FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(
              CurvedAnimation(parent: animation, curve: MsgMotion.spring)),
          child: child,
        ),
      ),
  };
}
