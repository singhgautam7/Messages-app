import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/money.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_skeleton.dart';
import 'money_data.dart';
import 'money_format.dart';
import 'money_sheets.dart';
import 'money_widgets.dart';

/// "Group by account", at the top of the Transactions chip.
class MoneyGroupSwitch extends ConsumerWidget {
  const MoneyGroupSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(moneyGroupProvider);
    final theme = Theme.of(context);
    void flip(bool v) => ref.read(moneyGroupProvider.notifier).set(v);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      child: Semantics(
        container: true,
        toggled: on,
        label: 'Group by account. Shows accounts, cards and transactions instead of chats',
        excludeSemantics: true,
        onTap: () => flip(!on),
        child: InkWell(
          onTap: () => flip(!on),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              spacing: MsgSpace.md,
              children: [
                Icon(Icons.account_balance_outlined, color: theme.colorScheme.onSurfaceVariant),
                Expanded(child: Text('Group by account', style: theme.textTheme.titleMedium)),
                Switch(value: on, onChanged: flip),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The banks view that takes the place of the chats.
/// Whether the banks view has just come, for the rows to rise in once.
final _entranceProvider = Provider.autoDispose((ref) => EntranceOnce());

class MoneyHomeSliver extends ConsumerWidget {
  const MoneyHomeSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(moneyHomeProvider);
    final home = async.valueOrNull;
    // Skeleton, error and content are one place, so that each turns into the next.
    Widget page(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.md),
      sliver: SliverToBoxAdapter(child: MsgReveal(child: child)),
    );
    if (home == null) {
      return page(
        async.hasError
            ? const SizedBox(key: ValueKey('error'), width: double.infinity, child: Text("Couldn't read your bank messages."))
            : const Column(
                key: ValueKey('loading'),
                spacing: MsgSpace.md,
                children: [MsgSkeleton(height: 120), MsgSkeleton(height: 72), MsgSkeleton(height: 72)],
              ),
      );
    }
    if (home.empty && home.hidden == 0 && home.readingTotal == null) {
      return SliverPadding(
        padding: const EdgeInsets.only(top: MsgSpace.xl),
        sliver: SliverToBoxAdapter(
          child: StaggeredEntrance(
            index: 0,
            child: MsgEmptyState(
              icon: Icons.account_balance_outlined,
              title: 'No bank messages found yet',
              description: 'When your bank texts you, its accounts show here.',
              actionLabel: 'Show messages',
              actionIcon: null,
              onAction: () => ref.read(moneyGroupProvider.notifier).set(false),
            ),
          ),
        ),
      );
    }
    final soFar = home.readingTotal != null;
    final banks = home.banks.where((b) => b.kind == 1).toList();
    final wallets = home.banks.where((b) => b.kind == 2).toList();
    final unknown = home.banks.where((b) => b.kind == 3).toList();
    Widget section(String title, Widget card, {Widget? action}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      // The action is 48 dp tall by itself, so the gap under the header goes.
      children: [MsgSectionHeader(title: title, trailing: action, padding: action == null ? const EdgeInsets.only(bottom: MsgSpace.sectionHeaderGap) : EdgeInsets.zero), card],
    );
    Widget banksCard(List<MoneyBank> list) => MsgGroup(
      // One row per account or card, a bank's own together. "Set bank" once per sender.
      children: [
        for (final b in list)
          for (final (i, a) in b.accounts.indexed)
            _AccountRow(b, a, key: ValueKey('${b.name}|${a.ending}'), soFar: soFar, setBank: i == 0 && b.header != null),
        // A sender with no account to show still needs its "Set bank".
        for (final b in list)
          if (b.accounts.isEmpty) _AccountRow(b, null, key: ValueKey(b.name), soFar: soFar, setBank: b.header != null),
      ],
    );
    // A part under the card, with the page's gap over it, so that it takes the gap along when it goes.
    Widget gapped(Widget child) => Padding(padding: const EdgeInsets.only(top: MsgSpace.screenMargin), child: child);
    // Every place is always there, so that each keeps its state and can animate out.
    final children = <Widget>[
      MsgReveal(child: soFar ? _Reading(home) : _MonthCard(home)),
      MsgReveal(
        child: home.upcoming.isEmpty
            ? null
            : gapped(section(
                'Upcoming',
                MsgReveal(
                  child: MsgGroup(
                    key: ValueKey([for (final d in home.upcoming) '${d.id} ${d.state} ${d.amount}'].join()),
                    children: [for (final d in home.upcoming) DueRow(d, onTap: () => showDueSheet(context, d))],
                  ),
                ),
                action: MsgSectionAction(label: 'See all', onTap: () => context.push('/money/upcoming')),
              )),
      ),
      MonthShift(
        month: home.month,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // While the messages are read, the banks stand under the progress with no heading (board TxParsing).
            if (banks.isNotEmpty) gapped(soFar ? banksCard(banks) : section('Accounts and cards', banksCard(banks))),
            if (wallets.isNotEmpty) gapped(section('Wallets and payment senders', banksCard(wallets))),
            if (unknown.isNotEmpty) gapped(section('Unknown senders', banksCard(unknown))),
          ],
        ),
      ),
      MsgReveal(
        child: home.notUnderstood == 0 && home.hidden == 0
            ? null
            : gapped(MsgGroup(
                children: [
                  if (home.notUnderstood > 0)
                    MsgListRow(
                      title: 'Not understood (${home.notUnderstood})',
                      trailing: const MsgChevron(),
                      onTap: () => context.push('/money/unread'),
                    ),
                  if (home.hidden > 0)
                    MsgListRow(
                      title: 'Hidden accounts (${home.hidden})',
                      trailing: const MsgChevron(),
                      onTap: () => context.push(Routes.hiddenMoney),
                    ),
                ],
              )),
      ),
      MsgReveal(child: soFar ? gapped(const _FromSms()) : null),
    ];
    final entrance = ref.watch(_entranceProvider);
    return page(
      Column(
        key: const ValueKey('content'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (i, c) in children.indexed) StaggeredEntrance(index: i, animate: entrance.fresh(), child: c)],
      ),
    );
  }
}

/// The banks of another month come from the side that month is on.
class MonthShift extends StatefulWidget {
  const MonthShift({super.key, required this.month, required this.child});
  final int month;
  final Widget child;

  @override
  State<MonthShift> createState() => _MonthShiftState();
}

class _MonthShiftState extends State<MonthShift> {
  var _direction = 1.0;

  @override
  void didUpdateWidget(MonthShift old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) _direction = widget.month > old.month ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) {
    final slide = MsgMotion.levelOf(context) == MotionLevel.expressive ? .08 : 0.0;
    final now = ValueKey(widget.month);
    return MsgReveal(
      transition: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          // The new month comes in from its side, the old one leaves by the other.
          position: Tween(begin: Offset(slide * _direction * (child.key == now ? 1 : -1), 0), end: Offset.zero).animate(a),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: now, child: widget.child),
    );
  }
}

class _FromSms extends StatelessWidget {
  const _FromSms();

  @override
  Widget build(BuildContext context) => Text(
    'From bank SMS',
    style: Theme.of(context).textTheme.labelMedium!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

class _MonthCard extends ConsumerWidget {
  const _MonthCard(this.home);
  final MoneyHome home;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final picked = await showMsgSheet<int>(
      context,
      builder: (context) => MsgBottomSheet(
        title: 'Month',
        child: MsgGroup(
          children: [
            for (final m in home.months)
              MsgListRow(
                title: monthName(m),
                selected: m == home.month,
                onTap: () => Navigator.of(context).pop(m),
              ),
          ],
        ),
      ),
    );
    if (picked != null) ref.read(moneyMonthProvider.notifier).state = picked;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return MsgCard(
      padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.xs, MsgSpace.lg, MsgSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                height: MsgSpace.tapTarget,
                child: InkWell(
                  onTap: () => _pick(context, ref),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 2,
                    children: [
                      MsgReveal(
                        axis: Axis.horizontal,
                        alignment: Alignment.centerLeft,
                        child: Text(key: ValueKey(home.month), monthName(home.month), style: theme.textTheme.titleSmall),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 18),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: MsgSpace.tapTarget,
                child: Semantics(
                  button: true,
                  label: 'From bank SMS. Why small payments may be missing',
                  excludeSemantics: true,
                  onTap: () => showWhySmall(context),
                  child: InkWell(
                    onTap: () => showWhySmall(context),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: MsgSpace.xs,
                      children: [
                        Text('From bank SMS', style: quiet),
                        Icon(Icons.info_outline_rounded, size: 16, color: quiet.color),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          )),
          // Another month's figures roll into place.
          MoneyTotalsBlock(home.totals),
        ],
      ),
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading(this.home);
  final MoneyHome home;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = home.readingDone ?? 0, total = home.readingTotal ?? 0;
    return MsgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: MsgSpace.md,
        children: [
          AnimatedValueText(
            value: done.toDouble(),
            text: 'Reading messages ${formatCount(done)} of ${formatCount(total)}',
            style: theme.textTheme.titleSmall,
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(end: total == 0 ? 0 : done / total),
            duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.reflow,
            curve: MsgMotion.curveEffects,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 4,
              trackGap: 0,
              stopIndicatorRadius: 0,
              borderRadius: MsgShape.fullR,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          MoneyTotalsBlock(home.totals, soFar: true),
        ],
      ),
    );
  }
}

/// One account or card: its bank and last digits, what kind it is, and its own month.
class _AccountRow extends StatelessWidget {
  const _AccountRow(this.bank, this.account, {super.key, required this.soFar, required this.setBank});
  final MoneyBank bank;
  final MoneyAccount? account;
  final bool soFar, setBank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final a = account;
    final ending = a?.ending;
    final title = a?.name ?? (ending == null ? bank.name : '${bank.name} $ending');
    final sub = soFar ? 'So far' : (ending == null ? 'Account not stated' : kindWord(a!.kind));
    final totals = a?.totals ?? bank.totals;
    // At large text the totals go under the name, so that neither squeezes the other.
    final large = MediaQuery.textScalerOf(context).scale(14) >= 18;
    final small = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    Widget line(String word, bool incoming) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$word ', style: small),
          TextSpan(
            text: sideText(totals, incoming),
            style: theme.textTheme.labelLarge!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
      textAlign: large ? TextAlign.start : TextAlign.end,
    );
    final figures = AnimatedSwitcher(
      duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
      child: totals.isEmpty
          ? Text('Nothing this month', style: small)
          : Column(
              key: ValueKey(outInText(totals)),
              crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: [line('Out', false), line('In', true)],
            ),
    );
    return Material(
      type: MaterialType.transparency,
      child: MsgInkWell(
press: PressKind.row,
        onTap: () => context.push(
          a == null
              ? Uri(path: '/money/bank', queryParameters: {'name': bank.name}).toString()
              : Uri(path: '/money/account', queryParameters: {'bank': bank.name, 'ending': ?ending}).toString(),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md),
            child: Row(
              spacing: MsgSpace.md,
              children: [
                BankMark(bank.name),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      Text(sub, style: small),
                      if (large) figures,
                      if (setBank)
                        TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                          onPressed: () => showSetBank(context, bank),
                          child: const Text('Set bank'),
                        ),
                    ],
                  ),
                ),
                if (!large) figures,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One upcoming payment: the day it is due, who, and how much.
class DueRow extends StatelessWidget {
  const DueRow(this.due, {super.key, this.onTap});
  final MoneyDue due;
  final VoidCallback? onTap;

  String get _sub => [
    if (due.autopay) 'Autopay',
    if (due.card && due.ending != null) 'Credit card XX${due.ending}',
    if (!due.card && due.ending != null) 'XX${due.ending}',
    if (due.minDue != null) 'Minimum ${moneyText(due.minDue!, due.currency)}',
    if (due.paid > 0 && due.state == 1) '${moneyText(due.paid, due.currency)} paid',
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final date = dayDate(due.dueDay);
    final past = due.state != 1;
    return Material(
      type: MaterialType.transparency,
      child: MsgInkWell(
press: PressKind.row,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 10),
          child: Row(
            spacing: MsgSpace.md,
            children: [
              if (past)
                MsgIconTile(icon: due.state == 2 ? Icons.check_circle_outline_rounded : Icons.help_outline_rounded, tone: MsgTone.primary)
              else
                Container(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: MsgShape.mediumR),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(weekdays[date.weekday - 1], style: theme.textTheme.labelSmall),
                      Text('${date.day}', style: theme.textTheme.titleMedium),
                    ],
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(due.payee, style: theme.textTheme.titleSmall),
                    if (past)
                      Text(
                        due.state == 2
                            ? (due.paidOnDay == null ? 'Marked as paid' : 'Paid on ${dayText(due.paidOnDay!)}')
                            : 'No payment message seen',
                        style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
                      )
                    else if (_sub.isNotEmpty)
                      Text(_sub, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              Text(
                moneyText(due.amount, due.currency),
                style: (past ? theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant) : theme.textTheme.titleSmall!)
                    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
