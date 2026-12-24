import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/data/apis.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import 'about_page.dart';

const _playPage = 'https://play.google.com/store/apps/details?id=com.grs.sms';

/// Board `RateSheet`. Opened by the person only; no rating is asked or kept.
Future<void> showRateSheet(BuildContext context) => showMsgSheet<void>(context, builder: (_) => const _RateSheet());

class _RateSheet extends ConsumerWidget {
  const _RateSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    void rate() {
      ref.read(systemApiProvider).openLink(_playPage);
      Navigator.pop(context);
    }

    return MsgBottomSheet(
      showClose: false,
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: MsgSpace.sm,
        children: [
          AppButton(
            label: 'Send feedback instead',
            type: AppButtonType.text,
            height: 48,
            fullWidth: true,
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.push(Routes.feedback);
            },
          ),
          AppButton(
            label: 'Rate on Google Play',
            icon: Icons.open_in_new_rounded,
            type: AppButtonType.primary,
            fullWidth: true,
            onPressed: rate,
          ),
        ],
      ),
      child: Column(
        spacing: MsgSpace.sm,
        children: [
          const AppIcon(size: 72),
          Padding(
            padding: const EdgeInsets.only(top: MsgSpace.sm),
            child: Text('Enjoying Messages?', textAlign: TextAlign.center, style: tt.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
          ),
          Text(
            'Messages is made by one person. A quick rating helps other people find it.',
            textAlign: TextAlign.center,
            style: tt.bodyLarge!.copyWith(color: cs.onSurfaceVariant),
          ),
          // One button, not five: nothing is chosen here, the rating is given in the store.
          Semantics(
            button: true,
            label: 'Five stars, rate on Google Play',
            excludeSemantics: true,
            onTap: rate,
            child: MsgInkWell(
              onTap: rate,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: MsgSpace.xs,
                  children: [for (var i = 0; i < 5; i++) Icon(Icons.star_rounded, size: 34, color: cs.primary)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
