import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';

const _seen = 'home.firstCardSeen';

/// Whether the one-time card is still to be shown.
final firstCardProvider = NotifierProvider<FirstCardNotifier, bool>(FirstCardNotifier.new);

class FirstCardNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(prefsProvider).getBool(_seen) != true;

  void close() {
    ref.read(prefsProvider).setBool(_seen, true);
    state = false;
  }
}

/// Board HomeFirstCard.
class FirstCard extends ConsumerWidget {
  const FirstCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.xs, MsgSpace.screenMargin, MsgSpace.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.lg, MsgSpace.lg, MsgSpace.sm),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Your texts are sorted',
                    style: theme.textTheme.titleMedium!.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                AppIconButton(
                  icon: Icons.close_rounded,
                  semanticLabel: 'Close',
                  size: 36,
                  onPressed: ref.read(firstCardProvider.notifier).close,
                ),
              ],
            ),
            Text(
              'The categories above hold each kind of message. If one lands in the wrong place, hold the chat and choose '
              'Move to.',
              style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
            ),
            Transform.translate(
              offset: const Offset(-MsgSpace.lg, 0),
              child: AppButton(
                label: 'Import a backup file',
                type: AppButtonType.text,
                height: 48,
                onPressed: () => context.push(Routes.settingsPage('Backup')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
