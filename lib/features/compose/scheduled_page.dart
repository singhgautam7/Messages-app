import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart' show DataEvent, StatusEvent, SystemPage;
import '../../core/channel/compose.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/errors/error_table.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_menu.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/person_avatar.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'compose_api.dart';
import 'schedule_sheet.dart';

enum _Do { send, time, text, sim, copy, delete }

/// Boards Scheduled, ScheduledEmpty and ScheduledMenu.
class ScheduledPage extends ConsumerStatefulWidget {
  const ScheduledPage({this.now = DateTime.now, super.key});
  final DateTime Function() now;

  @override
  ConsumerState<ScheduledPage> createState() => _ScheduledPageState();
}

class _ScheduledPageState extends ConsumerState<ScheduledPage> {
  late final ComposeApi _api = ref.read(composeApiProvider);
  StreamSubscription<Object>? _events;
  List<ComposeScheduled>? _rows;
  bool _failed = false;

  /// Only the rows of the first load fade in; later ones grow.
  bool _fresh = true;

  @override
  void initState() {
    super.initState();
    _events = ref.read(engineEventsProvider).listen((e) {
      if (e is DataEvent && e.what == 'scheduled' || e is StatusEvent) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _api.scheduled(0);
      if (!mounted) return;
      final first = _rows == null;
      setState(() {
        _rows = rows;
        _failed = false;
      });
      if (first) WidgetsBinding.instance.addPostFrameCallback((_) => _fresh = false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  bool get _h24 => switch (ref.read(settingProvider('ui.timeFormat'))) {
    'h24' => true,
    'h12' => false,
    _ => MediaQuery.alwaysUse24HourFormatOf(context),
  };

  Future<void> _report(ComposeResult r) async {
    if (!r.ok && mounted) showMsgSnackBar(context, errorFor(r.errorId, r.args).message, isError: true);
    await _load();
  }

  Future<void> _edit(ComposeScheduled s, {String? text, int? atMs, int? subId}) async =>
      _report(await _api.schedule(s.id, s.chatId, text ?? s.text, atMs ?? s.atMs, subId ?? s.subId ?? -1));

  Future<void> _newTime(ComposeScheduled s) async {
    final status = await ref.read(systemApiProvider).status();
    if (!mounted) return;
    final at = await showScheduleSheet(
      context,
      text: s.text,
      to: 'To ${s.title}${s.simSlot == null ? '' : ', from SIM ${s.simSlot}'}',
      now: widget.now,
      h24: _h24,
      exactAllowed: status.exactAlarms,
      allowAlarms: () => ref.read(systemApiProvider).openPage(SystemPage.exactAlarms, null),
      initial: s.missed ? null : DateTime.fromMillisecondsSinceEpoch(s.atMs),
    );
    if (at != null) await _edit(s, atMs: at.millisecondsSinceEpoch);
  }

  /// Board ScheduledMenu: beside the row that was held.
  Future<void> _menu(ComposeScheduled s, BuildContext row) async {
    final sims = await ref.read(sendApiProvider).sims();
    if (!mounted || !row.mounted) return;
    final choice = await showMsgMenu<_Do>(
      context: row,
      minWidth: 224,
      entries: [
        const MsgMenuEntry(value: _Do.send, label: 'Send now', icon: Icons.send_outlined),
        const MsgMenuEntry(value: _Do.time, label: 'Change time', icon: Icons.schedule_rounded),
        const MsgMenuEntry(value: _Do.text, label: 'Edit text', icon: Icons.edit_outlined),
        if (sims.length > 1) const MsgMenuEntry(value: _Do.sim, label: 'Change SIM', icon: Icons.sim_card_outlined),
        const MsgMenuEntry(value: _Do.copy, label: 'Copy', icon: Icons.content_copy_rounded),
        const MsgMenuEntry(value: _Do.delete, label: 'Delete', icon: Icons.delete_outlined, destructive: true),
      ],
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case _Do.send:
        await _report(await _api.sendScheduledNow(s.id));
      case _Do.time:
        await _newTime(s);
      case _Do.text:
        final text = await showMsgSheet<String>(context, builder: (_) => _EditText(s.text));
        if (text != null && text.trim().isNotEmpty) await _edit(s, text: text);
      case _Do.sim:
        final other = sims.where((x) => x.subId != s.subId).firstOrNull;
        if (other != null) await _edit(s, subId: other.subId);
      case _Do.copy:
        await ref.read(systemApiProvider).copy(s.text, false);
      case _Do.delete:
        final r = await _api.deleteScheduled(s.id);
        if (!mounted) return;
        if (r.ok) {
          showMsgSnackBar(
            context,
            'Scheduled message deleted',
            actionLabel: 'Undo',
            onAction: () async => _report(await _api.restoreScheduled(s.id)),
          );
        }
        await _report(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    ref.watch(settingProvider('ui.timeFormat'));
    final rows = _rows;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    return Scaffold(
      backgroundColor: cs.surface,
      body: MsgHeaderPage(
        header: MsgAppBar(
          showBack: true,
          title: 'Scheduled',
          actions: [AppIconButton(icon: Icons.add_rounded, semanticLabel: 'New message', onPressed: () => context.push(Routes.newMessage))],
        ),
        body: CustomScrollView(
          slivers: [
            MsgHeaderPage.sliverGap(),
            if (_failed)
              SliverFillRemaining(
                hasScrollBody: false,
                child: MsgEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: "Couldn't load",
                  description: 'Scheduled messages are kept.',
                  actionLabel: 'Try again',
                  onAction: _load,
                ),
              )
            else if (rows != null) ...[
              SliverPadding(
                padding: rows.isEmpty ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                sliver: DecoratedSliver(
                  decoration: rows.isEmpty
                      ? const BoxDecoration()
                      : BoxDecoration(color: cs.surfaceContainer, borderRadius: MsgShape.cardR, border: Border.all(color: cs.outlineVariant)),
                  sliver: MsgAnimatedRows<ComposeScheduled>(
                    rows: rows,
                    id: (s) => s.id,
                    empty: const SliverFillRemaining(
                      hasScrollBody: false,
                      child: MsgEmptyState(icon: Icons.schedule_rounded, title: 'Nothing scheduled', description: 'Hold Send in any chat to pick a time.'),
                    ),
                    row: (s, i, _) {
                      final when = '${formatScheduled(s.atMs, h24: _h24)}${s.simSlot == null ? '' : ', SIM ${s.simSlot}'}';
                      final problem = s.errorId != null
                          ? errorFor(s.errorId).message
                          : (s.missed ? errorFor('E-58').message : null);
                      return StaggeredEntrance(
                        index: i,
                        animate: _fresh,
                        child: DecoratedBox(
                          decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: cs.outlineVariant))),
                          child: Material(
                            type: MaterialType.transparency,
                            child: Builder(
                              builder: (row) => InkWell(
                                onTap: () => context.push(Routes.chat(s.chatId)),
                                onLongPress: () {
                                  MsgHaptics.longPress();
                                  _menu(s, row);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 10),
                                  child: Row(
                                    spacing: MsgSpace.md,
                                    children: [
                                      PersonAvatar(senderKey: s.title, colorIndex: s.colorSeed, name: s.title, size: 40),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
                                            // Edited text, time, SIM or a problem cross-fades.
                                            MsgReveal(
                                              alignment: Alignment.topLeft,
                                              child: Text(s.text, key: ValueKey(s.text), maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
                                            ),
                                            MsgReveal(
                                              alignment: Alignment.topLeft,
                                              child: Text(when, key: ValueKey(when), style: theme.textTheme.bodyMedium!.copyWith(color: cs.primary, fontWeight: FontWeight.w600)),
                                            ),
                                            MsgReveal(
                                              alignment: Alignment.topLeft,
                                              child: problem == null
                                                  ? const SizedBox.shrink(key: ValueKey('fine'))
                                                  : Text(problem, key: ValueKey(problem), style: theme.textTheme.bodySmall!.copyWith(color: cs.error, fontWeight: FontWeight.w600)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (rows.isNotEmpty)
                const SliverPadding(
                  padding: EdgeInsets.all(MsgSpace.screenMargin),
                  sliver: SliverToBoxAdapter(child: MsgInfoLine(text: 'The phone must be on and have signal at that time.')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EditText extends StatefulWidget {
  const _EditText(this.text);
  final String text;

  @override
  State<_EditText> createState() => _EditTextState();
}

class _EditTextState extends State<_EditText> {
  late final _field = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Edit text',
    showClose: false,
    actions: AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(_field.text)),
    child: TextField(controller: _field, autofocus: true, minLines: 1, maxLines: 5, textCapitalization: TextCapitalization.sentences),
  );
}
