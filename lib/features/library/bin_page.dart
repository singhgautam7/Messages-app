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
    fetch: (ref, cursor, limit) async {
      final page = await ref.read(chatsApiProvider).binPage(cursor, limit);
      return (page.rows, page.cursor);
    },
    builder: (context, ref, list) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final selecting = _selected.isNotEmpty;

      Future<void> act(Future<Result> Function(List<int>) call, String Function(int) words) async {
        final ids = _selected.toList();
        final result = await call(ids);
        setState(_selected.clear);
        await list.reload();
        if (context.mounted) report(context, ref, result, words(ids.length));
      }

      String messages(int n) => n == 1 ? '1 message' : '$n messages';

      Future<void> empty() async {
        final api = ref.read(chatsApiProvider);
        final total = (await api.binPage(null, 1)).total;
        if (!context.mounted ||
            !await confirmSheet(
              context,
              title: 'Empty recycle bin?',
              body: '${messages(total)} will be deleted for good. This cannot be undone.',
              action: 'Delete ${messages(total)}',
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
          slivers: [
            pagedSliver<BinRow>(
              list,
              empty: const MsgEmptyState(
                icon: Icons.delete_rounded,
                title: 'Recycle bin is empty',
                description: 'Deleted messages wait here before they are gone for good.',
              ),
              id: (r) => r.binId,
              row: (r, i, count) {
                final on = _selected.contains(r.binId);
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
                      onTap: selecting ? () => _toggle(r.binId) : null,
                      onLongPress: () => _toggle(r.binId),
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
          ],
          bottom: [
            if (selecting) ...[
              AppButton(
                label: 'Delete forever',
                type: AppButtonType.danger,
                fullWidth: true,
                onPressed: () async {
                  if (!await confirmSheet(
                    context,
                    title: 'Delete ${messages(_selected.length)} forever?',
                    body: 'This cannot be undone.',
                    action: 'Delete forever',
                  )) {
                    return;
                  }
                  await act(ref.read(chatsApiProvider).binDelete, (n) => '${messages(n)} deleted');
                },
              ),
              AppButton(
                label: 'Restore',
                type: AppButtonType.primary,
                fullWidth: true,
                onPressed: () => act(ref.read(chatsApiProvider).restore, (n) => '${messages(n)} restored'),
              ),
            ] else if (list.rows.isNotEmpty)
              AppButton(label: 'Empty recycle bin', icon: Icons.delete_outlined, type: AppButtonType.danger, fullWidth: true, onPressed: empty),
          ],
        ),
      );
    },
  );
}
