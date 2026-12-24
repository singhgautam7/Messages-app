import '../../core/motion/motion.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';

import '../../core/channel/money.g.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/msg_list.dart';
import 'money_format.dart';

/// "Out ₹28,689" over the big figure, with the arrow that goes with the colour.
class MoneySide extends StatelessWidget {
  const MoneySide({super.key, required this.incoming, required this.value, required this.text, this.soFar = false});
  final bool incoming, soFar;
  final int value;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = incoming ? context.msg.moneyIn : context.msg.moneyOut;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: MsgSpace.xs,
          children: [
            Icon(incoming ? Icons.south_west_rounded : Icons.north_east_rounded, size: 14, color: color),
            Text(
              '${incoming ? 'In' : 'Out'}${soFar ? ' so far' : ''}',
              style: theme.textTheme.labelMedium!.copyWith(color: color),
            ),
          ],
        ),
        AnimatedValueText(
          value: value.toDouble(),
          text: text,
          style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

/// Out and In, one pair per currency. Currencies are never added up.
class MoneyTotalsBlock extends StatelessWidget {
  const MoneyTotalsBlock(this.totals, {super.key, this.soFar = false});
  final List<MoneyTotals> totals;
  final bool soFar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: MsgSpace.sm,
    children: [
      for (final t in totals.isEmpty ? [MoneyTotals(currency: 'INR', out: 0, inn: 0)] : totals)
        Wrap(
          spacing: MsgSpace.xl,
          runSpacing: MsgSpace.sm,
          children: [
            MoneySide(incoming: false, value: t.out, text: moneyText(t.out, t.currency), soFar: soFar),
            MoneySide(incoming: true, value: t.inn, text: moneyText(t.inn, t.currency), soFar: soFar),
          ],
        ),
    ],
  );
}

/// "Out ₹3,690, In ₹85,799".
String outInText(List<MoneyTotals> t) => 'Out ${sideText(t, false)}, In ${sideText(t, true)}';

/// The month header over a card of rows.
class MoneyMonthHeader extends StatelessWidget {
  const MoneyMonthHeader(this.month, this.totals, {super.key});
  final int month;
  final List<MoneyTotals> totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.xs, 0, MsgSpace.xs, MsgSpace.sm),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: MsgSpace.sm,
        children: [
          Semantics(header: true, child: Text(monthName(month), style: theme.textTheme.titleMedium)),
          Text(outInText(totals), style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// One transaction: arrow tile, who, when and labels, the signed amount. Grey when not counted.
class MoneyRowTile extends StatelessWidget {
  const MoneyRowTile(this.row, {super.key, this.onTap, this.cards = const {}, this.h24 = false, this.picked});

  /// Ticked or not while rows are being chosen. Null otherwise.
  final bool? picked;
  final MoneyRow row;
  final VoidCallback? onTap;
  /// Endings that are cards, named on their rows.
  final Set<String> cards;
  final bool h24;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final grey = greyed(row);
    final when = [
      row.means == null ? dayText(row.day) : dayTimeText(row.day, row.timeMs, h24: h24),
      ?row.means,
      if (row.means == null && cards.contains(row.ending)) 'card XX${row.ending}',
    ].join(', ');
    final color = grey ? cs.onSurfaceVariant : cs.onSurface;
    final strong = theme.textTheme.titleMedium!.copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()]);
    final labels = rowLabels(row);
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
              if (picked != null)
                Semantics(
                  checked: picked,
                  child: Icon(picked! ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: cs.primary),
                ),
              Semantics(
                label: row.incoming ? 'In' : 'Out',
                child: MsgIconTile(
                  icon: row.incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
                  tone: grey ? MsgTone.neutral : (row.incoming ? MsgTone.moneyIn : MsgTone.moneyOut),
                  color: grey ? cs.surfaceContainerHighest : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(rowTitle(row), style: strong, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Text(when, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
                        for (final l in labels) MoneyPill(l),
                      ],
                    ),
                  ],
                ),
              ),
              Text(signedMoney(row.amount, row.currency, row.incoming), style: strong),
            ],
          ),
        ),
      ),
    );
  }
}

class MoneyPill extends StatelessWidget {
  const MoneyPill(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm, vertical: 1),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(MsgShape.small)),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: cs.onSurface)),
    );
  }
}

/// A grouped card whose rows are built only when scrolled to.
class MoneyCardSliver extends StatelessWidget {
  const MoneyCardSliver({super.key, required this.count, required this.builder});
  final int count;
  final Widget Function(BuildContext, int) builder;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedSliver(
      decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: MsgShape.cardR, border: Border.all(color: cs.outlineVariant)),
      sliver: SliverList.separated(
        itemCount: count,
        itemBuilder: builder,
        separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: cs.outlineVariant),
      ),
    );
  }
}

/// The square mark of a bank: its first letter.
class BankMark extends StatelessWidget {
  const BankMark(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    final n = name.codeUnits.fold(0, (a, b) => a + b) % 5;
    final (bg, fg) = switch (n) {
      0 => (t.av1, t.onAv1),
      1 => (t.av2, t.onAv2),
      2 => (t.av3, t.onAv3),
      3 => (t.av4, t.onAv4),
      _ => (t.av5, t.onAv5),
    };
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: MsgShape.mediumR),
        child: Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(), style: Theme.of(context).textTheme.labelLarge!.copyWith(color: fg)),
      ),
    );
  }
}
