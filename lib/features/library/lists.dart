import '../../core/motion/motion.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/format/format.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/person_avatar.dart';
import '../../shared/widgets/settings_section.dart';
import '../home/chat_tile.dart';
import '../home/chip_bar.dart' show chipLabels;
import '../home/home_providers.dart';
import 'actions.dart';
import 'page.dart';

/// Where the blocked senders are added and unblocked.
const blockedSendersPath = '/spam/senders';

/// The avatar of a sender in a list.
Widget senderAvatar(WidgetRef ref, SenderEntry s, {double size = 40}) =>
    PersonAvatar.sender(title: s.title, kind: s.kind, colorSeed: s.colorSeed, isContact: s.isContact, size: size);

/// A line under a list, there while [show].
SliverToBoxAdapter _note(BuildContext context, String text, bool show) => SliverToBoxAdapter(
  child: MsgReveal(
    child: !show
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.lg, MsgSpace.screenMargin, 0),
            child: MsgInfoLine(text: text),
          ),
  ),
);

/// A message with who sent it, one slice of a card (boards Starred, Moved).
class FoundTile extends ConsumerWidget {
  const FoundTile({super.key, required this.found, this.line, this.trailing, this.onLongPress});
  final Found found;
  final String? line;
  final Widget? trailing;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final m = found.message;
    return MsgInkWell(
press: PressKind.row,
      onTap: () => context.push(Routes.chat(found.from.chatId, messageId: m.id)),
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(MsgSpace.lg, 14, MsgSpace.sm, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            senderAvatar(ref, found.from),
            const SizedBox(width: MsgSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The name, and the day at the far end of its line.
                  Row(
                    spacing: MsgSpace.sm,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          found.from.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Text(formatRowDate(m.timeMs, now: ref.watch(clockProvider)()), style: theme.textTheme.bodySmall),
                    ],
                  ),
                  if (line != null) Text(line!, style: theme.textTheme.bodySmall),
                  Text(m.text, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Board Starred.
class StarredPage extends ConsumerWidget {
  const StarredPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PagedBuilder<Found>(
    fetch: (ref, cursor, limit) async {
      final page = await ref.read(threadApiProvider).starred(cursor, limit);
      return (page.rows, page.cursor);
    },
    builder: (context, ref, list) {
      Future<void> unstar(Found f) async {
        final api = ref.read(threadApiProvider);
        final ids = [f.message.id];
        final result = await api.setStarred(ids, false);
        await list.reload();
        if (!context.mounted) return;
        report(context, ref, result, 'Unstarred', undo: () async {
          await api.setStarred(ids, true);
          await list.reload();
        });
      }

      return LibraryScaffold(
        header: MsgAppBar(
          showBack: true,
          title: 'Starred',
          actions: [
            AppIconButton(
              icon: Icons.search_rounded,
              semanticLabel: 'Search',
              onPressed: () => context.push(Routes.search, extra: 'starred'),
            ),
          ],
        ),
        slivers: [
          pagedSliver<Found>(
            list,
            empty: const MsgEmptyState(
              icon: Icons.star_rounded,
              title: 'No starred messages',
              description: 'Hold a message and choose Star to keep it here.',
            ),
            id: (f) => f.message.id,
            row: (f, i, count) => CardSlice(
              key: ValueKey(f.message.id),
              first: i == 0,
              last: i == count - 1,
              child: FoundTile(
                found: f,
                onLongPress: () async {
                  final picked = await askSheet<String>(
                    context,
                    title: f.from.title,
                    choices: const [
                      (value: 'copy', label: 'Copy', type: AppButtonType.normal),
                      (value: 'unstar', label: 'Unstar', type: AppButtonType.normal),
                      (value: 'open', label: 'Open in chat', type: AppButtonType.primary),
                    ],
                  );
                  if (!context.mounted) return;
                  if (picked == 'copy') await ref.read(systemApiProvider).copy(f.message.text, false);
                  if (picked == 'unstar') await unstar(f);
                  if (picked == 'open' && context.mounted) {
                    await context.push<void>(Routes.chat(f.from.chatId, messageId: f.message.id));
                  }
                },
                trailing: AppIconButton(
                  icon: Icons.star_rounded,
                  kind: AppIconButtonKind.plain,
                  semanticLabel: 'Unstar',
                  tint: Theme.of(context).colorScheme.primary,
                  onPressed: () => unstar(f),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The row of an archived or blocked chat.
Widget _chatRow(WidgetRef ref, ChatRow row, {bool selected = false, VoidCallback? onTap, VoidCallback? onLongPress}) =>
    ChatTile(
      key: ValueKey(row.chatId),
      row: row,
      now: ref.watch(clockProvider)(),
      errorText: ref.watch(errorTextProvider),
      compact: ref.watch(settingProvider('ui.density')) == 'compact',
      previewLines: ref.watch(settingProvider('ui.previewLines')) as int,
      photos: ref.watch(settingProvider('ui.contactPhotos')) == true,
      warnScam: ref.watch(settingProvider('sorting.scamWarnings')) == true,
      selected: selected,
      onTap: onTap,
      onLongPress: onLongPress,
    );

Future<Fetched<ChatRow>> _listed(WidgetRef ref, bool blocked, String? cursor, int limit) async {
  final page = await ref.read(chatsApiProvider).listed(blocked, cursor, limit);
  return (page.rows, page.cursor);
}

/// Board Archived.
class ArchivedPage extends ConsumerWidget {
  const ArchivedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PagedBuilder<ChatRow>(
    fetch: (ref, cursor, limit) => _listed(ref, false, cursor, limit),
    builder: (context, ref, list) {
      Future<void> menu(ChatRow row) async {
        final picked = await askSheet<String>(
          context,
          title: row.title,
          choices: const [
            (value: 'delete', label: 'Delete', type: AppButtonType.danger),
            (value: 'back', label: 'Unarchive', type: AppButtonType.primary),
          ],
        );
        if (!context.mounted) return;
        final api = ref.read(chatsApiProvider);
        if (picked == 'delete') await deleteChats(context, ref, [row], Chip.all);
        if (picked == 'back') {
          final result = await api.setArchived([row.chatId], false);
          await list.reload();
          if (!context.mounted) return;
          report(context, ref, result, '${row.title} unarchived', undo: () async {
            await api.setArchived([row.chatId], true);
            await list.reload();
          });
        }
      }

      return LibraryScaffold(
        header: MsgAppBar(
          showBack: true,
          title: 'Archived',
          actions: [
            AppIconButton(
              icon: Icons.search_rounded,
              semanticLabel: 'Search',
              onPressed: () => context.push(Routes.search),
            ),
          ],
        ),
        slivers: [
          pagedSliver<ChatRow>(
            list,
            empty: const MsgEmptyState(
              icon: Icons.archive_rounded,
              title: 'Nothing archived',
              description: 'Swipe a chat left to archive it.',
            ),
            id: (row) => row.chatId,
            row: (row, _, _) => _chatRow(
              ref,
              row,
              onTap: () => context.push(Routes.chat(row.chatId)),
              onLongPress: () => menu(row),
            ),
          ),
          _note(
            context,
            'A new message brings a chat back to Home. You can change that in Settings.',
            list.rows.isNotEmpty && ref.watch(settingProvider('home.keepArchived')) != true,
          ),
        ],
      );
    },
  );
}

/// Board Spam.
class SpamPage extends ConsumerStatefulWidget {
  const SpamPage({super.key});

  @override
  ConsumerState<SpamPage> createState() => _SpamPageState();
}

class _SpamPageState extends ConsumerState<SpamPage> {
  final _selected = <int>{};

  /// How many senders are blocked, for the row that leads to them.
  int? _senders;

  @override
  void initState() {
    super.initState();
    _count();
  }

  Future<void> _count() async {
    final senders = await ref.read(chatsApiProvider).blockedSenders();
    if (mounted) setState(() => _senders = senders.length);
  }

  @override
  Widget build(BuildContext context) => PagedBuilder<ChatRow>(
    fetch: (ref, cursor, limit) => _listed(ref, true, cursor, limit),
    builder: (context, ref, list) {
      final cs = Theme.of(context).colorScheme;
      final picked = [for (final r in list.rows) if (_selected.contains(r.chatId)) r];
      // One chat needs no choosing.
      final targets = picked.isNotEmpty ? picked : (list.rows.length == 1 ? list.rows : const <ChatRow>[]);
      final ids = [for (final r in targets) r.chatId];
      final who = targets.length == 1 ? targets.single.title : '${targets.length} chats';
      void toggle(int id) => setState(() => _selected.remove(id) || _selected.add(id));

      return LibraryScaffold(
        header: const MsgAppBar(showBack: true, title: 'Spam and blocked'),
        slivers: [
          pagedSliver<ChatRow>(
            list,
            empty: const MsgEmptyState(
              icon: Icons.block_rounded,
              title: 'Nothing blocked',
              description: 'Messages from blocked senders arrive here without a notification.',
            ),
            id: (row) => row.chatId,
            row: (row, _, _) => _chatRow(
              ref,
              row,
              selected: _selected.contains(row.chatId),
              onTap: () => _selected.isEmpty ? context.push(Routes.chat(row.chatId)) : toggle(row.chatId),
              onLongPress: () => toggle(row.chatId),
            ),
          ),
          _note(context, 'Messages from blocked senders arrive here without a notification. Nothing is reported to anyone.', list.rows.isNotEmpty),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.lg, MsgSpace.screenMargin, 0),
              child: SettingsCard(
                children: [
                  SettingsTile(
                    icon: Icons.format_list_bulleted_rounded,
                    label: 'Blocked senders',
                    subtitle: switch (_senders) {
                      null => 'Add and unblock',
                      1 => '1 sender',
                      final n => '$n senders',
                    },
                    trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                    onTap: () async {
                      await context.push<void>(blockedSendersPath);
                      if (mounted) await _count();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
        bottom: [
          if (list.rows.isNotEmpty)
            Row(
              spacing: MsgSpace.sm,
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Delete',
                    type: AppButtonType.danger,
                    onPressed: targets.isEmpty
                        ? null
                        : () async {
                            await deleteChats(context, ref, targets, Chip.all);
                            _selected.clear();
                            await list.reload();
                          },
                  ),
                ),
                Expanded(
                  child: AppButton(
                    label: 'Unblock',
                    type: AppButtonType.primary,
                    onPressed: targets.isEmpty
                        ? null
                        : () async {
                            final api = ref.read(chatsApiProvider);
                            final result = await api.setBlocked(ids, false);
                            setState(_selected.clear);
                            await list.reload();
                            await _count();
                            if (!context.mounted) return;
                            report(context, ref, result, '$who unblocked', undo: () async {
                              await api.setBlocked(ids, true);
                              await list.reload();
                            });
                          },
                  ),
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// Sender rows in one card with a button each (board SenderRules).
class _SenderList extends ConsumerWidget {
  const _SenderList({required this.rows, required this.line, required this.button, required this.empty});
  final Widget empty;
  final List<SenderEntry> rows;
  final String Function(SenderEntry) line;
  final Widget Function(SenderEntry) button;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MsgAnimatedRows<SenderEntry>(
    rows: rows,
    id: (s) => s.senderKey,
    empty: SliverFillRemaining(hasScrollBody: false, child: empty),
    row: (s, i, count) {
      return CardSlice(
        key: ValueKey(s.senderKey),
        first: i == 0,
        last: i == count - 1,
        child: MsgListRow(
          leading: senderAvatar(ref, s),
          title: s.title,
          titleLines: 2,
          subtitle: line(s),
          trailing: button(s),
          minHeight: 64,
        ),
      );
    },
  );
}

/// Reads a short list again after each change.
mixin _Reloads<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  List<SenderEntry>? rows;

  Future<List<SenderEntry>> read();

  Future<void> reload() async {
    final next = await read();
    if (mounted) setState(() => rows = next);
  }

  @override
  void initState() {
    super.initState();
    reload();
  }
}

/// Board SenderRules.
class SenderRulesPage extends ConsumerStatefulWidget {
  const SenderRulesPage({super.key});

  @override
  ConsumerState<SenderRulesPage> createState() => _SenderRulesState();
}

class _SenderRulesState extends ConsumerState<SenderRulesPage> with _Reloads {
  @override
  Future<List<SenderEntry>> read() => ref.read(chatsApiProvider).senderRules();

  @override
  Widget build(BuildContext context) {
    final list = rows;
    return LibraryScaffold(
      header: const MsgAppBar(showBack: true, title: 'Sender rules', subtitle: 'Sorting'),
      slivers: [
        if (list != null) ...[
          _SenderList(
            empty: const MsgEmptyState(
              icon: Icons.rule_rounded,
              title: 'No sender rules',
              description: 'Hold a chat and choose Move to, to add one.',
            ),
            rows: list,
            line: (s) => 'Always ${chipLabels[s.chip] ?? ''}',
            button: (s) => AppIconButton(
              icon: Icons.close_rounded,
              semanticLabel: 'Remove rule',
              size: 36,
              onPressed: () async {
                final api = ref.read(chatsApiProvider);
                final result = await api.removeSenderRule(s.senderKey);
                await reload();
                if (!context.mounted) return;
                report(context, ref, result, 'Rule removed', undo: s.chip == null || s.chatId == 0
                    ? null
                    : () async {
                        await api.moveChats([s.chatId], s.chip!);
                        await reload();
                      });
              },
            ),
          ),
          _note(context, 'Hold a chat and choose Move to, to add one.', list.isNotEmpty),
        ],
      ],
    );
  }
}

/// No board: the list behind "Blocked senders, Add and unblock".
class BlockedSendersPage extends ConsumerStatefulWidget {
  const BlockedSendersPage({super.key});

  @override
  ConsumerState<BlockedSendersPage> createState() => _BlockedSendersState();
}

class _BlockedSendersState extends ConsumerState<BlockedSendersPage> with _Reloads {
  @override
  Future<List<SenderEntry>> read() => ref.read(chatsApiProvider).blockedSenders();

  Future<void> _add() async {
    final address = await showMsgSheet<String>(context, builder: (_) => const _AddSender());
    if (address == null || address.trim().isEmpty || !mounted) return;
    final result = await ref.read(chatsApiProvider).blockAddress(address);
    await reload();
    if (mounted) report(context, ref, result, '${address.trim()} blocked');
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    return LibraryScaffold(
      header: const MsgAppBar(showBack: true, title: 'Blocked senders'),
      slivers: [
        if (list != null)
          _SenderList(
            empty: const MsgEmptyState(
              icon: Icons.block_rounded,
              title: 'No blocked senders',
              description: 'Messages from blocked senders arrive in Spam and blocked without a notification.',
            ),
            rows: list,
            line: (s) => 'Blocked',
            button: (s) => AppButton(
              label: 'Unblock',
              type: AppButtonType.text,
              height: 48,
              onPressed: s.chatId == 0
                  ? null
                  : () async {
                      final api = ref.read(chatsApiProvider);
                      final result = await api.setBlocked([s.chatId], false);
                      await reload();
                      if (!context.mounted) return;
                      report(context, ref, result, '${s.title} unblocked', undo: () async {
                        await api.setBlocked([s.chatId], true);
                        await reload();
                      });
                    },
            ),
          ),
      ],
      bottom: [AppButton(label: 'Add a sender', type: AppButtonType.primary, fullWidth: true, onPressed: _add)],
    );
  }
}

class _AddSender extends StatefulWidget {
  const _AddSender();

  @override
  State<_AddSender> createState() => _AddSenderState();
}

class _AddSenderState extends State<_AddSender> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Add a sender',
    showClose: false,
    actions: AppButton(
      label: 'Block',
      type: AppButtonType.primary,
      fullWidth: true,
      onPressed: () => Navigator.of(context).pop(_text.text),
    ),
    child: TextField(
      controller: _text,
      autofocus: true,
      onSubmitted: (v) => Navigator.of(context).pop(v),
      decoration: const InputDecoration(labelText: 'Number or sender name'),
    ),
  );
}

/// No board: "only this message" moves, to see and undo.
class MovedPage extends ConsumerWidget {
  const MovedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PagedBuilder<Found>(
    fetch: (ref, cursor, limit) async {
      final page = await ref.read(threadApiProvider).moved(cursor, limit);
      return (page.rows, page.cursor);
    },
    builder: (context, ref, list) => LibraryScaffold(
      header: const MsgAppBar(showBack: true, title: 'Moved messages', subtitle: 'Sorting'),
      slivers: [
        pagedSliver<Found>(
          list,
          empty: const MsgEmptyState(
            icon: Icons.drive_file_move_rounded,
            title: 'No moved messages',
            description: 'Messages you move one at a time show here.',
          ),
          row: (f, i, _) => CardSlice(
            key: ValueKey(f.message.id),
            first: i == 0,
            last: i == list.rows.length - 1,
            child: FoundTile(
              found: f,
              line: 'Moved to ${chipLabels[f.message.chip]}',
              trailing: AppIconButton(
                icon: Icons.undo_rounded,
                semanticLabel: 'Undo move',
                onPressed: () async {
                  final api = ref.read(threadApiProvider);
                  final chip = f.message.chip;
                  final result = await api.undoMoved([f.message.id]);
                  await list.reload();
                  if (!context.mounted) return;
                  report(context, ref, result, 'Move undone', undo: () async {
                    await api.moveMessage(f.message.id, chip, false);
                    await list.reload();
                  });
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
