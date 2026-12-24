import 'package:flutter/material.dart' hide Chip;
import 'package:go_router/go_router.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/msg_icons.dart';
import '../../../shared/widgets/app_icon_button.dart';
import '../../../shared/widgets/msg_menu.dart';
import 'chat_tokens.dart';
import 'sender_avatar.dart';
import 'thread_controller.dart';

enum ChatMenu { search, starred, media, details, move, pin, mute, archive, addContact, block, report, delete }

/// Back, who, Call and the overflow.
class ChatHeader extends StatelessWidget {
  const ChatHeader({required this.controller, required this.onMenu, required this.onDial, this.chip, this.scam = false, this.photo, super.key});

  /// Its info is null until it arrives.
  final ThreadController controller;
  final void Function(ChatMenu) onMenu;
  final VoidCallback onDial;

  /// Of the newest received message.
  final Chip? chip;

  /// A message here looks like a scam.
  final bool scam;
  final ImageProvider? photo;

  Future<void> _menu(BuildContext context, ChatInfo i) async {
    MsgMenuEntry<ChatMenu> e(ChatMenu v, String label, IconData icon, {bool destructive = false, bool on = false}) =>
        MsgMenuEntry(value: v, label: label, icon: icon, destructive: destructive, selected: on);
    final choice = await showMsgMenu<ChatMenu>(
      context: context,
      buttonIcon: Icons.more_vert_rounded,
      // These four leave the menu open, and show what they did.
      live: controller,
      onQuick: onMenu,
      quick: () {
        final now = controller.info ?? i;
        final muted = now.mutedUntilMs != 0;
        return [
          e(ChatMenu.pin, now.pinned ? 'Unpin' : 'Pin', now.pinned ? MsgIcons.unpin : MsgIcons.pin, on: now.pinned),
          e(ChatMenu.mute, muted ? 'Unmute' : 'Mute', muted ? MsgIcons.unmute : MsgIcons.mute, on: muted),
          e(ChatMenu.archive, now.archived ? 'Unarchive' : 'Archive', MsgIcons.archive, on: now.archived),
          if (now.kind != SenderKind.group) e(ChatMenu.move, 'Move to', MsgIcons.move),
        ];
      },
      entries: [
        e(ChatMenu.search, 'Search in chat', MsgIcons.search),
        e(ChatMenu.starred, 'Starred in this chat', MsgIcons.star),
        e(ChatMenu.media, 'Media and links', MsgIcons.media),
        e(ChatMenu.details, 'Chat details', MsgIcons.info),
        const MsgMenuEntry.divider(),
        if (i.kind == SenderKind.number && !i.isContact) e(ChatMenu.addContact, 'Add to contacts', MsgIcons.addPerson),
        e(ChatMenu.report, 'Report a problem', MsgIcons.flag),
        if (i.kind != SenderKind.group) e(ChatMenu.block, i.blocked ? 'Unblock' : 'Block', MsgIcons.block, destructive: true),
        e(ChatMenu.delete, 'Delete chat', MsgIcons.delete, destructive: true),
      ],
    );
    if (choice != null) onMenu(choice);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final i = controller.info;
    final title = theme.textTheme.titleMedium!.copyWith(fontSize: 18, height: 1.33, fontWeight: FontWeight.w600);
    final sub = i == null
        ? null
        : i.kind == SenderKind.group
        ? '${i.members.length + 1} people'
        : (i.kind == SenderKind.letters && i.title != i.address ? i.address : null);
    // Two lines have to fit into the pill at every text size.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: sub == null ? 2 : 1.2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
        child: Row(
          spacing: MsgSpace.xs,
          children: [
            AppIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: () => context.canPop() ? context.pop() : context.go('/')),
            if (i == null)
              const Spacer()
            else ...[
              senderAvatar(title: i.title, kind: i.kind, colorSeed: i.colorSeed, isContact: i.isContact, size: ChatSize.avatar, chip: chip, scam: scam, photo: photo),
              const SizedBox(width: ChatSize.tail),
              Expanded(
                child: InkWell(
                  onTap: () => onMenu(ChatMenu.details),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                    child: Semantics(
                      header: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // A number is shown whole.
                          if (i.title.startsWith('+'))
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(i.title, style: title.copyWith(fontSize: 14)),
                            )
                          else
                            Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: title),
                          if (sub != null)
                            Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (i.kind == SenderKind.number) AppIconButton(icon: Icons.call_outlined, semanticLabel: 'Call', onPressed: onDial),
              Builder(
                builder: (context) => AppIconButton(icon: Icons.more_vert_rounded, semanticLabel: 'More', onPressed: () => _menu(context, i)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
