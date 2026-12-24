import 'package:flutter/material.dart';

import '../../../core/errors/error_table.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';

/// A warning over a chat or its composer (boards ComposeTooBig, ErrorPattern): the icon says what
/// kind it is, and its one action is words.
class ProblemCard extends StatelessWidget {
  const ProblemCard({required this.error, required this.onAction, this.onDismiss, super.key});
  final AppError error;
  final VoidCallback onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.msg;
    final words = theme.textTheme.bodyMedium!.copyWith(color: t.onProblemContainer, fontWeight: FontWeight.w600);
    final icon = switch (error.fix) {
      ErrorFix.simSettings || ErrorFix.chooseSim || ErrorFix.pickSim => Icons.sim_card_outlined,
      ErrorFix.setDefault => Icons.sms_failed_outlined,
      _ => Icons.error_outline_rounded,
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.md, onDismiss == null ? MsgSpace.lg : MsgSpace.xs, MsgSpace.xs),
        decoration: BoxDecoration(color: t.problemContainer, borderRadius: MsgShape.cardR),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: MsgSpace.md,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: MsgSpace.xs),
              child: ExcludeSemantics(child: Icon(icon, size: 20, color: t.onProblemContainer)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(padding: const EdgeInsets.only(top: MsgSpace.xs), child: Text(error.message, style: words)),
                  if (error.button != null)
                    TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(
                        foregroundColor: t.onProblemContainer,
                        minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget),
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                        textStyle: theme.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w700),
                      ),
                      child: Text(error.button!),
                    )
                  else
                    const SizedBox(height: MsgSpace.sm),
                ],
              ),
            ),
            if (onDismiss != null) AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Dismiss', onPressed: onDismiss),
          ],
        ),
      ),
    );
  }
}
