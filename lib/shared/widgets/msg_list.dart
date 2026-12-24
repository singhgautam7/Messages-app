import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import 'app_button.dart';
import 'msg_ink_well.dart';

/// Section header (components/cards-lists.md): labelMedium caps, 0.8 tracking,
/// onSurfaceVariant, 8 above the content, optional trailing slot.
///
/// Adapted from Mull `shared/widgets/section_header.dart`.
class MsgSectionHeader extends StatelessWidget {
  final String title;

  /// Trailing slot, e.g. [MsgSectionAction] or a bodySmall note.
  final Widget? trailing;

  /// Inline widgets after the title (help glyph, Beta pill).
  final List<Widget> inline;
  final VoidCallback? onTitleTap;
  final EdgeInsetsGeometry padding;

  const MsgSectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.inline = const [],
    this.onTitleTap,
    this.padding = const EdgeInsets.only(bottom: MsgSpace.sectionHeaderGap),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget head = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            title.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium!.copyWith(
              letterSpacing: 0.8,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        for (final w in inline) ...[const SizedBox(width: 6), w],
      ],
    );
    // Its own node, or a screen reader joins it with whatever is near.
    head = Semantics(container: true, header: true, child: head);
    if (onTitleTap != null) {
      // tap-exempt: text link
      head = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTitleTap,
        child: head,
      );
    }
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Row(
          children: [
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: head),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// The trailing labelLarge primary text action of a section header
/// ("View all", "Full screen", "Edit").
class MsgSectionAction extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const MsgSectionAction({super.key, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // tap-exempt: text link
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: MsgSpace.tapTarget, minHeight: MsgSpace.tapTarget),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: theme.textTheme.labelLarge!.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card: surfaceContainer, 1dp outlineVariant, radius 20, padding 16 (hero 20).
class MsgCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool hero;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  const MsgCard({
    super.key,
    required this.child,
    this.padding,
    this.hero = false,
    this.color,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pad =
        padding ??
        EdgeInsets.all(
          hero ? MsgSpace.cardPaddingHero : MsgSpace.cardPadding,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: MsgShape.cardR,
      side: BorderSide(color: borderColor ?? cs.outlineVariant),
    );
    if (onTap == null) {
      return Semantics(
        container: true,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: color ?? cs.surfaceContainer,
            shape: shape,
          ),
          child: Padding(padding: pad, child: child),
        ),
      );
    }
    return Pressable(
      kind: PressKind.card,
      child: Material(
        color: color ?? cs.surfaceContainer,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: MsgInkWell(
          onTap: onTap,
          borderRadius: MsgShape.cardR,
          child: Padding(padding: pad, child: child),
        ),
      ),
    );
  }
}

/// Grouped list: one card, rows divided by 1dp outlineVariant (grouping over
/// boxing).
class MsgGroup extends StatelessWidget {
  final List<Widget> children;

  /// Left inset of the dividers.
  final double dividerInset;
  final Color? color;

  const MsgGroup({
    super.key,
    required this.children,
    this.dividerInset = 0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // First show of a page or sheet: the route is still animating in. Read
    // once by StaggeredEntrance; rebuilds and late-built groups never replay.
    final firstShow = ModalRoute.of(context)?.animation?.status ==
        AnimationStatus.forward;
    return Material(
      color: color ?? cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: MsgShape.cardR,
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (children[i] case final MsgGroupReveal r)
              r._withDivider(i > 0
                  ? Divider(height: 1, thickness: 1, indent: dividerInset, color: cs.outlineVariant)
                  : null)
            else ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: dividerInset,
                color: cs.outlineVariant,
              ),
            if (i < 6)
              StaggeredEntrance(
                key: children[i].key is GlobalKey ? null : children[i].key,
                index: i,
                animate: firstShow,
                child: children[i],
              )
            else
              children[i],
            ],
          ],
        ],
      ),
    );
  }
}

/// A [MsgGroup] row that eases in and out (height + fade on the standard
/// spring, instant at Off) instead of popping; its divider moves with it.
/// Keep it in the children list and flip [visible].
class MsgGroupReveal extends StatelessWidget {
  const MsgGroupReveal({super.key, required this.visible, required this.child})
      : _divider = null;
  const MsgGroupReveal._(this.visible, this.child, this._divider, {super.key});

  final bool visible;
  final Widget child;
  final Widget? _divider;

  MsgGroupReveal _withDivider(Widget? d) =>
      MsgGroupReveal._(visible, child, d, key: key);

  @override
  Widget build(BuildContext context) {
    final level = MsgMotion.levelOf(context);
    final curve = MsgMotion.spatialCurve(level, MsgMotion.standardCurve).clamped;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: level == MotionLevel.off ? Duration.zero : curve.settle,
      curve: curve,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [?_divider, child],
      ),
      builder: (context, t, child) => t <= 0
          ? const SizedBox.shrink()
          : ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: t,
                child: Opacity(opacity: t, child: child),
              ),
            ),
    );
  }
}

/// List row (2g): min 56 / 72 / 88, padding 16 / 8, leading 24 icon or 40
/// tile, gap 16, titleMedium + bodyMedium, trailing slot.
class MsgListRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final Widget? titleTrailing;
  final String? subtitle;
  final Widget? below;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool dense;
  final bool destructive;
  final double? minHeight;
  final int titleLines;
  final int subtitleLines;

  /// e.g. line-through for completed items.
  final TextDecoration? titleDecoration;

  const MsgListRow({
    super.key,
    required this.title,
    this.leading,
    this.titleTrailing,
    this.subtitle,
    this.below,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.dense = false,
    this.destructive = false,
    this.minHeight,
    this.titleLines = 1,
    this.subtitleLines = 1,
    this.titleDecoration,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final titleColor = selected
        ? cs.onSecondaryContainer
        : (destructive ? cs.error : cs.onSurface);
    final subColor = selected ? cs.onSecondaryContainer : cs.onSurfaceVariant;
    final h =
        minHeight ??
        (subtitle == null
            ? MsgSpace.listItem1
            : (below == null ? MsgSpace.listItem2 : MsgSpace.listItem3));

    final tappable = onTap != null || onLongPress != null;
    // Tappable rows: the state layer is inset 4 dp with 16 dp corners, so it
    // follows the group's 20 dp edge; layout at rest is unchanged.
    final inset = tappable ? _kRowInset : 0.0;
    final body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: MsgSpace.listRowPadH - inset,
        vertical: MsgSpace.listRowPadV - inset,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: MsgSpace.lg),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: titleLines,
                        overflow: TextOverflow.ellipsis,
                        style:
                            (dense
                                    ? theme.textTheme.titleSmall
                                    : theme.textTheme.titleMedium)!
                                .copyWith(
                                  color: titleColor,
                                  decoration: titleDecoration,
                                ),
                      ),
                    ),
                    if (titleTrailing != null) ...[
                      const SizedBox(width: MsgSpace.sm),
                      titleTrailing!,
                    ],
                  ],
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: subtitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: subColor,
                    ),
                  ),
                ?below,
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: MsgSpace.md),
            trailing!,
          ],
        ],
      ),
    );
    final content = Container(
      constraints: BoxConstraints(minHeight: h),
      color: selected ? cs.secondaryContainer : null,
      padding: EdgeInsets.all(inset),
      child: tappable
          ? MsgInkWell(
              borderRadius: MsgShape.largeR,
              onTap: onTap,
              onLongPress: onLongPress,
              child: body,
            )
          : body,
    );
    if (!tappable) return content;
    return Pressable(kind: PressKind.row, child: content);
  }
}

const double _kRowInset = 4;

/// Trailing chevron (20, onSurfaceVariant).
class MsgChevron extends StatelessWidget {
  const MsgChevron({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    Icons.chevron_right_rounded,
    size: 20,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

/// Pressed layer of rows and cards (handoff v4): onSurface 10%.
WidgetStateProperty<Color?> msgPressedLayer(ColorScheme cs) =>
    WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.pressed) ? cs.onSurface.withValues(alpha: 0.1) : null,
    );

/// A row that opens a group of settings (Components 2m): 72 min, tonal tile,
/// title, one line of live values, chevron.
class MsgGroupRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const MsgGroupRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final row = Container(
      constraints: const BoxConstraints(minHeight: MsgSpace.listItem2),
      padding: const EdgeInsets.all(_kRowInset),
      child: MsgInkWell(
        borderRadius: MsgShape.largeR,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MsgSpace.lg - _kRowInset,
            vertical: MsgSpace.md - _kRowInset,
          ),
          child: Row(
          children: [
            MsgIconTile(icon: icon, glyph: 22),
            const SizedBox(width: MsgSpace.lg),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium!.copyWith(color: cs.onSurface)),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: MsgSpace.lg),
            const MsgChevron(),
          ],
          ),
        ),
      ),
    );
    return onTap == null ? row : Pressable(kind: PressKind.row, child: row);
  }
}

/// A state that needs acting on (Components 2m): errorContainer, message, one
/// action.
class MsgStatusBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  const MsgStatusBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(MsgSpace.lg),
      decoration: BoxDecoration(color: cs.errorContainer, borderRadius: MsgShape.cardR),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 24, color: cs.onErrorContainer),
              const SizedBox(width: MsgSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall!.copyWith(color: cs.onErrorContainer)),
                    Text(body, style: theme.textTheme.bodyMedium!.copyWith(color: cs.onErrorContainer)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: MsgSpace.md),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton(
              label: actionLabel,
              type: AppButtonType.danger,
              filled: true,
              height: 40,
              onPressed: onAction,
            ),
          ),
        ],
      ),
    );
  }
}

/// A quiet note: 16 icon and bodySmall, on the page's own edge.
class MsgInfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final EdgeInsetsGeometry padding;

  const MsgInfoLine({
    super.key,
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.padding = const EdgeInsets.symmetric(horizontal: MsgSpace.xs),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: MsgSpace.sm),
          Expanded(
            child: Text(text, style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

/// Container role pairs for icon tiles and pills.
/// The content tones pair with a word or an icon, never colour alone.
enum MsgTone { secondary, primary, neutral, error, warning, moneyIn, moneyOut, delivery, otp, scam }

(Color, Color) msgToneColors(BuildContext context, MsgTone tone) {
  final cs = Theme.of(context).colorScheme;
  final t = context.msg;
  return switch (tone) {
    MsgTone.secondary => (cs.secondaryContainer, cs.onSecondaryContainer),
    MsgTone.primary => (cs.primaryContainer, cs.onPrimaryContainer),
    MsgTone.neutral => (cs.surfaceContainerHigh, cs.onSurfaceVariant),
    MsgTone.error => (cs.errorContainer, cs.onErrorContainer),
    MsgTone.warning => (t.problemContainer, t.onProblemContainer),
    MsgTone.moneyIn => (t.moneyInContainer, t.onMoneyInContainer),
    MsgTone.moneyOut => (t.moneyOutContainer, t.onMoneyOutContainer),
    MsgTone.delivery => (t.deliveryContainer, t.onDeliveryContainer),
    MsgTone.otp => (t.otpContainer, t.onOtpContainer),
    MsgTone.scam => (t.scamContainer, t.onScamContainer),
  };
}

/// 40dp icon tile, radius 12, container role + glyph 20.
class MsgIconTile extends StatelessWidget {
  final IconData icon;
  final MsgTone tone;
  final double size;
  final double? glyph;
  final bool circle;

  /// Corner radius when not [circle]; default 12.
  final double? radius;

  /// Colours outside the tone pairs (the path sheet's current page).
  final Color? color;
  final Color? iconColor;

  const MsgIconTile({
    super.key,
    required this.icon,
    this.tone = MsgTone.secondary,
    this.size = 40,
    this.glyph,
    this.circle = false,
    this.radius,
    this.color,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = msgToneColors(context, tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? bg,
        borderRadius: circle
            ? MsgShape.fullR
            : radius == null
                ? MsgShape.mediumR
                : BorderRadius.circular(radius!),
      ),
      child: Icon(icon, size: glyph ?? size / 2, color: iconColor ?? fg),
    );
  }
}

/// Status pill: labelMedium, radius full, padding 2 / 8.
class MsgPill extends StatelessWidget {
  final String label;
  final MsgTone tone;
  const MsgPill({
    super.key,
    required this.label,
    this.tone = MsgTone.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = msgToneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: MsgShape.fullR),
      child: Text(
        label,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelMedium!.copyWith(color: fg),
      ),
    );
  }
}

/// Splits a trailing "(Beta)"-style tag off a label ("Ask Msg (Beta)" ->
/// ("Ask Msg", "Beta")), so the tag renders as a [MsgPill] instead of
/// brackets. Works for translated tags ("(बीटा)") since it keys on the
/// parentheses, not the word.
(String, String?) splitTrailingTag(String label) {
  final m = RegExp(r'^(.*\S)\s*\(([^()]+)\)\s*$').firstMatch(label);
  if (m == null) return (label, null);
  final tag = m.group(2)!;
  // Sentence-case all-caps tags ("BETA" -> "Beta"); leave other scripts alone.
  final pretty = tag == tag.toUpperCase() && tag != tag.toLowerCase()
      ? tag[0] + tag.substring(1).toLowerCase()
      : tag;
  return (m.group(1)!, pretty);
}
