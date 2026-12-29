import 'dart:math' as math;

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/settings_section.dart';
import '../home/chat_tile.dart' show largeText;
import '../home/chip_bar.dart' show chipLabels;
import '../home/home_providers.dart' show clockProvider;
import 'lists.dart';
import 'page.dart';

enum Period {
  month('This month', 'day', 1),
  quarter('3 months', 'week', 3),
  year('Year', 'month', 12);

  const Period(this.label, this.bucket, this._step);
  final String label;
  final String bucket;

  /// Months back to the period before.
  final int _step;

  /// Its first day.
  DateTime from(DateTime now) => switch (this) {
    Period.month => DateTime(now.year, now.month),
    Period.quarter => DateTime(now.year, now.month - 2),
    Period.year => DateTime(now.year),
  };

  /// The same number of days of the period before, to compare with this one so far. A day that
  /// month lacks (31 February) ends at the month's end.
  (DateTime, DateTime) previous(DateTime now) {
    final start = from(now);
    final end = DateTime(now.year, now.month - _step + 1);
    final same = DateTime(now.year, now.month - _step, now.day, now.hour, now.minute);
    return (DateTime(start.year, start.month - _step), same.isBefore(end) ? same : end);
  }

  /// What [previous] covers, in words.
  String before(DateTime now) => switch (this) {
    Period.month => DateFormat('MMMM').format(DateTime(now.year, now.month - 1)),
    Period.quarter => 'the 3 months before',
    Period.year => '${now.year - 1}',
  };
}

/// How [received] compares with [previous], the count of [Period.previous].
(IconData, String) comparison(int received, int previous, String before) {
  if (previous == 0) {
    return (received == 0 ? Icons.trending_flat_rounded : Icons.arrow_upward_rounded, 'None in the same days of $before');
  }
  final of = before.startsWith('the ') ? 'of' : 'in';
  if (received == previous) return (Icons.trending_flat_rounded, 'As many as in the same days $of $before');
  final percent = math.max(1, ((received - previous).abs() * 100 / previous).round());
  return received > previous
      ? (Icons.arrow_upward_rounded, '$percent% more than the same days $of $before')
      : (Icons.arrow_downward_rounded, '$percent% fewer than the same days $of $before');
}

/// "12 AM" or "00:00".
String hourLabel(int hour, {required bool h24}) =>
    h24 ? '${'$hour'.padLeft(2, '0')}:00' : '${hour % 12 == 0 ? 12 : hour % 12} ${hour % 24 < 12 ? 'AM' : 'PM'}';

/// The hour from [hour]: "between 10 and 11 AM".
String _hourSpan(int hour, {required bool h24}) {
  final next = (hour + 1) % 24;
  var first = hourLabel(hour, h24: h24);
  // One AM or PM says both.
  if (!h24 && (hour < 12) == (next < 12)) first = first.split(' ').first;
  return 'between $first and ${hourLabel(next, h24: h24)}';
}

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

int _peak(List<int> counts) => counts.indexOf(counts.reduce(math.max));

/// The busiest hour and weekday, in words.
String busiest(List<int> hours, List<int> weekdays, {required bool h24}) =>
    'Most arrive ${_hourSpan(_peak(hours), h24: h24)}, and on ${_weekdays[_peak(weekdays)]}s';

TextStyle _head(ThemeData t) => t.textTheme.titleMedium!.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
TextStyle _quiet(ThemeData t) => t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant);

/// One bar of [_Bars]. [caption] goes under it, [spoken] is what a screen reader says.
typedef _Bar = ({String id, String? caption, String spoken, int count});

/// Board Analytics' chart: each bar with its number above and its name below. With [fit] they all
/// share the width; else more bars than fit (the days of a month) scroll sideways, the newest first
/// in view. With a [peak] the other bars step back.
class _Bars extends StatelessWidget {
  const _Bars(this.bars, {required this.label, this.numbers = true, this.fit = false, this.peak, this.height = 108});
  final List<_Bar> bars;
  final String label;
  final bool numbers;
  final bool fit;
  final int? peak;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final most = bars.fold(1, (m, b) => math.max(m, b.count));
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final value = theme.textTheme.bodySmall!.copyWith(color: cs.onSurface);
    Widget words(String text, TextStyle? style) {
      final t = Text(text, maxLines: 1, softWrap: false, style: style);
      return fit ? FittedBox(fit: BoxFit.scaleDown, child: t) : t;
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, box) {
          // Room for "9 Jan" or a four figure count.
          final slot = fit ? box.maxWidth / bars.length : (box.maxWidth / bars.length).clamp(28 * scale, box.maxWidth);
          final row = Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, b) in bars.indexed)
                SizedBox(
                  key: ValueKey(b.id),
                  width: slot,
                  child: Semantics(
                    label: b.spoken,
                    excludeSemantics: true,
                    child: Column(
                      spacing: MsgSpace.xs,
                      children: [
                        if (numbers) words(formatCount(b.count), value),
                        AnimatedContainer(
                          duration: off ? Duration.zero : MsgMotion.reflow,
                          curve: MsgMotion.curveEffects,
                          width: math.min(20, slot * 0.7),
                          // A sliver for none, so that the hours read as a row.
                          height: math.max(numbers ? 0 : 2, height * b.count / most),
                          decoration: BoxDecoration(
                            color: peak == null || peak == i ? cs.primary : cs.primary.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        if (b.caption != null) words(b.caption!, theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
            ],
          );
          if (fit) return row;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: SizedBox(width: slot * bars.length, child: row),
          );
        },
      ),
    );
  }
}

/// The category and SIM the numbers are for; null is all of them.
typedef _Filter = ({Period period, Chip? chip, int? sim});

/// The two filters under the period choice. A set one shows its value and is cleared by a tap.
class _Filters extends StatelessWidget {
  const _Filters({required this.filter, required this.twoSims, required this.onChip, required this.onSim});
  final _Filter filter;
  final bool twoSims;
  final ValueChanged<Chip?> onChip;
  final ValueChanged<int?> onSim;

  Future<void> _pick<T>(BuildContext context, String title, List<(T, String)> options, ValueChanged<T> onPicked) async {
    final picked = await showMsgSheet<(T,)>(
      context,
      builder: (sheet) => MsgBottomSheet(
        title: title,
        child: Wrap(
          spacing: MsgSpace.sm,
          children: [
            for (final (value, label) in options)
              MsgChip(label: label, showCheck: false, onTap: () => Navigator.of(sheet).pop((value,))),
          ],
        ),
      ),
    );
    if (picked != null) onPicked(picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    final chip = filter.chip;
    final sim = filter.sim;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      child: Row(
        spacing: MsgSpace.sm,
        children: [
          MsgChip(
            label: chip == null ? 'All categories' : chipLabels[chip]!,
            selected: chip != null,
            showCheck: false,
            dropdown: chip == null,
            trailing: chip == null ? null : Icons.close_rounded,
            semanticLabel: chip == null ? null : 'Clear category ${chipLabels[chip]}',
            onTap: chip != null
                ? () => onChip(null)
                : () => _pick<Chip>(context, 'Category', [
                    for (final c in chipLabels.keys)
                      if (c != Chip.all) (c, chipLabels[c]!),
                  ], onChip),
          ),
          if (twoSims || sim != null)
            MsgChip(
              label: sim == null ? 'Both SIMs' : 'SIM $sim',
              selected: sim != null,
              showCheck: false,
              dropdown: sim == null,
              trailing: sim == null ? null : Icons.close_rounded,
              semanticLabel: sim == null ? null : 'Clear SIM $sim',
              onTap: sim != null ? () => onSim(null) : () => _pick<int>(context, 'SIM', const [(1, 'SIM 1'), (2, 'SIM 2')], onSim),
            ),
        ],
      ),
    );
  }
}

/// A figure with its words under it.
class _Figure extends StatelessWidget {
  const _Figure(this.value, this.text, this.label);
  final double value;
  final String text;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedValueText(value: value, text: text, style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
          Text(label, style: _quiet(theme)),
        ],
      ),
    );
  }
}

/// Equal columns, each row as high as its tallest.
class _Grid extends StatelessWidget {
  const _Grid(this.children, {required this.columns});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MsgSpace.sm,
    children: [
      for (var i = 0; i < children.length; i += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.sm,
            children: [for (final c in children.skip(i).take(columns)) Expanded(child: c)],
          ),
        ),
    ],
  );
}

/// Messages received, against the period before.
class _Summary extends StatelessWidget {
  const _Summary({required this.data, required this.period, required this.now});
  final Analytics data;
  final Period period;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final span = switch (period) {
      Period.month => 'in ${DateFormat('MMMM').format(now)} so far',
      Period.quarter => 'in 3 months',
      Period.year => 'in ${now.year} so far',
    };
    // Calendar days, so that a clock change can't lose one.
    final days =
        DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(period.from(now).year, period.from(now).month)).inDays + 1;
    final a = data.received / days;
    final average = a > 0 && a < 10 ? a.toStringAsFixed(1) : formatCount(a.round());
    final previous = data.previous;
    final versus = previous == null ? null : comparison(data.received, previous, period.before(now));
    final figures = [
      _Figure(a, average, 'a day on average'),
      _Figure(data.sent.toDouble(), formatCount(data.sent), 'sent'),
      _Figure(data.unread.toDouble(), formatCount(data.unread), 'unread'),
    ];
    return MsgCard(
      hero: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedValueText(
                  value: data.received.toDouble(),
                  text: formatCount(data.received),
                  style: theme.textTheme.displaySmall!.copyWith(fontWeight: FontWeight.w700),
                ),
                Text('${data.received == 1 ? 'message' : 'messages'} received $span', style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          if (versus != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MsgSpace.sm,
              children: [
                ExcludeSemantics(child: Icon(versus.$1, size: 18, color: theme.colorScheme.onSurfaceVariant)),
                Expanded(child: Text(versus.$2, style: _quiet(theme))),
              ],
            ),
          Divider(height: 1, thickness: 1, color: theme.colorScheme.outlineVariant),
          // One under the other when the text is too large for three side by side.
          if (largeText(context))
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: MsgSpace.sm, children: figures)
          else
            _Grid(figures, columns: 3),
        ],
      ),
    );
  }
}

/// A count per category; a tap narrows the page to one, a second tap takes that off.
class _Categories extends StatelessWidget {
  const _Categories({required this.chips, required this.selected, required this.onTap});
  final List<ChipTotal> chips;
  final Chip? selected;
  final ValueChanged<Chip?> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final level = MsgMotion.levelOf(context);
    final large = largeText(context);
    final rows = [
      ...chips,
      // The chosen one stays in sight with nothing in it.
      if (selected != null && !chips.any((c) => c.chip == selected)) ChipTotal(chip: selected!, count: 0),
    ];
    final most = rows.fold(1, (m, c) => math.max(m, c.count));
    // One width for all, so that the bars end together: room for the longest count on one line.
    final countWidth = math.max(40.0, MediaQuery.textScalerOf(context).scale(10) * formatCount(most).length);
    Widget bar(ChipTotal c, bool quiet) => ClipRRect(
      borderRadius: MsgShape.fullR,
      child: ColoredBox(
        color: cs.surfaceContainerHighest,
        // Draws in on first view and moves with the period.
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            begin: level == MotionLevel.expressive ? 0 : null,
            end: c.count == 0 ? 0 : (c.count / most).clamp(0.02, 1).toDouble(),
          ),
          duration: level == MotionLevel.off ? Duration.zero : MsgMotion.reflow,
          curve: MsgMotion.curveEffects,
          builder: (context, v, _) => FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: v,
            child: ColoredBox(color: quiet ? cs.primary.withValues(alpha: 0.45) : cs.primary, child: const SizedBox(height: 12)),
          ),
        ),
      ),
    );
    return MsgCard(
      // The rows bring their own side padding, for the chosen one's fill.
      padding: const EdgeInsets.fromLTRB(MsgSpace.sm, MsgSpace.cardPadding, MsgSpace.sm, MsgSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.sm, 0, MsgSpace.sm, MsgSpace.xs),
            child: Text('By category', style: _head(theme)),
          ),
          for (final c in rows)
            Builder(
              key: ValueKey(c.chip),
              builder: (context) {
                final on = c.chip == selected;
                final name = Text(
                  chipLabels[c.chip]!,
                  style: on ? theme.textTheme.labelLarge : theme.textTheme.bodyMedium,
                );
                final count = AnimatedValueText(
                  value: c.count.toDouble(),
                  text: formatCount(c.count),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelLarge,
                );
                return Semantics(
                  button: true,
                  selected: on,
                  child: MergeSemantics(
                    child: Material(
                      color: on ? cs.secondaryContainer : cs.secondaryContainer.withValues(alpha: 0),
                      borderRadius: MsgShape.mediumR,
                      clipBehavior: Clip.antiAlias,
                      child: MsgInkWell(
                        onTap: () => onTap(on ? null : c.chip),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm, vertical: MsgSpace.xs),
                            child: large
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    spacing: MsgSpace.xs,
                                    children: [
                                      Row(children: [Expanded(child: name), count]),
                                      bar(c, selected != null && !on),
                                    ],
                                  )
                                : Row(
                                    spacing: 10,
                                    children: [
                                      SizedBox(width: MediaQuery.textScalerOf(context).scale(96), child: name),
                                      Expanded(child: bar(c, selected != null && !on)),
                                      SizedBox(width: countWidth, child: count),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// When messages arrive, by hour and by weekday.
class _Busiest extends StatelessWidget {
  const _Busiest({required this.hours, required this.weekdays, required this.h24});
  final List<int> hours;
  final List<int> weekdays;
  final bool h24;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String messages(int n) => n == 1 ? '1 message' : '${formatCount(n)} messages';
    return MsgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          Text('Busiest times', style: _head(theme)),
          Text(busiest(hours, weekdays, h24: h24), style: theme.textTheme.bodyMedium),
          _Bars(
            [
              for (final (h, n) in hours.indexed)
                (id: 'h$h', caption: null, spoken: '${hourLabel(h, h24: h24)}, ${messages(n)}', count: n),
            ],
            label: 'Messages by hour of the day',
            numbers: false,
            fit: true,
            peak: _peak(hours),
            height: 72,
          ),
          // A quarter each, so every label starts under its first bar.
          ExcludeSemantics(
            child: Row(
              children: [
                // Half as many when the text is large, so that they don't touch.
                for (final h in largeText(context) ? const [0, 12] : const [0, 6, 12, 18])
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(hourLabel(h, h24: h24), maxLines: 1, style: _quiet(theme)),
                    ),
                  ),
              ],
            ),
          ),
          _Bars(
            [
              for (final (d, n) in weekdays.indexed)
                (id: 'd$d', caption: _weekdays[d].substring(0, largeText(context) ? 1 : 3), spoken: '${_weekdays[d]}, ${messages(n)}', count: n),
            ],
            label: 'Messages by day of the week',
            fit: true,
            peak: _peak(weekdays),
            height: 72,
          ),
        ],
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
  _Filter _filter = (period: Period.month, chip: null, sim: null);
  Analytics? _data;

  /// What [_data] is about: the old numbers stay until the new ones are here.
  late _Filter _shown = _filter;
  var _ask = 0;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final ask = ++_ask;
    final filter = _filter;
    final now = ref.read(clockProvider)();
    final (previousFrom, previousTo) = filter.period.previous(now);
    try {
      final data = await ref.read(chatsApiProvider).analytics(
        filter.period.from(now).millisecondsSinceEpoch,
        filter.period.bucket,
        previousFrom.millisecondsSinceEpoch,
        previousTo.millisecondsSinceEpoch,
        filter.chip,
        filter.sim,
      );
      if (!mounted || ask != _ask) return;
      setState(() {
        _data = data;
        _shown = filter;
        _failed = false;
      });
    } catch (_) {
      // What is on screen stays.
      if (mounted && ask == _ask) setState(() => _failed = _data == null);
    }
  }

  void _set(_Filter filter) {
    setState(() => _filter = filter);
    _read();
  }

  void _setChip(Chip? chip) => _set((period: _filter.period, chip: chip, sim: _filter.sim));
  void _setSim(int? sim) => _set((period: _filter.period, chip: _filter.chip, sim: sim));

  /// Every day of the month, the quiet ones too. Weeks and months as they come.
  List<_Bar> _days(Analytics data, DateTime now) {
    _Bar bar(String id, String name, int n) => (id: id, caption: name, spoken: '$name, ${formatCount(n)}', count: n);
    DateTime start(DayCount d) => DateTime.fromMillisecondsSinceEpoch(d.startMs);
    if (_shown.period == Period.month) {
      final byDay = {for (final d in data.days) start(d).day: d.count};
      return [for (var d = 1; d <= now.day; d++) bar('$d', '$d', byDay[d] ?? 0)];
    }
    final format = DateFormat(_shown.period == Period.year ? 'MMM' : 'd MMM');
    return [for (final d in data.days) bar('${d.startMs}', format.format(start(d)), d.count)];
  }

  List<Widget> _sections(BuildContext context, Analytics data) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final now = ref.watch(clockProvider)();
    final format = ref.watch(settingProvider('ui.timeFormat'));
    final h24 = format == 'h24' || (format == 'system' && MediaQuery.alwaysUse24HourFormatOf(context));
    final chip = _shown.chip;
    final filtered = chip != null || _shown.sim != null;
    if (data.received == 0 && data.sent == 0) {
      return [
        filtered
            ? MsgEmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'Nothing here',
                description: 'No messages for this filter.',
                actionLabel: 'Clear filters',
                actionIcon: Icons.close_rounded,
                onAction: () => _set((period: _filter.period, chip: null, sim: null)),
              )
            : const MsgEmptyState(
                icon: Icons.bar_chart_rounded,
                title: 'Nothing to count yet',
                description: 'Messages you receive show here.',
              ),
      ];
    }
    // Parcels are not counted by category or SIM, so another filter leaves them out.
    final parcels = _shown.sim == null && (chip == null || chip == Chip.delivery);
    final tiles = [
      for (final (n, one, many, show) in [
        (data.codes, 'code received', 'codes received', !filtered || data.codes > 0),
        (data.parcels, 'parcel received', 'parcels received', parcels),
        (data.late, 'parcel late', 'parcels late', parcels),
        (data.scams, 'scam warning', 'scam warnings', data.scams > 0),
        (data.media, 'picture message', 'picture messages', data.media > 0),
      ])
        if (show) MsgCard(key: ValueKey(many), child: _Figure(n.toDouble(), formatCount(n), n == 1 ? one : many)),
    ];
    return [
      _Summary(data: data, period: _shown.period, now: now),
      MsgCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.md,
          children: [
            Text('Messages each ${_shown.period.bucket}', style: _head(theme)),
            _Bars(_days(data, now), label: 'Messages each ${_shown.period.bucket}'),
          ],
        ),
      ),
      _Categories(chips: data.chips, selected: _filter.chip, onTap: _setChip),
      if (data.received >= 10) _Busiest(hours: data.hours, weekdays: data.weekdays, h24: h24),
      if (tiles.isNotEmpty) _Grid(tiles, columns: tiles.length == 2 || tiles.length == 4 || largeText(context) ? 2 : 3),
      if (data.top.isNotEmpty)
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final twoSims = ref.watch(statusProvider.select((s) => (s.valueOrNull?.sims ?? 1) > 1));
    const gap = MsgSpace.xl - MsgSpace.xs;
    const margin = EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin);
    return LibraryScaffold(
      header: const MsgAppBar(showBack: true, title: 'Analytics'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.sm,
            children: [
              Padding(
                padding: margin,
                child: MsgChoice<Period>(
                  options: [for (final p in Period.values) (p, p.label)],
                  selected: _filter.period,
                  onChanged: (p) => _set((period: p, chip: _filter.chip, sim: _filter.sim)),
                ),
              ),
              _Filters(filter: _filter, twoSims: twoSims, onChip: _setChip, onSim: _setSim),
              Padding(
                padding: margin.copyWith(top: gap - MsgSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    if (_failed)
                      MsgEmptyState(
                        icon: Icons.error_outline_rounded,
                        title: "Couldn't load this",
                        description: 'Try again in a moment.',
                        actionLabel: 'Retry',
                        actionIcon: Icons.refresh_rounded,
                        onAction: _read,
                      )
                    else if (data != null)
                      for (final (i, section) in _sections(context, data).indexed) StaggeredEntrance(index: i, child: section),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
