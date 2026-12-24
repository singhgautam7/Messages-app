import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';

/// What a swipe shows behind the row, and does.
class SwipeSide {
  const SwipeSide({
    required this.icon,
    required this.label,
    required this.color,
    required this.onColor,
    required this.onSwiped,
    this.removes = false,
  });
  final IconData icon;
  final String label;
  final Color color;
  final Color onColor;
  final VoidCallback onSwiped;

  /// The row leaves the list, so it slides all the way out.
  final bool removes;
}

/// Swipe right and left (board HomeSwipe). Has no controller until a finger moves it.
class SwipeRow extends StatefulWidget {
  const SwipeRow({super.key, required this.child, this.right, this.left, this.gone = false});
  final Widget child;
  final SwipeSide? right;
  final SwipeSide? left;

  /// The row is leaving the list: it stays where the finger left it.
  final bool gone;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with TickerProviderStateMixin {
  static const _share = 0.4;
  static const _fling = 800.0;

  /// A quick flick has to go this far too, or a touch that slips does something to a chat.
  static const _flingShare = 0.25;

  double _dx = 0;
  AnimationController? _anim;
  bool _past = false;

  void _stop() {
    _anim?.dispose();
    _anim = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    var dx = _dx + d.delta.dx;
    if (widget.right == null && dx > 0) dx = 0;
    if (widget.left == null && dx < 0) dx = 0;
    final past = dx.abs() >= context.size!.width * _share;
    if (past && !_past) MsgHaptics.threshold();
    _past = past;
    setState(() => _dx = dx);
  }

  Future<void> _end(DragEndDetails d) async {
    final width = context.size!.width;
    final v = d.velocity.pixelsPerSecond.dx;
    final fast = v.abs() >= _fling;
    final back = fast && v.sign != _dx.sign;
    final flung = fast && !back && _dx.abs() >= width * _flingShare;
    final side = (_past && !back) || flung ? (_dx > 0 ? widget.right : (_dx < 0 ? widget.left : null)) : null;
    _past = false;
    if (side != null && !side.removes) side.onSwiped();
    final to = side != null && side.removes ? _dx.sign * width : 0.0;
    await _slide(to);
    if (side != null && side.removes && mounted) {
      side.onSwiped();
      // Still here if the engine refused.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.gone) setState(() => _dx = 0);
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  Future<void> _slide(double to) async {
    _stop();
    if (MsgMotion.levelOf(context) == MotionLevel.off) {
      setState(() => _dx = to);
      return;
    }
    final c = _anim = AnimationController(vsync: this, duration: MsgMotion.reflow);
    final from = _dx;
    c.addListener(() => setState(() => _dx = from + (to - from) * MsgMotion.curveEffects.transform(c.value)));
    await c.forward().orCancel.catchError((_) {});
    if (mounted && _anim == c) _stop();
  }

  @override
  Widget build(BuildContext context) {
    // The same tree with no sides, so that the row keeps its state into selection and back.
    final none = widget.right == null && widget.left == null;
    final side = _dx > 0 ? widget.right : (_dx < 0 ? widget.left : null);
    return GestureDetector(
      onHorizontalDragStart: none ? null : (_) => _stop(),
      onHorizontalDragUpdate: none ? null : _update,
      onHorizontalDragEnd: none ? null : _end,
      child: Stack(
        children: [
          if (side != null)
            Positioned.fill(
              child: ColoredBox(
                color: side.color,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
                  child: Row(
                    mainAxisAlignment: _dx > 0 ? MainAxisAlignment.start : MainAxisAlignment.end,
                    children: [
                      Icon(side.icon, size: 22, color: side.onColor),
                      const SizedBox(width: MsgSpace.sm),
                      Text(
                        side.label,
                        style: Theme.of(context).textTheme.labelLarge!.copyWith(color: side.onColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dx, 0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: _dx == 0 ? null : BorderRadius.circular(MsgShape.largeIncreased),
              ),
              child: Material(type: MaterialType.transparency, child: widget.child),
            ),
          ),
        ],
      ),
    );
  }
}
