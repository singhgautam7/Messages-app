import '../../core/format/format.dart';
import '../compose/compose_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../safety/about_page.dart';
import 'setup_motion.dart';
import 'welcome_tour.dart';

/// [child] (Home) unless Messages is not the SMS app, a first run is still going, or the phone is full.
/// Home is shown while the status is still being read, so start-up never waits for it.
///
/// First run: Welcome, Before you switch, permissions, Make default, terms. The step is kept, so a process
/// that dies in the middle goes on from there. Whoever already had the role goes straight to Home.
class SetupGate extends ConsumerStatefulWidget {
  const SetupGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<SetupGate> createState() => _SetupGateState();
}

/// The first run's step in SharedPreferences. Absent: never started.
const setupStepKey = 'setup.step';

/// Android's notification dialog has been asked for once, so Continue doesn't ask again.
const _askedNotificationsKey = 'setup.askedNotifications';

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
  final _terms = <int>{};

  /// The status was known on an earlier build, so a change of page is one the person can see.
  bool _known = false;

  void _go(int step) {
    setState(() {
      _step = step;
      _refused = false;
    });
    ref.read(prefsProvider).setInt(setupStepKey, step);
  }

  Future<void> _allow(Permission p) async {
    if (p == Permission.notifications) await ref.read(prefsProvider).setBool(_askedNotificationsKey, true);
    await ref.read(systemApiProvider).requestPermission(p);
    if (mounted) await ref.read(statusProvider.notifier).refresh();
  }

  /// Going on without allowing is a no for contacts and phone. Notifications get Android's own question once.
  Future<void> _afterPermissions(Status status) async {
    final api = ref.read(systemApiProvider);
    if (!status.contacts) await api.declinePermission(Permission.contacts);
    if (!status.phone) await api.declinePermission(Permission.phone);
    // Never asked here, but the SMS role grants it too. The first recording or dictation is the yes.
    if (!status.microphone) await api.declinePermission(Permission.microphone);
    if (!mounted) return;
    if (!status.notifications && !(ref.read(prefsProvider).getBool(_askedNotificationsKey) ?? false)) {
      await _allow(Permission.notifications);
    }
    if (mounted) _go(SetupStep.makeDefault);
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
    // The welcome is a page of its own, outside the frame of the other steps.
    final tour = status != null && !status.isDefault && !status.wasDefault && (_step ?? SetupStep.welcome) == SetupStep.welcome;
    final page = status == null || tour ? null : _page(status);
    final known = _known;
    _known = status != null;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    // Setup to Home and back is a fade-through. Nothing moves while the status is first read.
    return AnimatedSwitcher(
      duration: off || !known ? Duration.zero : MsgMotion.reflow,
      reverseDuration: off ? Duration.zero : MsgMotion.fast,
      transitionBuilder: fadeThrough,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [for (final p in previous) IgnorePointer(key: p.key, child: p), ?current],
      ),
      child: tour
          ? WelcomeTour(key: const ValueKey('tour'), onSkip: () => _go(SetupStep.beforeSwitch))
          : page == null
          ? KeyedSubtree(key: const ValueKey('home'), child: widget.child)
          : KeyedSubtree(key: const ValueKey('setup'), child: _SetupFrame(page: page)),
    );
  }

  /// The setup page to show, or null for Home.
  _Page? _page(Status status) {
    final step = _step;
    if (!status.isDefault) {
      if (status.wasDefault) return _roleLost(onAsk: _ask, onSettings: () => context.push(Routes.settings));
      switch (step ?? SetupStep.welcome) {
        case SetupStep.beforeSwitch:
          return _beforeSwitch(
            onBack: () => _go(SetupStep.welcome),
            onContinue: () => _go(SetupStep.permissions),
          );
        case SetupStep.permissions:
          return _permissions(
            status,
            onBack: () => _go(SetupStep.beforeSwitch),
            onAllow: _allow,
            onContinue: () => _afterPermissions(status),
          );
        default:
          return _refused
              ? _refusedPage(onAsk: _ask, onLater: () => setState(() => _refused = false))
              : _makeDefault(onAsk: _ask, onBack: () => _go(SetupStep.permissions));
      }
    }
    // The role is ours during a first run that is still going, however it was given: only the terms are left.
    if (step != null && step < SetupStep.done) {
      return _termsPage(
        ticked: _terms,
        onTick: (i, v) => setState(() => v ? _terms.add(i) : _terms.remove(i)),
        onAgree: () => _go(SetupStep.done),
      );
    }
    if (status.storageFull && !_fullDismissed) {
      return _storageFull(
        onOpen: () => ref.read(systemApiProvider).openPage(SystemPage.storage, null),
        onRead: () => setState(() => _fullDismissed = true),
      );
    }
    return null;
  }
}

/// One step: where it stands in the flow, its content and its buttons.
class _Page {
  const _Page({
    required this.order,
    required this.body,
    required this.label,
    required this.onMain,
    this.secondary,
    this.onBack,
  });
  final double order;
  final Widget body;
  final String label;
  final VoidCallback? onMain;
  final (String, VoidCallback)? secondary;
  final VoidCallback? onBack;
}

/// Content that scrolls, with its buttons pinned at the bottom; the main one is lowest. The frame stays from
/// step to step: the content moves sideways, forward or back, and the button's words cross-fade.
class _SetupFrame extends StatefulWidget {
  const _SetupFrame({required this.page});
  final _Page page;

  @override
  State<_SetupFrame> createState() => _SetupFrameState();
}

class _SetupFrameState extends State<_SetupFrame> {
  /// 1 forward, -1 back.
  double _way = 1;

  @override
  void didUpdateWidget(_SetupFrame old) {
    super.didUpdateWidget(old);
    if (widget.page.order != old.page.order) _way = widget.page.order > old.page.order ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final level = MsgMotion.levelOf(context);
    final key = ValueKey(page.order);
    final back = page.onBack;
    final secondary = page.secondary;
    return PopScope(
      canPop: back == null,
      onPopInvokedWithResult: (popped, _) => popped ? null : back?.call(),
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 74,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MsgReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.centerLeft,
                    child: back == null
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(left: MsgSpace.md),
                            child: AppIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Back', onPressed: back),
                          ),
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: switch (level) {
                      MotionLevel.expressive => MsgMotion.tabSlide,
                      MotionLevel.subtle => MsgMotion.fast,
                      MotionLevel.off => Duration.zero,
                    },
                    switchInCurve: MsgMotion.curveEffects,
                    switchOutCurve: MsgMotion.curveEffects.flipped,
                    transitionBuilder: (child, a) {
                      if (level != MotionLevel.expressive) return FadeTransition(opacity: a, child: child);
                      final from = child.key == key ? _way : -_way;
                      return SlideTransition(
                        position: Tween(begin: Offset(from, 0), end: Offset.zero).animate(a),
                        child: child,
                      );
                    },
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final p in previous) IgnorePointer(key: p.key, child: ExcludeSemantics(child: p)),
                        ?current,
                      ],
                    ),
                    child: KeyedSubtree(key: key, child: SingleChildScrollView(child: page.body)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, MsgSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MsgReveal(
                      alignment: Alignment.bottomCenter,
                      child: secondary == null
                          ? null
                          : Padding(
                              key: ValueKey(secondary.$1),
                              padding: const EdgeInsets.only(bottom: MsgSpace.sm),
                              child: AppButton(
                                label: secondary.$1,
                                type: AppButtonType.text,
                                height: 48,
                                fullWidth: true,
                                onPressed: secondary.$2,
                              ),
                            ),
                    ),
                    MsgReveal(
                      child: AppButton(
                        key: ValueKey((page.order, page.label)),
                        label: page.label,
                        type: AppButtonType.primary,
                        fullWidth: true,
                        onPressed: page.onMain,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    Widget enter(int i, Widget child) => Enter(at: i, child: child);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.xl, 0, MsgSpace.xl, MsgSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          enter(
            0,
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
          ),
          enter(1, Text(line, style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant))),
          for (final c in children) enter(2, c),
        ],
      ),
    );
  }
}

/// Board `BeforeSwitch`: RCS has to be off first.
_Page _beforeSwitch({required VoidCallback onBack, required VoidCallback onContinue}) => _Page(
  order: 1,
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
      Consumer(
        builder: (context, ref, _) => AppButton(
          label: 'Turn it off on the web instead',
          icon: Icons.open_in_new_rounded,
          type: AppButtonType.text,
          height: 48,
          fullWidth: true,
          onPressed: () => ref.read(systemApiProvider).openLink('https://messages.google.com/disable-chat'),
        ),
      ),
    ],
  ),
);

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

/// Board `SetupPermissions`: what the permissions are not for.
class _StaysHere extends StatelessWidget {
  const _StaysHere();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(MsgSpace.lg),
      decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, borderRadius: MsgShape.cardR),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          Icon(Icons.wifi_off_rounded, color: on),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text('This data stays on your phone', style: theme.textTheme.titleMedium!.copyWith(color: on, fontWeight: FontWeight.w600)),
                Text(
                  'Messages is completely offline. It uses these permissions only to work, and never sends this data anywhere.',
                  style: theme.textTheme.bodyMedium!.copyWith(color: on),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Board `Terms`: one of the two documents, opened from its card.
class _Document extends StatelessWidget {
  const _Document({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: MsgShape.cardR, side: BorderSide(color: cs.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(MsgSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.mediumR),
                    child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: cs.onSurfaceVariant),
                ],
              ),
              Text(title, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Board `SetupPermissions`. Asked before the SMS role, which would grant them unasked.
_Page _permissions(
  Status status, {
  required VoidCallback onBack,
  required ValueChanged<Permission> onAllow,
  required VoidCallback onContinue,
}) => _Page(
  order: 2,
  label: 'Continue',
  onMain: onContinue,
  onBack: onBack,
  body: Builder(
    builder: (context) {
      Widget row(IconData icon, String title, String sub, bool on, Permission p) => _Row(
        leading: Icon(icon),
        title: title,
        sub: sub,
        trailing: MsgReveal(
          axis: Axis.horizontal,
          alignment: Alignment.centerRight,
          child: on
              ? Text('Allowed', key: const ValueKey('allowed'), style: TextStyle(color: context.msg.moneyIn, fontWeight: FontWeight.w600))
              : AppButton(
                  label: 'Allow',
                  height: 40,
                  onPressed: () => onAllow(p),
                ),
        ),
      );
      return _Step(
        title: 'Three permissions',
        line: 'Contacts and Phone are optional. You can allow them later in Settings, Permissions.',
        children: [
          MsgGroup(
            children: [
              row(Icons.contacts_outlined, 'Contacts', 'Shows names instead of numbers', status.contacts, Permission.contacts),
              row(Icons.sim_card_outlined, 'Phone', 'Tells your two SIMs apart', status.phone, Permission.phone),
              row(Icons.notifications_none_rounded, 'Notifications', 'Tells you when a text arrives', status.notifications, Permission.notifications),
            ],
          ),
          const _StaysHere(),
        ],
      );
    },
  ),
);

const _termsLines = [
  'I agree to the Terms of use',
  'I have read the Privacy policy',
  'I understand that bank totals and delivery cards come from SMS and may be incomplete',
];

/// Board `Terms`.
_Page _termsPage({required Set<int> ticked, required void Function(int, bool) onTick, required VoidCallback onAgree}) => _Page(
  order: 4,
  label: 'Agree and continue',
  onMain: ticked.length == _termsLines.length ? onAgree : null,
  body: Builder(
    builder: (context) => _Step(
      title: 'One last thing',
      line: 'Please read and agree to continue.',
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.md,
            children: [
              Expanded(child: _Document(icon: Icons.gavel_rounded, title: 'Terms of use', onTap: () => context.push(termsPath))),
              Expanded(child: _Document(icon: Icons.shield_outlined, title: 'Privacy policy', onTap: () => context.push(privacyPath))),
            ],
          ),
        ),
        MsgGroup(
          children: [
            for (final (i, line) in _termsLines.indexed)
              CheckboxListTile(
                value: ticked.contains(i),
                title: Text(line, style: Theme.of(context).textTheme.bodyLarge),
                controlAffinity: ListTileControlAffinity.leading,
                horizontalTitleGap: 6,
                onChanged: (v) => onTick(i, v!),
              ),
          ],
        ),
      ],
    ),
  ),
);

/// Board `StorageFull`: Android stops taking texts, so say it before anything else.
_Page _storageFull({required VoidCallback onOpen, required VoidCallback onRead}) => _Page(
  order: 6,
  label: 'Free up space',
  onMain: onOpen,
  secondary: ('Read my messages', onRead),
  body: const MsgEmptyState(
    icon: Icons.sd_card_alert_outlined,
    title: 'Phone storage is full. New messages may not arrive.',
    description: 'Android stops taking texts until there is space.',
  ),
);

_Page _makeDefault({required VoidCallback onAsk, required VoidCallback onBack}) => _Page(
  order: 3,
  label: 'Set as default',
  onMain: onAsk,
  onBack: onBack,
  body: const _MakeDefault(),
);

class _MakeDefault extends StatelessWidget {
  const _MakeDefault();

  static const _rows = [
    (Icons.sms_outlined, 'Reads and sorts your texts', 'Only on this phone'),
    (Icons.send_outlined, 'Sends and receives for you', 'With your usual SIM and plan'),
    (Icons.undo_rounded, 'Change it back any time', 'From Android settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
        padding: const EdgeInsets.fromLTRB(MsgSpace.xl, 0, MsgSpace.xl, MsgSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Enter(at: 0, child: Semantics(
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
            )),
            Enter(at: 1, child: Text(
              'Android will ask you to choose. After that, texts arrive here.',
              style: theme.textTheme.bodyLarge!.copyWith(color: cs.onSurfaceVariant),
            )),
            Enter(at: 2, child: Container(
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
            )),
          ],
        ),
      );
  }
}

/// E-01.
_Page _refusedPage({required VoidCallback onAsk, required VoidCallback onLater}) => _Page(
  order: 3.5,
  label: 'Set as default',
  onMain: onAsk,
  secondary: ('Not now', onLater),
  body: const MsgEmptyState(
    icon: Icons.sms_failed_outlined,
    title: 'Set Messages as your SMS app to use it.',
    description: 'No messages have been read. Nothing changes until you choose.',
  ),
);

/// Said on the role lost page.
final _scheduledCountProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.read(composeApiProvider).scheduled(0)).length,
);

/// E-02.
_Page _roleLost({required VoidCallback onAsk, required VoidCallback onSettings}) => _Page(
  order: 5,
  label: 'Set as default',
  onMain: onAsk,
  secondary: ('Settings and backup', onSettings),
  body: Consumer(
    builder: (context, ref, _) {
      final n = ref.watch(_scheduledCountProvider).valueOrNull ?? 0;
      return MsgEmptyState(
        icon: Icons.sync_problem_outlined,
        title: 'Messages is no longer your SMS app. Nothing is sent or received here.',
        description: [
          if (n > 0) '${countWord(n, 'scheduled message')} will not be sent.',
          'Your stars, rules and settings are kept.',
        ].join(' '),
      );
    },
  ),
);
