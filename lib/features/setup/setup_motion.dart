import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/category_icon.dart';

/// Milliseconds [from] to [to] of the welcome, as a share of [t].
double _part(double t, int from, int to) =>
    ((t * MsgMotion.welcome.inMilliseconds - from) / (to - from)).clamp(0.0, 1.0);

/// Fade and rise driven by [animation]: at Expressive part [at] of the welcome's content, at Subtle all together.
/// Null is the end state. It takes taps and is read from the first frame.
class Rise extends StatelessWidget {
  const Rise({required this.animation, required this.at, required this.child, super.key});
  final Animation<double>? animation;
  final int at;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final subtle = MsgMotion.levelOf(context) == MotionLevel.subtle;
    return AnimatedBuilder(
      animation: animation ?? kAlwaysCompleteAnimation,
      child: child,
      builder: (context, child) {
        final v = animation?.value ?? 1;
        final t = MsgMotion.curveEffects.transform(subtle || v == 1 ? v : _part(v, 900 + 80 * at, 1150 + 80 * at));
        return Opacity(
          opacity: t,
          alwaysIncludeSemantics: true,
          child: Transform.translate(offset: Offset(0, subtle ? 0 : (1 - t) * MsgSpace.md), child: child),
        );
      },
    );
  }
}

/// One part of a setup step, rising in after 80, 160 or 260 ms (Kuber's entrance). With [intro] it waits for
/// the welcome's flight instead. Off: just there.
class Enter extends StatefulWidget {
  const Enter({required this.at, required this.child, this.intro, super.key});
  final int at;
  final Animation<double>? intro;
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
    if (widget.intro != null || level == MotionLevel.off) return;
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
    if (widget.intro != null) return Rise(animation: widget.intro, at: widget.at, child: widget.child);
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

/// The app icon on Welcome. At Expressive six kinds of message spring up around it, fly in and it answers with a
/// small spring. Once [intro] is done only the icon is left.
class WelcomeMark extends StatelessWidget {
  const WelcomeMark({required this.intro, required this.icon, super.key});
  final Animation<double>? intro;
  final Widget icon;

  static const _from = [
    Offset(-122, -62),
    Offset(112, -84),
    Offset(-128, 46),
    Offset(130, 22),
    Offset(-64, 100),
    Offset(84, 92),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = context.msg;
    final tiles = [
      for (final (glyph, color, container) in [
        (Icons.person_rounded, cs.onPrimaryContainer, cs.primaryContainer),
        (Icons.account_balance_wallet_rounded, m.moneyIn, m.moneyInContainer),
        (Icons.password_rounded, m.onOtpContainer, m.otpContainer),
        (Icons.local_shipping_rounded, m.onDeliveryContainer, m.deliveryContainer),
        (Icons.local_offer_rounded, m.onProblemContainer, m.problemContainer),
        (Icons.account_balance_rounded, cs.onTertiaryContainer, cs.tertiaryContainer),
      ])
        CategoryIcon(icon: glyph, color: color, container: container),
    ];
    final flight = MsgMotion.levelOf(context) == MotionLevel.expressive;
    return AnimatedBuilder(
      animation: intro ?? kAlwaysCompleteAnimation,
      child: icon,
      builder: (context, child) {
        final t = intro?.value ?? 1;
        final flying = flight && t < 1;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Behind the icon, so that they go into it.
            if (flying)
              for (final (i, tile) in tiles.indexed) _tile(i, t, tile),
            Transform.scale(
              key: const ValueKey('mark'),
              scale: flying ? 1 + .08 * math.sin(math.pi * _part(t, 850, 1150)) : 1,
              child: child,
            ),
          ],
        );
      },
    );
  }

  Widget _tile(int i, double t, Widget tile) {
    final up = MsgMotion.defaultCurve.transform(_part(t, 60 * i, 60 * i + 350));
    final gone = MsgMotion.curveEffects.transform(_part(t, 600 + 30 * i, 900 + 30 * i));
    return Transform.translate(
      key: ValueKey(i),
      offset: _from[i] * (1 - gone),
      child: Opacity(
        opacity: (1 - (gone - .7) / .3).clamp(0.0, 1.0),
        child: Transform.scale(scale: up * (1 - .7 * gone), child: tile),
      ),
    );
  }
}

/// Setup to Home: the old page fades out, the new one fades in and grows from .96.
Widget fadeThrough(Widget child, Animation<double> a) => FadeTransition(
  opacity: CurvedAnimation(parent: a, curve: const Interval(.35, 1, curve: MsgMotion.curveEffects)),
  child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: child),
);
