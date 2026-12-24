import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import 'about_page.dart';

/// Board `AppLock`.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key, required this.onUnlock});
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Material(
      color: cs.surface,
      // A little above the middle, as on the board.
      child: Align(
        alignment: const Alignment(0, -0.18),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(MsgSpace.xl),
          // Over a cover that is already whole.
          child: StaggeredEntrance(index: 0, child: Column(
            spacing: MsgSpace.md,
            children: [
              const AppIcon(size: 80),
              Text('Messages is locked', style: tt.titleLarge),
              Text(
                'Use your fingerprint, face or screen lock',
                textAlign: TextAlign.center,
                style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: MsgSpace.xl),
              // No tooltip: this is above the navigator, which holds the overlay.
              IconButton.filledTonal(
                iconSize: 44,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(88),
                  backgroundColor: cs.primaryContainer,
                  foregroundColor: cs.onPrimaryContainer,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MsgShape.extraLarge)),
                ),
                onPressed: onUnlock,
                icon: const Icon(Icons.fingerprint_rounded, semanticLabel: 'Unlock'),
              ),
            ],
          )),
        ),
      ),
    );
  }
}
