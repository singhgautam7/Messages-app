import 'package:flutter/material.dart' hide Chip;

import '../../../core/channel/api.g.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/msg_bottom_sheet.dart';
import 'sheets.dart';

enum Attach { photos, camera, video, file, contact, schedule }

/// Board AttachSheet. Schedule is for text only: it is off with something attached.
class AttachSheet extends StatelessWidget {
  const AttachSheet({required this.maxWords, required this.hasFiles, super.key});

  /// "300 KB".
  final String maxWords;
  final bool hasFiles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const items = [
      (Attach.photos, Icons.photo_outlined, 'Photos'),
      (Attach.camera, Icons.photo_camera_outlined, 'Camera'),
      (Attach.video, Icons.videocam_outlined, 'Video'),
      (Attach.file, Icons.insert_drive_file_outlined, 'File'),
      (Attach.contact, Icons.person_outline_rounded, 'Contact card'),
      (Attach.schedule, Icons.schedule_rounded, 'Schedule'),
    ];
    Widget tile((Attach, IconData, String) item) {
      final (value, icon, label) = item;
      final off = value == Attach.schedule && hasFiles;
      return Expanded(
        child: Semantics(
          button: true,
          enabled: !off,
          child: InkWell(
            borderRadius: MsgShape.cardR,
            onTap: off ? null : () => Navigator.of(context).pop(value),
            child: Column(
              spacing: MsgSpace.sm,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: off ? cs.surfaceContainerHigh : cs.primaryContainer, borderRadius: MsgShape.largeR),
                  child: Icon(icon, color: off ? cs.onSurfaceVariant : cs.onPrimaryContainer),
                ),
                Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      );
    }

    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    return MsgBottomSheet(
      title: 'Attach',
      showClose: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.lg,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final i in items.take(3)) tile(i)]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final i in items.skip(3)) tile(i)]),
          Row(
            spacing: MsgSpace.sm,
            children: [
              Icon(Icons.info_outline_rounded, size: 20, color: cs.onSurfaceVariant),
              Expanded(
                child: Text(
                  hasFiles ? 'Only text can be scheduled.' : 'Your network allows up to $maxWords. Pictures are made smaller to fit.',
                  style: muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef MoveChoice = ({Chip chip, bool always});

/// Board MoveTo. A mobile number can't be Transactions or Government.
class MoveSheet extends StatefulWidget {
  const MoveSheet({required this.number, required this.current, required this.askScope, super.key});
  final bool number;
  final Chip? current;

  /// False moves the whole sender (from the chat menu).
  final bool askScope;

  @override
  State<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<MoveSheet> {
  bool _always = true;
  late Chip? _chip = widget.current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final chips = [
      for (final c in chipNames.keys)
        if (!widget.number || (c != Chip.transactions && c != Chip.government)) c,
    ];
    return MsgBottomSheet(
      title: 'Move to',
      showClose: false,
      actions: AppButton(
        label: 'Move',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: _chip == null ? null : () => Navigator.of(context).pop<MoveChoice>((chip: _chip!, always: _always)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          if (widget.askScope)
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: true, label: Text('All from this sender')), ButtonSegment(value: false, label: Text('Only this message'))],
              selected: {_always},
              onSelectionChanged: (s) => setState(() => _always = s.first),
            ),
          Wrap(
            spacing: MsgSpace.sm,
            children: [
              for (final c in chips) ChoiceChip(label: Text(chipNames[c]!), selected: _chip == c, showCheckmark: false, onSelected: (_) => setState(() => _chip = c)),
            ],
          ),
          if (widget.number) Text("Transactions and Government can't be chosen for a mobile number.", style: muted),
        ],
      ),
    );
  }
}

enum ScamChoice { notSpam, block }

/// Board ScamWhy.
class ScamWhySheet extends StatelessWidget {
  const ScamWhySheet({required this.reasons, super.key});
  final List<ScamReason> reasons;

  static (IconData, String, String) _words(ScamReason r) => switch (r.id) {
    'number' => (Icons.dialpad_rounded, 'Unknown mobile number', 'Real companies use a business sender'),
    'sender' => (Icons.help_outline_rounded, 'Unknown sender', 'It is not a business we know'),
    'link' => (Icons.link_rounded, 'Has a link', 'It asks you to open a website'),
    'pressure' => (Icons.timer_outlined, 'Pushes you to act', r.quote ?? ''),
    _ => (Icons.key_off_outlined, 'Asks for something secret', r.quote ?? ''),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return MsgBottomSheet(
      title: 'Why this warning',
      showClose: false,
      actions: Column(
        spacing: MsgSpace.sm,
        children: [
          AppButton(label: 'Not spam', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(ScamChoice.notSpam)),
          AppButton(label: 'Block', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(ScamChoice.block)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in reasons)
            if (_words(r) case (final icon, final title, final detail))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: cs.onSurfaceVariant),
                title: Text(title, style: theme.textTheme.titleMedium),
                subtitle: detail.isEmpty ? null : Text(detail),
              ),
          Text(
            'This is a guess from the text on your phone. Check with the sender before paying.',
            style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// A list of choices: held links, the chat menu on small things.
class ChoiceSheet<T> extends StatelessWidget {
  const ChoiceSheet({required this.items, this.title, super.key});
  final String? title;
  final List<(T, IconData, String)> items;

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: title,
    showClose: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (value, icon, label) in items)
          ListTile(
            minTileHeight: MsgSpace.tapTarget,
            leading: Icon(icon),
            title: Text(label, style: Theme.of(context).textTheme.titleMedium),
            onTap: () => Navigator.of(context).pop(value),
          ),
      ],
    ),
  );
}

/// Before something that can't be taken back at once. True to go on.
class ConfirmSheet extends StatelessWidget {
  const ConfirmSheet({required this.title, required this.text, required this.action, super.key});
  final String title;
  final String text;
  final String action;

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: title,
    showClose: false,
    actions: Column(
      spacing: MsgSpace.sm,
      children: [
        AppButton(label: action, type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
        AppButton(label: 'Cancel', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(false)),
      ],
    ),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}
