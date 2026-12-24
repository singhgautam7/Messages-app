import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/motion/motion.dart';
import '../../../core/settings/settings_store.dart';
import '../../../core/theme/app_theme.dart';
import 'chat_tokens.dart';

/// The tinted top of a bubble. The full message text always follows it. Money and delivery
/// headers (later phases) are more cases of [smartHeaderFor].
class SmartHeader extends StatelessWidget {
  const SmartHeader({required this.color, required this.child, super.key});
  final Color color;
  final Widget child;

  @override
  // A Material, so ink inside the header shows on its colour.
  Widget build(BuildContext context) => Material(
    color: color,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: ChatSize.padH, vertical: MsgSpace.md),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// The header for [row], or null for a plain bubble.
Widget? smartHeaderFor(BuildContext context, MessageRow row, {required void Function(String code) onCopy}) {
  final code = row.otpCode;
  if (code == null || code.isEmpty) return null;
  final t = context.msg;
  return SmartHeader(
    color: t.otpContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Wraps under the code at a large font size.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: MsgSpace.sm,
          children: [
        Consumer(
          builder: (context, ref, _) {
            final text = Theme.of(context).textTheme;
            final large = text.headlineLarge!.copyWith(fontSize: 34, height: 40 / 34);
            final style = switch (ref.watch(settingProvider('otp.codeSize'))) {
              'normal' => text.headlineMedium!,
              'xlarge' => text.displayMedium!,
              _ => large,
            };
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                code,
                style: style.copyWith(
                  color: t.onOtpContainer,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            );
          },
        ),
        CopyCodeButton(onCopy: () => onCopy(code)),
          ],
        ),
        if (row.otpFor case final purpose?)
          Text(purpose, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: t.onOtpContainer, fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    ),
  );
}

/// "Copy", then a check and "Copied" for a moment (HANDOFF section 9).
class CopyCodeButton extends StatefulWidget {
  const CopyCodeButton({required this.onCopy, super.key});
  final VoidCallback onCopy;

  /// How long "Copied" stays.
  static const back = Duration(milliseconds: 1500);

  @override
  State<CopyCodeButton> createState() => _CopyCodeButtonState();
}

class _CopyCodeButtonState extends State<CopyCodeButton> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _copy() {
    widget.onCopy();
    MsgHaptics.confirm();
    _timer?.cancel();
    setState(() => _timer = Timer(CopyCodeButton.back, () => setState(() => _timer = null)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = _timer != null;
    return Semantics(
      container: true,
      button: true,
      label: done ? 'Copied' : 'Copy code',
      excludeSemantics: true,
      onTap: _copy,
      child: InkWell(
        onTap: _copy,
        customBorder: const StadiumBorder(),
        child: SizedBox(
          height: MsgSpace.tapTarget,
          child: Center(
            widthFactor: 1,
            child: Ink(
              padding: const EdgeInsets.fromLTRB(10, MsgSpace.sm, ChatSize.padH, MsgSpace.sm),
              decoration: BoxDecoration(color: cs.primary, borderRadius: MsgShape.fullR),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  AnimatedSwitcher(
                    duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                    // The check lands on springFast; Subtle only fades.
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: MsgMotion.levelOf(context) == MotionLevel.expressive
                          ? ScaleTransition(
                              scale: a.drive(Tween(begin: 0.5, end: 1.0).chain(CurveTween(curve: MsgMotion.fastCurve))),
                              child: child,
                            )
                          : child,
                    ),
                    child: Icon(done ? Icons.check_rounded : Icons.content_copy_rounded, key: ValueKey(done), size: 18, color: cs.onPrimary),
                  ),
                  MsgReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.centerLeft,
                    child: Text(done ? 'Copied' : 'Copy', key: ValueKey(done), style: Theme.of(context).textTheme.labelLarge!.copyWith(color: cs.onPrimary)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
