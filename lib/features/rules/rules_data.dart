import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/rules.g.dart';
import '../../core/data/events.dart';
import '../../core/format/format.dart';
import '../home/chip_bar.dart' show chipLabels;

final rulesApiProvider = Provider<RulesApi>((ref) => RulesApi());

/// The rules, the SIMs and whether Android allows full screen. Read again when rules change.
final rulesProvider = AsyncNotifierProvider.autoDispose<RulesNotifier, RulesData>(RulesNotifier.new);

class RulesNotifier extends AutoDisposeAsyncNotifier<RulesData> {
  @override
  Future<RulesData> build() {
    final sub = ref.watch(engineEventsProvider).listen((e) {
      if (e is DataEvent && e.what == 'rules') refresh();
    });
    ref.onDispose(sub.cancel);
    return ref.watch(rulesApiProvider).load();
  }

  Future<void> refresh() async => state = await AsyncValue.guard(ref.read(rulesApiProvider).load);

  /// Shows the new order or switch at once, then saves it.
  void show(List<RulesRule> rules) {
    final data = state.valueOrNull;
    if (data == null) return;
    state = AsyncData(RulesData(rules: rules, sims: data.sims, fullScreenAllowed: data.fullScreenAllowed));
  }
}

RulesRule newRule() => RulesRule(
  id: 0,
  on: true,
  currency: 'INR',
  exceptContacts: false,
  keepCodes: false,
  style: RulesStyle.normal,
  vibrate: true,
);

/// A copy the editor can change.
RulesRule copyRule(RulesRule r) => RulesRule.decode(r.encode());

const styleLabels = {
  RulesStyle.loud: 'Loud',
  RulesStyle.normal: 'Normal',
  RulesStyle.silent: 'Silent',
  RulesStyle.fullScreen: 'Full screen',
  RulesStyle.none: "Don't notify",
};

/// Grouped as rupees are: the last three digits, then twos.
String formatAmount(int minor, String currency) {
  var s = (minor ~/ 100).toString();
  if (s.length > 3) {
    final head = s.substring(0, s.length - 3).replaceAll(RegExp(r'\B(?=(\d{2})+$)'), ',');
    s = '$head,${s.substring(s.length - 3)}';
  }
  final cents = minor % 100;
  if (cents != 0) s = '$s.${cents.toString().padLeft(2, '0')}';
  return currency == 'INR' ? '₹$s' : '$currency $s';
}

String chipName(int category) => chipLabels[Chip.values[category]]!;

String timeRange(int from, int to) => '${formatMinutes(from)} and ${formatMinutes(to)}';

/// The rule as a plain sentence (boards R2 and R4). Words marked true are the user's own choices, set bold.
List<(String, bool)> ruleSentence(RulesRule r) {
  final parts = <(String, bool)>[];
  void add(String text, [bool bold = false]) => parts.add((text, bold));
  final sender = r.senderName;
  final chip = r.chip == null ? null : chipName(r.chip!);
  add('When ');
  if (sender != null) {
    add(sender, true);
    add(chip == null ? ' sends ' : ' sends a $chip message');
    if (r.amountAbove == null && chip == null) add('a message');
  } else {
    add(chip == null ? 'a message' : 'a $chip message');
    add(r.amountAbove != null || r.words != null ? ' ' : ' arrives');
  }
  if (r.amountAbove != null) {
    add(sender != null ? 'an amount above ' : 'has an amount above ');
    add(formatAmount(r.amountAbove!, r.currency), true);
  }
  if (r.words != null) {
    add('${r.amountAbove != null ? ' and ' : (sender != null ? ' that ' : '')}contains ');
    add(r.words!, true);
  }
  if (r.sim != null) add(' on another SIM');
  if (r.fromMinute != null) {
    add(' between ');
    add(timeRange(r.fromMinute!, r.toMinute!), true);
  }
  add(', ');
  switch (r.style) {
    case RulesStyle.fullScreen:
      add('show it ');
      add('full screen', true);
    case RulesStyle.loud:
      add('make it ');
      add('loud', true);
    case RulesStyle.normal:
      add('notify ');
      add('normally', true);
    case RulesStyle.silent:
      add('keep it ');
      add('silent', true);
    case RulesStyle.none:
      add('do not notify', true);
  }
  add('.');
  return parts;
}
