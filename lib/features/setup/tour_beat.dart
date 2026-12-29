import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The welcome tour's loop. Times in this folder are percent of it, as in the board's keyframes.
const tourLoop = Duration(seconds: 8);

/// The part of the loop that plays. Every scene's first element comes in from 0% and everything is gone at
/// 98%, so the ends are cut: a round starts with that element already there, as the one before fades out.
const tourStart = .02;
const tourEnd = .965;

/// A time of the loop where every scene is at rest: the board's reduced motion frame.
const tourRest = .9;

const arrive = Cubic(.2, 1.25, .35, 1);
const flyOff = Cubic(.5, 0, .3, 1);

/// Share of the way from [from] to [to] (percent of the loop) at [v], along [curve].
double part(double v, double from, double to, Curve curve) => curve.transform(((v * 100 - from) / (to - from)).clamp(0.0, 1.0));

/// A value worked out from the loop's time.
class Timed<T> extends Animatable<T> {
  Timed(this.at);
  final T Function(double v) at;

  @override
  T transform(double t) => at(t);
}

/// One element of a scene, moving between [from] and [to] percent of the loop. Only its transform and
/// opacity change, so nothing is rebuilt while it plays.
class Beat extends StatelessWidget {
  /// Comes in from [offset], [degrees], [scale] and [tilt] (rotateX) to its place. With [fade] it also
  /// appears, holds until 94% and is gone at 98% (not with [stays]).
  const Beat(
    this.t,
    this.from,
    this.to, {
    required this.child,
    super.key,
    this.offset = Offset.zero,
    this.degrees = 0,
    this.scale = 1,
    this.tilt = 0,
    this.curve = arrive,
    this.fade = true,
    this.stays = false,
  }) : away = false,
       opacity = 1;

  /// Leaves its place for [offset] and [scale], straightening from [degrees], and goes from [opacity] to nothing.
  const Beat.away(
    this.t,
    this.from,
    this.to, {
    required this.child,
    super.key,
    this.offset = Offset.zero,
    this.degrees = 0,
    this.scale = 1,
    this.opacity = 1,
    this.curve = flyOff,
  }) : away = true,
       tilt = 0,
       fade = true,
       stays = true;

  final Animation<double> t;
  final double from, to, degrees, scale, tilt, opacity;
  final Offset offset;
  final Curve curve;
  final bool fade, stays, away;
  final Widget child;

  double _opacity(double v) {
    final p = part(v, from, to, curve);
    if (away) return opacity * (1 - p).clamp(0.0, 1.0);
    return p.clamp(0.0, 1.0) * (stays ? 1 : 1 - part(v, 94, 98, Curves.ease));
  }

  Matrix4 _matrix(double v) {
    final p = part(v, from, to, curve);
    // How far from its place it still is (arriving), or has gone (leaving).
    final d = away ? p : 1 - p;
    final m = Matrix4.identity()
      ..translateByDouble(offset.dx * d, offset.dy * d, 0, 1)
      ..rotateZ(degrees * (away ? 1 - p : d) * math.pi / 180);
    if (tilt != 0) {
      m
        ..setEntry(3, 2, -1 / 500)
        ..rotateX(tilt * d * math.pi / 180);
    }
    final s = 1 + (scale - 1) * d;
    return m..scaleByDouble(s, s, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    var w = child;
    if (offset != Offset.zero || degrees != 0 || scale != 1 || tilt != 0) {
      w = MatrixTransition(animation: t, alignment: Alignment.center, onTransform: _matrix, child: w);
    }
    return fade ? FadeTransition(opacity: t.drive(Timed(_opacity)), child: w) : w;
  }
}

/// Grows from the left, as a bar fills.
class Fill extends StatelessWidget {
  const Fill(this.t, this.from, this.to, {required this.curve, required this.child, super.key});
  final Animation<double> t;
  final double from, to;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) => MatrixTransition(
    animation: t,
    alignment: Alignment.centerLeft,
    onTransform: (v) => Matrix4.diagonal3Values(part(v, from, to, curve), 1, 1),
    child: child,
  );
}

/// The full screen alert's bell: 1.8 s of ringing, over and over.
class Ring extends StatelessWidget {
  const Ring(this.t, {required this.child, super.key});
  final Animation<double> t;
  final Widget child;

  static const _at = [0.0, .1, .2, .3, .4, .5, .6, 1.0];
  static const _degrees = [0.0, -14.0, 14.0, -14.0, 14.0, -14.0, 0.0, 0.0];

  static double angle(double v) {
    final s = v * tourLoop.inMilliseconds / 1800 % 1;
    var i = 1;
    while (s > _at[i]) {
      i++;
    }
    final p = Curves.easeInOut.transform(((s - _at[i - 1]) / (_at[i] - _at[i - 1])).clamp(0.0, 1.0));
    return (_degrees[i - 1] + (_degrees[i] - _degrees[i - 1]) * p) * math.pi / 180;
  }

  @override
  Widget build(BuildContext context) => MatrixTransition(
    animation: t,
    alignment: const Alignment(0, -.8),
    onTransform: (v) => Matrix4.rotationZ(angle(v)),
    child: child,
  );
}
