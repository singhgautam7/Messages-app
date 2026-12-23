import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// `sheetAnimationStyle:` for showModalBottomSheet at the current level.
///
/// Expressive: in on springSlow (clamped, so no overshoot gap shows), out on
/// springStandard (clamped). Subtle: springSubtle both ways. Off: 90 ms
/// (Flutter's sheet route slides, it cannot fade in place).
AnimationStyle msgSheetStyle(BuildContext context) =>
    _style(MsgMotion.levelOf(context), MsgMotion.slowCurve,
        reverse: MsgMotion.standardCurve);

/// `animationStyle:` for showDialog at the current level. Expressive:
/// springDefault clamped, out on the same. Subtle: springSubtle. Off: 90 ms.
/// (Flutter's dialog transition is a fade; there is no scale hook.)
AnimationStyle msgDialogStyle(BuildContext context) =>
    _style(MsgMotion.levelOf(context), MsgMotion.defaultCurve);

AnimationStyle _style(MotionLevel level, SpringCurve spring,
    {SpringCurve? reverse}) {
  if (level == MotionLevel.off) {
    return AnimationStyle(
      curve: Curves.linear,
      duration: MsgMotion.fxInstant,
      reverseCurve: Curves.linear,
      reverseDuration: MsgMotion.fxInstant,
    );
  }
  final inC = MsgMotion.spatialCurve(level, spring);
  final outC = level == MotionLevel.subtle
      ? MsgMotion.subtleCurve
      : (reverse ?? spring);
  return AnimationStyle(
    curve: inC.clamped,
    duration: inC.settle,
    reverseCurve: outC.clamped,
    reverseDuration: outC.settle,
  );
}
