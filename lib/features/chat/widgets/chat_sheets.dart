import 'package:flutter/material.dart' hide Chip;

import '../../../core/channel/api.g.dart';
import '../../../core/errors/error_table.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/msg_bottom_sheet.dart';
import '../../../shared/widgets/msg_list.dart';
import '../../../shared/widgets/sheet_button_section.dart';

enum Attach { photos, camera, video, file, contact, schedule }

/// Board AttachSheet. Schedule is for text only: it is off with something attached. A contact can go as text, so it
/// stays on where the network takes no MMS.
class AttachSheet extends StatelessWidget {
  const AttachSheet({required this.maxWords, required this.hasFiles, super.key});

  /// "300 KB". Null where the network takes no MMS.
  final String? maxWords;
  final bool hasFiles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const items = [
      (Attach.photos, Icons.photo_library_outlined, 'Photos'),
      (Attach.camera, Icons.photo_camera_outlined, 'Camera'),
      (Attach.video, Icons.videocam_outlined, 'Video'),
      (Attach.file, Icons.description_outlined, 'File'),
      (Attach.contact, Icons.contacts_outlined, 'Contact'),
      (Attach.schedule, Icons.schedule_rounded, 'Schedule'),
    ];
    Widget tile((Attach, IconData, String) item) {
      final (value, icon, label) = item;
      final off = switch (value) {
        Attach.schedule => hasFiles,
        Attach.contact => false,
        _ => maxWords == null,
      };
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
                FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: theme.textTheme.bodyMedium)),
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
                  hasFiles
                      ? 'Only text can be scheduled.'
                      : maxWords == null
                      ? errorFor('E-40').message
                      : 'Your network allows up to $maxWords. Pictures are made smaller to fit.',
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

enum ScamChoice { notSpam, block }

/// The scam card's one line, from the same reasons as the "Why" sheet.
String scamLine(List<ScamReason> reasons) {
  final ids = {for (final r in reasons) r.id};
  final who = ids.contains('number') ? 'An unknown number' : 'An unknown sender';
  final did = [
    if (ids.contains('link')) 'sent a link',
    if (ids.contains('pressure')) 'pushes you to act',
    if (ids.contains('secret')) 'asks for something secret',
  ];
  if (did.isEmpty) return '';
  final most = did.sublist(0, did.length - 1).join(', ');
  return '$who ${most.isEmpty ? did.last : '$most and ${did.last}'}.';
}

/// Board ScamWhy.
class ScamWhySheet extends StatelessWidget {
  const ScamWhySheet({required this.reasons, super.key});
  final List<ScamReason> reasons;

  static (IconData, String, String) _words(ScamReason r) => switch (r.id) {
    'number' => (Icons.person_off_outlined, 'Unknown mobile number', 'Real companies use a business sender'),
    'sender' => (Icons.help_outline_rounded, 'Unknown sender', 'It is not a business we know'),
    'link' => (Icons.link_rounded, 'Has a link', 'It asks you to open a website'),
    'pressure' => (Icons.timer_outlined, 'Pushes you to act', r.quote ?? ''),
    _ => (Icons.key_off_outlined, 'Asks for something secret', r.quote ?? ''),
  };

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: 'Why this warning',
    showClose: false,
    actions: SheetButtonRow(
      children: [
        AppButton(label: 'Not spam', type: AppButtonType.outline, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(ScamChoice.notSpam)),
        AppButton(label: 'Block', type: AppButtonType.danger, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(ScamChoice.block)),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MsgSpace.lg,
      children: [
        MsgGroup(
          children: [
            for (final r in reasons)
              if (_words(r) case (final icon, final title, final detail))
                MsgListRow(
                  leading: MsgIconTile(icon: icon, tone: MsgTone.primary),
                  title: title,
                  titleLines: 2,
                  subtitle: detail.isEmpty ? null : detail,
                  subtitleLines: 3,
                  minHeight: 64,
                ),
          ],
        ),
        const MsgInfoLine(text: 'This is a guess from the text on your phone. Check with the sender before paying.'),
      ],
    ),
  );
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
