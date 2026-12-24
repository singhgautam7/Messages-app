import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/parcels.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_skeleton.dart';
import '../home/home_motion.dart';
import 'parcel_actions.dart';
import 'parcel_card.dart';
import 'parcels_data.dart';

/// Board DeliveryClosed.
class ClosedDeliveriesPage extends ConsumerWidget {
  const ClosedDeliveriesPage({super.key});

  static String _line(ParcelsCard c) {
    final how = c.state == ParcelsState.history ? 'No final SMS' : c.statusText.toLowerCase();
    return [c.shop ?? c.subtitle, how].where((s) => s.isNotEmpty).join(', ');
  }

  static IconData _icon(ParcelsCard c) => c.state == ParcelsState.history
      ? Icons.help_outline_rounded
      : switch (c.status) {
          ParcelStatusId.delivered => Icons.check_circle_outline_rounded,
          ParcelStatusId.cancelled => Icons.cancel_outlined,
          _ => Icons.inventory_2_outlined,
        };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final rows = ref.watch(closedParcelsProvider);
    final list = rows.valueOrNull;
    const side = EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin);
    return Scaffold(
      body: MsgHeaderPage(
        header: const MsgAppBar(showBack: true, title: 'Closed deliveries'),
        body: CustomScrollView(
          slivers: [
            MsgHeaderPage.sliverGap(),
            // A row opened again shrinks away; Undo brings it back the same way.
            SliverPadding(
              padding: side,
              sliver: DecoratedSliver(
                // Board DeliveryClosed: one outlined card around the rows.
                decoration: list == null || list.isEmpty
                    ? const BoxDecoration()
                    : BoxDecoration(borderRadius: MsgShape.cardR, border: Border.all(color: cs.outlineVariant)),
                position: DecorationPosition.foreground,
                sliver: DiffRows<ParcelsCard>(
              rows: list ?? const [],
              id: (c) => c.id,
              loaded: list != null,
              loading: SliverPadding(
                padding: EdgeInsets.zero,
                sliver: SliverToBoxAdapter(
                  child: rows.hasError
                      ? const MsgEmptyState(icon: Icons.inbox_outlined, title: "Couldn't load", description: 'Go back and open it again.')
                      : const MsgSkeleton(height: 3 * MsgSpace.listItem2, borderRadius: MsgShape.largeIncreased),
                ),
              ),
              empty: const SliverFillRemaining(
                hasScrollBody: false,
                child: MsgEmptyState(icon: Icons.inbox_outlined, title: 'No closed deliveries', description: 'Parcels you closed or received land here.'),
              ),
              row: (c, i, n) {
                if (i == n - 1) WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(closedParcelsProvider.notifier).loadMore());
                final round = MsgShape.cardR.topLeft;
                return Material(
                    color: cs.surfaceContainer,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.vertical(top: i == 0 ? round : Radius.zero, bottom: i == n - 1 ? round : Radius.zero),
                    child: Column(
                      children: [
                        if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                        MsgListRow(
                          leading: MsgIconTile(icon: _icon(c), tone: MsgTone.primary),
                          title: c.title,
                          subtitle: _line(c),
                          subtitleLines: 2,
                          trailing: Text(weekDate(c.closedMs), style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                          onTap: () => context.push(parcelPath(c.id)),
                          onLongPress: () => reopenParcel(context, c),
                        ),
                      ],
                    ),
                );
              },
            )),
            ),
            SliverToBoxAdapter(
              child: MsgReveal(
                child: list == null || list.isEmpty
                    ? null
                    : Padding(
                        padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.lg, MsgSpace.screenMargin, MsgSpace.xxl + systemNavBarInset(context)),
                        child: const MsgInfoLine(text: 'Hold one to open it again.'),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
