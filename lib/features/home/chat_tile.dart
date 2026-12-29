import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Chip;

import '../../core/channel/api.g.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/sim_badge.dart';
import '../chat/widgets/sender_avatar.dart';

/// Text this large stacks the row (board LargeHome). Measured on body text: from Android 14 large text grows less.
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) >= 21;

const _padH = MsgSpace.screenMargin;
const _avatarGap = 14.0;

/// How far the unread badge stands out past the avatar's corner.
const _badgeOut = 6.0;

/// One chat (board RowStates). Draws what it is given; taps and state are the list's.
class ChatTile extends StatelessWidget {
  const ChatTile({
    super.key,
    required this.row,
    required this.now,
    required this.errorText,
    this.compact = false,
    this.previewLines = 1,
    this.photo,
    this.rowCopy = true,
    this.warnScam = true,
    this.h24 = false,
    this.selected = false,
    this.icon,
    this.onTap,
    this.onLongPress,
    this.onCopy,
    this.note,
  });

  final ChatRow row;
  final DateTime now;
  final String Function(String id) errorText;
  final bool compact;
  final int previewLines;
  final ImageProvider? photo;
  final bool rowCopy;

  /// "Scam warnings": off draws a flagged row like any other.
  final bool warnScam;
  final bool h24;
  final bool selected;

  /// For a business sender, in place of the one its newest message gives it.
  final IconData? icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final void Function(String code)? onCopy;

  /// A small line under the preview (board Drafts: a draft without a chat).
  final String? note;

  bool get _unread => row.unread > 0;

  @override
  Widget build(BuildContext context) {
    final warn = row.scam && warnScam;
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
    final preview = _preview(context, strong, quiet, large ? 1 : previewLines, warn);
    final sims = [for (final s in row.simSlots) SimBadge(s)];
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

    final noteLine = note == null
        ? null
        : Row(
            children: [
              Icon(Icons.add_comment_outlined, size: 14, color: quiet),
              const SizedBox(width: MsgSpace.xs),
              Flexible(
                child: Text(note!, style: theme.textTheme.bodySmall!.copyWith(fontSize: 12, height: 16 / 12, color: quiet)),
              ),
            ],
          );

    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final face = selected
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
    // The check takes the avatar's place on the same spot.
    final avatar = AnimatedSwitcher(
      duration: off ? Duration.zero : MsgMotion.fast,
      switchInCurve: MsgMotion.curveEffects,
      switchOutCurve: MsgMotion.curveEffects,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .8, end: 1.0).animate(a), child: child),
      ),
      child: KeyedSubtree(key: ValueKey(selected), child: face),
    );
    // The unread count sits on the avatar's top left corner; the check of a selected row takes its place.
    final marked = Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          left: -_badgeOut,
          top: -math.min(_badgeOut, padV),
          child: MsgReveal(
            axis: Axis.horizontal,
            alignment: Alignment.center,
            child: _unread && !selected
                ? _Badge(row.unread, ring: cs.surface, size: compact ? 20 : 24, key: ValueKey(row.unread))
                : null,
          ),
        ),
      ],
    );

    Widget previewRow({bool withCopy = false}) => Row(
      children: [
        ...preview,
        if (withCopy && code != null) ...[const SizedBox(width: MsgSpace.sm), CopyCode(code: code, onCopy: onCopy!)],
        for (final s in sims) ...[const SizedBox(width: MsgSpace.sm), s],
      ],
    );

    Widget content(double inset) {
    if (large) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: padV),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            marked,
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
                      MsgReveal(
                        axis: Axis.horizontal,
                        alignment: Alignment.centerLeft,
                        child: code == null ? null : CopyCode(code: code, onCopy: onCopy!),
                      ),
                    ],
                  ),
                  ?scheduled,
                  ?noteLine,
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
      final lineH = scaler.scale(14) * 20 / 14;
      final column = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          titleRow,
          const SizedBox(height: 2),
          // With a Copy button the line is drawn over the tile instead, so that it gets 48 dp.
          // A code arriving or running out cross-fades the line.
          MsgReveal(
            alignment: Alignment.topLeft,
            child: code != null
                ? SizedBox(key: const ValueKey('code'), height: lineH, width: double.infinity)
                : KeyedSubtree(key: const ValueKey('line'), child: previewRow()),
          ),
          if (scheduled != null) ...[const SizedBox(height: 2), scheduled],
          if (noteLine != null) ...[const SizedBox(height: 2), noteLine],
        ],
      );
      final base = Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: padV),
        child: Row(
          children: [marked, const SizedBox(width: _avatarGap), Expanded(child: column)],
        ),
      );
      final top = padV + scaler.scale(16) * 24 / 16 + 2 + lineH / 2 - MsgSpace.tapTarget / 2;
      // Always a stack, so that the avatar is kept when the Copy button goes.
      return Stack(
        fit: StackFit.passthrough,
        children: [
          AnimatedContainer(
            duration: off ? Duration.zero : MsgMotion.fast,
            curve: MsgMotion.curveEffects,
            constraints: BoxConstraints(minHeight: code == null ? 0 : top + MsgSpace.tapTarget),
            child: base,
          ),
          Positioned(
            left: inset + avatarSize + _avatarGap,
            right: inset,
            top: top,
            height: MsgSpace.tapTarget,
            child: MsgReveal(child: code == null ? null : previewRow(withCopy: true)),
          ),
        ],
      );
    }
    }

    // Selecting tints the row and draws it in from the edges.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: off ? Duration.zero : MsgMotion.fast,
      curve: MsgMotion.curveEffects,
      builder: (context, k, _) => Padding(
        padding: EdgeInsets.symmetric(horizontal: MsgSpace.sm * k),
        child: Material(
          color: cs.secondaryContainer.withValues(alpha: k),
          borderRadius: BorderRadius.circular(MsgShape.large * k),
          animationDuration: Duration.zero,
          child: Semantics(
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
              child: content(_padH + (MsgSpace.md - _padH) * k),
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar(double size) {
    return senderAvatar(
      title: row.title,
      kind: row.kind,
      colorSeed: row.colorSeed,
      isContact: row.isContact,
      size: size,
      chip: row.chip,
      businessIcon: icon,
      scam: row.scam && warnScam,
      photo: photo,
    );
  }

  /// The icons and the text of the preview line.
  List<Widget> _preview(BuildContext context, Color strong, Color quiet, int lines, bool warn) {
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
            text: draft,
            style: TextStyle(color: quiet, fontWeight: FontWeight.w400, fontVariations: const [FontVariation('wght', 400)]),
          )
        : error != null
        ? accent(errorText(error), cs.error)
        : TextSpan(
            text:
                '${warn ? 'Looks like a scam. ' : ''}'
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
      if (warn) mark(Icons.gpp_maybe_rounded, 'Warning', context.msg.scam, size: 18),
      if (draft != null) const Padding(padding: EdgeInsets.only(right: MsgSpace.sm), child: _DraftTag()),
      Expanded(
        child: Text.rich(span, maxLines: lines, overflow: TextOverflow.ellipsis, style: base),
      ),
    ];
  }
}

/// The mark of a chat with something typed and not sent (board RowStates).
class _DraftTag extends StatelessWidget {
  const _DraftTag();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 20),
      padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: MsgShape.fullR),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          Icon(Icons.edit_rounded, size: 12, color: cs.onPrimaryContainer),
          Text(
            'Draft',
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              fontSize: 12,
              height: 20 / 12,
              color: cs.onPrimaryContainer,
              fontWeight: FontWeight.w700,
              fontVariations: const [FontVariation('wght', 700)],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.n, {required this.ring, required this.size, super.key});
  final int n;

  /// Ring and all; less on the smaller avatar of a compact row.
  final double size;

  /// The row's own colour, so that the badge stands apart from the avatar.
  final Color ring;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: '$n unread',
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        // Inside the 2 dp ring.
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: cs.primary,
          borderRadius: MsgShape.fullR,
          border: Border.all(color: ring, width: 2),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          // It sits on a picture of a fixed size, so it grows only so far.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Text(
              n > 99 ? '99+' : '$n',
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                fontSize: 12,
                height: 16 / 12,
                color: cs.onPrimary,
                fontWeight: FontWeight.w600,
                fontVariations: const [FontVariation('wght', 600)],
              ),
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
                  MsgReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _copied ? 'Copied' : 'Copy',
                      key: ValueKey(_copied),
                      style: theme.textTheme.labelLarge!.copyWith(
                        fontSize: 14,
                        height: 20 / 14,
                        color: t.onOtpContainer,
                        fontWeight: FontWeight.w600,
                      ),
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
