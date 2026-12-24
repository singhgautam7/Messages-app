import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/rules.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_choice.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_form_widgets.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'rule_pickers.dart';
import 'rules_data.dart';
import 'rules_page.dart';
import 'rules_ui.dart';

const _styleIcons = {
  RulesStyle.loud: Icons.notifications_active_outlined,
  RulesStyle.normal: Icons.notifications_none_rounded,
  RulesStyle.silent: Icons.notifications_off_outlined,
  RulesStyle.fullScreen: Icons.fullscreen_rounded,
  RulesStyle.none: Icons.block_rounded,
};

/// Board R4.
class RuleEditorPage extends ConsumerStatefulWidget {
  const RuleEditorPage(this.rule, {super.key});

  /// Null or id 0: a new one.
  final RulesRule? rule;

  @override
  ConsumerState<RuleEditorPage> createState() => _RuleEditorState();
}

class _RuleEditorState extends ConsumerState<RuleEditorPage> {
  late final RulesRule _rule = widget.rule == null ? newRule() : copyRule(widget.rule!);
  late final _note = TextEditingController(text: _rule.note);
  var _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _hasCondition =>
      _rule.sender != null ||
      _rule.chip != null ||
      _rule.words != null ||
      _rule.amountAbove != null ||
      _rule.sim != null ||
      _rule.fromMinute != null;

  RulesRule _result() => copyRule(_rule)..note = _note.text.trim().isEmpty ? null : _note.text.trim();

  Future<void> _condition([RuleCondition? known]) async {
    final sims = ref.read(rulesProvider).valueOrNull?.sims ?? const [];
    final which = known ?? await pickCondition(context);
    if (which == null || !mounted) return;
    await editCondition(context, ref, which, _rule, sims);
    if (mounted) setState(() {});
  }

  Future<void> _style(RulesStyle style) async {
    setState(() => _rule.style = style);
    // Asked for when a rule first chooses it (board R8).
    if (style != RulesStyle.fullScreen) return;
    final data = await ref.read(rulesApiProvider).load();
    if (mounted && !data.fullScreenAllowed) await context.push(fullScreenPath);
  }

  Future<void> _save() async {
    if (_busy) return;
    _busy = true;
    try {
      final api = ref.read(rulesApiProvider);
      final rule = _result();
      if (await api.silencesCodes(rule)) {
        if (!mounted) return;
        final choice = await showMsgSheet<bool>(context, builder: (_) => const RuleWarningSheet());
        if (choice == null) return;
        if (choice) rule.keepCodes = true;
      }
      await api.save(rule, null);
      if (mounted) context.pop();
    } finally {
      _busy = false;
    }
  }

  Future<void> _sound() async {
    final picked = await ref.read(rulesApiProvider).pickSound(_rule.sound);
    if (picked == null || !mounted) return;
    setState(() {
      _rule
        ..sound = picked.uri
        ..soundName = picked.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // Keeps the SIMs read while the editor is up.
    final sims = ref.watch(rulesProvider).valueOrNull?.sims ?? const <RulesSim>[];
    final conditions = <RuleCondition, String>{
      if (_rule.sender != null) RuleCondition.sender: _rule.senderName ?? _rule.sender!,
      if (_rule.chip != null) RuleCondition.chip: chipName(_rule.chip!),
      if (_rule.words != null) RuleCondition.words: _rule.words!,
      if (_rule.amountAbove != null) RuleCondition.amount: formatAmount(_rule.amountAbove!, _rule.currency),
      if (_rule.sim != null) RuleCondition.sim: simName(sims, _rule.sim!),
      if (_rule.fromMinute != null) RuleCondition.time: '${formatMinutes(_rule.fromMinute!)} to ${formatMinutes(_rule.toMinute!)}',
    };
    // A part that comes with a choice, and takes its gap along when it goes.
    Widget option(bool shown, Widget child, {double top = 0}) =>
        MsgReveal(child: shown ? Padding(padding: EdgeInsets.only(top: top), child: child) : null);
    Widget line() => Divider(height: 1, thickness: 1, color: cs.outlineVariant);
    final alerts = _rule.style != RulesStyle.none && _rule.style != RulesStyle.silent;
    final sentence = ruleSentence(_result());
    return Scaffold(
      body: ScreenEntrance(
        id: 'rule-editor',
        child: MsgFormScaffold(
          appBar: MsgAppBar(showBack: true, closeIcon: true, title: _rule.id == 0 ? 'New rule' : 'Edit rule'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The rule read back: it turns into the new words as choices are made.
              MsgReveal(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  key: ValueKey('${sentence.take(sentence.length - 1).join()}${_note.text.trim().isEmpty}'),
                  width: double.infinity,
                  child: RuleText(
                    [
                      ...sentence.take(sentence.length - 1),
                      (_note.text.trim().isEmpty ? '.' : ' with your note.', false),
                    ],
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w500),
                    color: cs.primary,
                  ),
                ),
              ),
              const SizedBox(height: MsgSpace.xl),
              const MsgSectionHeader(title: 'When all of these match'),
              RuleCard(
                child: Column(
                  children: [
                    // Every condition has its place, so one that is added or removed moves alone.
                    for (final which in RuleCondition.values)
                      MsgReveal(
                        key: ValueKey(which),
                        child: conditions[which] == null
                            ? null
                            : Column(
                                children: [
                                  _Row(
                                    icon: conditionIcons[which]!,
                                    label: conditionLabels[which]!,
                                    value: conditions[which]!,
                                    onTap: () => _condition(which),
                                    trailing: AppIconButton(
                                      size: 36,
                                      semanticLabel: 'Remove: ${conditionLabels[which]}',
                                      icon: Icons.close_rounded,
                                      onPressed: () => setState(() => clearCondition(_rule, which)),
                                    ),
                                  ),
                                  line(),
                                ],
                              ),
                      ),
                    ListTile(
                      horizontalTitleGap: MsgSpace.md,
                      // Under the middle of the tiles above.
                      leading: SizedBox(width: 40, child: Icon(Icons.add_rounded, color: cs.primary)),
                      title: Text(
                        'Add a condition',
                        style: theme.textTheme.labelLarge?.copyWith(color: cs.primary, fontWeight: FontWeight.w600),
                      ),
                      onTap: _condition,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MsgSpace.cardGap),
              RuleCard(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Except saved contacts'),
                      value: _rule.exceptContacts,
                      onChanged: (v) => setState(() => _rule.exceptContacts = v),
                    ),
                    SwitchListTile(
                      title: const Text('Leave codes and bank texts out'),
                      value: _rule.keepCodes,
                      onChanged: (v) => setState(() => _rule.keepCodes = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MsgSpace.sectionGap),
              const MsgSectionHeader(title: 'Then notify me like this'),
              MsgChoice(
                options: [for (final style in _styleIcons.keys) (style, styleLabels[style]!)],
                icons: _styleIcons,
                selected: _rule.style,
                onChanged: _style,
              ),
              option(
                _rule.style == RulesStyle.loud || _rule.style == RulesStyle.fullScreen,
                top: MsgSpace.sm,
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    'Also arrives from muted chats and kinds you switched off.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ),
              const SizedBox(height: MsgSpace.md),
              option(
                _rule.style != RulesStyle.none,
                RuleCard(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.md, MsgSpace.lg, MsgSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: MsgSpace.xs,
                          children: [
                            Row(
                              spacing: MsgSpace.sm,
                              children: [
                                Icon(Icons.sticky_note_2_outlined, size: 16, color: cs.onSurfaceVariant),
                                Expanded(
                                  child: ExcludeSemantics(
                                    child: Text('Your note, shown above the message', style: theme.textTheme.bodySmall),
                                  ),
                                ),
                              ],
                            ),
                            Semantics(
                              label: 'Your note, shown above the message',
                              child: TextField(
                                controller: _note,
                                maxLength: 80,
                                textCapitalization: TextCapitalization.sentences,
                                onChanged: (_) => setState(() {}),
                                style: theme.textTheme.titleMedium,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(vertical: MsgSpace.md),
                                  counterText: '',
                                  hintText: 'Add a note',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      option(
                        alerts,
                        Column(
                          children: [
                            line(),
                            _Row(
                              icon: Icons.volume_up_outlined,
                              label: 'Sound',
                              value: _rule.sound == null ? 'Phone default' : (_rule.sound!.isEmpty ? 'Silent' : _rule.soundName ?? 'Chosen'),
                              onTap: _sound,
                              trailing: const Icon(Icons.chevron_right_rounded),
                            ),
                            line(),
                            _Row(
                              icon: Icons.vibration_rounded,
                              label: 'Vibration',
                              value: _rule.vibrate ? 'On' : 'Off',
                              onTap: () => setState(() => _rule.vibrate = !_rule.vibrate),
                              trailing: MergeSemantics(
                                child: Semantics(label: 'Vibration', child: Switch(value: _rule.vibrate, onChanged: (v) => setState(() => _rule.vibrate = v))),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MsgSpace.lg),
              const MsgInfoLine(text: onlyNotifications),
              if (_rule.id != 0)
                Padding(
                  padding: const EdgeInsets.only(top: MsgSpace.lg),
                  child: AppButton(
                    label: 'Delete rule',
                    type: AppButtonType.text,
                    onPressed: () {
                      final rules = ref.read(rulesProvider).valueOrNull?.rules ?? const <RulesRule>[];
                      final at = rules.indexWhere((r) => r.id == _rule.id);
                      deleteRule(context, ref, widget.rule!, at < 0 ? rules.length : at);
                      context.pop();
                    },
                  ),
                ),
            ],
          ),
          bottomAction: Row(
            spacing: MsgSpace.md,
            children: [
              AppButton(
                  label: 'Test',
                  icon: Icons.play_circle_outline_rounded,
                  type: AppButtonType.outline,
                  onPressed: _rule.style == RulesStyle.none
                      ? null
                      : () async {
                          await ref.read(rulesApiProvider).test(_result());
                          if (context.mounted) showMsgSnackBar(context, 'Test notification sent');
                        },
              ),
              Expanded(
                child: AppButton(
                  label: 'Save rule',
                  type: AppButtonType.primary,
                  onPressed: _hasCondition ? _save : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, required this.onTap, required this.trailing});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListTile(
      leading: DecoratedBox(
        decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: cs.onPrimaryContainer)),
      ),
      title: Text(label, style: theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
      subtitle: MsgReveal(
        alignment: Alignment.topLeft,
        child: SizedBox(
          key: ValueKey(value),
          width: double.infinity,
          child: Text(value, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        ),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// Board R6. True: leave codes and bank texts out. False: save as it is. Null: back to the rule.
class RuleWarningSheet extends StatelessWidget {
  const RuleWarningSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = Theme.of(context).extension<MsgTokens>()!;
    final on = tokens.onProblemContainer;
    return MsgBottomSheet(
      title: 'This also silences codes',
      showClose: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.problemContainer,
              borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md + 2),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_outlined, color: on),
                  const SizedBox(width: MsgSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'One-time codes and bank texts match this rule.',
                          style: theme.textTheme.titleSmall?.copyWith(color: on),
                        ),
                        Text('You would not hear them arrive.', style: theme.textTheme.bodyMedium?.copyWith(color: on)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: MsgSpace.lg),
          AppButton(label: 'Back to the rule', type: AppButtonType.text, height: 48, onPressed: () => context.pop()),
          const SizedBox(height: MsgSpace.sm),
          AppButton(label: 'Save anyway', type: AppButtonType.outline, height: 48, onPressed: () => context.pop(false)),
          const SizedBox(height: MsgSpace.sm),
          AppButton(label: 'Leave codes and bank texts out', type: AppButtonType.primary, onPressed: () => context.pop(true)),
        ],
      ),
    );
  }
}
