import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/rules.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_form_widgets.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../settings/setting_rows.dart' show RowShell;
import 'rules_data.dart';

/// Board R8, and R9 once Android has been asked and said no.
class FullScreenPage extends ConsumerStatefulWidget {
  const FullScreenPage({super.key, this.refused = false});
  final bool refused;

  @override
  ConsumerState<FullScreenPage> createState() => _FullScreenPageState();
}

class _FullScreenPageState extends ConsumerState<FullScreenPage> {
  late var _refused = widget.refused;
  var _asked = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _back);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back from Android's settings.
  Future<void> _back() async {
    if (!_asked) return;
    await ref.read(rulesProvider.notifier).refresh();
    if (!mounted) return;
    if (ref.read(rulesProvider).valueOrNull?.fullScreenAllowed ?? false) {
      context.pop();
    } else {
      setState(() => _refused = true);
    }
  }

  void _openSettings() {
    _asked = true;
    ref.read(systemApiProvider).openPage(SystemPage.fullScreen, null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rules = [
      for (final r in ref.watch(rulesProvider).valueOrNull?.rules ?? const <RulesRule>[])
        if (r.style == RulesStyle.fullScreen) r,
    ];
    final on = Theme.of(context).extension<MsgTokens>()!.onProblemContainer;
    final body = _refused
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.lg,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).extension<MsgTokens>()!.problemContainer,
                  borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(MsgSpace.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: MsgSpace.md,
                    children: [
                      Icon(Icons.warning_amber_outlined, size: 20, color: on),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Android has not allowed this yet', style: theme.textTheme.titleSmall?.copyWith(color: on)),
                            Text(
                              'Your full screen rules arrive as a pop-up at the top instead.',
                              style: theme.textTheme.bodyMedium?.copyWith(color: on),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (rules.isNotEmpty)
                MsgGroup(
                  children: [
                    RowShell(
                      icon: Icons.rule_rounded,
                      label: 'Rules using it',
                      line: [
                        for (final r in rules)
                          [?r.senderName, ?r.words, if (r.amountAbove != null) 'above ${formatAmount(r.amountAbove!, r.currency)}']
                              .join(' '),
                      ].join('\n'),
                      trailing: Text('${rules.length}', style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  ],
                ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.md,
            children: [
              Text('See the messages you can not miss', style: theme.textTheme.headlineMedium),
              Text(
                'Rules set to Full screen fill the screen with your note, even when the phone is locked.',
                style: theme.textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
              ),
              const MsgGroup(
                children: [
                  RowShell(icon: Icons.settings_outlined, label: 'Android asks once', line: 'Turn on Messages on the next page'),
                  RowShell(icon: Icons.lock_outline_rounded, label: 'Follows your lock screen setting', line: 'Hidden text stays hidden'),
                  RowShell(icon: Icons.rule_rounded, label: 'Only your rules use it', line: 'Nothing else in the app does'),
                ],
              ),
              // The board stops above; this is what Android really does.
              const MsgInfoLine(text: 'Android shows it only when the phone is locked or its screen is off. Otherwise it is a pop-up.'),
            ],
          );
    return Scaffold(
      body: ScreenEntrance(
        id: 'full-screen',
        child: MsgFormScaffold(
          appBar: const MsgAppBar(showBack: true, title: 'Full screen alerts'),
          // Android said no: the pitch turns into what that means.
          body: MsgReveal(child: KeyedSubtree(key: ValueKey(_refused), child: body)),
          bottomAction: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.sm,
            children: [
              MsgReveal(
                child: _refused
                    ? AppButton(
                        key: const ValueKey('test'),
                        label: 'Test it',
                        icon: Icons.play_circle_outline_rounded,
                        type: AppButtonType.normal,
                        fullWidth: true,
                        onPressed: () => ref.read(rulesApiProvider).test(rules.isEmpty ? (newRule()..style = RulesStyle.fullScreen) : rules.first),
                      )
                    : AppButton(label: 'Not now', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => context.pop()),
              ),
              AppButton(
                label: 'Open Android settings',
                icon: Icons.open_in_new_rounded,
                type: AppButtonType.primary,
                onPressed: _openSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
