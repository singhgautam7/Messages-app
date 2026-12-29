import 'package:flutter/material.dart' hide Chip;

import '../../../core/channel/api.g.dart';
import '../../../core/format/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/locale_font.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/msg_bottom_sheet.dart';
import '../../../shared/widgets/msg_list.dart';
import '../../../shared/widgets/sim_badge.dart';
import '../../home/chat_tile.dart' show largeText;
import 'chat_tokens.dart';

/// The card around a sheet's rows.
class SheetCard extends StatelessWidget {
  const SheetCard({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: MsgShape.cardR, side: BorderSide(color: cs.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Board SimSheet. Picking a SIM closes it with that SIM's subId; the switch is saved at once.
class SimSheet extends StatefulWidget {
  const SimSheet({
    required this.sims,
    required this.selected,
    required this.lastReceivedSlot,
    required this.locked,
    required this.onLock,
    required this.onSetNumber,
    super.key,
  });
  final List<Sim> sims;
  final int? selected;
  final int? lastReceivedSlot;
  final bool locked;

  /// Null unlocks.
  final Future<void> Function(int? subId) onLock;

  /// Stores a typed number and gives the SIMs as they are after it.
  final Future<List<Sim>> Function(int subId, String number) onSetNumber;

  @override
  State<SimSheet> createState() => _SimSheetState();
}

class _SimSheetState extends State<SimSheet> {
  late bool _always = widget.locked;
  late List<Sim> _sims = widget.sims;

  Future<void> _addNumber(Sim sim) async {
    final number = await showMsgSheet<String>(context, builder: (_) => SimNumberSheet(slot: sim.slot, number: sim.typed == true ? sim.number! : ''));
    if (number == null) return;
    final sims = await widget.onSetNumber(sim.subId, number);
    if (mounted) setState(() => _sims = sims);
  }

  static bool _none(Sim s) => s.number == null || s.number!.isEmpty;

  /// The SIM's number, or that it has none, and under it whether the last message came to it.
  Widget _simLines(Sim s, ThemeData theme, TextStyle muted, {Widget? button}) => AnimatedSwitcher(
    duration: MsgMotion.of(context, MsgMotion.fast),
    layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
    child: Column(
      key: ValueKey((s.number, s.typed)),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_none(s) ? 'Number not known' : s.number!, style: muted),
        if (s.slot == widget.lastReceivedSlot)
          Text('Last message came here', style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.primary)),
        ?button,
      ],
    ),
  );

  /// The way to type a number, or to change what was typed.
  Widget? _numberButton(Sim s) => !_none(s) && s.typed != true
      ? null
      : TextButton(
          onPressed: () => _addNumber(s),
          style: TextButton.styleFrom(minimumSize: const Size.square(MsgSpace.tapTarget), padding: EdgeInsets.zero),
          child: Text(_none(s) ? 'Add number' : 'Change', semanticsLabel: _none(s) ? null : 'Change number'),
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    final large = largeText(context);
    return MsgBottomSheet(
      title: 'Send from',
      showClose: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChatSize.padH,
        children: [
          SheetCard(
            children: [
              for (final (i, s) in _sims.indexed) ...[
                if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: s.subId == widget.selected,
                  child: ListTile(
                    minTileHeight: ChatSize.composer,
                    leading: Icon(
                      s.subId == widget.selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                      color: s.subId == widget.selected ? cs.primary : cs.outline,
                    ),
                    title: Row(
                      spacing: MsgSpace.sm,
                      children: [
                        Flexible(child: Text(s.label, style: theme.textTheme.titleMedium)),
                        // The name of a SIM nobody named says it already.
                        if (s.label != 'SIM ${s.slot}') SimBadge(s.slot, large: true),
                      ],
                    ),
                    // Beside the lines; under them when the text is too large for both.
                    subtitle: _simLines(s, theme, muted, button: large ? _numberButton(s) : null),
                    trailing: large ? null : _numberButton(s),
                    onTap: () async {
                      if (_always) await widget.onLock(s.subId);
                      if (context.mounted) Navigator.of(context).pop(s.subId);
                    },
                  ),
                ),
              ],
            ],
          ),
          SheetCard(
            children: [
              SwitchListTile(
                secondary: const MsgIconTile(icon: Icons.lock_outline_rounded, tone: MsgTone.primary),
                value: _always,
                onChanged: widget.selected == null
                    ? null
                    : (v) {
                        setState(() => _always = v);
                        widget.onLock(v ? widget.selected : null);
                      },
                title: Text('Always use this SIM here', style: theme.textTheme.titleMedium),
                subtitle: Text('Only for this chat', style: muted),
              ),
            ],
          ),
          Row(
            spacing: ChatSize.padV,
            children: [
              Icon(Icons.info_outline_rounded, size: 20, color: cs.onSurfaceVariant),
              Expanded(child: Text('Texts are charged by the SIM you send from.', style: muted)),
            ],
          ),
        ],
      ),
    );
  }
}

/// One phone field for a SIM that does not carry its own number. Pops what was typed.
class SimNumberSheet extends StatefulWidget {
  const SimNumberSheet({required this.slot, this.number = '', super.key});
  final int slot;

  /// Typed before. Then an empty field takes it back.
  final String number;

  @override
  State<SimNumberSheet> createState() => _SimNumberSheetState();
}

class _SimNumberSheetState extends State<SimNumberSheet> {
  static final _allowed = RegExp(r'^[0-9+ \-]+$');
  static final _digit = RegExp('[0-9]');
  late final _field = TextEditingController(text: widget.number);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String? get _number {
    final text = _field.text.trim();
    if (text.isEmpty && widget.number.isNotEmpty) return text;
    final digits = _digit.allMatches(text).length;
    // 15 is the longest a phone number gets.
    return _allowed.hasMatch(text) && digits >= 5 && digits <= 15 ? text : null;
  }

  void _save() {
    if (_number case final number?) Navigator.of(context).pop(number);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MsgBottomSheet(
      title: 'Number on SIM ${widget.slot}',
      showClose: false,
      actions: ListenableBuilder(
        listenable: _field,
        builder: (_, _) => AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: _number == null ? null : _save),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          TextField(
            controller: _field,
            autofocus: true,
            keyboardType: TextInputType.phone,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(labelText: 'Phone number'),
          ),
          Text('It stays on this phone.', style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

enum MessageChoice { copy, copyCode, selectText, forward, share, save, star, select, move, info, report, retry, delete }

/// Board MessageMenu, with the options that work today.
class MessageSheet extends StatelessWidget {
  const MessageSheet({required this.row, required this.who, required this.time, super.key});
  final MessageRow row;
  final String who;
  final String time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final failed = row.state == MessageState.failed || row.state == MessageState.notConfirmed;
    void pick(MessageChoice c) => Navigator.of(context).pop(c);
    final tiles = [
      if (row.text.isNotEmpty) ...[
        (Icons.content_copy_rounded, 'Copy all', MessageChoice.copy),
        (Icons.text_fields_rounded, 'Copy a part', MessageChoice.selectText),
      ],
      if (row.otpCode != null) (Icons.password_rounded, 'Copy code', MessageChoice.copyCode),
      (Icons.shortcut_rounded, 'Forward', MessageChoice.forward),
      if (row.otpCode == null) (Icons.share_outlined, 'Share', MessageChoice.share),
    ];
    Widget line(IconData icon, String label, MessageChoice c, {Color? color}) => ListTile(
      minTileHeight: MsgSpace.tapTarget,
      leading: Icon(icon, color: color ?? cs.onSurfaceVariant),
      title: Text(label, style: theme.textTheme.titleMedium!.copyWith(color: color)),
      onTap: () => pick(c),
    );
    return MsgBottomSheet(
      showClose: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          if (row.text.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: ChatSize.padV),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: const BorderRadius.all(Radius.circular(ChatSize.radius)).copyWith(bottomLeft: const Radius.circular(ChatSize.tail)),
                ),
                child: Text(row.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
              ),
            ),
          Text(
            [who, time, if (row.simSlot != null) 'SIM ${row.simSlot}'].join(', '),
            style: theme.textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant),
          ),
          if (tiles.isNotEmpty)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MsgSpace.sm,
                children: [
                  for (final (icon, label, c) in tiles)
                    Expanded(
                      child: SheetCard(
                        children: [
                          InkWell(
                            onTap: () => pick(c),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.xs, vertical: MsgSpace.md),
                              child: Column(
                                spacing: ChatSize.tail,
                                children: [
                                  Icon(icon, size: 22),
                                  Text(label, textAlign: TextAlign.center, style: theme.textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          SheetCard(
            children: [
              if (failed) line(Icons.refresh_rounded, 'Retry', MessageChoice.retry),
              line(
                row.starred ? Icons.star_rounded : Icons.star_border_rounded,
                row.starred ? 'Unstar' : 'Star',
                MessageChoice.star,
              ),
              if (row.attachments.any((a) => a.mime != 'text/plain' && a.mime != 'application/smil'))
                line(Icons.download_rounded, 'Save to phone', MessageChoice.save),
              line(Icons.check_circle_outline_rounded, 'Select more messages', MessageChoice.select),
              if (row.incoming) line(Icons.drive_file_move_outline, 'Move to another category', MessageChoice.move),
              line(Icons.info_outline_rounded, 'Message info', MessageChoice.info),
              line(Icons.flag_outlined, 'Report a problem', MessageChoice.report),
            ],
          ),
          SheetCard(children: [line(Icons.delete_outlined, 'Delete message', MessageChoice.delete, color: cs.error)]),
        ],
      ),
    );
  }
}

const chipNames = {
  Chip.personal: 'Personal',
  Chip.transactions: 'Transactions',
  Chip.bills: 'Bills',
  Chip.delivery: 'Delivery',
  Chip.otp: 'OTP',
  Chip.promotional: 'Promotional',
  Chip.government: 'Government',
  Chip.others: 'Others',
};

/// Why [row] is in its category: the rule of specs/engine.md, "Sorting order", that chose it.
String? sortedWhy(MessageRow row) => switch (row.rule) {
  2 => 'You moved this message',
  3 => 'You moved this sender',
  4 => 'Sender is a saved contact',
  5 => 'It has a one-time code',
  6 => 'Government sender',
  7 => row.scam ? 'Unknown number, looks like a scam' : 'Sender is a mobile number',
  8 => 'Sender is marked as promotional',
  9 => 'It reads as a bank transaction',
  10 => 'It reads as a delivery update',
  11 => 'It has offer wording',
  12 => 'Nothing else matched',
  13 => 'It reads as a bill or a recharge',
  _ => null,
};

/// Board MessageInfo. True to move the message to another category.
class MessageInfoSheet extends StatelessWidget {
  const MessageInfoSheet({required this.row, required this.from, required this.parts, required this.h24, super.key});
  final MessageRow row;
  final String from;
  final int? parts;
  final bool h24;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium!;
    String when(int ms) => ms == 0 ? 'not known' : '${longDay(ms)}, ${formatClock(ms, h24: h24)}';
    final lines = [
      (row.incoming ? 'From' : 'To', from),
      ('Category', chipNames[row.chip] ?? 'Others'),
      if (sortedWhy(row) case final why?) ('Why', why),
      if (row.incoming) ...[('Sent', when(row.sentMs)), ('Received', when(row.timeMs))] else ('Sent', when(row.timeMs)),
      if (row.simSlot != null) ('SIM', 'SIM ${row.simSlot}'),
      ('Type', row.mms ? 'MMS' : (parts == null ? 'SMS' : 'SMS, ${countWord(parts!, 'part')}')),
    ];
    return MsgBottomSheet(
      title: 'Message info',
      showClose: false,
      actions: !row.incoming
          ? null
          : AppButton(label: 'Move to another category', height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
      child: Column(
        children: [
          for (final (k, v) in lines)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: MsgSpace.lg,
                  children: [
                    Text(k, style: style.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    Flexible(child: Text(v, textAlign: TextAlign.right, style: style.copyWith(fontWeight: FontWeight.w500))),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Board LinkConfirm. True to open.
class LinkSheet extends StatelessWidget {
  const LinkSheet({required this.url, super.key});
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MsgBottomSheet(
      title: 'This link may be unsafe',
      showClose: false,
      actions: Column(
        spacing: MsgSpace.lg,
        children: [
          AppButton(label: 'Open anyway', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
          AppButton(label: "Don't open", type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(false)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.lg,
        children: [
          Text(url, style: monoFont(fontSize: theme.textTheme.bodyLarge!.fontSize, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
          Text(
            'The sender is not a business we know. Opening it can cost you money.',
            style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Before sending again what may already have gone. True to send.
class ResendSheet extends StatelessWidget {
  const ResendSheet({required this.message, required this.warning, super.key});
  final String message;
  final String warning;

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: message,
    showClose: false,
    actions: Column(
      spacing: MsgSpace.sm,
      children: [
        AppButton(label: 'Send again', type: AppButtonType.text, height: 48, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
        AppButton(label: 'Cancel', type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(false)),
      ],
    ),
    child: Text(warning, style: Theme.of(context).textTheme.bodyMedium),
  );
}
