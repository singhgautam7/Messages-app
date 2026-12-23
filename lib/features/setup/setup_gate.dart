import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_empty_state.dart';

/// [child] (Home) unless Messages is not the SMS app. Home is shown while the status is
/// still being read, so start-up never waits for it.
class SetupGate extends ConsumerStatefulWidget {
  const SetupGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<SetupGate> createState() => _SetupGateState();
}

class _SetupGateState extends ConsumerState<SetupGate> {
  bool _refused = false;

  Future<void> _ask() async {
    final granted = await ref.read(systemApiProvider).requestRole();
    if (!mounted) return;
    setState(() => _refused = !granted);
    await ref.read(statusProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(statusProvider).valueOrNull;
    if (status == null || status.isDefault) return widget.child;
    if (status.wasDefault) return _RoleLost(status: status, onAsk: _ask);
    if (_refused) return _Refused(onAsk: _ask, onLater: () => setState(() => _refused = false));
    return _MakeDefault(onAsk: _ask);
  }
}

/// Content that scrolls, with its buttons pinned at the bottom; the main one is lowest.
class _SetupFrame extends StatelessWidget {
  const _SetupFrame({required this.body, required this.onAsk, this.secondary});
  final Widget body;
  final VoidCallback onAsk;
  final (String, VoidCallback)? secondary;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The header the later setup steps will use.
          const SizedBox(height: 74),
          Expanded(child: SingleChildScrollView(child: body)),
          Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.sm, MsgSpace.screenMargin, MsgSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.sm,
              children: [
                if (secondary != null)
                  AppButton(label: secondary!.$1, type: AppButtonType.text, fullWidth: true, onPressed: secondary!.$2),
                AppButton(
                  label: 'Set as default',
                  type: AppButtonType.primary,
                  height: 56,
                  fullWidth: true,
                  onPressed: onAsk,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _MakeDefault extends StatelessWidget {
  const _MakeDefault({required this.onAsk});
  final VoidCallback onAsk;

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
      onAsk: onAsk,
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
    onAsk: onAsk,
    secondary: ('Not now', onLater),
    body: const MsgEmptyState(
      icon: Icons.sms_failed_rounded,
      title: 'Set Messages as your SMS app to use it.',
      description: 'No messages have been read. Nothing changes until you choose.',
    ),
  );
}

/// E-02.
class _RoleLost extends StatelessWidget {
  const _RoleLost({required this.status, required this.onAsk});
  final Status status;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) => _SetupFrame(
    onAsk: onAsk,
    secondary: ('Settings and backup', () => context.push(Routes.settings)),
    body: const MsgEmptyState(
      icon: Icons.sms_failed_rounded,
      title: 'Messages is no longer your SMS app. Nothing is sent or received here.',
      description: 'Your stars, rules and settings are kept.',
    ),
  );
}
