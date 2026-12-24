import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/rules.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_form_widgets.dart';
import '../../shared/widgets/msg_skeleton.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../settings/settings_model.dart' show rowIcons;
import 'rules_data.dart';
import 'rules_page.dart';

const _kinds = {
  'personal': 'Personal',
  'otp': 'OTP',
  'transactions': 'Transactions',
  'bills': 'Bills',
  'delivery': 'Delivery',
  'government': 'Government',
  'promotional': 'Promotional',
  'others': 'Others',
};

/// The kind's own icon, as on its row in Notifications.
IconData _kindIcon(String kind) => rowIcons['notify.$kind'] ?? Icons.notifications_off_outlined;

/// One line of the check: fine when [fix] is null.
class _Item {
  const _Item(this.icon, this.title, {this.about, this.fixLabel, this.fix});
  final IconData icon;
  final String title;
  final String? about;
  final String? fixLabel;
  final VoidCallback? fix;
}

/// Board R12.
class CheckNotificationsPage extends ConsumerStatefulWidget {
  const CheckNotificationsPage({super.key});

  @override
  ConsumerState<CheckNotificationsPage> createState() => _CheckState();
}

class _CheckState extends ConsumerState<CheckNotificationsPage> {
  RulesCheck? _check;
  var _failed = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Fixes happen in Android's settings, so it reads again on the way back.
    _lifecycle = AppLifecycleListener(onResume: _load);
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final check = await ref.read(rulesApiProvider).check();
      await ref.read(statusProvider.notifier).refresh();
      if (mounted) setState(() => _check = check);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<_Item> _items(RulesCheck c) {
    final system = ref.read(systemApiProvider);
    void open(SystemPage page, [String? channel]) => system.openPage(page, channel);
    return [
      _Item(
        Icons.notifications_none_rounded,
        c.notificationsAllowed ? 'Notifications allowed' : 'Notifications are off.',
        fixLabel: 'Turn on',
        fix: c.notificationsAllowed ? null : () => open(SystemPage.notifications),
      ),
      _Item(
        Icons.sms_outlined,
        c.defaultApp ? 'Default SMS app' : 'Messages is not the default SMS app.',
        fixLabel: 'Fix',
        fix: c.defaultApp ? null : () async {
          await system.requestRole();
          await _load();
        },
      ),
      for (final MapEntry(key: kind, value: name) in _kinds.entries)
        if (c.kindsOff.contains(kind))
          _Item(_kindIcon(kind), '$name notifications are off.', fixLabel: 'Turn on', fix: () async {
            await ref.read(settingsProvider.notifier).setSetting('notify.$kind', true);
            await _load();
          })
        else if (c.channelsOff.contains(kind))
          _Item(
            _kindIcon(kind),
            '$name notifications are off.',
            fixLabel: 'Turn on',
            fix: () => open(SystemPage.channel, kind),
          ),
      if (ref.read(settingProvider('notify.lockScreen')) != 'full' && (ref.read(statusProvider).valueOrNull?.lockScreenShows ?? false))
        _Item(
          Icons.lock_open_outlined,
          'Android shows whole texts on the lock screen.',
          fixLabel: 'Fix',
          fix: () => open(SystemPage.lockScreen),
        ),
      if (!c.exactAlarms)
        _Item(
          Icons.battery_alert_outlined,
          'Your phone may delay scheduled messages.',
          fixLabel: 'Fix',
          fix: () => open(SystemPage.exactAlarms),
        ),
      _Item(
        Icons.fullscreen_rounded,
        'Full screen alerts',
        about: c.fullScreenAllowed ? 'Allowed' : 'Not allowed',
        fixLabel: 'Fix',
        fix: c.fullScreenAllowed ? null : () => open(SystemPage.fullScreen),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tokens = Theme.of(context).extension<MsgTokens>()!;
    final check = _check;
    final items = check == null ? const <_Item>[] : _items(check);
    final wrong = items.where((i) => i.fix != null).length;
    return Scaffold(
      body: ScreenEntrance(
        id: 'check-notifications',
        child: MsgFormScaffold(
          appBar: const MsgAppBar(showBack: true, title: 'Check notifications'),
          // The results come in one after another; a fixed one turns into its tick.
          body: MsgReveal(child: KeyedSubtree(
            key: ValueKey(check == null ? _failed : null),
            child: check == null
              ? _failed
                    ? const MsgEmptyState(
                        icon: Icons.error_outline_rounded,
                        title: "Couldn't check",
                        description: 'Go back and try again.',
                      )
                    : const Column(spacing: MsgSpace.md, children: [MsgSkeleton(height: 64), MsgSkeleton(height: 192)])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: MsgSpace.xl - 4,
                  children: [
                    if (wrong > 0)
                      DecoratedBox(
                        key: const ValueKey('banner'),
                        decoration: BoxDecoration(
                          color: tokens.problemContainer,
                          borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.md + 2),
                          child: Row(
                            children: [
                              Icon(Icons.warning_amber_outlined, color: tokens.onProblemContainer),
                              const SizedBox(width: MsgSpace.md),
                              AnimatedValueText(
                                value: wrong.toDouble(),
                                text: wrong == 1 ? '1 thing to fix' : '$wrong things to fix',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: tokens.onProblemContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    RuleCard(
                      child: Column(
                        children: [
                          for (final (i, item) in items.indexed) StaggeredEntrance(
                            // Two kinds can share an icon.
                            key: ValueKey(item.title.endsWith('are off.') ? item.title : item.icon),
                            index: i,
                            child: Column(children: [
                            if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                            ListTile(
                              minTileHeight: 64,
                              horizontalTitleGap: MsgSpace.md,
                              leading: DecoratedBox(
                                decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
                                child: SizedBox(width: 40, height: 40, child: Icon(item.icon, size: 20, color: cs.onPrimaryContainer)),
                              ),
                              title: Text(item.title, style: theme.textTheme.titleMedium),
                              subtitle: item.about == null ? null : Text(item.about!),
                              trailing: MsgReveal(
                                axis: Axis.horizontal,
                                alignment: Alignment.centerRight,
                                child: item.fix == null
                                    ? Icon(key: const ValueKey('fine'), Icons.check_circle_rounded, color: tokens.moneyIn, semanticLabel: 'Fine')
                                    : AppButton(key: const ValueKey('fix'), label: item.fixLabel!, height: 40, onPressed: item.fix),
                              ),
                            ),
                          ]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
          )),
          bottomAction: AppButton(
            label: 'Send a test',
            icon: Icons.play_circle_outline_rounded,
            type: AppButtonType.primary,
            fullWidth: true,
            onPressed: () async {
              await ref.read(rulesApiProvider).test(newRule());
              if (context.mounted) showMsgSnackBar(context, 'Test notification sent');
            },
          ),
        ),
      ),
    );
  }
}
