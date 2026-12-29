import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_menu.dart';
import '../../shared/widgets/person_avatar.dart';
import 'actions.dart';
import 'page.dart';

Future<Fetched<BinRow>> fetchBin(WidgetRef ref, String? cursor, int limit) async {
  final page = await ref.read(chatsApiProvider).binPage(cursor, limit);
  return (page.rows, page.cursor);
}

String _messages(int n) => n == 1 ? '1 message' : '$n messages';

/// Restores [ids], or deletes them for good after asking. [done] runs before the list is read again.
Future<void> _act(
  BuildContext context,
  WidgetRef ref,
  Paged<BinRow> list,
  List<int> ids, {
  required bool restore,
  VoidCallback? done,
}) async {
  final api = ref.read(chatsApiProvider);
  if (!restore &&
      !await confirmSheet(
        context,
        title: 'Delete ${_messages(ids.length)} forever?',
        body: 'This cannot be undone.',
        action: 'Delete forever',
      )) {
    return;
  }
  final result = await (restore ? api.restore(ids) : api.binDelete(ids));
  if (context.mounted) done?.call();
  await list.reload();
  if (context.mounted) {
    report(context, ref, result, '${_messages(ids.length)} ${restore ? 'restored' : 'deleted'}');
  }
}

/// What a tap or hold on a row does on Home, where nothing is selected.
Future<void> binAsk(BuildContext context, WidgetRef ref, Paged<BinRow> list, BinRow row) async {
  final restore = await askSheet<bool>(
    context,
    title: row.title,
    choices: const [
      (value: false, label: 'Delete forever', type: AppButtonType.danger),
      (value: true, label: 'Restore', type: AppButtonType.primary),
    ],
  );
  if (restore != null && context.mounted) await _act(context, ref, list, [row.binId], restore: restore);
}

/// The deleted messages: the rows of this page and of Home's Recycle bin.
List<Widget> binSlivers(
  BuildContext context,
  WidgetRef ref,
  Paged<BinRow> list, {
  Set<int> selected = const {},
  void Function(BinRow)? onTap,
  required void Function(BinRow) onLongPress,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  return [
    pagedSliver<BinRow>(
      list,
      empty: const MsgEmptyState(
        icon: Icons.delete_rounded,
        title: 'Recycle bin is empty',
        description: 'Deleted messages wait here before they are gone for good.',
      ),
      id: (r) => r.binId,
      row: (r, i, count) {
        final on = selected.contains(r.binId);
        final left = r.daysLeft;
        return CardSlice(
          key: ValueKey(r.binId),
          first: i == 0,
          last: i == count - 1,
          child: Semantics(
            selected: on,
            child: MsgListRow(
              // The avatar turns into the tick.
              leading: AnimatedSwitcher(
                duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                child: on
                    ? CircleAvatar(
                        key: const ValueKey('on'),
                        radius: 20,
                        backgroundColor: cs.primary,
                        child: Icon(Icons.check_rounded, color: cs.onPrimary, size: 20),
                      )
                    : PersonAvatar.sender(title: r.title, kind: r.kind, colorSeed: r.colorSeed, isContact: r.isContact, size: 40),
              ),
              title: r.title,
              subtitle: r.text,
              subtitleLines: 2,
              selected: on,
              minHeight: 64,
              trailing: left == null
                  ? null
                  : Text(
                      left == 1 ? '1 day left' : '$left days left',
                      style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
                    ),
              onTap: onTap == null ? null : () => onTap(r),
              onLongPress: () => onLongPress(r),
            ),
          ),
        );
      },
    ),
    SliverToBoxAdapter(
      child: MsgReveal(
        child: list.rows.isEmpty
            ? null
            : const Padding(
                padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.lg, MsgSpace.screenMargin, 0),
                child: MsgInfoLine(text: 'Hold a message to restore it.'),
              ),
      ),
    ),
  ];
}

/// Board RecycleBin. Hold a message to select; then restore or delete for good.
class BinPageView extends ConsumerStatefulWidget {
  const BinPageView({super.key});

  @override
  ConsumerState<BinPageView> createState() => _BinPageState();
}

class _BinPageState extends ConsumerState<BinPageView> {
  final _selected = <int>{};

  void _toggle(int id) => setState(() => _selected.remove(id) || _selected.add(id));

  @override
  Widget build(BuildContext context) => PagedBuilder<BinRow>(
    fetch: fetchBin,
    builder: (context, ref, list) {
      final cs = Theme.of(context).colorScheme;
      final selecting = _selected.isNotEmpty;

      Future<void> act({required bool restore}) =>
          _act(context, ref, list, _selected.toList(), restore: restore, done: () => setState(_selected.clear));

      Future<void> empty() async {
        final api = ref.read(chatsApiProvider);
        final total = (await api.binPage(null, 1)).total;
        if (!context.mounted ||
            !await confirmSheet(
              context,
              title: 'Empty recycle bin?',
              body: '${_messages(total)} will be deleted for good. This cannot be undone.',
              action: 'Delete ${_messages(total)}',
            )) {
          return;
        }
        final result = await api.emptyBin();
        setState(_selected.clear);
        await list.reload();
        if (context.mounted) report(context, ref, result, 'Recycle bin emptied');
      }

      return PopScope(
        canPop: !selecting,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) setState(_selected.clear);
        },
        child: LibraryScaffold(
          header: selecting
              ? MsgAppBar(
                  title: '${_selected.length} selected',
                  showBack: true,
                  closeIcon: true,
                  floating: false,
                  background: cs.surfaceContainer,
                  onBack: () => setState(_selected.clear),
                  actions: [
                    AppIconButton(
                      icon: Icons.select_all_rounded,
                      semanticLabel: 'Select all',
                      onPressed: () => setState(() => _selected.addAll([for (final r in list.rows) r.binId])),
                    ),
                  ],
                )
              : MsgAppBar(
                  showBack: true,
                  title: 'Recycle bin',
                  actions: [
                    if (list.rows.isNotEmpty)
                      Builder(
                        builder: (anchor) => AppIconButton(
                          icon: Icons.more_vert_rounded,
                          semanticLabel: 'More',
                          onPressed: () async {
                            final picked = await showMsgMenu<bool>(
                              context: anchor,
                              buttonIcon: Icons.more_vert_rounded,
                              entries: const [
                                MsgMenuEntry(value: true, label: 'Select all', icon: Icons.select_all_rounded),
                              ],
                            );
                            if (picked == true) setState(() => _selected.addAll([for (final r in list.rows) r.binId]));
                          },
                        ),
                      ),
                  ],
                ),
          slivers: binSlivers(
            context,
            ref,
            list,
            selected: _selected,
            onTap: selecting ? (r) => _toggle(r.binId) : null,
            onLongPress: (r) => _toggle(r.binId),
          ),
          bottom: [
            if (selecting) ...[
              AppButton(
                label: 'Delete forever',
                type: AppButtonType.danger,
                fullWidth: true,
                onPressed: () => act(restore: false),
              ),
              AppButton(
                label: 'Restore',
                type: AppButtonType.primary,
                fullWidth: true,
                onPressed: () => act(restore: true),
              ),
            ] else if (list.rows.isNotEmpty)
              AppButton(label: 'Empty recycle bin', icon: Icons.delete_outlined, type: AppButtonType.danger, fullWidth: true, onPressed: empty),
          ],
        ),
      );
    },
  );
}
