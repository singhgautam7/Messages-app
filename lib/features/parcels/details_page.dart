import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/parcels.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_skeleton.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../home/home_providers.dart' show clockProvider;
import 'parcel_actions.dart';
import 'parcel_card.dart';
import 'parcels_data.dart';

/// Board DeliveryDetails: the card, then every step with its text.
class ParcelDetailsPage extends ConsumerWidget {
  const ParcelDetailsPage(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(parcelDetailsProvider(id));
    final d = details.valueOrNull;
    return Scaffold(
      body: MsgHeaderPage(
        header: MsgAppBar(
          showBack: true,
          title: d?.card.title ?? 'Delivery',
          actions: [
            if (d != null)
              AppIconButton(icon: Icons.more_vert_rounded, semanticLabel: 'More', onPressed: () => showParcelMenu(context, ref, d.card)),
          ],
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xxl + systemNavBarInset(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.lg,
            children: [
              MsgHeaderPage.gap(),
              SkeletonCrossFade(
                loading: d == null && details.isLoading,
                placeholder: const SizedBox(width: double.infinity, child: MsgSkeleton(height: 240, borderRadius: MsgShape.largeIncreased)),
                child: d == null
                    ? const MsgEmptyState(icon: Icons.local_shipping_outlined, title: 'No longer here', description: 'This delivery was removed.')
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MsgSpace.lg, children: _body(context, ref, d)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, WidgetRef ref, ParcelsDetails d) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    final h24 = parcelsH24(context, ref);
    final at = ref.watch(clockProvider)();
    return [
      ScreenEntrance(id: 'parcel-$id', child: DeliveryCard(d.card, actions: false)),
      if (d.card.senders != null)
        Row(
          spacing: 10,
          children: [
            Icon(Icons.link_rounded, size: 20, color: cs.onSurfaceVariant),
            Expanded(child: Text('From ${d.card.senders}', style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant))),
          ],
        ),
      // A new text grows the timeline.
      MsgReveal(child: Column(
        key: ValueKey(d.timeline.length),
        children: [
          for (final (i, s) in d.timeline.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  SizedBox(
                    width: 12,
                    child: Column(
                      children: [
                        const SizedBox(height: 6),
                        Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: context.msg.delivery)),
                        if (i < d.timeline.length - 1) Expanded(child: Container(width: 2, color: cs.outlineVariant)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => context.push(Routes.chat(s.chatId, messageId: s.messageId)),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              spacing: MsgSpace.sm,
                              children: [
                                Expanded(child: Text(s.statusText, style: theme.textTheme.titleMedium)),
                                Text(_when(s.atMs, at, h24), style: small),
                              ],
                            ),
                            Text(s.body, style: theme.textTheme.bodyMedium),
                            Text(s.sender, style: small),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      )),
    ];
  }

  /// "Today, 2:10 PM", else "Wed 6 Jan".
  static String _when(int ms, DateTime now, bool h24) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return today ? 'Today, ${statusTime(ms, now: now, h24: h24)}' : weekDate(ms);
  }
}
