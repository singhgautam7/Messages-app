import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_choice.dart';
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

/// Board Analytics' chart: each bar with its number above and its name below. More bars than
/// fit (the days of a month) scroll sideways, the newest first in view.
class _Bars extends StatelessWidget {
  const _Bars(this.bars, {required this.label});
  final List<(String, int)> bars;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final most = bars.fold(1, (m, b) => b.$2 > m ? b.$2 : m);
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final value = theme.textTheme.bodySmall!.copyWith(color: cs.onSurface);
    return Semantics(
      container: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, box) {
          // Room for "9 Jan" or a four figure count.
          final slot = (box.maxWidth / bars.length).clamp(28 * scale, box.maxWidth);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: SizedBox(
              width: slot * bars.length,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (name, n) in bars)
                    SizedBox(
                      key: ValueKey(name),
                      width: slot,
                      child: MergeSemantics(
                        child: Column(
                          spacing: MsgSpace.xs,
                          children: [
                            Text(formatCount(n), maxLines: 1, style: value),
                            AnimatedContainer(
                              duration: off ? Duration.zero : MsgMotion.reflow,
                              curve: MsgMotion.curveEffects,
                              width: 20,
                              height: 108 * n / most,
                              decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(6)),
                            ),
                            Text(name, maxLines: 1, softWrap: false, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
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

  /// What [_data] is about: the old chart stays until the new numbers are here.
  Period _shown = Period.month;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final period = _period;
    final from = period.from(ref.read(clockProvider)()).millisecondsSinceEpoch;
    final data = await ref.read(chatsApiProvider).analytics(from, period.bucket);
    if (mounted && period == _period) {
      setState(() {
        _data = data;
        _shown = period;
      });
    }
  }

  /// Every day of the month, the quiet ones too. Weeks and months as they come.
  List<(String, int)> _bars(Analytics data, DateTime now) {
    final counts = {for (final d in data.days) DateTime.fromMillisecondsSinceEpoch(d.startMs): d.count};
    if (_shown == Period.month) {
      final byDay = {for (final e in counts.entries) e.key.day: e.value};
      return [for (var d = 1; d <= now.day; d++) ('$d', byDay[d] ?? 0)];
    }
    final format = DateFormat(_shown == Period.year ? 'MMM' : 'd MMM');
    return [for (final e in counts.entries) (format.format(e.key), e.value)];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final level = MsgMotion.levelOf(context);
    final data = _data;
    final now = ref.watch(clockProvider)();
    final total = data?.days.fold(0, (sum, d) => sum + d.count) ?? 0;
    final most = data == null || data.chips.isEmpty ? 1 : data.chips.first.count;
    final span = switch (_shown) {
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
                MsgChoice<Period>(
                  options: [for (final p in Period.values) (p, p.label)],
                  selected: _period,
                  onChanged: (p) {
                    setState(() => _period = p);
                    _read();
                  },
                ),
                if (data != null && total == 0)
                  const MsgEmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'Nothing to count yet',
                    description: 'Messages you receive show here.',
                  )
                else if (data != null) ...[
                  StaggeredEntrance(
                    index: 0,
                    child: MsgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.md,
                      children: [
                        // The count goes under the title only when it can't sit beside it.
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: MsgSpace.sm,
                          children: [
                            Text('Messages each ${_shown.bucket}', style: head),
                            AnimatedValueText(value: total.toDouble(), text: '${formatCount(total)} $span', style: quiet),
                          ],
                        ),
                        _Bars(_bars(data, now), label: 'Messages each ${_shown.bucket}'),
                      ],
                    ),
                  ),
                  ),
                  StaggeredEntrance(
                    index: 1,
                    child: MsgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.md,
                      children: [
                        Text('By category', style: head),
                        for (final c in data.chips)
                          Row(
                            key: ValueKey(c.chip),
                            spacing: 10,
                            children: [
                              SizedBox(width: 96, child: Text(chipLabels[c.chip]!, style: theme.textTheme.bodyMedium)),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: MsgShape.fullR,
                                  child: ColoredBox(
                                    color: cs.surfaceContainerHighest,
                                    // Draws in on first view and moves with the period.
                                    child: TweenAnimationBuilder<double>(
                                      tween: Tween(
                                        begin: level == MotionLevel.expressive ? 0 : null,
                                        end: (c.count / most).clamp(0.02, 1).toDouble(),
                                      ),
                                      duration: level == MotionLevel.off ? Duration.zero : MsgMotion.reflow,
                                      curve: MsgMotion.curveEffects,
                                      builder: (context, v, _) => FractionallySizedBox(
                                        alignment: AlignmentDirectional.centerStart,
                                        widthFactor: v,
                                        child: ColoredBox(color: cs.primary, child: const SizedBox(height: 12)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 40,
                                child: AnimatedValueText(
                                  value: c.count.toDouble(),
                                  text: formatCount(c.count),
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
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
                                  AnimatedValueText(
                                    value: n.toDouble(),
                                    text: formatCount(n),
                                    style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700),
                                  ),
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
