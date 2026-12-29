import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/contact_photo.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_menu.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../home/chat_tile.dart';
import '../home/home_providers.dart';
import 'actions.dart';
import 'page.dart';

// The engine gives them all at once, newest first. A draft row shows only the draft.
Future<Fetched<ChatRow>> fetchDrafts(WidgetRef ref, String? cursor, int limit) async => (
  [
    for (final r in await ref.read(chatsApiProvider).drafts())
      r
        ..unread = 0
        ..simSlots = []
        ..pinned = false
        ..muted = false
        ..scheduledMs = null
        ..errorId = null,
  ],
  null,
);

Future<void> _delete(BuildContext context, WidgetRef ref, Paged<ChatRow> list, List<ChatRow> rows, String message) async {
  final api = ref.read(threadApiProvider);
  final was = [for (final r in rows) (r.chatId, r.draft ?? '')];
  for (final (id, _) in was) {
    await api.saveDraft(id, '');
  }
  await list.reload();
  if (!context.mounted) return;
  showMsgSnackBar(
    context,
    message,
    actionLabel: 'Undo',
    onAction: () async {
      // Oldest first, so that the newest is the newest again.
      for (final (id, text) in was.reversed) {
        await api.saveDraft(id, text);
      }
      await list.reload();
    },
  );
}

/// The drafts: the rows of this page and of Home's Drafts.
List<Widget> draftSlivers(BuildContext context, WidgetRef ref, Paged<ChatRow> list) {
  Future<void> menu(ChatRow row) async {
    final picked = await askSheet<String>(
      context,
      title: row.title,
      choices: const [
        (value: 'delete', label: 'Delete', type: AppButtonType.danger),
        (value: 'open', label: 'Open', type: AppButtonType.primary),
      ],
    );
    if (!context.mounted) return;
    if (picked == 'delete') await _delete(context, ref, list, [row], 'Draft deleted');
    if (picked == 'open' && context.mounted) await context.push<void>(Routes.chat(row.chatId));
  }

  return [
    pagedSliver<ChatRow>(
      list,
      empty: const MsgEmptyState(
        icon: Icons.edit_note_rounded,
        title: 'No drafts',
        description: 'A message you start and leave is kept here.',
      ),
      id: (r) => r.chatId,
      row: (r, _, _) => ChatTile(
        key: ValueKey(r.chatId),
        row: r,
        now: ref.watch(clockProvider)(),
        errorText: ref.watch(errorTextProvider),
        photo: contactPhoto(ref, r.photoUri, 48),
        warnScam: false,
        note: r.messageId == 0 ? 'New message, no chat yet' : null,
        onTap: () => context.push(Routes.chat(r.chatId)),
        onLongPress: () => menu(r),
      ),
    ),
    if (list.rows.isNotEmpty)
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, 0),
          child: MsgInfoLine(text: 'Drafts save as you type. Tap one to carry on, or hold it to delete.'),
        ),
      ),
  ];
}

/// Boards Drafts and DraftsEmpty.
class DraftsPage extends ConsumerWidget {
  const DraftsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PagedBuilder<ChatRow>(
    fetch: fetchDrafts,
    builder: (context, ref, list) {
      Future<void> more(BuildContext button) async {
        final picked = await showMsgMenu<bool>(
          context: button,
          entries: const [
            MsgMenuEntry(value: true, label: 'Delete all drafts', icon: Icons.delete_outlined, destructive: true),
          ],
        );
        if (picked != true || !context.mounted) return;
        final rows = list.rows;
        final n = rows.length;
        if (!await confirmSheet(context, title: 'Delete all drafts?', action: 'Delete')) return;
        if (context.mounted) await _delete(context, ref, list, rows, n == 1 ? 'Draft deleted' : '$n drafts deleted');
      }

      return LibraryScaffold(
        header: MsgAppBar(
          showBack: true,
          title: 'Drafts',
          actions: [
            if (list.rows.isNotEmpty)
              Builder(
                builder: (button) => AppIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'More',
                  onPressed: () => more(button),
                ),
              ),
          ],
        ),
        slivers: draftSlivers(context, ref, list),
      );
    },
  );
}
