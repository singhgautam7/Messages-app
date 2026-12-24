import 'package:messages/core/utils/locale_font.dart';
import 'package:flutter/material.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';

class MsgEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;

  /// Null for an action that adds nothing.
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const MsgEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.actionIcon = Icons.add_rounded,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final level = MsgMotion.levelOf(context);
    // Runs once, on first build: tile scale 0.9 to 1 (springDefault) + fade,
    // text fades 40 ms later. Subtle: fades only. Off: none.
    Widget enter(
        {required Widget child, required bool tile, required bool scale}) {
      if (level == MotionLevel.off) return child;
      final spring = tile && scale;
      final delay = tile ? Duration.zero : const Duration(milliseconds: 40);
      final total = (spring ? MsgMotion.defaultCurve.settle : MsgMotion.fxFast) + delay;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: total,
        curve: spring
            ? MsgMotion.defaultCurve
            : Interval(delay.inMicroseconds / total.inMicroseconds, 1,
                curve: MsgMotion.curveEffects),
        child: child,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: spring
              ? Transform.scale(scale: 0.9 + 0.1 * t, child: child)
              : child,
        ),
      );
    }

    final expressive = level == MotionLevel.expressive;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            enter(
              tile: true,
              scale: expressive,
              child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(MsgShape.extraLarge),
              ),
              child: Icon(
                icon,
                color: cs.primary,
                size: 36,
              ),
            )),
            const SizedBox(height: MsgSpace.md),
            enter(
              tile: false,
              scale: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
            Text(
              title,
              style: localeFont(
                fontSize: 18,
                height: 24 / 18,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: MsgSpace.xs),
            Text(
              description,
              style: localeFont(
                fontSize: 14,
                color: cs.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: MsgSpace.md),
              FilledButton.icon(
                onPressed: onAction,
                icon: actionIcon == null ? null : Icon(actionIcon, size: 20),
                label: Text(
                  actionLabel!,
                  style: localeFont(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}