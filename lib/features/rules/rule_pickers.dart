import 'package:flutter/material.dart' hide Chip;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/rules.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_list.dart';
import '../home/chip_bar.dart' show chipIcons, chipLabels;
import '../settings/setting_rows.dart' show RowShell;
import 'rules_data.dart';

/// The six of board R5, each at most once in a rule.
enum RuleCondition { sender, chip, words, amount, sim, time }

const conditionLabels = {
  RuleCondition.sender: 'Sender is',
  RuleCondition.chip: "Sender's category is",
  RuleCondition.words: 'Text contains',
  RuleCondition.amount: 'Amount is above',
  RuleCondition.sim: 'From SIM',
  RuleCondition.time: 'Time is between',
};

const _about = {
  RuleCondition.sender: 'A contact, number or business',
  RuleCondition.chip: 'For example Delivery',
  RuleCondition.words: 'A word or phrase',
  RuleCondition.amount: 'For bank messages',
  RuleCondition.sim: 'SIM 1 or SIM 2',
  RuleCondition.time: 'For example at night',
};

const conditionIcons = {
  RuleCondition.sender: Icons.person_outline_rounded,
  RuleCondition.chip: Icons.category_outlined,
  RuleCondition.words: Icons.abc_rounded,
  RuleCondition.amount: Icons.currency_rupee_rounded,
  RuleCondition.sim: Icons.sim_card_outlined,
  RuleCondition.time: Icons.schedule_rounded,
};

void clearCondition(RulesRule r, RuleCondition c) {
  switch (c) {
    case RuleCondition.sender:
      r.sender = r.senderName = null;
    case RuleCondition.chip:
      r.chip = null;
    case RuleCondition.words:
      r.words = null;
    case RuleCondition.amount:
      r.amountAbove = null;
    case RuleCondition.sim:
      r.sim = null;
    case RuleCondition.time:
      r.fromMinute = r.toMinute = null;
  }
}

String simName(List<RulesSim> sims, int subId) {
  for (final s in sims) {
    if (s.subId == subId) return 'SIM ${s.slot}, ${s.label}';
  }
  return 'A SIM that is not in the phone';
}

class _Choice<T> extends StatelessWidget {
  const _Choice(this.title, this.choices, {this.more});
  final String title;
  final List<(T, IconData, String, String?)> choices;
  final String? more;

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: title,
    subtitle: more,
    // The sheet paints its own background, so the rows need their own ink.
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, icon, label, about) in choices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: about == null ? null : Text(about),
              onTap: () => context.pop(value),
            ),
        ],
      ),
    ),
  );
}

/// Board R5: all six, always. Picking one the rule already has changes it.
Future<RuleCondition?> pickCondition(BuildContext context) => showMsgSheet<RuleCondition>(
  context,
  builder: (sheet) => MsgBottomSheet(
    title: 'When',
    showClose: false,
    child: MsgGroup(
      children: [
        for (final c in RuleCondition.values)
          RowShell(
            // The board's amount row has a banknote; the editor's has the rupee.
            icon: c == RuleCondition.amount ? Icons.payments_outlined : conditionIcons[c],
            label: conditionLabels[c]!,
            line: _about[c],
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => sheet.pop(c),
          ),
      ],
    ),
  ),
);

/// Asks for one condition's value and puts it in [rule]. Backing out changes nothing.
Future<void> editCondition(BuildContext context, WidgetRef ref, RuleCondition c, RulesRule rule, List<RulesSim> sims) async {
  switch (c) {
    case RuleCondition.sender:
      final chatId = await showMsgSheet<int>(context, builder: (_) => const _SenderSheet());
      if (chatId == null) return;
      final sender = await ref.read(rulesApiProvider).sender(chatId);
      if (sender == null) return;
      rule
        ..sender = sender.key
        ..senderName = sender.name;
    case RuleCondition.chip:
      final chip = await showMsgSheet<Chip>(
        context,
        builder: (_) => _Choice<Chip>("Sender's category is", [
          for (final chip in chipLabels.keys.skip(1)) (chip, chipIcons[chip]!, chipLabels[chip]!, null),
        ]),
      );
      if (chip != null) rule.chip = chip.index;
    case RuleCondition.words:
      final text = await _ask(context, 'Text contains', 'A word or phrase', rule.words);
      if (text != null) rule.words = text;
    case RuleCondition.amount:
      final text = await _ask(
        context,
        'Amount is above',
        'In rupees',
        rule.amountAbove == null ? null : '${rule.amountAbove! ~/ 100}',
        digits: true,
      );
      final rupees = int.tryParse(text ?? '');
      if (rupees != null) rule.amountAbove = rupees * 100;
    case RuleCondition.sim:
      final sim = await showMsgSheet<int>(
        context,
        builder: (_) => _Choice<int>('From SIM', [
          for (final s in sims) (s.subId, Icons.sim_card_rounded, 'SIM ${s.slot}', s.label),
        ], more: sims.isEmpty ? 'No SIM in the phone' : null),
      );
      if (sim != null) rule.sim = sim;
    case RuleCondition.time:
      Future<TimeOfDay?> pick(String help, int minutes) => showTimePicker(
        context: context,
        helpText: help,
        initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      );
      final from = await pick('From', rule.fromMinute ?? 23 * 60);
      if (from == null || !context.mounted) return;
      final to = await pick('To', rule.toMinute ?? 7 * 60);
      // The same time twice would be no time at all.
      if (to == null || to == from) return;
      rule
        ..fromMinute = from.hour * 60 + from.minute
        ..toMinute = to.hour * 60 + to.minute;
  }
}

Future<String?> _ask(BuildContext context, String title, String hint, String? now, {bool digits = false}) =>
    showMsgSheet<String>(context, builder: (_) => _TextSheet(title, hint, now, digits));

class _TextSheet extends StatefulWidget {
  const _TextSheet(this.title, this.hint, this.initial, this.digits);
  final String title;
  final String hint;
  final String? initial;
  final bool digits;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final value = _text.text.trim();
    if (value.isNotEmpty) context.pop(value);
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: widget.title,
    actions: AppButton(label: 'Done', type: AppButtonType.primary, fullWidth: true, onPressed: _done),
    child: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: widget.digits ? TextInputType.number : null,
      inputFormatters: widget.digits
          ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)]
          : [LengthLimitingTextInputFormatter(60)],
      decoration: InputDecoration(labelText: widget.hint, border: const OutlineInputBorder()),
      onSubmitted: (_) => _done(),
    ),
  );
}

/// The newest chats. Gives back a chat id.
// ponytail: the first 200 chats with a search over them; page further when a sender can't be found.
class _SenderSheet extends ConsumerStatefulWidget {
  const _SenderSheet();

  @override
  ConsumerState<_SenderSheet> createState() => _SenderSheetState();
}

class _SenderSheetState extends ConsumerState<_SenderSheet> {
  late final Future<ChatPage> _chats = ref.read(chatsApiProvider).page(Chip.all, false, null, 200);
  var _query = '';

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Sender is',
    child: FutureBuilder<ChatPage>(
      future: _chats,
      builder: (context, snapshot) {
        final rows = snapshot.data?.rows;
        // The wheel turns into the chats.
        Widget faded(Widget child) =>
            MsgReveal(child: KeyedSubtree(key: ValueKey((rows == null, snapshot.hasError)), child: child));
        if (rows == null) {
          return faded(SizedBox(
            height: 120,
            child: Center(child: snapshot.hasError ? const Text("Couldn't load your chats.") : const CircularProgressIndicator()),
          ));
        }
        final shown = [for (final r in rows) if (r.title.toLowerCase().contains(_query)) r];
        return faded(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), labelText: 'Search'),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: MsgSpace.sm),
            SizedBox(
              height: 360,
              child: Material(
                type: MaterialType.transparency,
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(shown[i].title),
                    onTap: () => context.pop(shown[i].chatId),
                  ),
                ),
              ),
            ),
          ],
        ));
      },
    ),
  );
}
