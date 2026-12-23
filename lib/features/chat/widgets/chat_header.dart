import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon_button.dart';
import '../../../shared/widgets/msg_menu.dart';
import '../../../shared/widgets/person_avatar.dart';
import 'chat_tokens.dart';

enum _Menu { pin, mute, archive }

/// Back, who, Call and the overflow.
class ChatHeader extends StatelessWidget {
  const ChatHeader({required this.info, required this.chats, required this.onDial, super.key});

  /// Null until it arrives.
  final ChatInfo? info;
  final ChatsApi chats;
  final VoidCallback onDial;

  Future<void> _menu(BuildContext context, ChatInfo i) async {
    final muted = i.mutedUntilMs != 0;
    final choice = await showMsgMenu<_Menu>(
      context: context,
      entries: [
        MsgMenuEntry(value: _Menu.pin, label: i.pinned ? 'Unpin' : 'Pin', icon: Icons.push_pin_outlined),
        MsgMenuEntry(value: _Menu.mute, label: muted ? 'Unmute' : 'Mute', icon: muted ? Icons.notifications_outlined : Icons.notifications_off_outlined),
        MsgMenuEntry(value: _Menu.archive, label: i.archived ? 'Unarchive' : 'Archive', icon: Icons.archive_outlined),
      ],
    );
    switch (choice) {
      case _Menu.pin:
        await chats.setPinned([i.chatId], !i.pinned);
      case _Menu.mute:
        await chats.setMuted([i.chatId], muted ? 0 : -1);
      case _Menu.archive:
        await chats.setArchived([i.chatId], !i.archived);
      case null:
    }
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
                child: Semantics(
                  header: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // A number is shown whole.
                      if (i.title.startsWith('+'))
                        FittedBox(fit: BoxFit.scaleDown, child: Text(i.title, style: title.copyWith(fontSize: 14)))
                      else
                        Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: title),
                      if (sub != null)
                        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                    ],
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
