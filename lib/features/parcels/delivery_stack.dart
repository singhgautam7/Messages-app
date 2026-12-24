import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/parcels.g.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../home/home_motion.dart';
import 'parcel_actions.dart';
import 'parcel_card.dart';
import 'parcels_data.dart';

/// Above the Delivery chats: the cards as a stack swiped sideways, or spread into a list. Boards D1 to D4 and D6.
/// Only transforms change while a finger is down.
class DeliveryStack extends ConsumerStatefulWidget {
  const DeliveryStack({super.key});

  @override
  ConsumerState<DeliveryStack> createState() => _DeliveryStackState();
}

class _DeliveryStackState extends ConsumerState<DeliveryStack> with TickerProviderStateMixin {
  /// How far the top card has been dragged.
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  /// 0 where the stack is, 1 with every card in its place in the list.
  late final AnimationController _spread = AnimationController(vsync: this);
  /// A card that came to the top by itself (added, or the one above it left) rises into place.
  late final AnimationController _rise = AnimationController(vsync: this, value: 1, duration: MsgMotion.fxDefault);
  /// The cards of the spread list, with those on their way out.
  RowDiff<ParcelsCard>? _diff;
  final _column = GlobalKey();
  int _index = 0;
  bool _all = false;
  bool _leaving = false;

  static const _tilt = 5 * math.pi / 180;

  @override
  void dispose() {
    _x.dispose();
    _spread.dispose();
    _rise.dispose();
    super.dispose();
  }

  /// Cards leave 30 ms apart; Subtle only fades. At most 8 are staggered.
  Duration _travel(int count, SpringCurve curve) => MsgMotion.levelOf(context) == MotionLevel.subtle
      ? MsgMotion.fast
      : curve.settle + MsgMotion.staggerStep * math.min(count - 1, 8);

  void _showAll(int count) {
    // The list starts at the first card, and gathering lands on it.
    setState(() {
      _all = true;
      _index = 0;
      _diff = null;
    });
    if (MsgMotion.levelOf(context) == MotionLevel.off) return;
    _spread
      ..duration = _travel(count, MsgMotion.defaultCurve)
      ..forward(from: 0);
  }

  Future<void> _gather(int count) async {
    if (MsgMotion.levelOf(context) != MotionLevel.off) {
      _spread.reverseDuration = _travel(count, MsgMotion.standardCurve);
      await _spread.reverse().orCancel.catchError((_) {});
    }
    if (!mounted) return;
    setState(() {
      _all = false;
      _x.value = 0;
    });
  }

  /// How far the header pushes the first place in the list down, before anything is laid out.
  static const _header = MsgSpace.tapTarget + MsgSpace.cardGap;

  /// One card of the list, on its way from or to the stack. It never fades: every card starts where the stack's
  /// is, under the first one, and travels to its place.
  Widget _travelling(int i, int count, Widget child) => AnimatedBuilder(
    animation: _spread,
    child: child,
    builder: (context, child) {
      final level = MsgMotion.levelOf(context);
      if (level == MotionLevel.off || _spread.isCompleted) return child!;
      if (level == MotionLevel.subtle) return Opacity(opacity: _spread.value, child: child);
      final gathering = _spread.status == AnimationStatus.reverse;
      final curve = gathering ? MsgMotion.standardCurve : MsgMotion.defaultCurve;
      final total = _travel(count, curve).inMicroseconds;
      final gone = (gathering ? 1 - _spread.value : _spread.value) * total;
      final p = curve.transform(
        ((gone - MsgMotion.staggerStep.inMicroseconds * math.min(i, 8)) / curve.settle.inMicroseconds).clamp(0.0, 1.0),
      );
      final shown = gathering ? 1 - p : p;
      final me = context.findRenderObject() as RenderBox?;
      final column = _column.currentContext?.findRenderObject() as RenderBox?;
      final laidOut = me != null && column != null && me.attached && me.hasSize && column.hasSize;
      final back = laidOut ? column.localToGlobal(Offset.zero).dy - me.localToGlobal(Offset.zero).dy : -_header;
      // Until the first layout only the first card's place is known. The others are under it anyway.
      return Opacity(
        opacity: i == 0 || laidOut ? 1 : 0,
        child: Transform.translate(offset: Offset(0, back * (1 - shown)), child: child),
      );
    },
  );

  /// 1 to the next card, -1 back.
  void _go(int step) => setState(() {
    _index += step;
    _x.value = 0;
  });

  Future<void> _release(double velocity, double width, int count) async {
    final x = _x.value;
    final level = MsgMotion.levelOf(context);
    final step = x < 0 ? 1 : -1;
    final there = _index + step >= 0 && _index + step < count;
    final fling = velocity.abs() > 700 && velocity.sign == x.sign;
    final go = there && x != 0 && (x.abs() > width * .4 || fling);
    if (level == MotionLevel.off) {
      go ? _go(step) : _x.value = 0;
      return;
    }
    final spring = MsgMotion.spatial(level, MsgMotion.springDefault);
    _leaving = go;
    await _x.springTo(go ? -step * width * 1.2 : 0, spring).orCancel.catchError((_) {});
    if (!mounted || !go) return;
    _leaving = false;
    _go(step);
  }

  @override
  Widget build(BuildContext context) {
    final level = MsgMotion.levelOf(context);
    ref.listen(openParcelsProvider, (before, after) {
      final was = before?.valueOrNull, now = after.valueOrNull;
      if (was == null || now == null || now.isEmpty || _all || MsgMotion.levelOf(context) == MotionLevel.off) return;
      if (was.isEmpty || was[_index.clamp(0, was.length - 1)].id != now[_index.clamp(0, now.length - 1)].id) {
        _rise.forward(from: 0);
      }
    });
    final cards = ref.watch(openParcelsProvider).valueOrNull ?? const <ParcelsCard>[];
    _index = cards.isEmpty ? 0 : _index.clamp(0, cards.length - 1);
    final all = _all && cards.length > 1;
    final content = cards.isEmpty
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: MsgSpace.md, bottom: MsgSpace.sm),
            child: all ? _list(context, cards) : _stack(context, cards),
          );
    return SlideIn(
      // AnimatedSize cannot take no time at all.
      child: level == MotionLevel.off
          ? content
          : AnimatedSize(
              duration: level == MotionLevel.subtle ? MsgMotion.fast : MsgMotion.reflow,
              curve: MsgMotion.curveEffects,
              alignment: Alignment.topCenter,
              child: content,
            ),
    );
  }

  /// Fades and, at Expressive, grows from .96.
  Widget _risen(Widget child) => AnimatedBuilder(
    animation: _rise,
    child: child,
    builder: (context, child) {
      final t = MsgMotion.curveEffects.transform(_rise.value);
      final grow = MsgMotion.levelOf(context) == MotionLevel.expressive;
      return Opacity(opacity: t, child: Transform.scale(scale: grow ? .96 + .04 * t : 1, child: child));
    },
  );

  /// "2 of 4": the words cross-fade when a number changes.
  Widget _count(String text, TextStyle style) => MsgReveal(
    alignment: Alignment.centerLeft,
    child: Text(text, key: ValueKey(text), style: style),
  );

  Widget _card(ParcelsCard c) => RepaintBoundary(child: DeliveryCard(c, key: ValueKey(c.id)));

  Widget _stack(BuildContext context, List<ParcelsCard> cards) {
    final cs = Theme.of(context).colorScheme;
    final n = cards.length;
    final behind = math.min(2, n - 1 - _index);

    Widget edge(int depth) => Positioned(
      left: 12.0 * depth,
      right: -8.0 - (depth - 1) * 6,
      top: 12.0 * depth,
      bottom: 12.0 * depth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: depth == 1 ? cs.surfaceContainerHigh : cs.surfaceContainerHighest,
          borderRadius: MsgShape.cardR,
          border: Border.all(color: cs.outlineVariant),
        ),
      ),
    );

    // The one a swipe would bring, rising from 0.96 as the top one goes.
    Widget under(int index, int sign, double width) => Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: AnimatedBuilder(
        animation: _x,
        builder: (context, child) {
          final off = MsgMotion.levelOf(context) == MotionLevel.off;
          final p = (_x.value.abs() / width).clamp(0.0, 1.0);
          return Offstage(offstage: off || _x.value * sign <= 0, child: Transform.scale(scale: .96 + .04 * p, child: child));
        },
        child: ExcludeSemantics(child: IgnorePointer(child: _card(cards[index]))),
      ),
    );

    final top = LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return GestureDetector(
          onHorizontalDragUpdate: n == 1
              ? null
              : (d) {
                  if (_leaving) return;
                  final x = _x.value + d.delta.dx;
                  // Nothing that way: it gives a little and comes back.
                  final there = x < 0 ? _index < n - 1 : _index > 0;
                  _x.value = there ? x : _x.value + d.delta.dx * .25;
                },
          onHorizontalDragEnd: n == 1 ? null : (d) => _release(d.primaryVelocity ?? 0, width, n),
          onHorizontalDragCancel: n == 1 ? null : () => _release(0, width, n),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var d = behind; d > 0; d--) edge(d),
              if (_index < n - 1) under(_index + 1, -1, width),
              if (_index > 0) under(_index - 1, 1, width),
              AnimatedBuilder(
                animation: _x,
                child: _risen(_card(cards[_index])),
                builder: (context, child) {
                  final level = MsgMotion.levelOf(context);
                  if (level == MotionLevel.off) return child!;
                  final angle = level == MotionLevel.expressive ? (_x.value / width).clamp(-1.0, 1.0) * _tilt : 0.0;
                  return Transform.translate(
                    offset: Offset(_x.value, 0),
                    child: Transform.rotate(angle: angle, child: child),
                  );
                },
              ),
            ],
          ),
        );
      },
    );

    final padded = Padding(padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin), child: top);
    if (n == 1) return padded;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      customSemanticsActions: {
        if (_index < n - 1) const CustomSemanticsAction(label: 'Next parcel'): () => _go(1),
        if (_index > 0) const CustomSemanticsAction(label: 'Previous parcel'): () => _go(-1),
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          padded,
          Padding(
            padding: const EdgeInsets.only(left: MsgSpace.screenMargin, right: MsgSpace.sm),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 88),
                  child: _count('${_index + 1} of $n', tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                ),
                Expanded(
                  child: Semantics(
                    label: 'Parcel ${_index + 1} of $n',
                    image: true,
                    // ponytail: every dot drawn, scaled down when there are very many.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        spacing: 6,
                        children: [
                          for (var i = 0; i < n; i++)
                            AnimatedContainer(
                              duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
                              width: i == _index ? 18 : 6,
                              height: 6,
                              decoration: BoxDecoration(color: i == _index ? cs.primary : cs.outline, borderRadius: BorderRadius.circular(MsgShape.full)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 88),
                  child: AppButton(label: 'Show all', type: AppButtonType.text, height: MsgSpace.tapTarget, onPressed: () => _showAll(n)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<ParcelsCard> cards) {
    final theme = Theme.of(context);
    final diff = _diff ??= RowDiff<ParcelsCard>((c) => c.id, cards, paged: false);
    diff.update(cards, animate: MsgMotion.levelOf(context) != MotionLevel.off);
    diff.built.addAll([for (final e in diff.entries) e.key]);
    final gone = ref.watch(leavingParcelProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      // Built from the bottom up, so that the first card is painted over the ones travelling from under it.
      child: Column(
        key: _column,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        verticalDirection: VerticalDirection.up,
        // The gap is each part's own, so that it goes with a card that goes.
        children: [
          Padding(
            padding: const EdgeInsets.only(top: MsgSpace.cardGap),
            child: AppButton(
              label: 'Closed deliveries',
              type: AppButtonType.text,
              height: MsgSpace.tapTarget,
              onPressed: () => context.push(Routes.closedDeliveries),
            ),
          ),
          for (final (i, e) in diff.entries.indexed.toList().reversed)
            MsgAnimatedListItem(
              key: e.key,
              present: !e.leaving,
              animateIn: e.animateIn,
              onRemoved: () => setState(() => diff.remove(e)),
              child: Padding(
                padding: const EdgeInsets.only(top: MsgSpace.cardGap),
                child: _travelling(
                  i,
                  diff.entries.length,
                  ExpandCollapse(expanded: !e.leaving && gone != e.row.id, child: _card(e.row)),
                ),
              ),
            ),
          FadeTransition(
            // Without motion the controller never runs.
            opacity: MsgMotion.levelOf(context) == MotionLevel.off ? kAlwaysCompleteAnimation : _spread,
            child: Row(
              children: [
                Expanded(
                  child: _count('${cards.length} on the way', theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ),
                AppButton(
                  label: 'Stack',
                  type: AppButtonType.text,
                  height: MsgSpace.tapTarget,
                  onPressed: () => _gather(cards.length),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
