import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/parcels.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/locale_font.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../library/actions.dart' show confirmSheet;
import 'parcels_data.dart';

/// The card that is filling its last step before it leaves.
final closingParcelProvider = StateProvider<int?>((ref) => null);

/// The delivered card on its way out.
final leavingParcelProvider = StateProvider<int?>((ref) => null);

/// Does it, then offers Undo. Everything is taken from [context] first: the card that asked may be gone by the end.
Future<void> _undoable(BuildContext context, Future<int> Function(ParcelsApi api) work, String message) async {
  final api = ProviderScope.containerOf(context, listen: false).read(parcelsApiProvider);
  final overlay = Overlay.of(context, rootOverlay: true);
  final token = await work(api);
  if (token == 0 || !overlay.mounted) return;
  showMsgSnackBar(overlay.context, message, overlay: overlay, actionLabel: 'Undo', onAction: () => api.undo(token));
}

Future<void> markDelivered(BuildContext context, WidgetRef ref, ParcelsCard card) {
  final closing = ref.read(closingParcelProvider.notifier);
  final still = MsgMotion.levelOf(context) == MotionLevel.off;
  final container = ProviderScope.containerOf(context, listen: false);
  return _undoable(context, (api) async {
    if (!still) {
      closing.state = card.id;
      MsgHaptics.confirm();
      await Future<void>.delayed(MsgMotion.fxDefault + MsgMotion.finishHold);
      container.read(leavingParcelProvider.notifier).state = card.id;
      await Future<void>.delayed(MsgMotion.reflow);
    }
    try {
      final token = await api.act(card.id, ParcelsAction.delivered);
      // The card stays filled until the list without it is here.
      container.invalidate(openParcelsProvider);
      await container.read(openParcelsProvider.future);
      return token;
    } finally {
      closing.state = null;
      container.read(leavingParcelProvider.notifier).state = null;
    }
  }, '${card.title} marked as delivered');
}

Future<void> closeParcel(BuildContext context, WidgetRef ref, ParcelsCard card) =>
    _undoable(context, (api) => api.act(card.id, ParcelsAction.close), '${card.title} closed');

Future<void> reopenParcel(BuildContext context, ParcelsCard card) =>
    _undoable(context, (api) => api.act(card.id, ParcelsAction.reopen), '${card.title} opened again');

void notYetParcel(WidgetRef ref, ParcelsCard card) => ref.read(parcelsApiProvider).act(card.id, ParcelsAction.notYet);

Future<void> sameParcel(BuildContext context, WidgetRef ref, ParcelsCard card, int otherId) =>
    _undoable(context, (api) => api.same(card.id, otherId), 'Joined as one parcel');

void notSameParcel(WidgetRef ref, ParcelsCard card, int otherId) => ref.read(parcelsApiProvider).notSame(card.id, otherId);

Future<void> separateParcel(BuildContext context, WidgetRef ref, ParcelsCard card) async {
  final yes = await confirmSheet(context, title: 'Separate these texts?', body: 'They become two cards.', action: 'Separate', destructive: false);
  if (!yes || !context.mounted) return;
  await _undoable(context, (api) => api.act(card.id, ParcelsAction.separate), 'Separated');
}

void copyTracking(BuildContext context, WidgetRef ref, String tracking) {
  ref.read(systemApiProvider).copy(tracking, false);
  MsgHaptics.confirm();
  showMsgSnackBar(context, 'Tracking ID copied');
}

/// Board OpenLink: the address is read before anything opens it.
Future<void> openTrackingLink(BuildContext context, WidgetRef ref, String link) async {
  final system = ref.read(systemApiProvider);
  final open = await showMsgSheet<bool>(context, builder: (_) => TrackingLinkSheet(link: link));
  if (open == null) return;
  if (open) {
    await system.openLink(link.contains('://') ? link : 'https://$link');
  } else {
    system.copy(link, false);
    if (context.mounted) showMsgSnackBar(context, 'Link copied');
  }
}

/// Pops true to open, false to copy.
class TrackingLinkSheet extends StatelessWidget {
  const TrackingLinkSheet({required this.link, super.key});
  final String link;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MsgBottomSheet(
      title: 'Open this link?',
      showClose: false,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.sm,
        children: [
          AppButton(label: 'Copy link', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(false)),
          AppButton(label: 'Open in browser', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.lg,
        children: [
          Text(link, style: monoFont(fontSize: theme.textTheme.bodyLarge!.fontSize, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
          Text(
            'It opens in your browser. Messages itself never goes online.',
            style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

typedef _Row = ({IconData icon, String title, String? subtitle, VoidCallback onTap});

/// Board DeliveryMenu.
Future<void> showParcelMenu(BuildContext context, WidgetRef ref, ParcelsCard card) async {
  final api = ref.read(parcelsApiProvider);
  final picked = await showMsgSheet<VoidCallback>(
    context,
    builder: (sheet) {
      // A row closes the sheet, then acts from the page under it.
      _Row row(IconData icon, String title, VoidCallback run, [String? subtitle]) =>
          (icon: icon, title: title, subtitle: subtitle, onTap: () => Navigator.of(sheet).pop(run));
      final tracking = card.tracking;
      final link = card.link;
      final open = card.state == ParcelsState.open || card.state == ParcelsState.asking;
      final rows = <_Row>[
        if (open) row(Icons.check_circle_outline_rounded, 'Mark as delivered', () => markDelivered(context, ref, card)),
        if (link != null) row(Icons.open_in_new_rounded, 'Open tracking link', () => openTrackingLink(context, ref, link), 'Shows the address first'),
        if (tracking != null) row(Icons.content_copy_rounded, 'Copy tracking ID', () => copyTracking(context, ref, tracking), tracking),
        row(
          Icons.chat_bubble_outline_rounded,
          'See messages',
          () => context.push(Routes.chat(card.chatId, messageId: card.messageId)),
          card.texts == 1 ? '1 text' : '${card.texts} texts',
        ),
        row(
          card.muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
          card.muted ? 'Unmute updates' : 'Mute updates',
          () => api.act(card.id, card.muted ? ParcelsAction.unmute : ParcelsAction.mute),
        ),
        row(Icons.merge_rounded, 'Same parcel as…', () => pickSameParcel(context, ref, card)),
        if (card.texts > 1 && (card.senderCount > 1 || card.linked))
          row(Icons.call_split_rounded, 'Separate', () => separateParcel(context, ref, card), 'Linked from ${card.senderCount} senders'),
        if (open) row(Icons.close_rounded, 'Close', () => closeParcel(context, ref, card), 'Stop following this parcel'),
      ];
      return MsgBottomSheet(
        title: card.title,
        showClose: false,
        child: MsgGroup(
          children: [
            for (final r in rows)
              MsgListRow(leading: MsgIconTile(icon: r.icon, tone: MsgTone.primary), title: r.title, subtitle: r.subtitle, onTap: r.onTap),
          ],
        ),
      );
    },
  );
  if (context.mounted) picked?.call();
}

/// "Same parcel as…": pick the other card.
Future<void> pickSameParcel(BuildContext context, WidgetRef ref, ParcelsCard card) async {
  final others = await ref.read(parcelsApiProvider).candidates(card.id);
  if (!context.mounted) return;
  final other = await showMsgSheet<int>(
    context,
    builder: (sheet) => MsgBottomSheet(
      title: 'Same parcel as…',
      child: others.isEmpty
          ? const Text('No other parcels.')
          : MsgGroup(
              children: [
                for (final o in others)
                  MsgListRow(
                    leading: const MsgIconTile(icon: Icons.local_shipping_outlined, tone: MsgTone.primary),
                    title: o.title,
                    subtitle: [o.subtitle, o.statusText].where((s) => s.isNotEmpty).join(', '),
                    onTap: () => Navigator.of(sheet).pop(o.id),
                  ),
              ],
            ),
    ),
  );
  if (other != null && context.mounted) await sameParcel(context, ref, card, other);
}
