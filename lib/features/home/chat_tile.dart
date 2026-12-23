import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Chip;

import '../../core/channel/api.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/person_avatar.dart';

/// Text this large stacks the row (board LargeHome).
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(100) >= 150;

const _padH = MsgSpace.screenMargin;
const _avatarGap = 14.0;

/// One chat (board RowStates). Draws what it is given; taps and state are the list's.
class ChatTile extends StatelessWidget {
  const ChatTile({
    super.key,
    required this.row,
    required this.now,
    required this.errorText,
    this.compact = false,
    this.previewLines = 1,
    this.photos = true,
    this.rowCopy = true,
    this.h24 = false,
    this.selected = false,
    this.icon,
    this.onTap,
    this.onLongPress,
    this.onCopy,
  });

  final ChatRow row;
  final DateTime now;
  final String Function(String id) errorText;
  final bool compact;
  final int previewLines;
  final bool photos;
  final bool rowCopy;
  final bool h24;
  final bool selected;

  /// For a business sender, by the chip it is shown under.
  final IconData? icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String code)? onCopy;

  bool get _unread => row.unread > 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final large = largeText(context);
    final avatarSize = compact ? 36.0 : 48.0;
    final padV = compact ? 5.0 : (large ? 12.0 : 10.0);
    final code = rowCopy && !selected && onCopy != null && row.draft == null ? row.otpCode : null;
    final strong = selected ? cs.onSecondaryContainer : cs.onSurface;
    final quiet = selected ? cs.onSecondaryContainer : cs.onSurfaceVariant;

    final title = Text(
      row.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium!.copyWith(
        fontSize: 16,
        height: 24 / 16,
        color: strong,
        fontWeight: _unread ? FontWeight.w700 : FontWeight.w500,
        fontVariations: [FontVariation('wght', _unread ? 700 : 500)],
      ),
    );
    final time = Text(
      formatRowDate(row.timeMs, now: now, h24: h24),
      style: theme.textTheme.bodySmall!.copyWith(
        fontSize: 12,
        height: 16 / 12,
        color: _unread && !selected ? cs.primary : quiet,
        fontWeight: _unread ? FontWeight.w600 : FontWeight.w400,
        fontVariations: [FontVariation('wght', _unread ? 600 : 400)],
      ),
    );
    final preview = _preview(context, strong, quiet, large ? 1 : previewLines);
    final sims = [for (final s in row.simSlots) _Sim(s)];
    final badge = _unread ? _Badge(row.unread) : null;
    final scheduled = row.scheduledMs == null
        ? null
        : Row(
            children: [
              Icon(Icons.schedule_rounded, size: 14, color: quiet),
              const SizedBox(width: MsgSpace.xs),
              Flexible(
                child: Text(
                  'Scheduled for ${formatScheduled(row.scheduledMs!, h24: h24)}',
                  maxLines: large ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 12, height: 16 / 12, color: quiet),
                ),
              ),
            ],
          );

    final avatar = selected
        ? Semantics(
            label: 'Selected',
            child: Container(
              width: avatarSize,
              height: avatarSize,
              decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, color: cs.onPrimary, size: avatarSize / 2),
            ),
          )
        : _avatar(avatarSize);

    Widget previewRow({bool withCopy = false}) => Row(
      children: [
        ...preview,
        if (withCopy && code != null) ...[const SizedBox(width: MsgSpace.sm), CopyCode(code: code, onCopy: onCopy!)],
        for (final s in sims) ...[const SizedBox(width: MsgSpace.sm), s],
        if (badge != null) ...[const SizedBox(width: MsgSpace.sm), badge],
      ],
    );

    final Widget body;
    final inset = selected ? MsgSpace.md : _padH;
    if (large) {
      body = Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: padV),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: _avatarGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  Row(children: preview),
                  Wrap(
                    spacing: MsgSpace.sm,
                    runSpacing: MsgSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      time,
                      ...sims,
                      ?badge,
                      if (code != null) CopyCode(code: code, onCopy: onCopy!),
                    ],
                  ),
                  ?scheduled,
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      final titleRow = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [Expanded(child: title), const SizedBox(width: MsgSpace.sm), time],
      );
      final scaler = MediaQuery.textScalerOf(context);
      final lineH = scaler.scale(20);
      final column = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          titleRow,
          const SizedBox(height: 2),
          // With a Copy button the line is drawn over the tile instead, so that it gets 48 dp.
          if (code != null) SizedBox(height: lineH) else previewRow(),
          if (scheduled != null) ...[const SizedBox(height: 2), scheduled],
        ],
      );
      final base = Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: padV),
        child: Row(
          children: [avatar, const SizedBox(width: _avatarGap), Expanded(child: column)],
        ),
      );
      if (code == null) {
        body = base;
      } else {
        final top = padV + scaler.scale(24) + 2 + lineH / 2 - MsgSpace.tapTarget / 2;
        body = Stack(
          children: [
            ConstrainedBox(constraints: BoxConstraints(minHeight: top + MsgSpace.tapTarget), child: base),
            Positioned(
              left: inset + avatarSize + _avatarGap,
              right: inset,
              top: top,
              height: MsgSpace.tapTarget,
              child: previewRow(withCopy: true),
            ),
          ],
        );
      }
    }

    final tile = Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress == null
            ? null
            : () {
                MsgHaptics.longPress();
                onLongPress!();
              },
        borderRadius: selected ? MsgShape.largeR : null,
        child: body,
      ),
    );
    if (!selected) return tile;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm),
      child: Material(color: cs.secondaryContainer, borderRadius: MsgShape.largeR, child: tile),
    );
  }

  Widget _avatar(double size) {
    final business = row.kind == SenderKind.letters || row.kind == SenderKind.shortCode;
    // Only banks get a name in place of their sender id.
    final bank = business && !row.isContact && row.title != row.title.toUpperCase();
    final uri = row.photoUri;
    final file = photos && uri != null && (uri.startsWith('/') || uri.startsWith('file:'))
        ? File(uri.startsWith('/') ? uri : Uri.parse(uri).toFilePath())
        : null;
    return PersonAvatar(
      senderKey: '${row.colorSeed}',
      colorIndex: row.colorSeed,
      // A bank shows one letter.
      name: bank ? row.title.split(' ').first : row.title,
      size: size,
      square: bank,
      photo: file == null ? null : ResizeImage(FileImage(file), width: (size * 3).round()),
      icon: row.kind == SenderKind.group
          ? Icons.group_rounded
          : (business && !bank && !row.isContact ? icon ?? Icons.storefront_rounded : null),
    );
  }

  /// The icons and the text of the preview line.
  List<Widget> _preview(BuildContext context, Color strong, Color quiet, int lines) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final base = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 20 / 14,
      color: _unread ? strong : quiet,
      fontWeight: _unread ? FontWeight.w500 : FontWeight.w400,
      fontVariations: [FontVariation('wght', _unread ? 500 : 400)],
    );
    TextSpan accent(String s, Color c) => TextSpan(
      text: s,
      style: TextStyle(color: c, fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)]),
    );
    final draft = row.draft;
    final error = row.errorId;
    final span = draft != null
        ? TextSpan(
            children: [
              accent('Draft', cs.primary),
              TextSpan(text: '  $draft', style: TextStyle(color: quiet, fontWeight: FontWeight.w400)),
            ],
          )
        : error != null
        ? accent(errorText(error), cs.error)
        : TextSpan(
            text:
                '${row.scam ? 'Looks like a scam. ' : ''}'
                '${row.previewSender == null ? '' : '${row.previewSender}: '}${row.preview}',
          );
    Widget mark(IconData i, String label, Color c, {double size = 16}) => Padding(
      padding: const EdgeInsets.only(right: MsgSpace.sm),
      child: Icon(i, size: size, color: c, semanticLabel: label),
    );
    return [
      if (row.pinned) mark(Icons.push_pin_rounded, 'Pinned', quiet),
      if (row.muted) mark(Icons.notifications_off_rounded, 'Muted', quiet),
      if (error != null && draft == null) mark(Icons.error_rounded, 'Failed', cs.error),
      if (row.scam) mark(Icons.gpp_maybe_rounded, 'Warning', context.msg.scam, size: 18),
      Expanded(
        child: Text.rich(span, maxLines: lines, overflow: TextOverflow.ellipsis, style: base),
      ),
    ];
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.n);
  final int n;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: '$n unread',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: cs.primary, borderRadius: MsgShape.fullR),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            '$n',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              fontSize: 12,
              height: 20 / 12,
              color: cs.onPrimary,
              fontWeight: FontWeight.w600,
              fontVariations: const [FontVariation('wght', 600)],
            ),
          ),
        ),
      ),
    );
  }
}

/// The SIM card shape with its slot number (board RowStates).
class _Sim extends StatelessWidget {
  const _Sim(this.slot);
  final int slot;

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    final (bg, fg) = slot == 2
        ? (t.sim2Container, t.onSim2Container)
        : (t.sim1Container, t.onSim1Container);
    return Semantics(
      label: 'SIM $slot',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 14, minHeight: 16),
        alignment: null,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(3),
            topRight: Radius.circular(5),
            bottomLeft: Radius.circular(3),
            bottomRight: Radius.circular(3),
          ),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            '$slot',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              fontSize: 11,
              height: 14 / 11,
              color: fg,
              fontWeight: FontWeight.w700,
              fontVariations: const [FontVariation('wght', 700)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Copy, then a check and "Copied" for 1.5 s (HANDOFF 9).
class CopyCode extends StatefulWidget {
  const CopyCode({super.key, required this.code, required this.onCopy});
  final String code;
  final void Function(String code) onCopy;

  @override
  State<CopyCode> createState() => _CopyCodeState();
}

class _CopyCodeState extends State<CopyCode> {
  static const _hold = Duration(milliseconds: 1500);
  Timer? _timer;

  bool get _copied => _timer != null;

  void _copy() {
    widget.onCopy(widget.code);
    MsgHaptics.confirm();
    _timer?.cancel();
    setState(() => _timer = Timer(_hold, () => mounted ? setState(() => _timer = null) : null));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.msg;
    final level = MsgMotion.levelOf(context);
    Widget icon = Icon(_copied ? Icons.check_rounded : Icons.content_copy_rounded, size: 15, color: t.onOtpContainer);
    // The controller only exists while the check is shown.
    if (_copied && level != MotionLevel.off) {
      final spring = level == MotionLevel.expressive;
      icon = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: spring ? MsgMotion.fastCurve.settle : MsgMotion.fxFast,
        curve: spring ? MsgMotion.fastCurve : MsgMotion.curveEffects,
        child: icon,
        builder: (_, v, child) => spring
            ? Transform.scale(scale: v, child: child)
            : Opacity(opacity: v.clamp(0, 1), child: child),
      );
    }
    return Semantics(
      button: true,
      label: _copied ? 'Copied' : 'Copy code',
      onTap: _copy,
      excludeSemantics: true,
      child: InkWell(
        onTap: _copy,
        borderRadius: MsgShape.fullR,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget, minWidth: MsgSpace.tapTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Ink(
              padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
              decoration: BoxDecoration(color: t.otpContainer, borderRadius: MsgShape.fullR),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: MsgSpace.xs),
                  Text(
                    _copied ? 'Copied' : 'Copy',
                    style: theme.textTheme.labelLarge!.copyWith(
                      fontSize: 14,
                      height: 20 / 14,
                      color: t.onOtpContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
