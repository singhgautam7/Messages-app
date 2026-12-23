import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';

/// Sizes of the chat boards that the shared scales don't have.
abstract final class ChatSize {
  static const double bubble = 272;

  /// A bubble with a smart header.
  static const double headed = 288;
  static const double picture = 260;
  static const double radius = MsgShape.largeIncreased;
  static const double tail = 6;
  static const double padH = 14;
  static const double padV = 10;
  static const double avatar = 40;
  static const double composer = 56;
  static const int composerLines = 5;

  /// Characters left at which "Near the limit" shows the counter.
  static const int nearLimit = 20;
}

/// Held for longer than this, a message is scheduled and not merely delayed (10 s is the longest delay).
const scheduledAfter = Duration(seconds: 30);

/// The clock, so tests can pin the day.
final chatNowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Today", "Yesterday", "Tue 5 Jan", with the year when it is not this one.
String dayLabel(int ms, DateTime now) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final ago = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  return switch (ago) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}',
  };
}

/// "Sat 9 Jan", "8 Jan 2027".
String shortDay(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

String longDay(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// The small SIM mark beside a time.
class SimBadge extends StatelessWidget {
  const SimBadge(this.slot, {this.large = false, super.key});
  final int slot;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    final (bg, fg) = slot == 2 ? (t.sim2Container, t.onSim2Container) : (t.sim1Container, t.onSim1Container);
    return Semantics(
      label: 'SIM $slot',
      excludeSemantics: true,
      child: Container(
        width: large ? 18 : 14,
        height: large ? 20 : 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.all(Radius.circular(3)).copyWith(topRight: const Radius.circular(5)),
        ),
        child: Text(
          '$slot',
          textScaler: TextScaler.noScaling,
          style: Theme.of(context).textTheme.labelSmall!.copyWith(color: fg, fontWeight: FontWeight.w700, height: 1),
        ),
      ),
    );
  }
}
