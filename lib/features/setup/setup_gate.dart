import '../../core/format/format.dart';
import '../compose/compose_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/screen_entrance.dart';
import '../safety/about_page.dart';

/// [child] (Home) unless Messages is not the SMS app, a first run is still going, or the phone is full.
/// Home is shown while the status is still being read, so start-up never waits for it.
///
/// First run: Welcome, Before you switch, Make default, permissions, terms. The step is kept, so a process
/// that dies in the middle goes on from there. Whoever already had the role goes straight to Home.
class SetupGate extends ConsumerStatefulWidget {
  const SetupGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<SetupGate> createState() => _SetupGateState();
}

/// The first run's step in SharedPreferences. Absent: never started.
const setupStepKey = 'setup.step';

abstract final class SetupStep {
  static const welcome = 0;
  static const beforeSwitch = 1;
  static const makeDefault = 2;
  static const permissions = 3;
  static const terms = 4;
  static const done = 5;
}

class _SetupGateState extends ConsumerState<SetupGate> {
  bool _refused = false;
  bool _fullDismissed = false;
  late int? _step = ref.read(prefsProvider).getInt(setupStepKey);

  void _go(int step) {
    setState(() {
      _step = step;
      _refused = false;
    });
    ref.read(prefsProvider).setInt(setupStepKey, step);
  }

  Future<void> _ask() async {
    final granted = await ref.read(systemApiProvider).requestRole();
    if (!mounted) return;
    setState(() => _refused = !granted);
    await ref.read(statusProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(statusProvider).valueOrNull;
    if (status == null) return widget.child;
    final step = _step;
    if (!status.isDefault) {
      if (status.wasDefault) return _RoleLost(status: status, onAsk: _ask);
      return switch (step ?? SetupStep.welcome) {
        SetupStep.welcome => _Welcome(onStart: () => _go(SetupStep.beforeSwitch)),
        SetupStep.beforeSwitch => _BeforeSwitch(
          onBack: () => _go(SetupStep.welcome),
          onContinue: () => _go(SetupStep.makeDefault),
        ),
        _ when _refused => _Refused(onAsk: _ask, onLater: () => setState(() => _refused = false)),
        _ => _MakeDefault(onAsk: _ask, onBack: () => _go(SetupStep.beforeSwitch)),
      };
    }
    // The role was just given, during a first run that is still going.
    if (step != null && step < SetupStep.done) {
      return step == SetupStep.terms
          ? _Terms(onAgree: () => _go(SetupStep.done))
          : _SetupPermissions(status: status, onContinue: () => _go(SetupStep.terms));
    }
    if (status.storageFull && !_fullDismissed) return _StorageFull(onRead: () => setState(() => _fullDismissed = true));
    return widget.child;
  }
}

/// Content that scrolls, with its buttons pinned at the bottom; the main one is lowest.
class _SetupFrame extends StatelessWidget {
  const _SetupFrame({required this.body, required this.label, required this.onMain, this.secondary, this.onBack});
  final Widget body;
  final String label;
  final VoidCallback? onMain;
  final (String, VoidCallback)? secondary;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: onBack == null,
    onPopInvokedWithResult: (popped, _) => popped ? null : onBack?.call(),
    child: Scaffold(
      body: SafeArea(
        child: ScreenEntrance(
          id: 'setup.$label',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 74,
                child: onBack == null
                    ? null
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: MsgSpace.lg),
                          child: IconButton.filledTonal(
                            tooltip: 'Back',
                            onPressed: onBack,
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        ),
                      ),
              ),
              Expanded(child: SingleChildScrollView(child: body)),
              Padding(
                padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, MsgSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: MsgSpace.sm,
                  children: [
                    if (secondary != null)
                      AppButton(label: secondary!.$1, type: AppButtonType.text, height: 48, fullWidth: true, onPressed: secondary!.$2),
                    AppButton(label: label, type: AppButtonType.primary, fullWidth: true, onPressed: onMain),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The big title of a setup step, with its line under it, then [children].
class _Step extends StatelessWidget {
  const _Step({required this.title, required this.line, this.children = const []});
  final String title;
  final String line;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.xl, 0, MsgSpace.xl, MsgSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.headlineMedium!.copyWith(
                fontSize: 28,
                height: 36 / 28,
                fontWeight: FontWeight.w700,
                fontVariations: const [FontVariation('wght', 700)],
                letterSpacing: -0.5,
              ),
            ),
          ),
          Text(line, style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ...children,
        ],
      ),
    );
  }
}

/// Board `Welcome`.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => _SetupFrame(
    label: 'Get started',
    onMain: onStart,
    body: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 250, child: Center(child: AppIcon(size: 132))),
        _Step(
          title: 'Every text, in its place',
          line: 'A fast SMS app that sorts chats, bank alerts, codes, deliveries and offers for you.',
          children: [MsgInfoLine(icon: Icons.lock_outline_rounded, text: "Everything stays on this phone. The app can't use the internet.")],
        ),
      ],
    ),
  );
}

/// Board `BeforeSwitch`: RCS has to be off first.
class _BeforeSwitch extends ConsumerWidget {
  const _BeforeSwitch({required this.onBack, required this.onContinue});
  final VoidCallback onBack;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SetupFrame(
    label: 'Done, continue',
    onMain: onContinue,
    secondary: ("I don't use RCS", onContinue),
    onBack: onBack,
    body: _Step(
      title: 'Before you switch',
      line: 'If RCS chats are on in Google Messages, turn them off first, or some messages may not arrive.',
      children: [
        MsgGroup(
          children: [
            for (final (i, text) in const [
              'Open Google Messages',
              'Tap your profile icon, then Messages settings',
              'Open RCS chats and turn it off',
            ].indexed)
              _Row(leading: Text('${i + 1}'), title: text),
          ],
        ),
        AppButton(
          label: 'Turn it off on the web instead',
          type: AppButtonType.text,
          height: 48,
          fullWidth: true,
          onPressed: () => ref.read(systemApiProvider).openLink('https://messages.google.com/disable-chat'),
        ),
      ],
    ),
  );
}

/// A tile, a title, a line and something at the end.
class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.title, this.sub, this.trailing});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 10),
        child: Row(
          spacing: MsgSpace.md,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
              child: IconTheme.merge(
                data: IconThemeData(size: 20, color: cs.onPrimaryContainer),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
                  child: leading,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
                  if (sub != null) Text(sub!, style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Board `SetupPermissions`. The SMS role grants most of them.
class _SetupPermissions extends ConsumerWidget {
  const _SetupPermissions({required this.status, required this.onContinue});
  final Status status;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget row(IconData icon, String title, String sub, bool on, Permission p) => _Row(
      leading: Icon(icon),
      title: title,
      sub: sub,
      trailing: on
          ? Text('Allowed', style: TextStyle(color: context.msg.moneyIn, fontWeight: FontWeight.w600))
          : AppButton(
              label: 'Allow',
              height: 40,
              onPressed: () async {
                await ref.read(systemApiProvider).requestPermission(p);
                await ref.read(statusProvider.notifier).refresh();
              },
            ),
    );
    return _SetupFrame(
      label: 'Continue',
      onMain: onContinue,
      body: _Step(
        title: 'Three permissions',
        line: 'Contacts and Phone are optional.',
        children: [
          MsgGroup(
            children: [
              row(Icons.contacts_outlined, 'Contacts', 'Shows names instead of numbers', status.contacts, Permission.contacts),
              row(Icons.sim_card_outlined, 'Phone', 'Tells your two SIMs apart', status.phone, Permission.phone),
              row(Icons.notifications_none_rounded, 'Notifications', 'Tells you when a text arrives', status.notifications, Permission.notifications),
            ],
          ),
        ],
      ),
    );
  }
}

/// Board `Terms`.
class _Terms extends StatefulWidget {
  const _Terms({required this.onAgree});
  final VoidCallback onAgree;

  @override
  State<_Terms> createState() => _TermsState();
}

class _TermsState extends State<_Terms> {
  static const _lines = [
    'I agree to the Terms of use',
    'I have read the Privacy policy',
    'I understand that bank totals and delivery cards come from SMS and may be incomplete',
  ];
  final _ticked = <int>{};

  @override
  Widget build(BuildContext context) => _SetupFrame(
    label: 'Agree and continue',
    onMain: _ticked.length == _lines.length ? widget.onAgree : null,
    body: _Step(
      title: 'One last thing',
      line: 'Please read and agree to continue.',
      children: [
        MsgGroup(
          children: [
            for (final (i, line) in _lines.indexed)
              CheckboxListTile(
                value: _ticked.contains(i),
                title: Text(line, style: Theme.of(context).textTheme.bodyLarge),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (v) => setState(() => v! ? _ticked.add(i) : _ticked.remove(i)),
              ),
          ],
        ),
        Wrap(
          spacing: MsgSpace.sm,
          children: [
            AppButton(label: 'Terms', type: AppButtonType.text, height: 48, onPressed: () => context.push(termsPath)),
            AppButton(label: 'Privacy policy', type: AppButtonType.text, height: 48, onPressed: () => context.push(privacyPath)),
          ],
        ),
      ],
    ),
  );
}

/// Board `StorageFull`: Android stops taking texts, so say it before anything else.
class _StorageFull extends ConsumerWidget {
  const _StorageFull({required this.onRead});
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SetupFrame(
    label: 'Free up space',
    onMain: () => ref.read(systemApiProvider).openPage(SystemPage.storage, null),
    secondary: ('Read my messages', onRead),
    body: const MsgEmptyState(
      icon: Icons.sd_card_alert_outlined,
      title: 'Phone storage is full. New messages may not arrive.',
      description: 'Android stops taking texts until there is space.',
    ),
  );
}

class _MakeDefault extends StatelessWidget {
  const _MakeDefault({required this.onAsk, required this.onBack});
  final VoidCallback onAsk;
  final VoidCallback onBack;

  static const _rows = [
    (Icons.sms_rounded, 'Reads and sorts your texts', 'Only on this phone'),
    (Icons.send_rounded, 'Sends and receives for you', 'With your usual SIM and plan'),
    (Icons.settings_backup_restore_rounded, 'Change it back any time', 'From Android settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return _SetupFrame(
      label: 'Set as default',
      onMain: onAsk,
      onBack: onBack,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(MsgSpace.xl, 0, MsgSpace.xl, MsgSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Make Messages your SMS app',
                style: theme.textTheme.headlineMedium!.copyWith(
                  fontSize: 28,
                  height: 36 / 28,
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation('wght', 700)],
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Text(
              'Android will ask you to choose. After that, texts arrive here.',
              style: theme.textTheme.bodyLarge!.copyWith(color: cs.onSurfaceVariant),
            ),
            Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                children: [
                  for (final (i, (icon, title, sub)) in _rows.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 64),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
                              child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
                            ),
                            const SizedBox(width: MsgSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(sub, style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// E-01.
class _Refused extends StatelessWidget {
  const _Refused({required this.onAsk, required this.onLater});
  final VoidCallback onAsk;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) => _SetupFrame(
    label: 'Set as default',
    onMain: onAsk,
    secondary: ('Not now', onLater),
    body: const MsgEmptyState(
      icon: Icons.sms_failed_rounded,
      title: 'Set Messages as your SMS app to use it.',
      description: 'No messages have been read. Nothing changes until you choose.',
    ),
  );
}

/// Said on the role lost page.
final _scheduledCountProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.read(composeApiProvider).scheduled(0)).length,
);

/// E-02.
class _RoleLost extends ConsumerWidget {
  const _RoleLost({required this.status, required this.onAsk});
  final Status status;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(_scheduledCountProvider).valueOrNull ?? 0;
    return _SetupFrame(
    label: 'Set as default',
    onMain: onAsk,
    secondary: ('Settings and backup', () => context.push(Routes.settings)),
    body: MsgEmptyState(
      icon: Icons.sms_failed_rounded,
      title: 'Messages is no longer your SMS app. Nothing is sent or received here.',
      description: [
        if (n > 0) '${countWord(n, 'scheduled message')} will not be sent.',
        'Your stars, rules and settings are kept.',
      ].join(' '),
    ),
    );
  }
}
