import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/money.g.dart';
import '../../core/theme/app_theme.dart';
import 'money_data.dart';
import 'money_format.dart';
import 'money_sheets.dart';

/// What a bank text says about money, tinted, on its bubble (board ChatBank). Nothing for other texts.
class MoneyChatLabel extends ConsumerWidget {
  const MoneyChatLabel(this.messageId, {super.key});
  final int messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(moneyLabelProvider(messageId)).valueOrNull;
    if (l == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final t = context.msg;
    final bg = l.incoming ? t.moneyInContainer : t.moneyOutContainer;
    final fg = l.incoming ? t.onMoneyInContainer : t.onMoneyOutContainer;
    final who = [
      switch (l.status) {
        MoneyStatus.failed => 'Failed',
        MoneyStatus.refund => l.merchant == null ? 'Refund' : 'Refund from ${l.merchant}',
        MoneyStatus.reversed => 'Reversal',
        _ => l.merchant ?? (l.incoming ? 'Received' : 'Paid'),
      },
      if (l.ending != null) 'XX${l.ending}',
    ].join(', ');
    return Material(
      color: bg,
      child: InkWell(
        onTap: () => showTxSheet(context, l.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, MsgSpace.md, 10),
          child: Row(
            spacing: 10,
            children: [
              Icon(l.incoming ? Icons.south_west_rounded : Icons.north_east_rounded, size: 20, color: fg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      signedMoney(l.amount, l.currency, l.incoming),
                      style: theme.textTheme.titleMedium!.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(who, style: theme.textTheme.bodySmall!.copyWith(color: fg)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
