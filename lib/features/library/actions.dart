import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_chips.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../home/chip_bar.dart' show chipLabels;
import '../home/home_providers.dart' show errorTextProvider;

/// One choice of [askSheet]; the last one is the main button, the lowest.
typedef Choice<T> = ({T value, String label, AppButtonType type});

/// A question with its answers stacked, least important first (boards DeleteAsk, BinOffAsk, RecycleEmptyAsk).
Future<T?> askSheet<T>(BuildContext context, {required String title, String? body, required List<Choice<T>> choices}) =>
    showMsgSheet<T>(
      context,
      builder: (sheet) => MsgBottomSheet(
        title: title,
        showClose: false,
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MsgSpace.sm,
          children: [
            for (final c in choices)
              AppButton(
                label: c.label,
                type: c.type,
                height: 48,
                fullWidth: true,
                onPressed: () => Navigator.of(sheet).pop(c.value),
              ),
          ],
        ),
        child: body == null
            ? const SizedBox.shrink()
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  body,
                  style: Theme.of(sheet).textTheme.bodyMedium!
                      .copyWith(color: Theme.of(sheet).colorScheme.onSurfaceVariant),
                ),
              ),
      ),
    );

/// Cancel, then the one that does it.
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  String? body,
  required String action,
  String cancel = 'Cancel',
  bool destructive = true,
}) async =>
    await askSheet<bool>(
      context,
      title: title,
      body: body,
      choices: [
        (value: false, label: cancel, type: AppButtonType.text),
        (value: true, label: action, type: destructive ? AppButtonType.danger : AppButtonType.primary),
      ],
    ) ??
    false;

/// Board BinOffAsk. True to turn the bin off.
Future<bool> confirmBinOff(BuildContext context) => confirmSheet(
  context,
  title: 'Turn the recycle bin off?',
  body: 'Deleted messages will be gone for good, including the ones Messages deletes for you.',
  cancel: 'Keep it on',
  action: 'Turn off',
);

int binDays(WidgetRef ref) => ref.read(settingProvider('cleanup.binDays')) as int;

/// Shows why it was refused, or [message] with Undo. False when refused.
bool report(BuildContext context, WidgetRef ref, Result result, String message, {Future<void> Function()? undo}) {
  if (!context.mounted) return result.ok;
  if (!result.ok) {
    showMsgSnackBar(context, ref.read(errorTextProvider)(result.errorId ?? 'E-49'), isError: true);
    return false;
  }
  showMsgSnackBar(context, message, actionLabel: undo == null ? null : 'Undo', onAction: undo);
  return true;
}

void _deleted(BuildContext context, WidgetRef ref, Result result, String message) {
  final api = ref.read(chatsApiProvider);
  final batch = result.id;
  report(context, ref, result, message, undo: batch == null ? null : () => api.undoDelete(batch));
}

String _gone(int days) => days == 0
    ? 'This cannot be undone.'
    : 'Deleted messages stay in the recycle bin for $days days.';

/// Delete whole chats, or only the messages of [chip] (board DeleteAsk). [hide] takes the rows away at once.
/// False when nothing was deleted.
Future<bool> deleteChats(
  BuildContext context,
  WidgetRef ref,
  List<ChatRow> rows,
  Chip chip, {
  Future<Result> Function(List<int> ids, Future<Result> Function() run)? hide,
}) async {
  if (rows.isEmpty) return false;
  final api = ref.read(chatsApiProvider);
  final ids = [for (final r in rows) r.chatId];
  final days = binDays(ref);
  final who = rows.length == 1 ? rows.single.title : '${rows.length} chats';
  final others = chip == Chip.all ? 0 : await api.otherMessages(ids, chip);
  if (!context.mounted) return false;
  var scope = chip;
  if (others > 0) {
    final picked = await askSheet<Object>(
      context,
      title: 'Delete $who?',
      body: '${rows.length == 1 ? 'This chat also has' : 'These chats also have'} '
          'messages in other categories. ${_gone(days)}',
      choices: [
        (value: false, label: 'Cancel', type: AppButtonType.text),
        (value: Chip.all, label: rows.length == 1 ? 'The whole chat' : 'The whole chats', type: AppButtonType.danger),
        (value: chip, label: 'Only the ${chipLabels[chip]} messages', type: AppButtonType.primary),
      ],
    );
    if (picked is! Chip) return false;
    scope = picked;
  } else if (rows.length > 1 || days == 0) {
    if (!await confirmSheet(context, title: 'Delete $who?', body: _gone(days), action: 'Delete')) return false;
  }
  if (!context.mounted) return false;
  Future<Result> run() => api.deleteChats(ids, scope);
  final result = hide == null ? await run() : await hide(ids, run);
  if (!context.mounted) return false;
  _deleted(context, ref, result, rows.length == 1 ? 'Chat deleted' : '${rows.length} chats deleted');
  return result.ok;
}

/// Delete messages of a chat. Asks only when the bin is off.
Future<bool> deleteMessages(BuildContext context, WidgetRef ref, List<int> messageIds) async {
  if (messageIds.isEmpty) return false;
  final many = messageIds.length > 1;
  if (binDays(ref) == 0 &&
      !await confirmSheet(
        context,
        title: many ? 'Delete ${messageIds.length} messages?' : 'Delete message?',
        body: 'This cannot be undone.',
        action: 'Delete',
      )) {
    return false;
  }
  if (!context.mounted) return false;
  final result = await ref.read(threadApiProvider).deleteMessages(messageIds);
  if (!context.mounted) return false;
  _deleted(context, ref, result, many ? '${messageIds.length} messages deleted' : 'Message deleted');
  return result.ok;
}

/// Board ChatMenu's Block, with the words of the study's 03 section 14.
Future<bool> blockChats(BuildContext context, WidgetRef ref, List<int> chatIds, String who) async {
  if (!await confirmSheet(
    context,
    title: 'Block $who?',
    body: 'Messages from this sender will go to Spam and blocked without a notification. This is only on this phone.',
    action: 'Block',
  )) {
    return false;
  }
  if (!context.mounted) return false;
  final api = ref.read(chatsApiProvider);
  final result = await api.setBlocked(chatIds, true);
  if (!context.mounted) return false;
  return report(context, ref, result, '$who blocked', undo: () => api.setBlocked(chatIds, false));
}

/// Move to (board MoveTo). With [messageId] the person also chooses "Only this message"; chats get a sender
/// rule each. [mobile]: a mobile number can't be a bank or the government.
Future<bool> moveTo(
  BuildContext context,
  WidgetRef ref, {
  List<int> chatIds = const [],
  int? messageId,
  required bool mobile,
  Chip? current,
}) async {
  final picked = await showMsgSheet<(Chip, bool)>(
    context,
    builder: (_) => MoveSheet(fromMessage: messageId != null, mobile: mobile, current: current),
  );
  if (picked == null || !context.mounted) return false;
  final (chip, always) = picked;
  final api = ref.read(chatsApiProvider);
  final result = messageId == null
      ? await api.moveChats(chatIds, chip)
      : await ref.read(threadApiProvider).moveMessage(messageId, chip, always);
  if (!context.mounted) return false;
  final token = result.id;
  return report(
    context,
    ref,
    result,
    'Moved to ${chipLabels[chip]}',
    undo: token == null ? null : () => api.undoMove(token),
  );
}

class MoveSheet extends StatefulWidget {
  const MoveSheet({super.key, required this.fromMessage, required this.mobile, this.current});
  final bool fromMessage;
  final bool mobile;
  final Chip? current;

  static List<Chip> chips(bool mobile) => [
    for (final c in Chip.values)
      if (c != Chip.all && !(mobile && (c == Chip.transactions || c == Chip.government))) c,
  ];

  @override
  State<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<MoveSheet> {
  bool _always = true;
  late Chip _chip = MoveSheet.chips(widget.mobile).firstWhere((c) => c == widget.current, orElse: () => Chip.personal);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final chips = MoveSheet.chips(widget.mobile);
    return MsgBottomSheet(
      title: 'Move to',
      showClose: false,
      actions: AppButton(
        label: 'Move',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: () => context.pop((_chip, _always)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          if (widget.fromMessage)
            Wrap(
              spacing: MsgSpace.sm,
              children: [
                for (final (label, v) in const [('All from this sender', true), ('Only this message', false)])
                  MsgChip(label: label, selected: _always == v, showCheck: false, onTap: () => setState(() => _always = v)),
              ],
            ),
          Material(
            color: cs.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MsgShape.largeIncreased),
              side: BorderSide(color: cs.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, c) in chips.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: cs.outlineVariant),
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: c == _chip,
                    child: MsgInkWell(
                      material: true,
                      onTap: () => setState(() => _chip = c),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 56),
                        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
                        child: Row(
                          children: [
                            Icon(
                              c == _chip ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                              size: 22,
                              color: c == _chip ? cs.primary : cs.outline,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                chipLabels[c]!,
                                style: theme.textTheme.titleMedium!.copyWith(
                                  fontSize: 16,
                                  fontWeight: c == _chip ? FontWeight.w600 : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.mobile)
            Text(
              "Transactions and Government can't be chosen for a mobile number.",
              style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
