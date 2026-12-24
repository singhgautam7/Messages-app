import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'motion_level.dart';
import 'spring_curve.dart';

/// One list row that grows in and shrinks out (motion.md "Lists").
///
/// Insert (Expressive): fade fx.fast, scale .92 to 1 on springDefault, height
/// 0 to h on springStandard. Remove: fade fx.instant + scale .96, then height
/// to 0 on springStandard, then [onRemoved]. Subtle: fade + height on
/// springSubtle. Off: fade 90 ms.
///
/// Lazy: works in SliverList.builder / SliverAnimatedList. Pass
/// [animateIn] true only for a row that was just inserted (existing rows
/// stay plain). To remove, keep the row in your list, set [present] false,
/// and drop it in [onRemoved]. Never use it to animate the layout of a long
/// list: only the rows on screen move.
class MsgAnimatedListItem extends StatefulWidget {
  const MsgAnimatedListItem({
    super.key,
    required this.child,
    this.present = true,
    this.animateIn = false,
    this.onRemoved,
  });

  final Widget child;
  final bool present;
  final bool animateIn;
  final VoidCallback? onRemoved;

  @override
  State<MsgAnimatedListItem> createState() => _ItemState();
}

class _ItemState extends State<MsgAnimatedListItem>
    with TickerProviderStateMixin {
  double _size = 1, _scale = 1, _fade = 1;
  AnimationController? _sizeC, _scaleC, _fadeC;
  bool _started = false;
  bool _removing = false;

  AnimationController _make(double from, void Function(double) set,
      {bool unbounded = true}) {
    final c = unbounded
        ? AnimationController.unbounded(vsync: this, value: from)
        : AnimationController(vsync: this, value: from);
    c.addListener(() => setState(() => set(c.value)));
    return c;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.animateIn) _insert(MsgMotion.levelOf(context));
    if (!widget.present) _remove(MsgMotion.levelOf(context));
  }

  @override
  void didUpdateWidget(MsgAnimatedListItem old) {
    super.didUpdateWidget(old);
    if (old.present && !widget.present) _remove(MsgMotion.levelOf(context));
  }

  void _insert(MotionLevel l) {
    _fade = 0;
    _fadeC = _make(0, (v) => _fade = v, unbounded: false);
    if (l == MotionLevel.off) {
      _fadeC!.animateTo(1,
          duration: MsgMotion.fxInstant, curve: MsgMotion.curveEffects);
      return;
    }
    _fadeC!.animateTo(1,
        duration: MsgMotion.fxFast, curve: MsgMotion.curveEffects);
    _size = 0;
    _sizeC = _make(0, (v) => _size = v.clamp(0.0, 1.0));
    _sizeC!.springTo(
        1, MsgMotion.spatial(l, MsgMotion.springStandard));
    if (l == MotionLevel.expressive) {
      _scale = .92;
      _scaleC = _make(.92, (v) => _scale = v);
      _scaleC!.springTo(1, MsgMotion.springDefault);
    }
  }

  Future<void> _remove(MotionLevel l) async {
    if (_removing) return;
    _removing = true;
    _fadeC ??= _make(_fade, (v) => _fade = v, unbounded: false);
    if (l == MotionLevel.off) {
      await _fadeC!
          .animateTo(0,
              duration: MsgMotion.fxInstant, curve: MsgMotion.curveEffects)
          .orCancel
          .catchError((_) {});
      if (mounted) widget.onRemoved?.call();
      return;
    }
    final fade = _fadeC!.animateTo(0,
        duration: l == MotionLevel.subtle
            ? MsgMotion.fxFast
            : MsgMotion.fxInstant,
        curve: MsgMotion.curveEffects);
    if (l == MotionLevel.expressive) {
      _scaleC ??= _make(_scale, (v) => _scale = v);
      _scaleC!.springTo(.96, MsgMotion.springFast);
      await fade.orCancel.catchError((_) {});
    }
    if (!mounted) return;
    _sizeC ??= _make(_size, (v) => _size = v.clamp(0.0, 1.0));
    await _sizeC!
        .springTo(0, MsgMotion.spatial(l, MsgMotion.springStandard))
        .orCancel
        .catchError((_) {});
    if (mounted) widget.onRemoved?.call();
  }

  @override
  void dispose() {
    _sizeC?.dispose();
    _scaleC?.dispose();
    _fadeC?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settled = _size == 1 && _scale == 1 && _fade == 1;
    return ClipRect(
      clipBehavior: settled ? Clip.none : Clip.hardEdge,
      child: Align(
        heightFactor: _size,
        alignment: Alignment.topCenter,
        child: Opacity(
          opacity: _fade.clamp(0.0, 1.0),
          child: Transform.scale(scale: _scale, child: widget.child),
        ),
      ),
    );
  }
}

/// The rows of a lazy list, as a sliver: a row added to [rows] grows in and one
/// taken out shrinks away ([MsgAnimatedListItem]). The first rows are just there.
/// [empty] (a sliver) shows once nothing is left.
class MsgAnimatedRows<T> extends StatefulWidget {
  const MsgAnimatedRows({super.key, required this.rows, required this.id, required this.row, required this.empty, this.animateAppends = true, this.sliver});

  final List<T> rows;
  final Object Function(T row) id;
  final Widget Function(T row, int i, int count) row;
  final Widget empty;

  /// False for a paged list: rows put after the last one are just there, as they arrive by scrolling.
  final bool animateAppends;

  /// The sliver the rows go in, when a lazy [SliverList] is not it (a reorderable one).
  final Widget Function(int count, NullableIndexedWidgetBuilder row, ChildIndexGetter find)? sliver;

  @override
  State<MsgAnimatedRows<T>> createState() => _RowsState<T>();
}

class _RowsState<T> extends State<MsgAnimatedRows<T>> {
  late List<T> _shown = [...widget.rows];
  final _built = <Object>{}, _leaving = <Object>{}, _added = <Object>{};

  /// A row that comes back while it is leaving starts again.
  final _again = <Object, int>{};

  @override
  void didUpdateWidget(MsgAnimatedRows<T> old) {
    super.didUpdateWidget(old);
    final now = {for (final r in widget.rows) widget.id(r)};
    final before = {for (final r in _shown) widget.id(r)};
    for (final k in _leaving.intersection(now)) {
      _again[k] = (_again[k] ?? 0) + 1;
      _added.add(k);
    }
    _leaving.removeAll(now);
    var appended = const <Object>{};
    if (!widget.animateAppends) {
      final last = widget.rows.lastIndexWhere((r) => before.contains(widget.id(r)));
      appended = {for (final r in widget.rows.skip(last + 1)) widget.id(r)};
    }
    _added.addAll(now.difference(before).difference(appended));
    final next = [...widget.rows];
    for (var i = 0; i < _shown.length; i++) {
      final k = widget.id(_shown[i]);
      // Only a row that was built can animate out, and say when it has.
      if (now.contains(k) || !_built.contains(k)) continue;
      _leaving.add(k);
      next.insert(i < next.length ? i : next.length, _shown[i]);
    }
    _shown = next;
    // Rows scrolled to later are not new any more.
    if (_added.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _added.clear());
  }

  void _removed(Object k) => setState(() {
    _shown.removeWhere((r) => widget.id(r) == k);
    _leaving.remove(k);
    _built.remove(k);
  });

  Key _key(Object k) => ValueKey((k, _again[k] ?? 0));

  @override
  Widget build(BuildContext context) {
    if (_shown.isEmpty) return widget.empty;
    final at = {for (var i = 0; i < _shown.length; i++) _key(widget.id(_shown[i])): i};
    Widget build(BuildContext context, int i) {
      final r = _shown[i];
      final k = widget.id(r);
      _built.add(k);
      return MsgAnimatedListItem(
        key: _key(k),
        present: !_leaving.contains(k),
        animateIn: _added.contains(k),
        onRemoved: () => _removed(k),
        child: IgnorePointer(ignoring: _leaving.contains(k), child: widget.row(r, i, _shown.length)),
      );
    }

    return widget.sliver?.call(_shown.length, build, (key) => at[key]) ??
        SliverList.builder(itemCount: _shown.length, findChildIndexCallback: (key) => at[key], itemBuilder: build);
  }
}

/// Says whether a row being built belongs to the first frame of [token]'s data,
/// for [StaggeredEntrance.animate]: rows built later by scrolling don't move.
class EntranceOnce {
  Object? _token;
  var _open = false;

  bool fresh([Object token = 0]) {
    if (token != _token) {
      _token = token;
      _open = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open = false);
    }
    return _open;
  }
}

/// First-load entrance: fade fx.fast + an 8 dp rise (4 dp at Subtle), delayed
/// by [MsgMotion.staggerDelay] of [index] (30 ms steps, the 7th and later
/// share the 6th's 150 ms). Never at Off. Once per page: pass [animate] false
/// for a refresh, a row that scrolled in, or while scrolling; it is read once,
/// when the row first builds. Lazy and cheap in SliverList.builder.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.animate = true,
  });

  final int index;
  final Widget child;
  final bool animate;

  @override
  State<StaggeredEntrance> createState() => _StaggerState();
}

class _StaggerState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  double _rise = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final l = MsgMotion.levelOf(context);
    if (!widget.animate || l == MotionLevel.off) return;
    _rise = l == MotionLevel.subtle ? 4 : 8;
    final delay = MsgMotion.staggerDelay(widget.index);
    final total = delay + MsgMotion.fxFast;
    _c = AnimationController(vsync: this, duration: total)
      ..animateTo(1,
          curve: Interval(
              delay.inMicroseconds / total.inMicroseconds, 1,
              curve: MsgMotion.curveEffects));
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (context, child) {
        final t = c.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, (1 - t) * _rise), child: child),
        );
      },
    );
  }
}
