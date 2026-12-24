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
                      Text(name, style: style.copyWith(color: fg, fontWeight: FontWeight.w700)),
                      Icon(Icons.arrow_drop_down_rounded, size: 16, color: fg),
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = theme.textTheme.bodyLarge!.copyWith(height: 24 / 16);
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
            simLine ?? const SizedBox(height: MsgSpace.sm),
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
                    padding: EdgeInsets.only(left: onAttach == null ? 20 : MsgSpace.xs, right: onMic == null ? 20 : MsgSpace.xs),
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
                                    child: Pressable(kind: PressKind.fab, morphCorners: false, onTap: onAttach, child: _tool(context, Icons.add_rounded)),
                                  ),
                          ),
                        Expanded(
                          child: replace != null
                              ? ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: ChatSize.composer),
                                  child: Padding(padding: const EdgeInsets.only(left: MsgSpace.md), child: replace),
                                )
                              : TextField(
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
                        hintText: 'Text message',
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
                        if (onMic != null) _mic(context),
                      ],
                    ),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final on = canSend && (value.text.trim().isNotEmpty || hasFiles);
                    return Semantics(
                      button: true,
                      enabled: on,
                      label: 'Send',
                      excludeSemantics: true,
                      onTap: on ? onSend : null,
                      onLongPressHint: onSchedule == null ? null : 'Send later',
                      onLongPress: on ? onSchedule : null,
                      child: TweenAnimationBuilder(
                        tween: ColorTween(end: on ? cs.primary : cs.surfaceContainerHigh),
                        duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                        builder: (context, color, child) => Material(color: color, shape: const CircleBorder(), clipBehavior: Clip.antiAlias, child: child),
                        child: InkWell(
                          onTap: on ? onSend : null,
                          onLongPress: on ? onSchedule : null,
                          child: SizedBox.square(
                            dimension: ChatSize.composer,
                            child: Icon(Icons.send_rounded, color: on ? cs.onPrimary : cs.onSurfaceVariant),
                          ),
                        ),
                      ),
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

  /// Tap to dictate, hold to record, slide left to throw it away.
  Widget _mic(BuildContext context) => Semantics(
    button: true,
    label: 'Microphone. Tap to dictate, hold to record',
    excludeSemantics: true,
    onTap: onMic,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onMic,
      onLongPressStart: onHoldMic == null ? null : (_) => onHoldMic!(),
      onLongPressMoveUpdate: (d) => onSlideMic?.call(d.offsetFromOrigin.dx < -_cancelAt),
      onLongPressEnd: (_) => onReleaseMic?.call(),
      onLongPressCancel: onReleaseMic,
      child: Pressable(kind: PressKind.fab, morphCorners: false, child: _tool(context, Icons.mic_none_rounded)),
    ),
  );

  /// Both tools inside the field: a plain 24 dp glyph in the middle of one line's height.
  Widget _tool(BuildContext context, IconData icon) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0),
    child: SizedBox(
      width: MsgSpace.tapTarget,
      height: ChatSize.composer,
      child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
