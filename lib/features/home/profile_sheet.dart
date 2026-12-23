import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../library/actions.dart';
import 'chip_bar.dart' show chipLabels;
import 'home_providers.dart';

const _iconKey = 'home.profileIcon';

/// `mark`, `initial:G` or `emoji:…`.
final profileIconProvider = NotifierProvider<ProfileIconNotifier, String>(ProfileIconNotifier.new);

class ProfileIconNotifier extends Notifier<String> {
  @override
  String build() => ref.watch(prefsProvider).getString(_iconKey) ?? 'mark';

  void choose(String icon) {
    ref.read(prefsProvider).setString(_iconKey, icon);
    state = icon;
  }
}

/// The chosen icon on its disc.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.icon, required this.size});
  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final at = icon.indexOf(':');
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
      child: at < 0
          ? Icon(Icons.forum_rounded, size: size / 2, color: cs.onPrimaryContainer)
          : Text(
              icon.substring(at + 1),
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w600, color: cs.onPrimaryContainer),
            ),
    );
  }
}

/// The header's way into the profile sheet (board Home).
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    button: true,
    label: 'Profile and settings',
    excludeSemantics: true,
    onTap: onPressed,
    child: InkResponse(
      onTap: onPressed,
      radius: MsgSpace.tapTarget / 2,
      child: SizedBox.square(
        dimension: MsgSpace.tapTarget,
        child: Center(child: ProfileAvatar(icon: ref.watch(profileIconProvider), size: 40)),
      ),
    ),
  );
}

/// Board ProfileSheet.
Future<void> showProfileSheet(BuildContext context, WidgetRef ref) async {
  // Read before the sheet opens, so that it doesn't change under the finger.
  final counts = await ref.read(chatsApiProvider).libraryCounts().then<LibraryCounts?>((c) => c, onError: (_) => null);
  if (!context.mounted) return;
  final picked = await showMsgSheet<String>(context, builder: (_) => _ProfileSheet(counts));
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case 'read':
      await _markAll(context, ref);
    case 'icon':
      await showMsgSheet<void>(context, builder: (_) => const ProfileIconSheet());
    default:
      await context.push<void>(picked);
  }
}

/// Boards MarkRead and MarkedRead: at once under All, else asked which.
Future<void> _markAll(BuildContext context, WidgetRef ref) async {
  final state = ref.read(homeProvider);
  var chip = state.chip;
  if (chip != Chip.all) {
    int unread(Chip c) => state.counts[c]?.unreadChats ?? 0;
    String chats(int n) => n == 1 ? '1 chat' : '$n chats';
    final picked = await askSheet<Object>(
      context,
      title: 'Mark as read',
      choices: [
        (value: false, label: 'Cancel', type: AppButtonType.text),
        (value: Chip.all, label: 'All chips, ${chats(unread(Chip.all))}', type: AppButtonType.normal),
        (value: chip, label: '${chipLabels[chip]}, ${chats(unread(chip))}', type: AppButtonType.primary),
      ],
    );
    if (picked is! Chip || !context.mounted) return;
    chip = picked;
  }
  final api = ref.read(chatsApiProvider);
  final result = await api.markAllRead(chip);
  ref.read(homeProvider.notifier).reload();
  if (!context.mounted) return;
  final n = int.tryParse(result.args?.firstOrNull ?? '') ?? 0;
  final token = result.id;
  report(
    context,
    ref,
    result,
    n == 1 ? '1 chat marked as read' : '$n chats marked as read',
    undo: token == null ? null : () async {
      await api.undoMarkRead(token);
      ref.read(homeProvider.notifier).reload();
    },
  );
}

class _ProfileSheet extends ConsumerWidget {
  const _ProfileSheet(this.counts);
  final LibraryCounts? counts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = counts;
    void pick(String value) => Navigator.of(context).pop(value);

    Widget card(List<(IconData, String, String, int?)> rows) => Material(
      color: cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (icon, label, value, count) in rows)
            MsgInkWell(
              material: true,
              onTap: () => pick(value),
              child: Container(
                constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg),
                child: Row(
                  children: [
                    Icon(icon, size: 22, color: cs.onSurfaceVariant),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(label, style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w500)),
                    ),
                    if (count != null && count > 0)
                      Text('$count', style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    return MsgBottomSheet(
      showClose: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              ProfileAvatar(icon: ref.watch(profileIconProvider), size: 48),
              const SizedBox(width: MsgSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Messages', style: theme.textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w600)),
                    Text(
                      'No account. Everything stays on this phone',
                      style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              AppIconButton(icon: Icons.edit_rounded, semanticLabel: 'Change icon', size: 36, onPressed: () => pick('icon')),
            ],
          ),
          card(const [(Icons.done_all_rounded, 'Mark all as read', 'read', null)]),
          card([
            (Icons.schedule_rounded, 'Scheduled', Routes.scheduled, c?.scheduled),
            (Icons.star_rounded, 'Starred', Routes.starred, c?.starred),
            (Icons.archive_rounded, 'Archived', Routes.archived, c?.archived),
            (Icons.block_rounded, 'Spam and blocked', Routes.spam, c?.blocked),
            (Icons.delete_rounded, 'Recycle bin', Routes.bin, c?.bin),
          ]),
          card([
            (Icons.bar_chart_rounded, 'Analytics', Routes.analytics, null),
            (Icons.cloud_upload_rounded, 'Backup', Routes.settingsPage('Backup'), null),
            (Icons.settings_rounded, 'Settings', Routes.settings, null),
            (Icons.verified_user_rounded, 'Permissions', Routes.permissions, null),
            (Icons.help_rounded, 'FAQ', Routes.faq, null),
            (Icons.info_rounded, 'About', Routes.about, null),
          ]),
        ],
      ),
    );
  }
}

/// Board ProfileIcon.
class ProfileIconSheet extends ConsumerStatefulWidget {
  const ProfileIconSheet({super.key});

  @override
  ConsumerState<ProfileIconSheet> createState() => _ProfileIconSheetState();
}

class _ProfileIconSheetState extends ConsumerState<ProfileIconSheet> {
  late final String _was = ref.read(profileIconProvider);
  late String _kind = _was.split(':').first;
  late final _initial = TextEditingController(text: _kind == 'initial' ? _was.substring(8) : 'M');
  late final _emoji = TextEditingController(text: _kind == 'emoji' ? _was.substring(6) : '🙂');

  @override
  void dispose() {
    _initial.dispose();
    _emoji.dispose();
    super.dispose();
  }

  /// One character as it is seen, or the app mark for none.
  String get _value {
    if (_kind == 'mark') return 'mark';
    final text = (_kind == 'initial' ? _initial : _emoji).text.trim().characters;
    if (text.isEmpty) return 'mark';
    return '$_kind:${_kind == 'initial' ? text.first.toUpperCase() : text.first}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget option(String kind, String label, Widget child) {
      final on = _kind == kind;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: () => setState(() => _kind = kind),
        child: Material(
          color: on ? cs.primary : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(on ? MsgShape.large : MsgShape.full),
          child: InkWell(
            borderRadius: BorderRadius.circular(on ? MsgShape.large : MsgShape.full),
            onTap: () => setState(() => _kind = kind),
            child: SizedBox.square(
              dimension: 56,
              child: Center(
                child: IconTheme(
                  data: IconThemeData(color: on ? cs.onPrimary : cs.onSurface, size: 26),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: on ? cs.onPrimary : cs.onSurface),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return MsgBottomSheet(
      title: 'Your icon',
      showClose: false,
      description: 'Shown at the top of Home. Only you see it.',
      actions: AppButton(
        label: 'Save',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: () {
          ref.read(profileIconProvider.notifier).choose(_value);
          Navigator.of(context).pop();
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: MsgSpace.lg,
        children: [
          Row(
            spacing: MsgSpace.md,
            children: [
              option('mark', 'App mark', const Icon(Icons.forum_rounded)),
              option(
                'initial',
                'Initial',
                Text(_initial.text.characters.isEmpty ? 'A' : _initial.text.characters.first.toUpperCase()),
              ),
              option('emoji', 'Emoji', const Icon(Icons.mood_rounded)),
            ],
          ),
          if (_kind != 'mark')
            TextField(
              controller: _kind == 'initial' ? _initial : _emoji,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: _kind == 'initial' ? 'Initial' : 'Emoji'),
            ),
        ],
      ),
    );
  }
}
