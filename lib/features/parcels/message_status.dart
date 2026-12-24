import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../home/home_providers.dart' show clockProvider;
import 'parcel_card.dart';
import 'parcels_data.dart';

/// Under a delivery text in a chat: what it said about the parcel. Board ChatDelivery.
class ParcelMessageStatus extends ConsumerWidget {
  const ParcelMessageStatus(this.messageId, {super.key});
  final int messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final line = ref.watch(parcelLineProvider(messageId)).valueOrNull;
    if (line == null) return const SizedBox.shrink();
    final t = context.msg;
    final tt = Theme.of(context).textTheme;
    final at = ref.watch(clockProvider)();
    final day = line.expectedDay;
    final today = DateTime.utc(at.year, at.month, at.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final expected = day == null || day < today
        ? null
        : (day == today ? 'today' : (day == today + 1 ? 'tomorrow' : 'by ${weekDate(day * Duration.millisecondsPerDay)}'));
    return Material(
      color: t.deliveryContainer,
      child: InkWell(
        onTap: () => context.push(parcelPath(line.parcelId)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, MsgSpace.sm, MsgSpace.md, MsgSpace.sm),
            child: Row(
              spacing: 10,
              children: [
                Icon(Icons.local_shipping_rounded, size: 20, color: t.onDeliveryContainer),
                Expanded(
                  child: MsgReveal(alignment: Alignment.centerLeft, child: Column(
                    key: ValueKey(line.statusText),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.statusText, style: tt.titleSmall!.copyWith(color: t.onDeliveryContainer, fontWeight: FontWeight.w700)),
                      Text([line.title, ?expected].join(', '), style: tt.bodySmall!.copyWith(color: t.onDeliveryContainer)),
                    ],
                  )),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: t.onDeliveryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
