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
            simLine ?? const SizedBox(height: MsgSpace.sm),
            if (counter != null)
              Padding(
                padding: const EdgeInsets.only(right: ChatSize.composer + 20, bottom: MsgSpace.xs),
                child: Text(
                  counter!,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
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
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(ChatSize.composer / 2)),
                    child: TextField(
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
                ),
                ValueListenableBuilder(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final on = canSend && value.text.trim().isNotEmpty;
                    return Semantics(
                      button: true,
                      enabled: on,
                      label: 'Send',
                      excludeSemantics: true,
                      onTap: on ? onSend : null,
                      child: Material(
                        color: on ? cs.primary : cs.surfaceContainerHigh,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: on ? onSend : null,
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
}
