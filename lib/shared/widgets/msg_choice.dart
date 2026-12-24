import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import 'msg_ink_well.dart';

/// One answer out of a few, all of them on show (HANDOFF 7.8): filled pills, the
/// picked one a 12 dp squircle in primary. For filters use MsgChip.
class MsgChoice<T> extends StatelessWidget {
  const MsgChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.columns,
    this.icons = const {},
    this.padding = MsgSpace.lg,
  });

  /// Value and label.
  final List<(T, String)> options;

  /// Null while nothing is picked.
  final T? selected;
  final ValueChanged<T> onChanged;

  /// Equal columns (board ScheduleSheet). Null: each as wide as its label, wrapping.
  final int? columns;

  /// Before the label, by value (board RuleEditor).
  final Map<T, IconData> icons;

  /// Either side of a label.
  final double padding;

  static const double _height = 44;

  @override
  Widget build(BuildContext context) {
    Widget pill((T, String) o) => _Pill(
      padding: padding,
      key: ValueKey(o.$1),
      label: o.$2,
      icon: icons[o.$1],
      selected: o.$1 == selected,
      wide: columns != null,
      onTap: () => onChanged(o.$1),
    );
    final perRow = columns;
    // The touch strip around each pill is part of the gap.
    if (perRow == null) {
      return Wrap(spacing: MsgSpace.sm, runSpacing: MsgSpace.xs, children: [for (final o in options) pill(o)]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: MsgSpace.xs,
      children: [
        for (var i = 0; i < options.length; i += perRow)
          Row(
            spacing: MsgSpace.sm,
            children: [
              for (var j = i; j < i + perRow; j++)
                Expanded(child: j < options.length ? pill(options[j]) : const SizedBox.shrink()),
            ],
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    this.icon,
    required this.selected,
    this.wide = false,
    required this.padding,
    required this.onTap,
  });
  final String label;

  /// Fills its column.
  final bool wide;
  final double padding;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final level = MsgMotion.levelOf(context);
    final off = level == MotionLevel.off;
    final spring = MsgMotion.spatialCurve(level, MsgMotion.fastCurve);
    void tap() {
      MsgHaptics.tick();
      onTap();
    }

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget, minWidth: MsgSpace.tapTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox(
              width: wide ? double.infinity : null,
              child: Pressable(
                kind: PressKind.chip,
                morphCorners: false,
                builder: (context, _, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: selected ? 1 : 0),
                  duration: off ? Duration.zero : spring.settle,
                  curve: spring.clamped,
                  builder: (context, k, _) => TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: selected ? cs.primary : cs.surfaceContainerHigh),
                    duration: off ? Duration.zero : MsgMotion.fast,
                    curve: MsgMotion.curveEffects,
                    builder: (context, fill, _) => Material(
                      color: fill,
                      animationDuration: Duration.zero,
                      borderRadius: BorderRadius.lerp(
                        BorderRadius.circular(MsgChoice._height / 2),
                        MsgShape.mediumR,
                        k,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: MsgInkWell(
                        onTap: tap,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: MsgChoice._height),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: padding),
                            child: Center(
                              widthFactor: 1,
                              heightFactor: 1,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: AnimatedDefaultTextStyle(
                                  duration: off ? Duration.zero : MsgMotion.fast,
                                  curve: MsgMotion.curveEffects,
                                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                                    color: selected ? cs.onPrimary : cs.onSurface,
                                    // Inter is a variable font: fontWeight alone changes nothing.
                                    fontVariations: [FontVariation('wght', selected ? 600 : 500)],
                                  ),
                                  child: icon == null
                                      ? Text(label, softWrap: false)
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          spacing: MsgSpace.sm,
                                          children: [
                                            // Takes the colour of the words, so it fades with them.
                                            Builder(
                                              builder: (c) =>
                                                  Icon(icon, size: 20, color: DefaultTextStyle.of(c).style.color),
                                            ),
                                            Text(label, softWrap: false),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
