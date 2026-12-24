import '../../core/motion/motion.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/rules.g.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/breakpoints.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_form_widgets.dart';
import '../../shared/widgets/msg_skeleton.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'rules_data.dart';
import 'rules_ui.dart';

const onlyNotifications = 'Rules only change notifications. Every message still appears in the app.';

/// Board R3's examples. They open the editor filled in.
List<(List<(String, bool)>, RulesRule Function())> get _examples => [
  (
    [('When my bank sends an amount above ₹10,000, show it ', false), ('full screen', true), ('.', false)],
    () => newRule()
      ..amountAbove = 1000000
      ..style = RulesStyle.fullScreen,
  ),
  (
    [('When a message contains ', false), ('school', true), (', make it ', false), ('loud', true), ('.', false)],
    () => newRule()
      ..words = 'school'
      ..style = RulesStyle.loud,
  ),
  (
    [('Between ', false), ('11 PM and 7 AM', true), (', keep Delivery ', false), ('silent', true), ('.', false)],
    () => newRule()
      ..chip = 3
      ..fromMinute = 23 * 60
      ..toMinute = 7 * 60
      ..style = RulesStyle.silent,
  ),
];

/// A sentence with the user's choices in bold.
class RuleText extends StatelessWidget {
  const RuleText(this.parts, {super.key, this.style, this.color});
  final List<(String, bool)> parts;
  final TextStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (final (text, bold) in parts)
          TextSpan(text: text, style: bold ? TextStyle(fontWeight: FontWeight.w700, color: color) : null),
      ],
    ),
    style: style ?? Theme.of(context).textTheme.bodyLarge,
  );
}

/// An outlined card of the boards.
class RuleCard extends StatelessWidget {
  const RuleCard({super.key, required this.child, this.onTap, this.padding = EdgeInsets.zero});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: MsgInkWell(press: PressKind.card, onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 20, color: cs.onSurfaceVariant),
        const SizedBox(width: MsgSpace.sm + 2),
        Expanded(
          child: Text(onlyNotifications, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ),
      ],
    );
  }
}

/// Whether the rules have just been read, for them to rise in once.
final _entranceProvider = Provider.autoDispose((ref) => EntranceOnce());

/// Boards R2 and R3.
class RulesPage extends ConsumerWidget {
  const RulesPage({super.key});

  void _edit(BuildContext context, RulesRule rule) => context.push(ruleEditorPath, extra: rule);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(rulesProvider);
    final rules = data.valueOrNull?.rules;
    final none = rules != null && rules.isEmpty;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    // The first rule added, or the last one deleted: one page turns into the other.
    return AnimatedSwitcher(
      duration: off ? Duration.zero : MsgMotion.fxDefault,
      switchInCurve: MsgMotion.curveEffects,
      switchOutCurve: MsgMotion.curveEffects,
      child: none ? _Empty(edit: (r) => _edit(context, r)) : _list(context, ref, data, rules),
    );
  }

  Widget _list(BuildContext context, WidgetRef ref, AsyncValue<RulesData> data, List<RulesRule>? rules) {
    final entrance = ref.watch(_entranceProvider);
    return Scaffold(
      key: const ValueKey('rules'),
      body: ScreenEntrance(
        id: 'rules',
        child: MsgHeaderPage(
          header: MsgAppBar(
            showBack: true,
            title: 'Rules',
            actions: [
              AppIconButton(
                icon: Icons.add_rounded,
                semanticLabel: 'New rule',
                kind: AppIconButtonKind.tonal,
                onPressed: () => _edit(context, newRule()),
              ),
            ],
          ),
          body: CustomScrollView(
            slivers: [
              MsgHeaderPage.sliverGap(),
              if (data.hasError && rules == null)
                SliverToBoxAdapter(
                  child: MsgEmptyState(
                    icon: Icons.error_outline_rounded,
                    title: "Couldn't open your rules",
                    description: 'Try again.',
                    actionLabel: 'Try again',
                    onAction: () => ref.read(rulesProvider.notifier).refresh(),
                  ),
                )
              else if (rules == null)
                SliverPadding(
                  padding: const EdgeInsets.all(MsgSpace.screenMargin),
                  sliver: SliverList.list(
                    children: const [MsgSkeleton(height: 88), SizedBox(height: MsgSpace.cardGap), MsgSkeleton(height: 88)],
                  ),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.xs, MsgSpace.screenMargin, MsgSpace.md),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'The first rule that matches wins. Drag to change the order.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                  sliver: MsgAnimatedRows<RulesRule>(
                    rows: rules,
                    id: (r) => r.id,
                    empty: const SliverToBoxAdapter(),
                    sliver: (count, row, find) => SliverReorderableList(
                      itemCount: count,
                      itemBuilder: (context, i) => row(context, i)!,
                      findChildIndexCallback: find,
                      onReorderItem: (from, to) => _reorder(context, ref, rules, from, to),
                    ),
                    row: (rule, i, _) => StaggeredEntrance(
                      index: i,
                      animate: entrance.fresh(),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: MsgSpace.cardGap),
                        child: _RuleRow(
                          rule: rule,
                          index: i,
                          simGone: rule.sim != null && !data.requireValue.sims.any((s) => s.subId == rule.sim),
                          refused: rule.style == RulesStyle.fullScreen && !data.requireValue.fullScreenAllowed,
                          onTap: () => _edit(context, rule),
                          onDelete: () => deleteRule(context, ref, rule, i),
                        ),
                      ),
                    ),
                  ),
                ),
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, 0),
                  sliver: SliverToBoxAdapter(child: _Footnote()),
                ),
              ],
              SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xxl + systemNavBarInset(context))),
            ],
          ),
        ),
      ),
    );
  }

  void _reorder(BuildContext context, WidgetRef ref, List<RulesRule> rules, int from, int to) {
    // ponytail: a drag while a deleted rule is still shrinking away counts that row too; 200 ms.
    if (from >= rules.length) return;
    final next = [...rules];
    final moved = next.removeAt(from);
    next.insert(to.clamp(0, next.length), moved);
    ref.read(rulesProvider.notifier).show(next);
    ref.read(rulesApiProvider).reorder([for (final r in next) r.id]);
  }
}

/// Deletes with Undo, which puts the rule back where it was.
Future<void> deleteRule(BuildContext context, WidgetRef ref, RulesRule rule, int position) async {
  final api = ref.read(rulesApiProvider);
  final overlay = Overlay.of(context, rootOverlay: true);
  await api.delete(rule.id);
  if (!overlay.mounted) return;
  showMsgSnackBar(
    overlay.context,
    'Rule deleted',
    overlay: overlay,
    actionLabel: 'Undo',
    onAction: () => api.save(rule, position),
  );
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({
    required this.rule,
    required this.index,
    required this.simGone,
    required this.refused,
    required this.onTap,
    required this.onDelete,
  });
  final RulesRule rule;
  final int index;
  final bool simGone;
  final bool refused;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final captions = [
      if (simGone) 'Its SIM is not in the phone, so it never matches',
      if (refused) 'Android has not allowed full screen, so it arrives as a pop-up',
      if (rule.exceptContacts) 'From anyone except saved contacts',
      if (rule.keepCodes) 'Codes and bank texts are left out',
      if (rule.note != null) 'With a note',
    ];
    return Semantics(
      customSemanticsActions: {const CustomSemanticsAction(label: 'Delete rule'): onDelete},
      child: RuleCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(0, MsgSpace.md, MsgSpace.lg, MsgSpace.md),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: 'Drag to reorder',
                child: SizedBox(
                  width: MsgSpace.xxxl,
                  height: MsgSpace.xxxl,
                  child: Icon(Icons.drag_indicator_rounded, color: cs.onSurfaceVariant),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MsgReveal(
                    alignment: Alignment.topLeft,
                    child: RuleText(key: ValueKey(ruleSentence(rule).join()), ruleSentence(rule)),
                  ),
                  MsgReveal(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      key: ValueKey('${captions.join()} $refused'),
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final c in captions)
                            Padding(
                              padding: const EdgeInsets.only(top: MsgSpace.xs),
                              child: Text(c, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                            ),
                          if (refused)
                            TextButton(
                              onPressed: () => context.push('$fullScreenPath?asked=1'),
                              child: const Text('Allow full screen'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MsgSpace.sm),
            MergeSemantics(
              child: Semantics(
                label: 'Rule on',
                child: Switch(
                  value: rule.on,
                  onChanged: (on) {
                    final next = copyRule(rule)..on = on;
                    final rules = ref.read(rulesProvider).requireValue.rules;
                    ref.read(rulesProvider.notifier).show([for (final r in rules) r.id == next.id ? next : r]);
                    ref.read(rulesApiProvider).save(next, null);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.edit});
  final void Function(RulesRule) edit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ScreenEntrance(
        id: 'rules-empty',
        child: MsgFormScaffold(
          appBar: const MsgAppBar(showBack: true, title: 'Rules'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.cardGap,
            children: [
              Text(
                'When a message arrives, notify me like this',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              for (final (words, rule) in _examples)
                RuleCard(
                  onTap: () => edit(rule()),
                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md + 2),
                  child: Row(
                    children: [
                      Expanded(child: RuleText(words)),
                      const SizedBox(width: MsgSpace.md),
                      Icon(Icons.add_rounded, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
              const _Footnote(),
            ],
          ),
          bottomAction: AppButton(
            label: 'Make your own',
            type: AppButtonType.primary,
            fullWidth: true,
            onPressed: () => edit(newRule()),
          ),
        ),
      ),
    );
  }
}
