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
import 'parcel_card.dart';
import 'parcels_data.dart';

/// Above the Delivery chats: the cards as a stack swiped sideways, or spread into a list. Boards D1 to D4 and D6.
/// Only transforms change while a finger is down.
class DeliveryStack extends ConsumerStatefulWidget {
  const DeliveryStack({super.key});

  @override
  ConsumerState<DeliveryStack> createState() => _DeliveryStackState();
}

class _DeliveryStackState extends ConsumerState<DeliveryStack> with SingleTickerProviderStateMixin {
  /// How far the top card has been dragged.
  late final AnimationController _x = AnimationController.unbounded(vsync: this);
  int _index = 0;
  bool _all = false;
  bool _leaving = false;

  static const _tilt = 5 * math.pi / 180;

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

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
    final cards = ref.watch(openParcelsProvider).valueOrNull ?? const <ParcelsCard>[];
    if (cards.isEmpty) return const SizedBox.shrink();
    _index = _index.clamp(0, cards.length - 1);
    final level = MsgMotion.levelOf(context);
    final all = _all && cards.length > 1;
    final content = all ? _list(context, cards) : _stack(context, cards);
    return Padding(
      padding: const EdgeInsets.only(bottom: MsgSpace.sm),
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
                child: _card(cards[_index]),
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
                  child: Text('${_index + 1} of $n', style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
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
                              decoration: BoxDecoration(color: i == _index ? cs.primary : cs.outline, borderRadius: BorderRadius.circular(3)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 88),
                  child: AppButton(label: 'Show all', type: AppButtonType.text, height: MsgSpace.tapTarget, onPressed: () => setState(() => _all = true)),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.cardGap,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${cards.length} on the way', style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ),
              AppButton(
                label: 'Stack',
                type: AppButtonType.text,
                height: MsgSpace.tapTarget,
                onPressed: () => setState(() {
                  _all = false;
                  _x.value = 0;
                }),
              ),
            ],
          ),
          for (final (i, c) in cards.indexed) _Arrive(index: i, key: ValueKey(c.id), child: _card(c)),
          AppButton(
            label: 'Closed deliveries',
            type: AppButtonType.text,
            height: MsgSpace.tapTarget,
            onPressed: () => context.push(Routes.closedDeliveries),
          ),
        ],
      ),
    );
  }
}

/// A card travelling to its place in the list, 30 ms after the one above it.
class _Arrive extends StatelessWidget {
  const _Arrive({required this.index, required this.child, super.key});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final level = MsgMotion.levelOf(context);
    if (level == MotionLevel.off) return child;
    final delay = level == MotionLevel.subtle ? Duration.zero : MsgMotion.staggerStep * math.min(index, 8);
    final total = delay + (level == MotionLevel.subtle ? MsgMotion.fast : MsgMotion.defaultCurve.settle);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(delay.inMicroseconds / total.inMicroseconds, 1, curve: level == MotionLevel.subtle ? MsgMotion.curveEffects : MsgMotion.defaultCurve),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        // From where the stack was, above.
        child: level == MotionLevel.subtle ? child : Transform.translate(offset: Offset(0, (1 - t) * -24.0 * index), child: child),
      ),
    );
  }
}
