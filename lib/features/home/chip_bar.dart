import 'package:flutter/material.dart' hide Chip;
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../settings/settings_model.dart' show chipsPage;
import 'chat_tile.dart' show largeText;

/// In the order they are offered in; `Chip.values` is the order of the stored ids.
const chipLabels = {
  Chip.all: 'All',
  Chip.personal: 'Personal',
  Chip.transactions: 'Transactions',
  Chip.bills: 'Bills',
  Chip.otp: 'OTP',
  Chip.delivery: 'Delivery',
  Chip.promotional: 'Promotional',
  Chip.government: 'Government',
  Chip.others: 'Others',
};

const chipIcons = {
  Chip.all: Icons.forum_outlined,
  Chip.personal: Icons.person_outline_rounded,
  Chip.transactions: Icons.account_balance_wallet_outlined,
  Chip.bills: Icons.receipt_long_outlined,
  Chip.otp: Icons.password_rounded,
  Chip.delivery: Icons.local_shipping_outlined,
  Chip.promotional: Icons.local_offer_outlined,
  Chip.government: Icons.account_balance_outlined,
  Chip.others: Icons.more_horiz_rounded,
};

const _chipAbout = {
  Chip.all: 'Every message from every sender',
  Chip.personal: 'People you talk to',
  Chip.transactions: 'Bank and wallet alerts',
  Chip.bills: 'Bills, recharges and plans',
  Chip.otp: 'One-time codes',
  Chip.delivery: 'Parcels and food orders',
  Chip.promotional: 'Offers and sales',
  Chip.government: 'Official notices',
  Chip.others: 'Travel, bookings and the rest',
};

/// The chips in the setting's order, without the hidden ones. Bills and Government
/// wait for their first message ([counts] not yet read counts as none).
List<Chip> visibleChips(List<String> order, Map<Chip, ChipCount> counts, Chip current) => [
  for (final name in order)
    if (Chip.values.asNameMap()[name] case final c?)
      if ((c != Chip.bills && c != Chip.government) || (counts[c]?.totalChats ?? (current == c ? 1 : 0)) > 0) c,
];

/// The right end of the row: the category button, and a short soft fade before its disc.
/// The last chip can scroll clear of it.
const _disc = MsgSpace.md + (MsgSpace.tapTarget + 40) / 2;
const _fade = _disc + MsgSpace.lg;

/// The chip row with its fade and the category button (boards Home, ChipSheet).
class ChipBar extends StatefulWidget {
  const ChipBar({
    super.key,
    required this.chips,
    required this.selected,
    required this.counts,
    required this.badges,
    required this.onSelected,
  });

  final List<Chip> chips;
  final Chip selected;
  final Map<Chip, ChipCount> counts;
  final bool badges;
  final ValueChanged<Chip> onSelected;

  @override
  State<ChipBar> createState() => _ChipBarState();
}

class _ChipBarState extends State<ChipBar> {
  final _scroll = ScrollController();
  var _keys = _newKeys();
  static Map<Chip, GlobalKey> _newKeys() => {for (final c in Chip.values) c: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _show(widget.selected, jump: true);
  }

  @override
  void didUpdateWidget(ChipBar old) {
    super.didUpdateWidget(old);
    // The first counts widen the chips. Later ones don't move a row the person may have scrolled.
    final firstCounts = old.counts.isEmpty && widget.counts.isNotEmpty;
    // Fresh chips: the badges of the first read are just there, and the row is scrolled with their width.
    if (firstCounts) _keys = _newKeys();
    if (old.selected != widget.selected || old.chips.length != widget.chips.length || firstCounts) {
      _show(widget.selected, jump: firstCounts);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the row only, never the list under it. It glides, except to where the row starts out ([jump]).
  void _show(Chip c, {required bool jump}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final box = _keys[c]!.currentContext?.findRenderObject();
    if (box == null || !_scroll.hasClients) return;
    _scroll.position.ensureVisible(
      box,
      alignment: 0.3,
      duration: jump
          ? Duration.zero
          : switch (MsgMotion.levelOf(context)) {
              MotionLevel.off => Duration.zero,
              MotionLevel.subtle => MsgMotion.fast,
              MotionLevel.expressive => MsgMotion.reflow,
            },
      curve: MsgMotion.curveEffects,
    );
  });

  Future<void> _sheet() async {
    final picked = await showMsgSheet<Chip>(
      context,
      builder: (_) => CategorySheet(chips: widget.chips, selected: widget.selected, counts: widget.counts),
    );
    if (picked == null || !mounted) return;
    widget.onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      children: [
        SingleChildScrollView(
          key: const PageStorageKey('chips'),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, _fade, 0),
          child: Row(
            spacing: MsgSpace.sm,
            children: [
              for (final c in widget.chips) _chip(c),
            ],
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: _fade,
          child: IgnorePointer(
            // No blur filter: its edge is a hard line through the letters.
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  // Slow at both ends, so neither end of the fade shows as a line.
                  colors: [for (final a in const [0.0, 0.16, 0.5, 0.84, 1.0]) cs.surface.withValues(alpha: a)],
                  stops: [for (final t in const [0.0, 0.25, 0.5, 0.75, 1.0]) t * (_fade - _disc) / _fade],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: MsgSpace.md,
          top: 0,
          bottom: 0,
          child: Center(
            child: AppIconButton(
              icon: Icons.menu_rounded,
              semanticLabel: 'All categories. ${chipLabels[widget.selected]} is selected',
              onPressed: _sheet,
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(Chip c) {
    final n = widget.counts[c]?.unreadChats ?? 0;
    final badge = widget.badges && n > 0;
    return MsgChip(
      key: _keys[c],
      label: chipLabels[c]!,
      badge: badge ? '$n' : null,
      plainBadge: true,
      compact: true,
      emphasis: true,
      showCheck: false,
      selected: c == widget.selected,
      semanticLabel: badge ? '${chipLabels[c]}, $n unread chats' : chipLabels[c],
      onTap: () => widget.onSelected(c),
    );
  }
}

/// Every chip with its unread count, the current one marked (board ChipSheet).
class CategorySheet extends StatelessWidget {
  const CategorySheet({super.key, required this.chips, required this.selected, required this.counts});
  final List<Chip> chips;
  final Chip selected;
  final Map<Chip, ChipCount> counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return MsgBottomSheet(
      title: 'Show messages',
      showClose: false,
      actions: AppButton(
        label: 'Edit categories',
        icon: Icons.tune_rounded,
        type: AppButtonType.text,
        fullWidth: true,
        onPressed: () {
          final router = GoRouter.of(context);
          Navigator.of(context).pop();
          router.push(Routes.settingsPage(chipsPage));
        },
      ),
      child: Material(
        color: cs.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
          side: BorderSide(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, c) in chips.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
              _row(context, c),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Chip c) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final on = c == selected;
    final fg = on ? cs.onPrimaryContainer : cs.onSurface;
    final n = counts[c]?.unreadChats ?? 0;
    return Semantics(
      button: true,
      selected: on,
      child: ColoredBox(
        color: on ? cs.primaryContainer : cs.surfaceContainer,
        child: MsgInkWell(
          material: true,
          onTap: () => Navigator.of(context).pop(c),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 6),
            child: Row(
              children: [
                Icon(chipIcons[c], size: 22, color: fg),
                const SizedBox(width: MsgSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chipLabels[c]!,
                        style: theme.textTheme.titleMedium!.copyWith(
                          fontSize: 16,
                          height: 22 / 16,
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _chipAbout[c]!,
                        style: theme.textTheme.bodySmall!.copyWith(fontSize: 12, color: on ? fg : cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: MsgSpace.md),
                if (n > 0) Text('$n', style: theme.textTheme.labelLarge!.copyWith(color: fg)),
                const SizedBox(width: MsgSpace.md),
                SizedBox(width: 20, child: on ? Icon(Icons.check_rounded, size: 20, color: fg) : null),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "2 unread out of 5 total" (nothing when all are read) with Unread only; the sorting line while older messages
/// are sorted.
class CountLine extends StatelessWidget {
  const CountLine({super.key, this.text, this.unreadOnly, this.onUnreadOnly, this.progress});
  /// Null when there is nothing to say: every chat is read.
  final String? text;

  /// Null hides the filter.
  final bool? unreadOnly;
  final ValueChanged<bool>? onUnreadOnly;

  /// Done share of the sorting.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // The words cross-fade when they change; the sorting line's number just counts up.
    final words = MsgReveal(
      alignment: AlignmentDirectional.centerStart.resolve(Directionality.of(context)),
      child: text == null
          ? null
          : Text(
              text!,
              key: ValueKey(progress == null ? text : 'sorting'),
              style: theme.textTheme.bodyMedium!.copyWith(fontSize: 14, height: 20 / 14, color: cs.onSurfaceVariant),
            ),
    );
    final filter = unreadOnly == null
        ? null
        : MsgChip(
            label: 'Unread only',
            compact: true,
            showCheck: false,
            selected: unreadOnly!,
            semanticLabel: 'Show unread only',
            onTap: () => onUnreadOnly!(!unreadOnly!),
          );
    final large = largeText(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.only(left: MsgSpace.screenMargin, right: MsgSpace.sm),
        child: large
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: MsgSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [if (text != null) words, if (filter != null) _Quiet(child: filter)],
                ),
              )
            : Row(
                children: [
                  Expanded(child: words),
                  if (filter != null) _Quiet(child: filter),
                ],
              ),
      ),
    );
    if (progress == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xs),
          child: ClipRRect(
            borderRadius: MsgShape.fullR,
            child: ColoredBox(
              color: cs.surfaceContainerHigh,
              child: AnimatedFractionallySizedBox(
                duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                curve: MsgMotion.curveEffects,
                alignment: AlignmentDirectional.centerStart,
                widthFactor: progress!.clamp(0.0, 1.0),
                child: ColoredBox(color: cs.primary, child: const SizedBox(height: 4, width: double.infinity)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The unselected filter has no outline on this line.
class _Quiet extends StatelessWidget {
  const _Quiet({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(outlineVariant: theme.colorScheme.surface),
      ),
      child: child,
    );
  }
}
