import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/channel/safety.g.dart';
import '../../core/data/apis.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/msg_progress.dart';
import '../../shared/widgets/password_focus.dart';
import '../settings/setting_rows.dart';
import 'page_frame.dart';
import 'safety_providers.dart';

/// Rows of the Backup settings page. A job that is already running is shown instead.
Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  if (await _showRunning(context, ref)) return;
  if (!context.mounted) return;
  final password = await showMsgSheet<String>(context, builder: (_) => const PasswordSheet());
  if (password == null || !context.mounted) return;
  if (await ref.read(safetyApiProvider).export(password, uiSettingsJson(ref)) && context.mounted) {
    unawaited(context.push(Routes.backup));
  }
}

Future<void> pickBackup(BuildContext context, WidgetRef ref) async {
  if (await _showRunning(context, ref)) return;
  if (await ref.read(safetyApiProvider).pickBackup() && context.mounted) unawaited(context.push(Routes.backup));
}

Future<bool> _showRunning(BuildContext context, WidgetRef ref) async {
  final phase = (await ref.read(safetyApiProvider).backupStatus()).phase;
  final busy = phase == SafetyPhase.writing || phase == SafetyPhase.reading || phase == SafetyPhase.restoring;
  if (busy && context.mounted) unawaited(context.push(Routes.backup));
  return busy;
}

/// A filled password field with its eye.
class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.label, required this.controller, required this.onChanged, this.next = false});
  final String label;
  final TextEditingController controller;
  final bool next;
  final VoidCallback onChanged;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.sm,
      children: [
        MsgSectionHeader(title: widget.label),
        PasswordFocus(
          child: TextField(
            controller: widget.controller,
            obscureText: _hidden,
            textInputAction: widget.next ? TextInputAction.next : TextInputAction.done,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => widget.onChanged(),
            decoration: InputDecoration(
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                icon: MsgReveal(
                  axis: Axis.horizontal,
                  child: Icon(key: ValueKey(_hidden), _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
                color: theme.colorScheme.onSurfaceVariant,
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Board `BackupPassword`. Pops the password, or '' for a file without one.
class PasswordSheet extends StatefulWidget {
  const PasswordSheet({super.key});

  @override
  State<PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<PasswordSheet> {
  final _first = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    _first.dispose();
    _again.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = _first.text;
    final b = _again.text;
    return MsgBottomSheet(
      title: 'Set a password',
      showClose: false,
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: MsgSpace.sm,
        children: [
          AppButton(
            label: 'Save without a password',
            type: AppButtonType.text,
            height: 48,
            fullWidth: true,
            onPressed: () => Navigator.pop(context, ''),
          ),
          AppButton(
            label: 'Choose where to save',
            type: AppButtonType.primary,
            fullWidth: true,
            onPressed: a.isNotEmpty && a == b ? () => Navigator.pop(context, a) : null,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.lg,
        children: [
          const MsgInfoLine(icon: Icons.warning_amber_outlined, text: 'There is no way to recover this password. Without it the file cannot be opened.'),
          _PasswordField(label: 'Password', next: true, controller: _first, onChanged: () => setState(() {})),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PasswordField(label: 'Repeat password', controller: _again, onChanged: () => setState(() {})),
              _Warning(b.isNotEmpty && b.length >= a.length && a != b ? "Passwords don't match." : null),
            ],
          ),
        ],
      ),
    );
  }
}

/// Boards `BackupProgress` and `RestorePreview`, and how a job ends.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  final _password = TextEditingController();

  /// Kept for the title once the preview is gone.
  bool _xml = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Each phase turns into the next.
  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(backupProvider.select((s) => s.valueOrNull?.phase));
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    return AnimatedSwitcher(
      duration: off ? Duration.zero : MsgMotion.fxDefault,
      switchInCurve: MsgMotion.curveEffects,
      switchOutCurve: MsgMotion.curveEffects,
      child: KeyedSubtree(key: ValueKey(phase), child: _phase(context)),
    );
  }

  Widget _phase(BuildContext context) {
    final status = ref.watch(backupProvider);
    final api = ref.read(safetyApiProvider);
    Future<void> then(Future<void> Function() act) async {
      await act();
      await ref.read(backupProvider.notifier).refresh();
    }

    final s = status.valueOrNull;
    if (s == null) {
      return SafetyFrame(
        title: 'Backup',
        children: [
          if (status.hasError)
            MsgEmptyState(
              icon: Icons.error_outline_rounded,
              title: "Couldn't open that file.",
              description: '',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(backupProvider),
            ),
        ],
      );
    }
    _xml = s.preview?.fromXml ?? _xml;
    final restoring = _xml ? 'Import' : 'Restore';

    return switch (s.phase) {
      SafetyPhase.writing => SafetyFrame(
        title: 'Export',
        bottom: [_cancel(() => then(api.cancelBackup))],
        children: [
          _Progress('Saving messages', s.done, s.total),
          const MsgInfoLine(text: 'You can leave this page.'),
        ],
      ),
      SafetyPhase.reading => SafetyFrame(
        title: restoring,
        bottom: [_cancel(() => then(api.cancelBackup))],
        children: [_Progress('Checking the file', s.done, 0)],
      ),
      SafetyPhase.restoring => SafetyFrame(
        title: restoring,
        bottom: [_cancel(() => then(api.cancelBackup))],
        children: [
          _Progress('Reading messages', s.done, s.total),
          const MsgInfoLine(text: 'You can leave this page. Existing messages are never deleted or replaced.'),
        ],
      ),
      SafetyPhase.needPassword => SafetyFrame(
        title: restoring,
        bottom: [
          AppButton(
            label: 'Open backup',
            type: AppButtonType.primary,
            fullWidth: true,
            onPressed: _password.text.isEmpty ? null : () => then(() => api.openBackup(_password.text)),
          ),
        ],
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PasswordField(label: 'Password', controller: _password, onChanged: () => setState(() {})),
              _Warning(s.error == SafetyError.wrongPassword ? 'Wrong password.' : null),
            ],
          ),
        ],
      ),
      SafetyPhase.preview => _preview(context, s, restoring, () => then(api.confirmRestore)),
      SafetyPhase.saved => _Done(title: 'Export', heading: 'Backup saved', line: '${_count(s.done)} messages'),
      SafetyPhase.restored => _Done(
        title: restoring,
        heading: s.failed == 0
            ? 'Restored ${_count(s.added)} messages'
            : 'Imported ${_count(s.added)} of ${_count(s.added + s.failed)}.',
        line: s.failed == 0 ? '' : "${_count(s.failed)} messages couldn't be restored.",
        retry: s.failed == 0 ? null : () => then(api.confirmRestore),
      ),
      SafetyPhase.failed => _failed(context, s.error),
      SafetyPhase.idle => const SafetyFrame(
        title: 'Backup',
        children: [
          MsgEmptyState(icon: Icons.save_outlined, title: 'Nothing is running', description: 'Start from Settings, Backup.'),
        ],
      ),
    };
  }

  Widget _cancel(VoidCallback onPressed) =>
      AppButton(label: 'Cancel', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: onPressed);

  Widget _preview(BuildContext context, SafetyBackupStatus s, String title, VoidCallback confirm) {
    final p = s.preview!;
    final fresh = p.messages - p.already;
    String day(int ms) => formatDate(ms).split(',').first;
    Widget row(IconData icon, String label, String? line, int n) => RowShell(
      icon: icon,
      label: label,
      line: line,
      trailing: Text(_count(n), style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
    );
    return SafetyFrame(
      title: title,
      bottom: [
        // One place for both, so that a notice brings no gap of its own when there is none.
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MsgReveal(
              child: switch (s.error) {
                SafetyError.noRole => const Padding(
                  key: ValueKey('role'),
                  padding: EdgeInsets.only(bottom: MsgSpace.sm),
                  child: MsgInfoLine(text: 'Set Messages as your SMS app to use it.'),
                ),
                SafetyError.storageFull => Column(
                  key: const ValueKey('full'),
                  spacing: MsgSpace.sm,
                  children: [
                    const MsgInfoLine(text: 'Phone storage is full.'),
                    AppButton(
                      label: 'Free up space',
                      type: AppButtonType.text,
                      height: 48,
                      fullWidth: true,
                      onPressed: () => ref.read(systemApiProvider).openPage(SystemPage.storage, null),
                    ),
                    const SizedBox.shrink(),
                  ],
                ),
                _ => null,
              },
            ),
            AppButton(
              label: fresh == 0 ? 'Nothing new to restore' : '$title ${_count(fresh)} messages',
              type: AppButtonType.primary,
              fullWidth: true,
              // Running it again also brings back stars and rules.
              onPressed: p.messages == 0 ? null : confirm,
            ),
          
          ],
        ),
      ],
      children: [
        MsgGroup(
          children: [
            row(Icons.chat_outlined, 'Messages', p.messages == 0 ? null : '${day(p.oldestMs)} to ${day(p.newestMs)}', p.messages),
            row(Icons.content_copy_rounded, 'Already on this phone', 'Will be skipped', p.already),
            row(Icons.image_outlined, 'Pictures and files', null, p.files),
            if (p.unknownSim > 0)
              row(
                Icons.sim_card_outlined,
                'From a SIM not in this phone',
                p.asSlot == 0 ? null : 'Will show as SIM ${p.asSlot}',
                p.unknownSim,
              ),
          ],
        ),
        const MsgInfoLine(text: 'Restore only adds. It never deletes or replaces messages.'),
      ],
    );
  }

  Widget _failed(BuildContext context, SafetyError error) {
    final (title, action) = switch (error) {
      SafetyError.newerVersion => ('Update Messages to restore this backup.', 'Open Play Store'),
      SafetyError.cantOpen => ("Couldn't open that file.", 'Choose again'),
      SafetyError.notSaved => ('Backup not saved.', 'Choose again'),
      _ => ("This file can't be read.", 'Choose another file'),
    };
    return SafetyFrame(
      title: 'Backup',
      children: [
        MsgEmptyState(
          icon: Icons.error_outline_rounded,
          title: title,
          description: '',
          actionLabel: action,
          onAction: () async {
            if (error == SafetyError.newerVersion) {
              await ref.read(systemApiProvider).openLink('https://play.google.com/store/apps/details?id=com.grs.sms');
            } else {
              await ref.read(safetyApiProvider).cancelBackup();
              if (!context.mounted) return;
              await (error == SafetyError.notSaved ? exportBackup : pickBackup)(context, ref);
              await ref.read(backupProvider.notifier).refresh();
            }
          },
        ),
      ],
    );
  }
}

String _count(int n) => formatCount(n);

/// A title, "6,240 of 10,000" and the bar.
class _Progress extends StatelessWidget {
  const _Progress(this.title, this.done, this.total);
  final String title;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.md,
      children: [
        Text(title, style: tt.titleLarge),
        AnimatedValueText(
          value: done.toDouble(),
          text: total == 0 ? _count(done) : '${_count(done)} of ${_count(total)}',
          style: tt.bodyLarge!.copyWith(color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        // The total arrives after the first count: the bar opens rather than pops in.
        MsgReveal(child: total > 0 ? MsgLinearProgress(value: (done / total).clamp(0, 1), height: 8, flat: true) : null),
      ],
    );
  }
}

/// An error line under a field, which opens as it appears.
class _Warning extends StatelessWidget {
  const _Warning(this.text);
  final String? text;

  @override
  Widget build(BuildContext context) => MsgReveal(
    child: text == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: MsgSpace.lg),
            child: SizedBox(width: double.infinity, child: Text(text!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ),
  );
}

class _Done extends ConsumerWidget {
  const _Done({required this.title, required this.heading, required this.line, this.retry});
  final String title;
  final String heading;
  final String line;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafetyFrame(
    title: title,
    bottom: [
      if (retry != null)
        AppButton(label: 'Try again', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: retry),
      AppButton(
        label: 'Done',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: () {
          unawaited(ref.read(safetyApiProvider).cancelBackup());
          context.pop();
        },
      ),
    ],
    // Board `ImportDone`: a tick, the numbers and what did not make it, from the top left.
    children: [
      StaggeredEntrance(
        index: 0,
        child: Builder(
          builder: (context) {
            final tt = Theme.of(context).textTheme;
            return Padding(
              padding: const EdgeInsets.only(top: MsgSpace.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MsgSpace.sm,
                children: [
                  Icon(Icons.check_circle_rounded, size: 48, color: context.msg.moneyIn),
                  Text(heading, style: tt.titleLarge),
                  if (line.isNotEmpty)
                    Text(line, style: tt.bodyLarge!.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}
