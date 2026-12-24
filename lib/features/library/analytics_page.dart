import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/format/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bar_chart.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/settings_section.dart';
import '../home/chip_bar.dart' show chipLabels;
import '../home/home_providers.dart' show clockProvider;
import 'lists.dart';
import 'page.dart';

enum Period {
  month('This month', 'day'),
  quarter('3 months', 'week'),
  year('Year', 'month');

  const Period(this.label, this.bucket);
  final String label;
  final String bucket;

  /// Its first day.
  DateTime from(DateTime now) => switch (this) {
    Period.month => DateTime(now.year, now.month),
    Period.quarter => DateTime(now.year, now.month - 2),
    Period.year => DateTime(now.year),
  };
}

/// Board Analytics: messages only.
class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  Period _period = Period.month;
  Analytics? _data;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final period = _period;
    final from = period.from(ref.read(clockProvider)()).millisecondsSinceEpoch;
    final data = await ref.read(chatsApiProvider).analytics(from, period.bucket);
    if (mounted && period == _period) setState(() => _data = data);
  }

  /// Every day of the month, the quiet ones too. Weeks and months as they come.
  List<MsgBar> _bars(Analytics data, DateTime now) {
    final counts = {for (final d in data.days) DateTime.fromMillisecondsSinceEpoch(d.startMs): d.count};
    if (_period == Period.month) {
      final byDay = {for (final e in counts.entries) e.key.day: e.value};
      return [for (var d = 1; d <= now.day; d++) MsgBar('$d', [(byDay[d] ?? 0).toDouble()])];
    }
    final format = DateFormat(_period == Period.year ? 'MMM' : 'd MMM');
    return [for (final e in counts.entries) MsgBar(format.format(e.key), [e.value.toDouble()])];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final data = _data;
    final now = ref.watch(clockProvider)();
    final total = data?.days.fold(0, (sum, d) => sum + d.count) ?? 0;
    final most = data == null || data.chips.isEmpty ? 1 : data.chips.first.count;
    final span = switch (_period) {
      Period.month => 'in ${DateFormat('MMMM').format(now)} so far',
      Period.quarter => 'in 3 months',
      Period.year => 'in ${now.year} so far',
    };
    final head = theme.textTheme.titleMedium!.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
    final quiet = theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);

    return LibraryScaffold(
      header: const MsgAppBar(showBack: true, title: 'Analytics'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.xl - MsgSpace.xs,
              children: [
                Wrap(
                  spacing: MsgSpace.sm,
                  children: [
                    for (final p in Period.values)
                      MsgChip(
                        label: p.label,
                        selected: p == _period,
                        showCheck: false,
                        onTap: () {
                          setState(() {
                            _period = p;
                            _data = null;
                          });
                          _read();
                        },
                      ),
                  ],
                ),
                if (data != null && total == 0)
                  const MsgEmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'Nothing to count yet',
                    description: 'Messages you receive show here.',
                  )
                else if (data != null) ...[
                  MsgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.md,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Messages each ${_period.bucket}', style: head),
                            Text('${formatCount(total)} $span', style: quiet),
                          ],
                        ),
                        Semantics(
                          label: 'Messages each ${_period.bucket}',
                          child: MsgBarChart(
                            bars: _bars(data, now),
                            colors: [cs.primary],
                            formatAxis: (v) => formatCount(v.round()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  MsgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.md,
                      children: [
                        Text('By chip', style: head),
                        for (final c in data.chips)
                          Row(
                            spacing: 10,
                            children: [
                              SizedBox(width: 96, child: Text(chipLabels[c.chip]!, style: theme.textTheme.bodyMedium)),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: MsgShape.fullR,
                                  child: ColoredBox(
                                    color: cs.surfaceContainerHighest,
                                    child: FractionallySizedBox(
                                      alignment: AlignmentDirectional.centerStart,
                                      widthFactor: (c.count / most).clamp(0.02, 1),
                                      child: ColoredBox(color: cs.primary, child: const SizedBox(height: 12)),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 40,
                                child: Text(
                                  formatCount(c.count),
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.sm,
                      children: [
                        for (final (n, label) in [
                          (data.codes, data.codes == 1 ? 'code received' : 'codes received'),
                          (data.parcels, data.parcels == 1 ? 'parcel received' : 'parcels received'),
                          (data.late, data.late == 1 ? 'parcel late' : 'parcels late'),
                        ])
                          Expanded(
                            child: MsgCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(formatCount(n), style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
                                  Text(label, style: quiet),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SettingsSectionLabel(label: 'Top senders'),
                      SettingsCard(
                        children: [
                          for (final (i, s) in data.top.indexed) ...[
                            if (i > 0) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
                            MsgListRow(
                              leading: senderAvatar(ref, s),
                              title: s.title,
                              subtitle: s.count == 1 ? '1 message' : '${formatCount(s.count)} messages',
                              trailing: const Icon(Icons.chevron_right_rounded),
                              minHeight: 64,
                              onTap: () => context.push(Routes.chat(s.chatId)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
