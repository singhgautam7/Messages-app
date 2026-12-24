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
/// A step forward or back is travelled: the line fills and the truck moves to its new place.
class StepLine extends StatefulWidget {
  const StepLine({
    required this.done,
    required this.steps,
    this.delivered = false,
    this.landing = false,
    this.icon = Icons.local_shipping_rounded,
    this.trouble = false,
    super.key,
  });

  /// What the step it is at shows, and whether something is wrong there (board CardStates).
  final IconData icon;
  final bool trouble;
  final int done;
  final int steps;
  final bool delivered;

  /// Delivered just now: the check lands (HANDOFF 9).
  final bool landing;

  @override
  State<StepLine> createState() => _StepLineState();
}

class _StepLineState extends State<StepLine> {
  /// Already delivered when first drawn, so there is nothing to land.
  late final _was = widget.delivered;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = context.msg;
    final delivered = widget.delivered;
    final steps = widget.steps;
    final color = delivered ? t.moneyIn : (widget.trouble ? t.problem : t.delivery);
    final last = delivered ? steps : widget.done;
    final level = MsgMotion.levelOf(context);
    final off = level == MotionLevel.off;
    Widget land(Widget check) {
      if (!(widget.landing || !_was) || off) return check;
      final subtle = level == MotionLevel.subtle;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: subtle ? MsgMotion.fast : MsgMotion.fastCurve.settle,
        curve: subtle ? MsgMotion.curveEffects : MsgMotion.fastCurve,
        child: check,
        builder: (_, t, child) => subtle ? Opacity(opacity: t, child: child) : Transform.scale(scale: t, child: child),
      );
    }

    Widget circle(double size, bool lit, Widget? child) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit ? color : color.withValues(alpha: 0),
        border: Border.all(color: lit ? color : cs.outline, width: 2),
      ),
      child: child,
    );

    /// The bar with the truck at step [p], which may be between two.
    Widget bar(double p) {
      final travelling = p != last;
      Widget dot(int i) {
        final near = (1 - (p - i).abs()).clamp(0.0, 1.0);
        return circle(
          12 + 20 * near,
          i <= p + .001,
          travelling || i != last
              ? null
              : delivered
              ? land(Icon(Icons.check_rounded, size: 18, color: cs.surface))
              : Icon(widget.icon, size: 18, color: cs.surface),
        );
      }

      Widget link(int i) {
        final full = (p - (i - 1)).clamp(0.0, 1.0);
        final round = BorderRadius.circular(MsgShape.full);
        return Container(
          height: 4,
          alignment: AlignmentDirectional.centerStart,
          decoration: BoxDecoration(color: full >= 1 ? color : cs.outlineVariant, borderRadius: round),
          child: full <= 0 || full >= 1
              ? null
              : FractionallySizedBox(
                  widthFactor: full,
                  heightFactor: 1,
                  child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: round)),
                ),
        );
      }

      final row = Row(
        spacing: MsgSpace.xs,
        children: [
          for (var i = 1; i <= steps; i++) ...[
            if (i > 1) Expanded(child: link(i)),
            dot(i),
          ],
        ],
      );
      if (!travelling || steps < 2) return row;
      return LayoutBuilder(
        builder: (context, box) {
          // From one dot to the next: a small dot, the gaps and one link.
          final link = (box.maxWidth - 12 * steps - 20 - 2 * MsgSpace.xs * (steps - 1)) / (steps - 1);
          return Stack(
            fit: StackFit.passthrough,
            children: [
              row,
              PositionedDirectional(
                start: (p - 1) * (12 + 2 * MsgSpace.xs + link),
                top: 0,
                child: circle(32, true, Icon(widget.icon, size: 18, color: cs.surface)),
              ),
            ],
          );
        },
      );
    }

    final curve = MsgMotion.spatialCurve(level, MsgMotion.standardCurve);
    return Semantics(
      label: 'Step $last of $steps',
      image: true,
      child: SizedBox(
        height: 32,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: last.toDouble()),
          duration: off ? Duration.zero : (delivered ? MsgMotion.fxDefault : curve.settle),
          curve: delivered ? MsgMotion.curveEffects : curve.clamped,
          builder: (context, p, _) => bar(p),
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
    final trouble = const {ParcelStatusId.failed, ParcelStatusId.returning, ParcelStatusId.delayed}.contains(card.status);
    final small = tt.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    final days = at.difference(DateTime.fromMillisecondsSinceEpoch(card.lastMs)).inDays;
    final expected = closing ? null : expectedLine(card, now: at, h24: h24);
    final subtitle = asking ? 'No update for $days days' : card.subtitle;

    // Side by side, or under each other at the large font sizes.
    final large = largeText(context);
    // The time drops under the status when the two don't fit, and at large text under what is expected
    // too (board LargeDelivery).
    Widget status(String text, Color color, String side, [String? expected]) {
      final title = Text(text, style: tt.titleMedium!.copyWith(color: color, fontWeight: FontWeight.w700));
      final time = Text(side, style: small);
      final under = expected == null ? null : Text(expected, style: tt.bodyMedium);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: large
            ? [title, ?under, time]
            : [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: MsgSpace.sm,
                  children: [title, time],
                ),
                ?under,
              ],
      );
    }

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

    // A part of the card that comes, goes or changes. [state] tells apart what cross-fades.
    Widget part(String id, Widget? child, [Object? state]) => MsgReveal(
      key: ValueKey(id),
      child: child == null ? null : Padding(key: ValueKey(state ?? id), padding: const EdgeInsets.only(top: 10), child: child),
    );

    final tracking = card.tracking;
    final order = card.order;
    final copied = tracking ?? order;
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
                        MsgReveal(
                          alignment: AlignmentDirectional.topStart.resolve(Directionality.of(context)),
                          child: subtitle.isEmpty
                              ? null
                              : Text(subtitle, key: ValueKey(subtitle), style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                        ),
                      ],
                    ),
                  ),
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
              part(
                'steps',
                !card.food && !asking && (closing || !_stopped.contains(card.status))
                    ? StepLine(
                        done: card.done,
                        steps: card.steps,
                        delivered: delivered,
                        landing: closing,
                        trouble: trouble,
                        icon: switch (card.status) {
                          ParcelStatusId.delayed => Icons.schedule_rounded,
                          ParcelStatusId.failed => Icons.priority_high_rounded,
                          ParcelStatusId.readyForPickup => Icons.storefront_rounded,
                          ParcelStatusId.pickupBooked => Icons.assignment_return_rounded,
                          _ => Icons.local_shipping_rounded,
                        },
                      )
                    : null,
              ),
              part(
                'status',
                asking
                    ? status('Did this arrive?', t.problem, 'Last text ${weekDate(card.lastMs)}')
                    : status(
                        closing ? 'Delivered' : card.statusText,
                        delivered ? t.moneyIn : (trouble ? t.problem : t.delivery),
                        'As of ${statusTime(card.statusMs, now: at, h24: h24)}',
                        expected,
                      ),
                (asking, closing, card.statusText, card.statusMs, expected),
              ),
              part(
                'code',
                code != null || cash != null
                    ? beside([
                        if (code != null) tile(card.status == ParcelStatusId.readyForPickup ? 'Pickup code' : 'Delivery code', code),
                        if (cash != null) tile('Cash to pay', cashText(cash, card.currency)),
                      ])
                    : null,
                (code, cash),
              ),
              part(
                'linked',
                card.linked && card.senders != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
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
                      )
                    : null,
              ),
              part(
                'maybe',
                card.maybeId != null && !asking
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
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
                      )
                    : null,
              ),
              part(
                'asking',
                asking
                    ? answers([
                        ('Yes', AppButtonType.primary, () => markDelivered(context, ref, card)),
                        ('Not yet', AppButtonType.normal, () => notYetParcel(ref, card)),
                        ('Close', AppButtonType.text, () => closeParcel(context, ref, card)),
                      ])
                    : null,
              ),
              part(
                'ids',
                !asking && !card.food && card.maybeId == null && (tracking != null || order != null)
                    ? beside(
                        [if (tracking != null) key('Tracking ID', tracking), if (order != null) key('Order', order)],
                        end: copied == null
                            ? null
                            : AppIconButton(
                                icon: Icons.content_copy_rounded,
                                semanticLabel: tracking == null ? 'Copy order ID' : 'Copy tracking ID',
                                size: 36,
                                onPressed: () => copyTracking(context, ref, copied, what: tracking == null ? 'Order ID' : 'Tracking ID'),
                              ),
                      )
                    : null,
              ),
              part(
                'see',
                actions && !card.food && card.maybeId == null && !(card.linked && card.senders != null) && !asking
                    ? outline('See messages', () => context.push(Routes.chat(card.chatId, messageId: card.messageId)))
                    : null,
              ),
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
