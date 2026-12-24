import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';

/// How far the chip's content still is from its place, in dp. Home sets it going on a chip change.
class HomeSlide extends InheritedWidget {
  const HomeSlide({required this.dx, required super.child, super.key});
  final Animation<double> dx;

  @override
  bool updateShouldNotify(HomeSlide old) => dx != old.dx;
}

/// [child] comes in sideways with the rest of the chip's content. A transform only, so it is fit for list rows.
class SlideIn extends StatelessWidget {
  const SlideIn({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dx = context.dependOnInheritedWidgetOfExactType<HomeSlide>()?.dx;
    if (dx == null) return child;
    return AnimatedBuilder(
      animation: dx,
      child: child,
      builder: (_, child) => Transform.translate(offset: Offset(dx.value, 0), child: child),
    );
  }
}

/// One place in a list that changes: a row, or what is left of one while it shrinks away.
class RowEntry<T> {
  RowEntry(this.row, this.id, this.turn, {this.animateIn = false});
  T row;
  final Object id;

  /// Counts the times this id has come anew, so that a moved row has its two places apart.
  final int turn;
  bool animateIn;
  bool leaving = false;

  Key get key => ValueKey((id, turn));
}

/// What is shown for a list whose rows come, go and move. A row that moved is taken out of its old place
/// and grows in at the new one, so nothing jumps.
class RowDiff<T> {
  RowDiff(this.id, List<T> rows, {this.paged = true}) {
    entries = [for (final r in rows) RowEntry(r, id(r), 0)];
  }

  final Object Function(T row) id;
  late List<RowEntry<T>> entries;

  /// Rows added after the others are a next page, brought by scrolling, and do not move.
  final bool paged;

  /// Only a row that was built can shrink away, and say when it has.
  final built = <Key>{};
  final _turns = <Object, int>{};

  /// More changes than this at once are not told one by one.
  static const _most = 20;

  void update(List<T> rows, {required bool animate}) {
    final old = [for (final e in entries) if (!e.leaving) e];
    final at = {for (var i = 0; i < old.length; i++) old[i].id: i};
    final seq = <int>[for (final r in rows) ?at[id(r)]];
    // The longest run still in order stays where it is; the others moved.
    final stay = {for (final i in _inOrder(seq)) old[i].id};
    var lastStay = -1;
    for (var i = 0; i < rows.length; i++) {
      if (stay.contains(id(rows[i]))) lastStay = i;
    }
    // A next page: rows added after the others, nothing taken out.
    final append = stay.length == old.length;
    final kept = {for (final e in old) if (stay.contains(e.id)) e.id: e};
    final next = <RowEntry<T>>[];
    var changed = old.length - stay.length;
    final seen = {for (final e in entries) e.id};
    for (var i = 0; i < rows.length; i++) {
      final k = id(rows[i]);
      final same = kept[k];
      if (same != null) {
        next.add(same..row = rows[i]);
        continue;
      }
      final page = paged && append && i > lastStay;
      if (!page) changed++;
      final turn = seen.contains(k) ? (_turns[k] = (_turns[k] ?? 0) + 1) : _turns[k] ?? 0;
      next.add(RowEntry(rows[i], k, turn, animateIn: !page));
    }
    if (!animate || changed > _most) {
      for (final e in next) {
        e.animateIn = false;
      }
      entries = next;
      return;
    }
    // Each row that goes stays behind the one it was under.
    final here = next.toSet();
    final after = <RowEntry<T>?, List<RowEntry<T>>>{};
    RowEntry<T>? last;
    for (final e in entries) {
      if (here.contains(e)) {
        last = e;
      } else if (built.contains(e.key)) {
        (after[last] ??= []).add(e..leaving = true);
      }
    }
    entries = after.isEmpty ? next : [...?after[null], for (final e in next) ...[e, ...?after[e]]];
  }

  void remove(RowEntry<T> e) {
    entries.remove(e);
    built.remove(e.key);
  }

  /// The longest increasing run of [seq].
  static List<int> _inOrder(List<int> seq) {
    final tails = <int>[], before = List.filled(seq.length, -1);
    for (var i = 0; i < seq.length; i++) {
      var lo = 0, hi = tails.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        seq[tails[mid]] < seq[i] ? lo = mid + 1 : hi = mid;
      }
      if (lo > 0) before[i] = tails[lo - 1];
      lo == tails.length ? tails.add(i) : tails[lo] = i;
    }
    return [for (var i = tails.isEmpty ? -1 : tails.last; i >= 0; i = before[i]) seq[i]];
  }
}

/// A lazy sliver whose rows grow in, shrink away and change places (see [RowDiff]). Rows that arrive by
/// scrolling do not move. The first rows of a load that was waited for come in with a short stagger.
class DiffRows<T> extends StatefulWidget {
  const DiffRows({
    super.key,
    required this.rows,
    required this.id,
    required this.row,
    required this.loaded,
    required this.loading,
    required this.empty,
  });

  final List<T> rows;
  final Object Function(T row) id;
  final Widget Function(T row, int i, int count) row;

  /// False while [rows] is still being read: what is on screen stays until then.
  final bool loaded;

  /// Slivers for no rows: still reading, and none.
  final Widget loading;
  final Widget empty;

  @override
  State<DiffRows<T>> createState() => _DiffRowsState<T>();
}

class _DiffRowsState<T> extends State<DiffRows<T>> {
  late final _diff = RowDiff<T>(widget.id, widget.rows);
  bool _stagger = false;

  @override
  void didUpdateWidget(DiffRows<T> old) {
    super.didUpdateWidget(old);
    // Most rebuilds of the page bring the same rows: no work, however long the list is.
    if (identical(old.rows, widget.rows) && old.loaded == widget.loaded) return;
    if (!widget.loaded && widget.rows.isEmpty && _diff.entries.isNotEmpty) return;
    final moving = MsgMotion.levelOf(context) != MotionLevel.off;
    final first = !old.loaded && _diff.entries.isEmpty && widget.rows.isNotEmpty;
    _diff.update(widget.rows, animate: moving && !first);
    if (first) _stagger = true;
    // Whatever is built later is not new any more.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _stagger = false;
      for (final e in _diff.entries) {
        e.animateIn = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = _diff.entries;
    if (entries.isEmpty) return widget.loaded ? widget.empty : widget.loading;
    final at = {for (var i = 0; i < entries.length; i++) entries[i].key: i};
    return SliverList.builder(
      itemCount: entries.length,
      findChildIndexCallback: (key) => at[key],
      itemBuilder: (context, i) {
        final e = entries[i];
        _diff.built.add(e.key);
        return SlideIn(
          key: e.key,
          child: MsgAnimatedListItem(
            present: !e.leaving,
            animateIn: e.animateIn,
            onRemoved: () => setState(() => _diff.remove(e)),
            child: StaggeredEntrance(
              index: i,
              animate: _stagger,
              child: IgnorePointer(ignoring: e.leaving, child: widget.row(e.row, i, entries.length)),
            ),
          ),
        );
      },
    );
  }
}
