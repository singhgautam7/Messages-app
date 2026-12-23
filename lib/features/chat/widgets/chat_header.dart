import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';
import '../../../shared/widgets/msg_menu.dart';
import '../../../shared/widgets/person_avatar.dart';
import 'chat_tokens.dart';

enum ChatMenu { search, starred, media, details, move, pin, mute, archive, addContact, block, report, delete }

/// Back, who, Call and the overflow.
class ChatHeader extends StatelessWidget {
  const ChatHeader({required this.info, required this.onMenu, required this.onDial, super.key});

  /// Null until it arrives.
  final ChatInfo? info;
  final void Function(ChatMenu) onMenu;
  final VoidCallback onDial;

  Future<void> _menu(BuildContext context, ChatInfo i) async {
    final muted = i.mutedUntilMs != 0;
    MsgMenuEntry<ChatMenu> e(ChatMenu v, String label, IconData icon, {bool destructive = false}) =>
        MsgMenuEntry(value: v, label: label, icon: icon, destructive: destructive);
    final choice = await showMsgMenu<ChatMenu>(
      context: context,
      entries: [
        e(ChatMenu.search, 'Search in chat', Icons.search_rounded),
        e(ChatMenu.starred, 'Starred in this chat', Icons.star_border_rounded),
        e(ChatMenu.media, 'Media and links', Icons.perm_media_outlined),
        e(ChatMenu.details, 'Chat details', Icons.info_outline_rounded),
        if (i.kind != SenderKind.group) e(ChatMenu.move, 'Move to', Icons.drive_file_move_outline),
        e(ChatMenu.pin, i.pinned ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
        e(ChatMenu.mute, muted ? 'Unmute' : 'Mute', muted ? Icons.notifications_outlined : Icons.notifications_off_outlined),
        e(ChatMenu.archive, i.archived ? 'Unarchive' : 'Archive', Icons.archive_outlined),
        if (i.kind == SenderKind.number && !i.isContact) e(ChatMenu.addContact, 'Add to contacts', Icons.person_add_alt_outlined),
        if (i.kind != SenderKind.group) e(ChatMenu.block, i.blocked ? 'Unblock' : 'Block', Icons.block_rounded),
        e(ChatMenu.report, 'Report a problem', Icons.flag_outlined),
        e(ChatMenu.delete, 'Delete chat', Icons.delete_outline_rounded, destructive: true),
      ],
    );
    if (choice != null) onMenu(choice);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final i = info;
    final title = theme.textTheme.titleMedium!.copyWith(fontSize: 18, height: 1.33, fontWeight: FontWeight.w600);
    final sub = i == null
        ? null
        : i.kind == SenderKind.group
        ? '${i.members.length + 1} people'
        : (i.kind == SenderKind.letters && i.title != i.address ? i.address : null);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
        child: Row(
          spacing: MsgSpace.xs,
          children: [
            AppIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: () => context.canPop() ? context.pop() : context.go('/')),
            if (i == null)
              const Spacer()
            else ...[
              _Avatar(i),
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

class _Avatar extends StatelessWidget {
  const _Avatar(this.info);
  final ChatInfo info;

  @override
  Widget build(BuildContext context) {
    final business = info.kind == SenderKind.letters || info.kind == SenderKind.shortCode;
    if (business && info.title != info.address) {
      // A bank: its initial in a square.
      final (bg, fg) = context.msg.avatar(info.colorSeed % 5);
      return ExcludeSemantics(
        child: Container(
          width: ChatSize.avatar,
          height: ChatSize.avatar,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: MsgShape.mediumR),
          child: Text(
            info.title.characters.firstOrNull ?? '',
            textScaler: TextScaler.noScaling,
            style: Theme.of(context).textTheme.labelLarge!.copyWith(color: fg, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
    return PersonAvatar(
      senderKey: info.address,
      name: info.title,
      size: ChatSize.avatar,
      icon: business ? Icons.storefront_outlined : (info.kind == SenderKind.group ? Icons.group_outlined : null),
    );
  }
}
