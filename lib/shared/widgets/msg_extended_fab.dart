import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import 'msg_ink_well.dart';

/// Where the button sits (Settings, Appearance, New message button).
enum MsgFabPosition { left, center, right }

/// Folds this page's [MsgExtendedFab] while its content scrolls down, and
/// unfolds it on scrolling up or at the top. One per page, around its
/// `Scaffold`: pages never share the state.
class MsgFabScroll extends StatefulWidget {
  const MsgFabScroll({super.key, required this.child});

  final Widget child;

  @override
  State<MsgFabScroll> createState() => _MsgFabScrollState();
}

class _MsgFabScrollState extends State<MsgFabScroll> {
  final _collapsed = ValueNotifier(false);

  @override
  void dispose() {
    _collapsed.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    // The real delta (drag and fling): UserScrollNotification flips to
    // "forward" at the end of many upward drags.
    final delta = n.scrollDelta ?? 0;
    if (n.metrics.extentBefore <= 0 || delta < -2) {
      _collapsed.value = false;
    } else if (delta > 2) {
      _collapsed.value = true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => _FabScope(
        notifier: _collapsed,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      );
}

class _FabScope extends InheritedNotifier<ValueNotifier<bool>> {
  const _FabScope({required super.notifier, required super.child});
}

/// The page's main action: a 56 high pill in primary (board Home) that folds to
/// its 56 round icon instead of hiding (board HomeScrolled, FabStates).
///
/// Use as `Scaffold.floatingActionButton` with [msgFabLocation]; it spans the
/// page width and places itself at [position]. [collapsed] overrides the page's
/// [MsgFabScroll]. Lists leave [clearance] of bottom padding.
class MsgExtendedFab extends StatefulWidget {
  const MsgExtendedFab({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.position = MsgFabPosition.right,
    this.collapsed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final MsgFabPosition position;
  final bool? collapsed;

  /// Bottom padding a list needs so its last row clears the button.
  static const double clearance = 110;

  @override
  State<MsgExtendedFab> createState() => _MsgExtendedFabState();
}

class _MsgExtendedFabState extends State<MsgExtendedFab> with TickerProviderStateMixin {
  // 1 open, 0 folded. Unbounded: the unfolding spring may pass 1.
  late final AnimationController _width = AnimationController.unbounded(vsync: this);
  late final AnimationController _label = AnimationController(vsync: this);
  bool? _folded;

  @override
  void dispose() {
    _width.dispose();
    _label.dispose();
    super.dispose();
  }

  /// Expressive: springStandard folds, springDefault unfolds. Subtle: the
  /// label fades over 150 ms and the width jumps. Off: both jump.
  void _sync(bool folded, MotionLevel level) {
    if (folded == _folded) return;
    final first = _folded == null;
    _folded = folded;
    final t = folded ? 0.0 : 1.0;
    if (first || level == MotionLevel.off) {
      _width.value = t;
      _label.value = t;
    } else if (level == MotionLevel.expressive) {
      _width.springTo(t, folded ? MsgMotion.springStandard : MsgMotion.springDefault);
      _label.animateTo(t, duration: MsgMotion.fxFast, curve: MsgMotion.curveEffects);
    } else if (folded) {
      _label.animateTo(0, duration: MsgMotion.fxFast, curve: MsgMotion.curveEffects).whenComplete(() {
        if (mounted && _folded == true) _width.value = 0;
      });
    } else {
      _width.value = 1;
      _label.animateTo(1, duration: MsgMotion.fxFast, curve: MsgMotion.curveEffects);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final scroll = context.dependOnInheritedWidgetOfExactType<_FabScope>()?.notifier?.value;
    _sync(widget.collapsed ?? scroll ?? false, MsgMotion.levelOf(context));
    final bottom = _fabBottom(MediaQueryData.fromView(View.of(context)).viewPadding.bottom);
    final width = MediaQuery.sizeOf(context).width;

    final button = Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: Pressable(
        kind: PressKind.fab,
        restRadius: 28,
        builder: (context, radius, _) => Material(
          color: cs.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          clipBehavior: Clip.antiAlias,
          child: MsgInkWell(
            onTap: widget.onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  minWidth: 56, minHeight: 56, maxWidth: width - 2 * MsgSpace.screenMargin),
              child: AnimatedBuilder(
                animation: Listenable.merge([_width, _label]),
                builder: (context, _) {
                  final k = _width.value < 0 ? 0.0 : _width.value;
                  final c = k.clamp(0.0, 1.0);
                  // Folded, 17 each side centres the 22 glyph in 56.
                  return Padding(
                    padding: EdgeInsets.only(left: 17 + c, right: 17 + 5 * c),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(widget.icon, size: 22, color: cs.onPrimary),
                        Flexible(
                          child: ClipRect(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: k,
                              heightFactor: 1,
                              child: Opacity(
                                opacity: _label.value,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 10),
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: theme.textTheme.titleMedium!
                                        .copyWith(color: cs.onPrimary, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The list fades out under the button (110 from the screen's edge).
          Positioned(
            left: 0,
            right: 0,
            bottom: -bottom,
            height: MsgExtendedFab.clearance,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.8],
                    colors: [cs.surface.withValues(alpha: 0), cs.surface],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
            child: Align(
              alignment: switch (widget.position) {
                MsgFabPosition.left => Alignment.centerLeft,
                MsgFabPosition.center => Alignment.center,
                MsgFabPosition.right => Alignment.centerRight,
              },
              heightFactor: 1,
              child: button,
            ),
          ),
        ],
      ),
    );
  }
}

/// The system inset, but never less than 22.
double _fabBottom(double inset) => inset > 22 ? inset : 22.0;

/// The location for [MsgExtendedFab].
const FloatingActionButtonLocation msgFabLocation = _MsgFabLocation();

class _MsgFabLocation extends FloatingActionButtonLocation {
  const _MsgFabLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) => Offset(
        (g.scaffoldSize.width - g.floatingActionButtonSize.width) / 2,
        g.contentBottom - g.floatingActionButtonSize.height - _fabBottom(g.minViewPadding.bottom),
      );
}
