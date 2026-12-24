import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import 'chat_tokens.dart';

/// The pill's colour change (HANDOFF section 9).
const simChange = Duration(milliseconds: 220);

/// The line above the field: which SIM a message leaves from (boards Chat, ChatGroup).
class SimLine extends StatelessWidget {
  const SimLine({required this.lead, required this.slot, required this.onTap, super.key});
  final String lead;

  /// Null: the user must choose.
  final int? slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = context.msg;
    final style = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    final (bg, fg) = switch (slot) {
      1 => (t.sim1Container, t.onSim1Container),
      2 => (t.sim2Container, t.onSim2Container),
      _ => (cs.secondaryContainer, cs.onSecondaryContainer),
    };
    final name = slot == null ? 'Choose SIM' : 'SIM $slot';
    return Semantics(
      button: true,
      label: '$lead $name. Change SIM',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: MsgShape.fullR,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
          child: Center(
            heightFactor: 1,
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ChatSize.tail,
              children: [
                Text(lead, style: style),
                AnimatedContainer(
                  duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : simChange,
                  constraints: const BoxConstraints(minHeight: 24),
                  padding: const EdgeInsets.only(left: MsgSpace.sm, right: MsgSpace.xs),
                  decoration: BoxDecoration(color: bg, borderRadius: MsgShape.fullR),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The label rolls up as the colour changes.
                      ClipRect(
                        child: AnimatedSwitcher(
                          duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : simChange,
                          switchInCurve: MsgMotion.curveEffects,
                          switchOutCurve: MsgMotion.curveEffects,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: MsgMotion.levelOf(context) == MotionLevel.expressive
                                ? SlideTransition(position: a.drive(Tween(begin: const Offset(0, 0.8), end: Offset.zero)), child: child)
                                : child,
                          ),
                          child: Text(name, key: ValueKey(name), style: style.copyWith(color: fg, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      Icon(Icons.expand_more_rounded, size: 16, color: fg),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The field and the Send button.
class Composer extends StatelessWidget {
  const Composer({
    required this.controller,
    required this.fieldKey,
    required this.enterSends,
    required this.canSend,
    required this.onSend,
    required this.maxFieldHeight,
    this.simLine,
    this.counter,
    this.above,
    this.replace,
    this.panel,
    this.hasFiles = false,
    this.onAttach,
    this.onSchedule,
    this.onMic,
    this.onHoldMic,
    this.onSlideMic,
    this.onReleaseMic,
    super.key,
  });

  final TextEditingController controller;
  final Key fieldKey;
  final bool enterSends;

  /// False without a SIM or the role. The text stays and can be edited.
  final bool canSend;
  final VoidCallback onSend;
  final double maxFieldHeight;
  final Widget? simLine;
  final String? counter;

  /// Over the SIM line: the tray, or the dictating bar.
  final Widget? above;

  /// Takes the place of the field, keeping the microphone under the finger.
  final Widget? replace;

  /// Takes the whole composer's place: a recording being listened to.
  final Widget? panel;

  /// Attachments alone can be sent.
  final bool hasFiles;
  final VoidCallback? onAttach;

  /// Holding Send.
  final VoidCallback? onSchedule;
  final VoidCallback? onMic;
  final VoidCallback? onHoldMic;

  /// How far left the held finger has slid.
  final void Function(bool cancel)? onSlideMic;
  final VoidCallback? onReleaseMic;

  static const double _cancelAt = 80;

  @override
  Widget build(BuildContext context) {
    if (panel case final panel?) return panel;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = theme.textTheme.bodyLarge!.copyWith(height: 24 / 16);
    // One line of the field at this font size: the plus sits in the middle of the last one.
    final line = math.max(ChatSize.composer, MediaQuery.textScalerOf(context).scale(16) * 24 / 16 + 2 * MsgSpace.lg);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: MsgSpace.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MsgReveal(alignment: Alignment.bottomCenter, child: above),
            MsgReveal(alignment: Alignment.bottomCenter, child: simLine ?? (above == null ? null : const SizedBox(key: ValueKey('nosim'), height: MsgSpace.sm))),
            MsgReveal(
              child: counter == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(right: ChatSize.composer + 20, bottom: MsgSpace.xs),
                      child: Text(
                        counter!,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: MsgSpace.sm,
              children: [
                Expanded(
                  child: Container(
                    key: fieldKey,
                    constraints: BoxConstraints(minHeight: ChatSize.composer, maxHeight: maxFieldHeight.clamp(ChatSize.composer, double.infinity)),
                    padding: EdgeInsets.only(left: onAttach == null ? 20 : MsgSpace.xs, right: 20),
                    decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(ChatSize.composer / 2)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (onAttach != null)
                          MsgReveal(
                            axis: Axis.horizontal,
                            alignment: Alignment.centerLeft,
                            child: replace != null
                                ? null
                                : Semantics(
                                    button: true,
                                    label: 'Attach',
                                    excludeSemantics: true,
                                    onTap: onAttach,
                                    child: Pressable(kind: PressKind.fab, morphCorners: false, onTap: onAttach, child: _tool(context, line, Icons.add_rounded)),
                                  ),
                          ),
                        Expanded(
                          // The recording takes the field's place. A cross-fade only: typing is never held by a size animation.
                          child: AnimatedSwitcher(
                            duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                            reverseDuration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.instant,
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.bottomLeft,
                              fit: StackFit.passthrough,
                              children: [...previous, ?current],
                            ),
                            child: replace != null
                                ? ConstrainedBox(
                                    key: const ValueKey('replace'),
                                    constraints: const BoxConstraints(minHeight: ChatSize.composer),
                                    child: Padding(padding: const EdgeInsets.only(left: MsgSpace.md), child: replace),
                                  )
                                : TextField(
                                    key: const ValueKey('field'),
                      controller: controller,
                      minLines: 1,
                      maxLines: ChatSize.composerLines,
                      style: text,
                      textCapitalization: TextCapitalization.sentences,
                      keyboardType: enterSends ? TextInputType.text : TextInputType.multiline,
                      textInputAction: enterSends ? TextInputAction.send : TextInputAction.newline,
                      // Not onSubmitted: that drops the keyboard.
                      onEditingComplete: enterSends ? onSend : null,
                      decoration: InputDecoration(
                        hintText: 'Message',
                        hintStyle: text.copyWith(color: cs.onSurfaceVariant),
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: MsgSpace.lg),
                      ),
                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final filled = value.text.trim().isNotEmpty || hasFiles;
                    // While recording the held finger is on it, so it stays a microphone.
                    final mic = onMic != null && (replace != null || !filled);
                    return Padding(
                      padding: EdgeInsets.only(bottom: (line - ChatSize.composer) / 2),
                      child: _RoundButton(composer: this, mic: mic, on: mic || canSend && filled),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A plain 24 dp glyph in the middle of one line's height.
  Widget _tool(BuildContext context, double height, IconData icon) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0),
    child: SizedBox(
      width: MsgSpace.tapTarget,
      height: height,
      child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// The round button beside the field. Nothing typed: the microphone, tap to dictate, hold to record, slide left to
/// throw it away. As soon as there is something to send it turns into Send, and holding that sends later.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.composer, required this.mic, required this.on});
  final Composer composer;
  final bool mic;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final level = MsgMotion.levelOf(context);
    final c = composer;
    final (color, glyph) = mic
        ? (cs.secondaryContainer, cs.onSecondaryContainer)
        : on
        ? (cs.primary, cs.onPrimary)
        : (cs.surfaceContainerHigh, cs.onSurfaceVariant);
    final tap = mic ? c.onMic : (on ? c.onSend : null);
    final schedule = !mic && on ? c.onSchedule : null;
    return Semantics(
      button: true,
      enabled: on,
      label: mic ? 'Microphone. Tap to dictate, hold to record' : 'Send',
      excludeSemantics: true,
      onTap: tap,
      onLongPressHint: mic || c.onSchedule == null ? null : 'Send later',
      onLongPress: schedule,
      child: GestureDetector(
        // One recogniser for both jobs, so a recording survives the change of glyph.
        onLongPressStart: mic ? (c.onHoldMic == null ? null : (_) => c.onHoldMic!()) : (schedule == null ? null : (_) => schedule()),
        onLongPressMoveUpdate: mic ? (d) => c.onSlideMic?.call(d.offsetFromOrigin.dx < -Composer._cancelAt) : null,
        onLongPressEnd: mic ? (_) => c.onReleaseMic?.call() : null,
        onLongPressCancel: mic ? c.onReleaseMic : null,
        child: Pressable(
          kind: PressKind.fab,
          morphCorners: false,
          child: TweenAnimationBuilder(
            tween: ColorTween(end: color),
            duration: level == MotionLevel.off ? Duration.zero : MsgMotion.fxDefault,
            builder: (context, color, child) => Material(color: color, shape: const CircleBorder(), clipBehavior: Clip.antiAlias, child: child),
            child: InkWell(
              onTap: tap,
              child: SizedBox.square(
                dimension: ChatSize.composer,
                child: AnimatedSwitcher(
                  duration: level == MotionLevel.off ? Duration.zero : MsgMotion.reflow,
                  reverseDuration: level == MotionLevel.off ? Duration.zero : MsgMotion.instant,
                  switchInCurve: MsgMotion.spatialCurve(level, MsgMotion.fastCurve),
                  // Subtle only fades.
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a.drive(Tween<double>(begin: 0, end: 1).chain(CurveTween(curve: const _Clamped()))),
                    child: level == MotionLevel.subtle ? child : ScaleTransition(scale: Tween(begin: 0.5, end: 1.0).animate(a), child: child),
                  ),
                  child: Icon(mic ? Icons.mic_none_rounded : Icons.send_rounded, key: ValueKey(mic), color: glyph),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A spring may pass 1, opacity may not.
class _Clamped extends Curve {
  const _Clamped();
  @override
  double transform(double t) => t.clamp(0.0, 1.0);
}
