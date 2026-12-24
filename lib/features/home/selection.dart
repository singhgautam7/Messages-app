import 'package:flutter/material.dart';

import '../../core/channel/api.g.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_menu.dart';
import 'home_providers.dart';

/// The header while selecting (boards HomeSelect, HomeSelectMenu).
MsgAppBar selectionHeader(
  BuildContext context, {
  required int count,
  bool tall = false,
  required List<ChatRow> rows,
  required VoidCallback onClose,
  required ValueChanged<RowAction> onAction,
  required VoidCallback onSelectAll,
  required VoidCallback onBlock,
}) => MsgAppBar(
  title: '$count selected',
  showBack: true,
  closeIcon: true,
  floating: false,
  tall: tall,
  onBack: onClose,
  background: Theme.of(context).colorScheme.surfaceContainer,
  actions: [
    AppIconButton(
      icon: Icons.delete_outlined,
      semanticLabel: 'Delete',
      kind: AppIconButtonKind.danger,
      onPressed: () => onAction(RowAction.delete),
    ),
    Builder(
      builder: (anchor) => AppIconButton(
        icon: Icons.more_vert_rounded,
        semanticLabel: 'More',
        onPressed: () async {
          final muted = HomeController.reverses(RowAction.mute, rows);
          final picked = await showMsgMenu<String>(
            context: anchor,
            buttonIcon: Icons.more_vert_rounded,
            entries: [
              MsgMenuEntry(
                value: 'mute',
                label: muted ? 'Unmute' : 'Mute',
                icon: muted ? Icons.notifications_outlined : Icons.notifications_off_outlined,
              ),
              const MsgMenuEntry(value: 'move', label: 'Move to', icon: Icons.drive_file_move_outline),
              const MsgMenuEntry(value: 'all', label: 'Select all', icon: Icons.select_all_rounded),
              const MsgMenuEntry(value: 'block', label: 'Block', icon: Icons.block_rounded, destructive: true),
            ],
          );
          if (picked == 'mute') onAction(RowAction.mute);
          if (picked == 'move') onAction(RowAction.move);
          if (picked == 'block') onBlock();
          if (picked == 'all') onSelectAll();
        },
      ),
    ),
  ],
);

/// Pin, Archive and Mark read on an inverse bar at the bottom. Labels go when they do not
/// fit; the 48 dp icons stay.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.rows, required this.onAction});
  final List<ChatRow> rows;
  final ValueChanged<RowAction> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pinned = HomeController.reverses(RowAction.pin, rows);
    final read = HomeController.reverses(RowAction.read, rows);
    final actions = [
      (RowAction.pin, Icons.push_pin_outlined, pinned ? 'Unpin' : 'Pin'),
      (RowAction.archive, Icons.archive_outlined, 'Archive'),
      (
        RowAction.read,
        read ? Icons.mark_chat_unread_outlined : Icons.mark_chat_read_outlined,
        read ? 'Mark unread' : 'Mark read',
      ),
    ];
    final style = theme.textTheme.labelLarge!.copyWith(color: cs.onInverseSurface, fontWeight: FontWeight.w600);
    final scaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(textDirection: TextDirection.ltr, textScaler: scaler);
    var need = MsgSpace.lg;
    for (final a in actions) {
      painter
        ..text = TextSpan(text: a.$3, style: style)
        ..layout();
      need += 2 * MsgSpace.md + 20 + 6 + painter.width;
    }
    painter.dispose();
    final labels = need <= MediaQuery.sizeOf(context).width - 2 * MsgSpace.xs;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Actions',
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: MsgShape.fullR, boxShadow: MsgElevation.float(cs)),
        child: Material(
          color: cs.inverseSurface,
          borderRadius: MsgShape.fullR,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm, vertical: MsgSpace.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (action, icon, label) in actions)
                  Semantics(
                    button: true,
                    label: label,
                    excludeSemantics: true,
                    onTap: () => onAction(action),
                    child: InkWell(
                      borderRadius: MsgShape.fullR,
                      onTap: () => onAction(action),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon, size: 20, color: cs.onInverseSurface),
                              if (labels) ...[const SizedBox(width: 6), Text(label, style: style)],
                            ],
                          ),
                        ),
                      ),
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
