import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Icon, word and colours of a swipe action (board SetSwipeActions).
(IconData, String) swipeLook(String action) => switch (action) {
  'archive' => (Icons.archive_outlined, 'Archive'),
  'delete' => (Icons.delete_outline_rounded, 'Delete'),
  'read' => (Icons.mark_chat_read_outlined, 'Mark read'),
  'pin' => (Icons.push_pin_outlined, 'Pin'),
  'mute' => (Icons.notifications_off_outlined, 'Mute'),
  'move' => (Icons.drive_file_move_outline, 'Move to'),
  _ => (Icons.block_rounded, 'None'),
};

/// A chat row mid swipe, between two still ones. A picture only, so it is
/// drawn at a fixed size and hidden from screen readers.
class SwipePicture extends StatelessWidget {
  const SwipePicture({super.key, required this.action, required this.right});

  final String action;

  /// The finger moves to the right, uncovering the left end.
  final bool right;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, word) = swipeLook(action);
    final (bg, fg) = switch (action) {
      'delete' => (cs.errorContainer, cs.onErrorContainer),
      'archive' => (context.msg.moneyInContainer, context.msg.onMoneyInContainer),
      'none' => (cs.surfaceContainerHigh, cs.onSurfaceVariant),
      _ => (cs.primaryContainer, cs.onPrimaryContainer),
    };
    Widget bar(double width, Color c) => Container(
      width: width,
      height: MsgSpace.sm,
      decoration: BoxDecoration(color: c, borderRadius: MsgShape.fullR),
    );
    Widget dot(Color c, [Widget? child]) => Container(
      width: MsgSpace.xxl,
      height: MsgSpace.xxl,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      child: child,
    );
    Widget lines(Color a, Color b) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: MsgSpace.xs,
      children: [bar(64, a), bar(104, b)],
    );
    Widget still() => SizedBox(
      height: MsgSpace.xxxl,
      child: Row(
        spacing: MsgSpace.md,
        children: [
          const SizedBox(width: MsgSpace.xs),
          dot(cs.surfaceContainerHigh),
          lines(cs.surfaceContainerHigh, cs.surfaceContainerHigh),
        ],
      ),
    );
    final label = SizedBox(
      width: 88,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: MsgSpace.xl, color: fg),
          Text(word, textScaler: TextScaler.noScaling, style: Theme.of(context).textTheme.labelSmall!.copyWith(color: fg)),
        ],
      ),
    );
    final finger = dot(cs.primary, Icon(Icons.swipe_rounded, size: MsgSpace.lg, color: cs.onPrimary));
    const corner = Radius.circular(MsgShape.large);
    final row = Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          // Rounded on the side that has moved off the action.
          borderRadius: right
              ? const BorderRadius.horizontal(left: corner)
              : const BorderRadius.horizontal(right: corner),
        ),
        child: Row(
          spacing: MsgSpace.md,
          children: [
            // Swiped left, the avatar is already off the edge.
            if (right)
              dot(
                context.msg.av1,
                Text(
                  'M',
                  textScaler: TextScaler.noScaling,
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(color: context.msg.onAv1),
                ),
              ),
            Expanded(child: lines(cs.outline, cs.surfaceContainerHigh)),
            finger,
          ],
        ),
      ),
    );
    return ExcludeSemantics(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: MsgShape.largeR,
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          children: [
            still(),
            SizedBox(
              height: 64,
              child: ColoredBox(
                color: bg,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: right ? [label, row] : [row, label],
                ),
              ),
            ),
            still(),
          ],
        ),
      ),
    );
  }
}
