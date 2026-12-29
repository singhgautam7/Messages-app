import 'package:flutter/material.dart';

import '../../../core/channel/compose.g.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/msg_bottom_sheet.dart';
import '../../../shared/widgets/msg_list.dart';
import '../../../shared/widgets/person_avatar.dart';
import 'sheets.dart';

/// [block] at the cursor, on lines of its own, with the cursor after it.
TextEditingValue insertLines(TextEditingValue value, String block) {
  final end = value.text.length;
  final at = value.selection.isValid ? value.selection : TextSelection.collapsed(offset: end);
  final before = value.text.substring(0, at.start);
  final after = value.text.substring(at.end);
  final head = '$before${before.isEmpty || before.endsWith('\n') ? '' : '\n'}$block';
  return TextEditingValue(
    text: '$head${after.isEmpty || after.startsWith('\n') ? '' : '\n'}$after',
    selection: TextSelection.collapsed(offset: head.length),
  );
}

/// What was chosen. No [text]: attach the contact card.
typedef ShareContact = ({String? text});

/// A picked contact: its numbers as text in the message, or its card as MMS.
class ShareContactSheet extends StatefulWidget {
  const ShareContactSheet({required this.contact, this.card = true, super.key});
  final ComposeContact contact;

  /// Whether the card can be sent at all.
  final bool card;

  @override
  State<ShareContactSheet> createState() => _ShareContactSheetState();
}

class _ShareContactSheetState extends State<ShareContactSheet> {
  late final _numbers = widget.contact.numbers;
  late final _ticked = <int>{for (var i = 0; i < (_numbers.length > 2 ? 1 : _numbers.length); i++) i};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    final name = widget.contact.name;
    final none = _numbers.isEmpty;
    return MsgBottomSheet(
      leadingIcon: PersonAvatar(senderKey: name, name: name),
      subtitle: 'Share contact',
      title: name,
      showClose: false,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.sm,
        children: [
          if (widget.card) ...[
            AppButton(
              label: 'Attach contact card',
              type: none ? AppButtonType.primary : AppButtonType.text,
              height: none ? 56 : 48,
              fullWidth: true,
              onPressed: () => Navigator.of(context).pop<ShareContact>((text: null)),
            ),
            Text('The card is sent as MMS, which can cost more.', textAlign: TextAlign.center, style: muted),
          ],
          if (!none)
            Padding(
              padding: const EdgeInsets.only(top: MsgSpace.sm),
              child: AppButton(
                label: 'Add as text',
                type: AppButtonType.primary,
                fullWidth: true,
                onPressed: _ticked.isEmpty
                    ? null
                    : () => Navigator.of(context).pop<ShareContact>((
                        text: [
                          // Saved without a name, a contact is named after its number.
                          if (!_numbers.any((n) => n.number == name)) name,
                          for (final (i, n) in _numbers.indexed)
                            if (_ticked.contains(i)) n.number,
                        ].where((l) => l.isNotEmpty).join('\n'),
                      )),
              ),
            ),
        ],
      ),
      child: none
          ? const MsgInfoLine(text: 'This contact has no number.')
          : SheetCard(
              children: [
                for (final (i, n) in _numbers.indexed) ...[
                  if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _ticked.contains(i),
                    onChanged: (v) => setState(() => v! ? _ticked.add(i) : _ticked.remove(i)),
                    // Smaller rather than broken over two lines.
                    title: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(n.number, style: theme.textTheme.titleMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                    subtitle: n.label.isEmpty ? null : Text(n.label, style: muted),
                  ),
                ],
              ],
            ),
    );
  }
}
