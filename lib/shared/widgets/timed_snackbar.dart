import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';

// Snackbars appear at the top, with a time line and Undo (HANDOFF 7.7, board
// DeliveryUndo). An OverlayEntry, not a route, so the back button never
// dismisses one.

// Whatever Undo takes back must be kept for longer than this.
const Duration _kSnackDuration = Duration(seconds: 7);
// Upper bound on an exit (the real ones are 140 ms or less).
const Duration _kAnimDuration = Duration(milliseconds: 220);

OverlayEntry? _currentEntry;
_MsgSnackBarController? _currentController;
Timer? _currentTimer;

void _dismissCurrent({bool replacing = false}) {
  _currentTimer?.cancel();
  _currentTimer = null;

  final controller = _currentController;
  final entry = _currentEntry;
  _currentController = null;
  _currentEntry = null;

  if (controller != null && entry != null) {
    // Bounded: with the app in the background no frames run, so the slide
    // out may never finish and the entry would be left on screen for good.
    controller
        .animateOut(replacing: replacing)
        .timeout(_kAnimDuration * 2, onTimeout: () {})
        .then((_) {
      if (entry.mounted) entry.remove();
    });
  } else {
    entry?.remove();
  }
}

/// Shows [message] at the top, replacing any snackbar already there. Give
/// [actionLabel] 'Undo' with [onAction] to take something back.
void showMsgSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  OverlayState? overlay,
}) {
  _dismissCurrent(replacing: true);

  // Callers that only hold a root-navigator context (e.g. a global service)
  // can pass [overlay] directly, because `Overlay.of` cannot resolve an
  // overlay from the Navigator's own context.
  final resolvedOverlay = overlay ??
      (context is StatefulElement && context.state is NavigatorState
          ? (context.state as NavigatorState).overlay
          : null) ??
      Overlay.of(context, rootOverlay: true);
  final controller = _MsgSnackBarController();
  final entry = OverlayEntry(
    builder: (_) => _MsgSnackBarWidget(
      controller: controller,
      message: message,
      isError: isError,
      actionLabel: actionLabel,
      onAction: onAction,
      onRequestClose: _dismissCurrent,
      duration: duration ?? _kSnackDuration,
    ),
  );
  _currentController = controller;
  _currentEntry = entry;
  resolvedOverlay.insert(entry);
  _currentTimer = Timer(duration ?? _kSnackDuration, _dismissCurrent);
}

// ---------------------------------------------------------------------------
// Controller — bridges the static dismiss logic with the widget's state.
// ---------------------------------------------------------------------------

class _MsgSnackBarController {
  _MsgSnackBarWidgetState? _state;

  void _attach(_MsgSnackBarWidgetState state) => _state = state;

  Future<void> animateOut({bool replacing = false}) async {
    final state = _state;
    if (state == null) return;
    await state._animateOut(replacing: replacing);
  }
}

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

class _MsgSnackBarWidget extends StatefulWidget {
  final _MsgSnackBarController controller;
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onRequestClose;
  final Duration duration;

  const _MsgSnackBarWidget({
    required this.controller,
    required this.message,
    required this.isError,
    required this.onRequestClose,
    required this.duration,
    this.actionLabel,
    this.onAction,
  });

  @override
  State<_MsgSnackBarWidget> createState() => _MsgSnackBarWidgetState();
}

class _MsgSnackBarWidgetState extends State<_MsgSnackBarWidget>
    with TickerProviderStateMixin {
  // Enter / exit position: 0 hidden, 1 shown (unbounded: the spring may pass 1).
  late final AnimationController _pos =
      AnimationController.unbounded(vsync: this);
  late final AnimationController _fade = AnimationController(vsync: this);
  // The finger's offset (dx > 0 = right, dy < 0 = up), springs back on release.
  late final AnimationController _dx =
      AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _dy =
      AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _progressCtrl;
  bool _actionFired = false;
  bool _started = false;
  bool _crossed = false;
  MotionLevel _level = MotionLevel.expressive;

  // Past this share of the snackbar's own size a release dismisses.
  static const double _kSwipeShare = 0.4;
  // Above this fling speed (dp/s) a release dismisses whatever the distance.
  static const double _kSwipeVelocityThreshold = 800.0;

  @override
  void initState() {
    super.initState();
    _progressCtrl = AnimationController(vsync: this, duration: widget.duration);
    widget.controller._attach(this);
    _progressCtrl.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _level = MsgMotion.levelOf(context);
    if (_started) return;
    _started = true;
    // Enter: y -100 % -> 0 on springDefault + fade fx.fast. Subtle:
    // springSubtle over 4 dp. Off: a 90 ms fade.
    _fade.animateTo(1,
        duration: _level == MotionLevel.off
            ? MsgMotion.fxInstant
            : MsgMotion.fxFast);
    if (_level == MotionLevel.off) {
      _pos.value = 1;
    } else {
      _pos.springTo(1, MsgMotion.spatial(_level, MsgMotion.springDefault));
    }
  }

  /// Leaves: up + fade over snackExit (140 ms); a swipe leaves the way it
  /// was thrown; a message being replaced only fades (the new one fades in).
  Future<void> _animateOut({bool replacing = false}) async {
    if (!mounted) return;
    _progressCtrl.stop();
    final off = _level == MotionLevel.off;
    final d = off ? MsgMotion.fxInstant : MsgMotion.snackExit;
    final fade = _fade.animateTo(0, duration: d, curve: Curves.easeIn);
    if (off || replacing) return fade;
    final w = context.size?.width ?? 320;
    final v = _lastFling;
    if (_leaveHorizontal && v.dx != 0) {
      final target = (v.dx > 0 ? 1 : -1) * (w + 40.0);
      final ms = ((target - _dx.value).abs() / v.dx.abs() * 1000)
          .clamp(80, 140)
          .round();
      await Future.wait([
        _dx.animateTo(target, duration: Duration(milliseconds: ms), curve: Curves.easeIn),
        fade,
      ]);
    } else {
      await Future.wait([
        _pos.animateTo(0, duration: d, curve: Curves.easeIn),
        fade,
      ]);
    }
  }

  Offset _lastFling = Offset.zero;
  bool _leaveHorizontal = false;

  @override
  void dispose() {
    _pos.dispose();
    _fade.dispose();
    _dx.dispose();
    _dy.dispose();
    _progressCtrl.dispose();
    super.dispose();
  }

  void _handleAction(VoidCallback? cb) {
    if (_actionFired) return;
    _actionFired = true;
    widget.onRequestClose();
    cb?.call();
  }

  void _onDragStart(DragStartDetails _) {
    // Pause the auto-dismiss timer once a drag begins — without this the
    // snackbar can disappear mid-swipe and leave a janky frame.
    _progressCtrl.stop();
    _currentTimer?.cancel();
    _dx.stop();
    _dy.stop();
  }

  double _share() {
    final size = context.size;
    if (size == null) return 0;
    return math.max(_dx.value.abs() / size.width, -_dy.value / size.height);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    // Horizontal moves freely; vertical only upward (dy <= 0) since the
    // snackbar lives at the top of the screen.
    _dx.value += details.delta.dx;
    _dy.value = (_dy.value + details.delta.dy).clamp(-200.0, 0.0);
    final past = _share() >= _kSwipeShare;
    if (past && !_crossed) MsgHaptics.threshold();
    _crossed = past;
  }

  void _onDragEnd(DragEndDetails details) {
    final v = details.velocity.pixelsPerSecond;
    if (_share() >= _kSwipeShare ||
        v.dx.abs() >= _kSwipeVelocityThreshold ||
        v.dy <= -_kSwipeVelocityThreshold) {
      _lastFling = v;
      _leaveHorizontal = _dx.value.abs() >= -_dy.value;
      widget.onRequestClose();
      return;
    }

    // Not dismissed: back on springFast, and the countdown resumes.
    _crossed = false;
    final spring = MsgMotion.spatial(_level, MsgMotion.springFast);
    if (_level == MotionLevel.off) {
      _dx.value = 0;
      _dy.value = 0;
    } else {
      _dx.springTo(0, spring);
      _dy.springTo(0, spring);
    }
    _progressCtrl.forward();
    // The dismiss timer ran on while the finger was down.
    _currentTimer?.cancel();
    _currentTimer = Timer(widget.duration * (1 - _progressCtrl.value), widget.onRequestClose);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final topPadding = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPadding + MsgSpace.sm,
      left: MsgSpace.md,
      right: MsgSpace.md,
      child: AnimatedBuilder(
        animation: Listenable.merge([_pos, _fade, _dx, _dy]),
        builder: (context, child) {
          // Compose the entry slide with the finger's offset, and fade as it
          // travels so a dismiss reads as intentional.
          final p = _pos.value;
          final drag = Offset(_dx.value, _dy.value);
          // Cap the drag fade at ~50 %; the full fade comes from the exit.
          final dragFade = (drag.distance / 200).clamp(0.0, 0.5);
          Widget w = child!;
          w = _level == MotionLevel.subtle
              ? Transform.translate(offset: Offset(0, -4 * (1 - p)), child: w)
              : FractionalTranslation(
                  translation: Offset(0, _level == MotionLevel.off ? 0 : p - 1),
                  child: w);
          return Opacity(
            opacity: (_fade.value * (1 - dragFade)).clamp(0.0, 1.0),
            child: Transform.translate(offset: drag, child: w),
          );
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          onVerticalDragStart: _onDragStart,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          child: _body(context, cs),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ColorScheme cs) {
    final theme = Theme.of(context);
    final bg = widget.isError ? cs.errorContainer : cs.inverseSurface;
    final fg = widget.isError ? cs.onErrorContainer : cs.onInverseSurface;
    final accent = widget.isError ? cs.onErrorContainer : cs.inversePrimary;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: bg,
        borderRadius: MsgShape.largeR,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
                child: Row(
                  children: [
                    if (widget.isError) ...[
                      Icon(Icons.error_outline_rounded, color: accent, size: 20),
                      const SizedBox(width: MsgSpace.md),
                    ],
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          widget.message,
                          style: theme.textTheme.bodyMedium!.copyWith(color: fg),
                        ),
                      ),
                    ),
                    if (widget.actionLabel != null)
                      TextButton(
                        onPressed: () => _handleAction(widget.onAction),
                        style: TextButton.styleFrom(
                          foregroundColor: accent,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Text(widget.actionLabel!),
                      ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: 'Close',
                      color: fg,
                      onPressed: widget.onRequestClose,
                    ),
                  ],
                ),
              ),
            ),
            // The time left, draining to the left.
            AnimatedBuilder(
              animation: _progressCtrl,
              builder: (context, _) => FractionallySizedBox(
                widthFactor: (1 - _progressCtrl.value).clamp(0.0, 1.0),
                child: ColoredBox(color: accent, child: const SizedBox(height: 3, width: double.infinity)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
