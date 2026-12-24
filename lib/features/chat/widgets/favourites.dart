import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/channel/api.g.dart' show ContactHit;
import '../../../core/data/contact_photo.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/person_avatar.dart';

/// Picture size and column width of the strip (board NewMessage).
const _size = 92.0;

/// The sideways strip of starred contacts. It bleeds off the right edge and never reorders.
class FavouriteStrip extends StatelessWidget {
  const FavouriteStrip({required this.people, required this.picked, required this.onTap, super.key});
  final List<ContactHit> people;
  final bool Function(ContactHit) picked;
  final ValueChanged<ContactHit> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // The name line grows with the font.
      height: _size + MsgSpace.sm + MediaQuery.textScalerOf(context).scale(20) + MsgSpace.xs,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
        itemCount: people.length,
        separatorBuilder: (_, _) => const SizedBox(width: MsgSpace.md),
        itemBuilder: (context, i) => _Favourite(person: people[i], shape: i % (_shapes.length - 1), picked: picked(people[i]), onTap: () => onTap(people[i])),
      ),
    );
  }
}

class _Favourite extends ConsumerWidget {
  const _Favourite({required this.person, required this.shape, required this.picked, required this.onTap});
  final ContactHit person;
  final int shape;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (bg, fg) = context.msg.avatar(person.colorSeed.abs() % MsgTokens.avatarCount);
    final initials = avatarInitials(person.name);
    final first = person.name.trim().split(RegExp(r'\s+')).first;
    final photo = contactPhoto(ref, person.photoUri, _size);
    final level = MsgMotion.levelOf(context);
    final curve = MsgMotion.fastCurve;
    return Semantics(
      button: true,
      selected: picked,
      label: person.name,
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: SizedBox(
          width: _size,
          child: Column(
            spacing: MsgSpace.sm,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: picked ? 1 : 0),
                duration: level == MotionLevel.off ? Duration.zero : curve.settle,
                curve: curve,
                builder: (context, t, _) {
                  final c = t.clamp(0.0, 1.0);
                  return ClipPath(
                    clipper: ShapeClipper(shape, t),
                    child: Container(
                      width: _size,
                      height: _size,
                      color: Color.lerp(bg, cs.primary, c),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: 1 - c,
                            child: Center(
                              child: initials.isEmpty
                                  ? Icon(Icons.person_rounded, size: _size / 2, color: fg)
                                  : Text(
                                      initials,
                                      textScaler: TextScaler.noScaling,
                                      style: theme.textTheme.titleMedium!.copyWith(fontSize: 32, height: 1, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: fg),
                                    ),
                            ),
                          ),
                          if (photo != null && c < 1)
                            Opacity(
                              opacity: 1 - c,
                              child: Image(image: photo, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                            ),
                          if (c > 0) Opacity(opacity: c, child: Icon(Icons.check_rounded, size: 36, color: cs.onPrimary)),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Text(first, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Points on every outline, so any shape morphs into any other.
const _points = 180;

/// Distance from the middle to a rounded rectangle (3 to 97 of 100) along [a], found by halving.
double _rounded(double a, double top, double bottom) {
  final dx = math.sin(a), dy = -math.cos(a);
  var lo = 0.0, hi = 70.0;
  for (var i = 0; i < 20; i++) {
    final r = (lo + hi) / 2;
    final x = (dx * r).abs(), y = dy * r;
    final corner = y < 0 ? top : bottom;
    final qx = x - (47 - corner), qy = y.abs() - (47 - corner);
    final inside = math.sqrt(math.pow(math.max(qx, 0), 2) + math.pow(math.max(qy, 0), 2)) + math.min(math.max(qx, qy), 0) <= corner;
    inside ? lo = r : hi = r;
  }
  return lo;
}

List<double> _outline(double Function(double a) radius) => [for (var i = 0; i < _points; i++) radius(i * 2 * math.pi / _points)];

/// The board's shapes by position (scalloped, arch, six lobes, twelve), then the picked rounded square.
final _shapes = [
  _outline((a) => 44.89 + 2.14 * math.cos(9 * a)),
  _outline((a) => _rounded(a, 47, 23)),
  _outline((a) => 43.48 + 3.47 * math.cos(6 * a)),
  _outline((a) => 45.36 + 1.61 * math.cos(12 * a)),
  _outline((a) => _rounded(a, 27, 27)),
];

/// Shape [shape] at [t] of the way to the rounded square.
class ShapeClipper extends CustomClipper<Path> {
  const ShapeClipper(this.shape, this.t);
  final int shape;
  final double t;

  @override
  Path getClip(Size size) {
    final from = _shapes[shape], to = _shapes.last;
    return Path()..addPolygon([
      for (var i = 0; i < _points; i++)
        () {
          final r = from[i] + (to[i] - from[i]) * t;
          final a = i * 2 * math.pi / _points;
          return Offset((50 + r * math.sin(a)) * size.width / 100, (50 - r * math.cos(a)) * size.height / 100);
        }(),
    ], true);
  }

  @override
  bool shouldReclip(ShapeClipper old) => old.shape != shape || old.t != t;
}
