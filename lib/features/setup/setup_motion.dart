import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';

/// One part of a setup step, rising in after 80, 160 or 260 ms (Kuber's entrance). Off: just there.
class Enter extends StatefulWidget {
  const Enter({required this.at, required this.child, super.key});
  final int at;
  final Widget child;

  static const _delays = [Duration(milliseconds: 80), Duration(milliseconds: 160), Duration(milliseconds: 260)];

  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _a;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final level = MsgMotion.levelOf(context);
    if (level == MotionLevel.off) return;
    final delay = level == MotionLevel.subtle ? Duration.zero : Enter._delays[math.min(widget.at, 2)];
    final total = delay + MsgMotion.fxFast;
    final c = _c = AnimationController(vsync: this, duration: total)..forward();
    _a = CurvedAnimation(parent: c, curve: Interval(delay.inMicroseconds / total.inMicroseconds, 1));
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a ?? kAlwaysCompleteAnimation,
      child: widget.child,
      builder: (context, child) {
        final t = MsgMotion.curveEffects.transform(_a?.value ?? 1);
        return Opacity(
          opacity: t,
          alwaysIncludeSemantics: true,
          child: Transform.translate(offset: Offset(0, (1 - t) * MsgSpace.md), child: child),
        );
      },
    );
  }
}

/// Setup to Home: the old page fades out, the new one fades in and grows from .96.
Widget fadeThrough(Widget child, Animation<double> a) => FadeTransition(
  opacity: CurvedAnimation(parent: a, curve: const Interval(.35, 1, curve: MsgMotion.curveEffects)),
  child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: child),
);
