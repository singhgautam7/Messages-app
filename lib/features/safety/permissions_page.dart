import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/safety.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_list.dart';
import '../settings/setting_rows.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

const fullScreenPath = '/permissions/fullscreen';

/// Board `Permissions`. Read again whenever the user comes back from Android's settings.
class PermissionsPage extends ConsumerStatefulWidget {
  const PermissionsPage({super.key});

  @override
  ConsumerState<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends ConsumerState<PermissionsPage> with WidgetsBindingObserver {
  SafetyLock? _lock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _readLock() async {
    final lock = await ref.read(safetyApiProvider).lockState();
    if (mounted) setState(() => _lock = lock);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.read(statusProvider.notifier).refresh();
    _readLock();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(statusProvider).valueOrNull;
    final api = ref.read(systemApiProvider);
    Future<void> ask(Permission p) async {
      await api.requestPermission(p);
      await ref.read(statusProvider.notifier).refresh();
    }

    Widget row(IconData icon, String label, String line, bool ok, {String done = 'OK', String fix = 'Allow', VoidCallback? onFix, VoidCallback? onTap}) =>
        RowShell(
          icon: icon,
          label: label,
          line: line,
          onTap: onTap,
          trailing: ok || onFix == null
              ? Text(ok ? done : 'Not set', style: Theme.of(context).textTheme.bodyMedium)
              : AppButton(label: fix, height: 40, onPressed: onFix),
        );

    return SafetyFrame(
      title: 'Permissions',
      children: [
        const MsgInfoLine(
          icon: Icons.lock_outline_rounded,
          text: "The app has no internet permission. It can't send your messages anywhere.",
        ),
        if (s != null)
          MsgGroup(
            children: [
              row(Icons.sms_outlined, 'Default SMS app', 'Needed to send and receive', s.isDefault, fix: 'Set', onFix: () async {
                await api.requestRole();
                await ref.read(statusProvider.notifier).refresh();
              }),
              row(Icons.chat_outlined, 'SMS', 'Read, sort and store texts', s.sms, onFix: () => api.openPage(SystemPage.app, null)),
              row(Icons.contacts_outlined, 'Contacts', 'Names and photos', s.contacts, onFix: () => ask(Permission.contacts)),
              row(Icons.sim_card_outlined, 'Phone', 'Tells your SIMs apart', s.phone, onFix: () => ask(Permission.phone)),
              row(Icons.notifications_none_rounded, 'Notifications', 'Tells you about new texts', s.notifications,
                  onFix: () => ask(Permission.notifications)),
              row(Icons.alarm_rounded, 'Alarms and reminders', 'Sends scheduled texts on time', s.exactAlarms,
                  onFix: () => api.openPage(SystemPage.exactAlarms, null)),
              row(Icons.mic_none_rounded, 'Microphone', 'Only while you record', s.microphone, onFix: () => ask(Permission.microphone)),
              row(Icons.battery_alert_outlined, 'Battery limits', 'Your phone may delay scheduled texts', !s.backgroundRestricted,
                  fix: 'Fix', onFix: () => api.openPage(SystemPage.app, null)),
              RowShell(
                icon: Icons.fullscreen_rounded,
                label: 'Full screen alerts',
                line: 'Only for rules you set to full screen',
                trailing: Text(s.fullScreen ? 'Allowed' : 'Not allowed', style: Theme.of(context).textTheme.bodyMedium),
                onTap: () => context.push(fullScreenPath),
              ),
              if (_lock case final lock?) row(Icons.lock_outline_rounded, 'Screen lock', 'Needed for app lock', lock.deviceSecure),
            ],
          ),
      ],
    );
  }
}

/// Boards `FullExplain` (before Android asks) and `FullDenied` (when it said no). Both lead to Android's page.
class FullScreenPage extends ConsumerWidget {
  const FullScreenPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(statusProvider).valueOrNull?.fullScreen ?? false;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodyLarge!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SafetyFrame(
      title: 'Full screen alerts',
      bottom: [
        AppButton(label: 'Not now', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => context.pop()),
        AppButton(
          label: 'Open Android settings',
          type: AppButtonType.primary,
          fullWidth: true,
          onPressed: () => ref.read(systemApiProvider).openPage(SystemPage.fullScreen, null),
        ),
      ],
      children: [
        Semantics(
          header: true,
          child: Text(
            allowed ? 'See the messages you can not miss' : 'Android has not allowed this yet',
            style: tt.headlineSmall,
          ),
        ),
        Text(
          allowed
              ? 'Rules set to Full screen fill the screen with your note, even when the phone is locked.'
              : 'Your full screen rules arrive as a pop-up at the top instead.',
          style: muted,
        ),
        const MsgGroup(
          children: [
            RowShell(icon: Icons.touch_app_outlined, label: 'Android asks once', line: 'Turn on Messages on the next page'),
            RowShell(icon: Icons.lock_outline_rounded, label: 'Follows your lock screen setting', line: 'Hidden text stays hidden'),
            RowShell(icon: Icons.rule_rounded, label: 'Only your rules use it', line: 'Nothing else in the app does'),
          ],
        ),
      ],
    );
  }
}
