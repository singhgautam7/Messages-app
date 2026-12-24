import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/format.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/settings_anchor.dart';
import '../settings/setting_rows.dart';
import 'backup_page.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

/// Board `BackupExport`: what goes into the file, then the password.
class ExportPage extends ConsumerWidget {
  const ExportPage({super.key, this.highlight});

  /// The switch a settings search opened this page for.
  final String? highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final catalog = ref.watch(catalogProvider);
    // Without the numbers, the plain words: never a zero that may be wrong.
    final info = ref.watch(exportInfoProvider).valueOrNull;
    final all = info == null || info.messages == 0
        ? 'SMS and MMS'
        : '${formatCount(info.messages)} SMS and MMS, ${formatDay(info.oldestMs)} to ${formatDay(info.newestMs)}';
    Widget row(String key, [String? sub]) => SettingsAnchor(key, child: SettingRow(catalog[key], sub: sub));
    return SettingsHighlight(
      rowId: highlight,
      child: SafetyFrame(
        title: 'Export',
        bottom: [
          AppButton(label: 'Continue', type: AppButtonType.primary, fullWidth: true, onPressed: () => exportBackup(context, ref)),
        ],
        children: [
          MsgGroup(
            children: [
              MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.all(MsgSpace.lg),
                  child: Row(
                    spacing: MsgSpace.md,
                    children: [
                      Icon(Icons.chat_rounded, color: cs.primary),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('All your messages', style: tt.titleMedium),
                            Text(
                              all,
                              style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.check_circle_rounded, color: cs.primary, semanticLabel: 'Included'),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const MsgSectionHeader(title: 'Also include'),
              MsgGroup(
                children: [
                  row('backup.otp', info == null || info.otp == 0 ? null : '${formatCount(info.otp)} ${info.otp == 1 ? 'code' : 'codes'} you received'),
                  row('backup.media', info == null || info.mediaBytes == 0 ? null : 'MMS attachments, ${formatBytes(info.mediaBytes)}'),
                  row('backup.settings'),
                ],
              ),
            ],
          ),
          const MsgInfoLine(icon: Icons.lock_outlined, text: 'The file is locked with a password you choose next.'),
        ],
      ),
    );
  }
}
