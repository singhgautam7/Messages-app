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
import '../../shared/widgets/screen_entrance.dart';
import 'rules_data.dart';
import 'rules_page.dart';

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
    Widget point(IconData icon, String title, String about) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: DecoratedBox(
        decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: cs.onPrimaryContainer)),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(about),
    );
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Android has not allowed this yet',
                        style: theme.textTheme.bodyMedium?.copyWith(color: on, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Your full screen rules arrive as a pop-up at the top instead.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: on),
                      ),
                    ],
                  ),
                ),
              ),
              if (rules.isNotEmpty)
                RuleCard(
                  padding: const EdgeInsets.all(MsgSpace.lg),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Rules using it', style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                            for (final r in rules)
                              Text(
                                [?r.senderName, ?r.words, if (r.amountAbove != null) 'above ${formatAmount(r.amountAbove!, r.currency)}']
                                    .join(' '),
                                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                      Text('${rules.length}', style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.lg,
            children: [
              Icon(Icons.fullscreen_rounded, size: 64, color: cs.primary),
              Text(
                'See the messages you can not miss',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                'Rules set to Full screen fill the screen with your note, even when the phone is locked.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
              ),
              Column(
                children: [
                  point(Icons.touch_app_rounded, 'Android asks once', 'Turn on Messages on the next page'),
                  point(Icons.lock_rounded, 'Follows your lock screen setting', 'Hidden text stays hidden'),
                  point(Icons.rule_rounded, 'Only your rules use it', 'Nothing else in the app does'),
                ],
              ),
              Text(
                'Android shows it only when the phone is locked or its screen is off. Otherwise it is a pop-up.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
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
                        type: AppButtonType.normal,
                        fullWidth: true,
                        onPressed: () => ref.read(rulesApiProvider).test(rules.isEmpty ? (newRule()..style = RulesStyle.fullScreen) : rules.first),
                      )
                    : AppButton(label: 'Not now', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => context.pop()),
              ),
              AppButton(label: 'Open Android settings', type: AppButtonType.primary, onPressed: _openSettings),
            ],
          ),
        ),
      ),
    );
  }
}
