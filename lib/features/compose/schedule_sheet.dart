import '../../core/motion/motion.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';

import '../../core/format/format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_list.dart';

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

typedef Shortcut = ({String label, DateTime at});

/// The six quick choices (board ScheduleSheet). One whose time has passed is left out.
List<Shortcut> scheduleShortcuts(DateTime now) {
  DateTime at(int days, int hour) => DateTime(now.year, now.month, now.day + days, hour);
  final all = <Shortcut>[
    (label: 'Tonight, 9 PM', at: at(0, 21)),
    (label: 'Tomorrow, 12 AM', at: at(1, 0)),
    (label: 'Tomorrow, 7 AM', at: at(1, 7)),
    (label: 'Tomorrow, 3 PM', at: at(1, 15)),
    (label: 'Tomorrow, 9 PM', at: at(1, 21)),
    (label: 'Monday, 9 AM', at: at((8 - now.weekday) % 7 == 0 ? 7 : (8 - now.weekday) % 7, 9)),
  ];
  return [for (final s in all) if (s.at.isAfter(now)) s];
}

/// "In 12 hours", "In 1 day".
String inWords(Duration d) {
  if (d.inMinutes < 60) return 'In ${countWord(d.inMinutes < 1 ? 1 : d.inMinutes, 'minute')}';
  if (d.inHours < 24) return 'In ${countWord(d.inHours, 'hour')}';
  return 'In ${countWord(d.inDays, 'day')}';
}

/// Boards ScheduleSheet, ScheduleCustom and SchedulePast. The chosen time, or null.
Future<DateTime?> showScheduleSheet(
  BuildContext context, {
  required String text,
  required String to,
  required DateTime Function() now,
  required bool h24,
  required bool exactAllowed,
  required VoidCallback allowAlarms,
  DateTime? initial,
}) => showMsgSheet<DateTime>(
  context,
  builder: (_) => ScheduleSheet(text: text, to: to, now: now, h24: h24, exactAllowed: exactAllowed, allowAlarms: allowAlarms, initial: initial),
);

class ScheduleSheet extends StatefulWidget {
  const ScheduleSheet({
    required this.text,
    required this.to,
    required this.now,
    required this.h24,
    required this.exactAllowed,
    required this.allowAlarms,
    this.initial,
    super.key,
  });
  final String text;

  /// "To Meera, from SIM 2".
  final String to;
  final DateTime Function() now;
  final bool h24;
  final bool exactAllowed;
  final VoidCallback allowAlarms;
  final DateTime? initial;

  @override
  State<ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<ScheduleSheet> {
  late DateTime _at = widget.initial ?? _default();

  DateTime _default() {
    final s = scheduleShortcuts(widget.now());
    return s.length > 2 ? s[2].at : s.first.at;
  }

  Future<void> _date() async {
    final now = widget.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _at.isBefore(today) ? today : _at,
      // Past days are off.
      firstDate: today,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (d != null && mounted) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
  }

  Future<void> _time() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: widget.h24), child: child!),
    );
    if (t != null && mounted) setState(() => _at = DateTime(_at.year, _at.month, _at.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    final now = widget.now();
    final past = !_at.isAfter(now);
    final today = DateUtils.isSameDay(_at, now);
    final clock = formatMinutes(_at.hour * 60 + _at.minute, h24: widget.h24).split(' ');

    Widget card(String top, String big, String small, VoidCallback onTap, {bool wrong = false}) {
      final fill = wrong ? cs.errorContainer : cs.primaryContainer;
      final ink = wrong ? cs.onErrorContainer : cs.onPrimaryContainer;
      return Expanded(
        child: Material(
          color: fill,
          borderRadius: MsgShape.cardR,
          clipBehavior: Clip.antiAlias,
          child: MsgInkWell(
            press: PressKind.card,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 14),
              // The new date or time cross-fades in.
              child: AnimatedSwitcher(
                duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                reverseDuration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.instant,
                layoutBuilder: (current, previous) => Stack(fit: StackFit.passthrough, children: [...previous, ?current]),
                child: Column(
                  key: ValueKey((top, big, small)),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(top, style: theme.textTheme.labelMedium!.copyWith(color: ink, fontWeight: FontWeight.w600))),
                        Icon(Icons.edit_outlined, size: 16, color: ink),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        maxLines: 1,
                        softWrap: false,
                        TextSpan(
                          children: [
                            TextSpan(
                              text: big,
                              style: theme.textTheme.displayMedium!.copyWith(fontSize: 44, height: 48 / 44, fontWeight: FontWeight.w700, letterSpacing: -1.5, color: ink),
                            ),
                            const TextSpan(text: ' '),
                            TextSpan(text: small, style: theme.textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w600, color: ink)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return MsgBottomSheet(
      title: 'Send later',
      showClose: false,
      actions: AppButton(label: 'Schedule', type: AppButtonType.primary, fullWidth: true, onPressed: past ? null : () => Navigator.of(context).pop(_at)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
              Text(widget.to, style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
          MsgChoice<DateTime>(
            columns: 2,
            options: [for (final s in scheduleShortcuts(now)) (s.at, s.label)],
            selected: _at,
            onChanged: (at) => setState(() => _at = at),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.sm,
              children: [
                card(
                  today ? 'Today' : _weekdays[_at.weekday - 1],
                  '${_at.day}',
                  _months[_at.month - 1],
                  _date,
                ),
                card(past ? 'Already passed' : inWords(_at.difference(now)), clock.first, clock.length > 1 ? clock[1] : '', _time, wrong: past),
              ],
            ),
          ),
          MsgReveal(
            alignment: Alignment.topLeft,
            child: past
                ? Text(
                    'It is ${formatMinutes(now.hour * 60 + now.minute, h24: widget.h24)} now. Pick a later time.',
                    key: const ValueKey('past'),
                    style: muted.copyWith(color: cs.error),
                  )
                : widget.exactAllowed
                ? const MsgInfoLine(key: ValueKey('on'), text: 'The phone must be on and have signal.')
                : InkWell(
                    key: const ValueKey('late'),
                    onTap: widget.allowAlarms,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('May be sent late. Allow alarms to send on time.', style: muted.copyWith(decoration: TextDecoration.underline)),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
