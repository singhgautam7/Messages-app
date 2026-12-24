import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/parcels.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../home/chat_tile.dart' show largeText;
import '../home/home_providers.dart' show clockProvider;
import 'parcel_actions.dart';
import 'parcels_data.dart';

/// Steps done, the one it is at (a truck), and those to come. All lit and ticked once delivered.
class StepLine extends StatelessWidget {
  const StepLine({required this.done, required this.steps, this.delivered = false, this.landing = false, super.key});
  final int done;
  final int steps;
  final bool delivered;

  /// Delivered just now: the check lands (HANDOFF 9).
  final bool landing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = context.msg;
    final color = delivered ? t.moneyIn : t.delivery;
    final last = delivered ? steps : done;
    final level = MsgMotion.levelOf(context);
    final off = level == MotionLevel.off;
    Widget land(Widget check) {
      if (!landing || off) return check;
      final subtle = level == MotionLevel.subtle;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: subtle ? MsgMotion.fast : MsgMotion.fastCurve.settle,
        curve: subtle ? MsgMotion.curveEffects : MsgMotion.fastCurve,
        child: check,
        builder: (_, t, child) => subtle ? Opacity(opacity: t, child: child) : Transform.scale(scale: t, child: child),
      );
    }

    Widget dot(int i) {
      final current = i == last;
      final size = current ? 32.0 : 12.0;
      return AnimatedContainer(
        duration: off ? Duration.zero : MsgMotion.fxDefault,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: i <= last ? color : color.withValues(alpha: 0),
          border: Border.all(color: i <= last ? color : cs.outline, width: 2),
        ),
        child: !current
            ? null
            : delivered
            ? land(Icon(Icons.check_rounded, size: 18, color: cs.surface))
            : Icon(Icons.local_shipping_rounded, size: 18, color: cs.surface),
      );
    }

    return Semantics(
      label: 'Step $last of $steps',
      image: true,
      child: SizedBox(
        height: 32,
        child: Row(
          spacing: MsgSpace.xs,
          children: [
            for (var i = 1; i <= steps; i++) ...[
              if (i > 1)
                Expanded(
                  child: AnimatedContainer(
                    duration: off ? Duration.zero : MsgMotion.fxDefault,
                    height: 4,
                    decoration: BoxDecoration(color: i <= last ? color : cs.outlineVariant, borderRadius: BorderRadius.circular(MsgShape.full)),
                  ),
                ),
              dot(i),
            ],
          ],
        ),
      ),
    );
  }
}

/// The surface every delivery card sits on.
class ParcelSurface extends StatelessWidget {
  const ParcelSurface({required this.child, this.color, super.key});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: color ?? cs.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: MsgShape.cardR, side: BorderSide(color: cs.outlineVariant)),
      child: child,
    );
  }
}

const _stopped = {ParcelStatusId.cancelled, ParcelStatusId.returning, ParcelStatusId.returned};

/// One parcel, in every state of board CardStates.
class DeliveryCard extends ConsumerWidget {
  const DeliveryCard(this.card, {this.actions = true, super.key});
  final ParcelsCard card;
  /// False on the details page, which is the card's own page.
  final bool actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final t = context.msg;
    final at = ref.watch(clockProvider)();
    final h24 = parcelsH24(context, ref);
    // "Mark as delivered" fills the last step before the card leaves.
    final closing = ref.watch(closingParcelProvider.select((id) => id == card.id));
    final asking = card.state == ParcelsState.asking && !closing;
    final delivered = closing || card.status == ParcelStatusId.delivered;
    final leaving = ref.watch(leavingParcelProvider.select((id) => id == card.id));
    final trouble = card.status == ParcelStatusId.failed || card.status == ParcelStatusId.returning;
    final small = tt.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    final days = at.difference(DateTime.fromMillisecondsSinceEpoch(card.lastMs)).inDays;
    final expected = closing ? null : expectedLine(card, now: at, h24: h24);
    final subtitle = asking ? 'No update for $days days' : card.subtitle;

    // The time drops under the status when the two don't fit (board LargeDelivery).
    Widget status(String text, Color color, String side) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: MsgSpace.sm,
      children: [
        Text(text, style: tt.titleMedium!.copyWith(color: color, fontWeight: FontWeight.w700)),
        Text(side, style: small),
      ],
    );
    // Side by side, or under each other at the large font sizes.
    final large = largeText(context);
    Widget beside(List<Widget> parts, {Widget? end}) => large
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MsgSpace.sm, children: [...parts, if (end != null) Align(alignment: Alignment.centerRight, child: end)])
        : Row(spacing: MsgSpace.sm, children: [for (final p in parts) Expanded(child: p), ?end]);

    Widget tile(String label, String value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: cs.surfaceContainerLowest, borderRadius: BorderRadius.circular(MsgShape.large)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: small),
          Text(value, style: tt.titleLarge!.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );

    Widget key(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: small),
        Text(value, style: monoFont(fontSize: tt.bodyMedium!.fontSize, fontWeight: FontWeight.w500, color: cs.onSurface)),
      ],
    );

    Widget answers(List<(String, AppButtonType, VoidCallback)> buttons) => Row(
      spacing: MsgSpace.sm,
      children: [
        for (final b in buttons)
          Expanded(child: AppButton(label: b.$1, type: b.$2, height: MsgSpace.tapTarget, horizontalPadding: MsgSpace.md, fullWidth: true, onPressed: b.$3)),
      ],
    );

    Widget outline(String label, VoidCallback onTap) =>
        AppButton(label: label, type: AppButtonType.outline, height: MsgSpace.tapTarget, fullWidth: true, onPressed: onTap);

    final tracking = card.tracking;
    final order = card.order;
    final code = card.code;
    final cash = card.cashMinor;
    final surface = ParcelSurface(
      child: MsgInkWell(
press: PressKind.card,
        onTap: actions ? () => context.push(parcelPath(card.id)) : null,
        onLongPress: actions ? () => showParcelMenu(context, ref, card) : null,
        child: Padding(
          padding: const EdgeInsets.all(MsgSpace.cardPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MsgSpace.md,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.title, style: tt.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
                        if (subtitle.isNotEmpty) Text(subtitle, style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  if (actions)
                    Transform.translate(
                      offset: const Offset(MsgSpace.sm, -MsgSpace.xs),
                      child: AppIconButton(
                        icon: Icons.more_vert_rounded,
                        semanticLabel: 'Card actions',
                        onPressed: () => showParcelMenu(context, ref, card),
                      ),
                    ),
                ],
              ),
              // A parcel that will not arrive has no way left to show (board CardStates).
              if (!card.food && !asking && (closing || !_stopped.contains(card.status))) StepLine(done: card.done, steps: card.steps, delivered: delivered, landing: closing),
              if (asking)
                status('Did this arrive?', t.problem, 'Last text ${weekDate(card.lastMs)}')
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    status(
                      closing ? 'Delivered' : card.statusText,
                      delivered ? t.moneyIn : (trouble ? t.problem : t.delivery),
                      'As of ${statusTime(card.statusMs, now: at, h24: h24)}',
                    ),
                    if (expected != null) Text(expected, style: tt.bodyMedium),
                  ],
                ),
              if (code != null || cash != null)
                beside([
                  if (code != null) tile(card.status == ParcelStatusId.readyForPickup ? 'Pickup code' : 'Delivery code', code),
                  if (cash != null) tile('Cash to pay', cashText(cash, card.currency)),
                ]),
              if (card.linked && card.senders != null) ...[
                Row(
                  spacing: 10,
                  children: [
                    Icon(Icons.link_rounded, size: 20, color: cs.onSurfaceVariant),
                    Expanded(
                      child: Text('From ${card.senders}, linked automatically', style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  ],
                ),
                outline('Separate', () => separateParcel(context, ref, card)),
              ],
              if (card.maybeId != null && !asking) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: MsgSpace.md),
                  decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(MsgShape.large)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Same parcel?', style: tt.titleSmall!.copyWith(color: cs.onPrimaryContainer)),
                      Text(card.maybeText ?? '', style: tt.bodyMedium!.copyWith(color: cs.onPrimaryContainer)),
                    ],
                  ),
                ),
                answers([
                  ('Yes', AppButtonType.primary, () => sameParcel(context, ref, card, card.maybeId!)),
                  ('No', AppButtonType.outline, () => notSameParcel(ref, card, card.maybeId!)),
                ]),
              ],
              if (asking)
                answers([
                  ('Yes', AppButtonType.primary, () => markDelivered(context, ref, card)),
                  ('Not yet', AppButtonType.normal, () => notYetParcel(ref, card)),
                  ('Close', AppButtonType.text, () => closeParcel(context, ref, card)),
                ]),
              if (!asking && !card.food && card.maybeId == null && (tracking != null || order != null))
                beside(
                  [if (tracking != null) key('Tracking ID', tracking), if (order != null) key('Order', order)],
                  end: tracking == null
                      ? null
                      : AppIconButton(
                          icon: Icons.content_copy_rounded,
                          semanticLabel: 'Copy Tracking ID',
                          size: 36,
                          onPressed: () => copyTracking(context, ref, tracking),
                        ),
                ),
              if (actions && !card.food && card.maybeId == null && !(card.linked && card.senders != null) && !asking)
                outline('See messages', () => context.push(Routes.chat(card.chatId, messageId: card.messageId))),
            ],
          ),
        ),
      ),
    );
    return AnimatedOpacity(
      opacity: leaving ? 0 : 1,
      duration: MsgMotion.of(context, MsgMotion.reflow),
      curve: MsgMotion.curveEffects,
      child: surface,
    );
  }
}

String parcelPath(int id) => '/deliveries/parcel/$id';
