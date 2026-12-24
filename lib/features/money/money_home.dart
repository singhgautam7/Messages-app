import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/money.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_skeleton.dart';
import 'money_data.dart';
import 'money_format.dart';
import 'money_sheets.dart';
import 'money_widgets.dart';

/// "Group by bank", at the top of the Transactions chip.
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
        label: 'Group by bank. Shows banks and transactions instead of chats',
        excludeSemantics: true,
        onTap: () => flip(!on),
        child: InkWell(
          onTap: () => flip(!on),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              spacing: MsgSpace.md,
              children: [
                Icon(Icons.account_balance_rounded, color: theme.colorScheme.onSurfaceVariant),
                Expanded(child: Text('Group by bank', style: theme.textTheme.titleMedium)),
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
class MoneyHomeSliver extends ConsumerWidget {
  const MoneyHomeSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(moneyHomeProvider);
    final home = async.valueOrNull;
    if (home == null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
          child: async.hasError
              ? const Text('Could not read your bank messages.')
              : const Column(spacing: MsgSpace.md, children: [MsgSkeleton(height: 120), MsgSkeleton(height: 72), MsgSkeleton(height: 72)]),
        ),
      );
    }
    if (home.empty && home.hidden == 0 && home.readingTotal == null) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: MsgEmptyState(
          icon: Icons.account_balance_rounded,
          title: 'No bank messages found yet',
          description: 'When your bank texts you, its accounts show here.',
          actionLabel: 'Show messages',
          onAction: () => ref.read(moneyGroupProvider.notifier).set(false),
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
      children: [for (final b in list) _BankRow(b, key: ValueKey('${home.month} ${b.name}'), soFar: soFar)],
    );
    final children = <Widget>[
      if (soFar) _Reading(home) else _MonthCard(home),
      if (home.upcoming.isNotEmpty)
        section(
          'Upcoming',
          MsgGroup(children: [for (final d in home.upcoming) DueRow(d, onTap: () => showDueSheet(context, d))]),
          action: MsgSectionAction(label: 'See all', onTap: () => context.push('/money/upcoming')),
        ),
      if (banks.isNotEmpty) section('Banks', banksCard(banks)),
      if (wallets.isNotEmpty) section('Wallets and payment senders', banksCard(wallets)),
      if (unknown.isNotEmpty) section('Unknown senders', banksCard(unknown)),
      if (home.notUnderstood > 0 || home.hidden > 0)
        MsgGroup(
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
        ),
      if (soFar) const _FromSms(),
    ];
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.md),
      sliver: SliverList.separated(
        itemCount: children.length,
        itemBuilder: (_, i) => children[i],
        separatorBuilder: (_, _) => const SizedBox(height: MsgSpace.screenMargin),
      ),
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
          Wrap(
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
                      Text(monthName(home.month), style: theme.textTheme.titleSmall),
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
          ),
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
          Text('Reading messages ${formatCount(done)} of ${formatCount(total)}', style: theme.textTheme.titleSmall),
          LinearProgressIndicator(
            value: total == 0 ? 0 : done / total,
            minHeight: 4,
            borderRadius: MsgShape.fullR,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
          MoneyTotalsBlock(home.totals, soFar: true),
        ],
      ),
    );
  }
}

class _BankRow extends StatelessWidget {
  const _BankRow(this.bank, {super.key, required this.soFar});
  final MoneyBank bank;
  final bool soFar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final endings = [for (final a in bank.accounts) if (a.ending != null) 'XX${a.ending}'];
    final sub = soFar
        ? 'So far'
        : endings.isEmpty
        ? 'Account not stated'
        : [...endings.take(3), if (endings.length > 3) '+${endings.length - 3}'].join(', ');
    final small = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    Widget line(String word, bool incoming) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$word ', style: small),
          TextSpan(
            text: sideText(bank.totals, incoming),
            style: theme.textTheme.labelLarge!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
      textAlign: TextAlign.end,
    );
    return Material(
      type: MaterialType.transparency,
      child: MsgInkWell(
press: PressKind.row,
        onTap: () => context.push(Uri(path: '/money/bank', queryParameters: {'name': bank.name}).toString()),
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
                      Text(bank.name, style: theme.textTheme.titleMedium),
                      Text(sub, style: small),
                      if (bank.header != null)
                        TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                          onPressed: () => showSetBank(context, bank),
                          child: const Text('Set bank'),
                        ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                  child: bank.totals.isEmpty
                      ? Text('Nothing this month', style: small)
                      : Column(
                          key: ValueKey(outInText(bank.totals)),
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [line('Out', false), line('In', true)],
                        ),
                ),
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
                MsgIconTile(icon: due.state == 2 ? Icons.check_rounded : Icons.help_outline_rounded, tone: MsgTone.primary)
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
                style: theme.textTheme.titleSmall!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
