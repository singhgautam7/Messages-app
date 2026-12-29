import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_empty_state.dart';
import '../../shared/widgets/msg_list.dart';
import '../home/home_motion.dart';

/// The frame of every page of this feature: the shared header over lazy slivers, buttons pinned at the bottom
/// (the main one last), and the banner while Messages is not the SMS app.
class LibraryScaffold extends ConsumerWidget {
  const LibraryScaffold({super.key, required this.header, required this.slivers, this.bottom = const [], this.controller});
  final MsgAppBar header;
  final List<Widget> slivers;
  final List<Widget> bottom;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notDefault = ref.watch(statusProvider.select((s) => s.valueOrNull?.isDefault == false));
    return Scaffold(
      body: MsgHeaderPage(
        header: header,
        body: CustomScrollView(
          controller: controller,
          slivers: [
            MsgHeaderPage.sliverGap(),
            SliverToBoxAdapter(
              child: MsgReveal(
                child: !notDefault
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin, vertical: MsgSpace.sm),
                        child: MsgStatusBanner(
                          icon: Icons.sms_failed_rounded,
                          title: 'Not your SMS app',
                          body: 'Set Messages as your SMS app to use it.',
                          actionLabel: 'Set as default',
                          onAction: () async {
                            await ref.read(systemApiProvider).requestRole();
                            await ref.read(statusProvider.notifier).refresh();
                          },
                        ),
                      ),
              ),
            ),
            ...slivers,
            SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xl + MediaQuery.paddingOf(context).bottom)),
          ],
        ),
      ),
      // The buttons come, go and change with the selection.
      bottomNavigationBar: MsgReveal(
        alignment: Alignment.bottomCenter,
        child: bottom.isEmpty
            ? null
            : SafeArea(
                key: ValueKey(bottom.length),
                minimum: const EdgeInsets.fromLTRB(
                  MsgSpace.screenMargin,
                  MsgSpace.sm,
                  MsgSpace.screenMargin,
                  MsgSpace.xl,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: MsgSpace.sm, children: bottom),
              ),
      ),
    );
  }
}

/// One page of a list and where the next starts.
typedef Fetched<T> = (List<T> rows, String? cursor);

/// A keyset list of the engine: loads as it is scrolled, reads again when something changed.
class Paged<T> extends ChangeNotifier {
  Paged(this._fetch, Stream<EngineEvent> events) {
    _sub = events.listen((e) {
      if (e is ChatsEvent || e is DataEvent && e.what == 'library') reload();
    });
    reload();
  }

  final Future<Fetched<T>> Function(String? cursor, int limit) _fetch;
  late final StreamSubscription<EngineEvent> _sub;
  List<T> rows = [];
  String? _cursor;
  bool loaded = false;
  bool failed = false;

  /// True while the first page is first drawn: only those rows fade in.
  bool fresh = false;
  var _ask = 0;
  var _busy = false;
  var _disposed = false;

  static const size = 30;

  /// As many as are on screen, from the top.
  Future<void> reload() => _load(null, rows.length < size ? size : rows.length.clamp(size, 100), replace: true);

  void more() {
    if (_cursor != null && !_busy) _load(_cursor, size, replace: false);
  }

  Future<void> _load(String? cursor, int limit, {required bool replace}) async {
    final ask = ++_ask;
    _busy = true;
    try {
      final (next, at) = await _fetch(cursor, limit);
      if (_disposed || ask != _ask) return;
      rows = replace ? next : [...rows, ...next];
      _cursor = at;
      if (!loaded) {
        fresh = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => fresh = false);
      }
      loaded = true;
      failed = false;
    } catch (_) {
      if (_disposed || ask != _ask) return;
      // What is on screen stays.
      failed = !loaded;
    }
    _busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    super.dispose();
  }
}

/// Owns a [Paged] and rebuilds with it.
class PagedBuilder<T> extends ConsumerStatefulWidget {
  const PagedBuilder({super.key, required this.fetch, required this.builder});
  final Future<Fetched<T>> Function(WidgetRef ref, String? cursor, int limit) fetch;
  final Widget Function(BuildContext context, WidgetRef ref, Paged<T> list) builder;

  @override
  ConsumerState<PagedBuilder<T>> createState() => _PagedBuilderState<T>();
}

class _PagedBuilderState<T> extends ConsumerState<PagedBuilder<T>> {
  late final _list = Paged<T>((c, l) => widget.fetch(ref, c, l), ref.read(engineEventsProvider));

  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back from a chat or the full page: not every change there sends an event.
    final here = ModalRoute.isCurrentOf(context) ?? true;
    if (here && _covered) _list.reload();
    _covered = !here;
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _list, builder: (context, _) => widget.builder(context, ref, _list));
}

/// The rows of [list], lazily, or what stands for none. With an [id], rows that come and go are animated.
Widget pagedSliver<T>(
  Paged<T> list, {
  required Widget empty,
  required Widget Function(T row, int i, int count) row,
  Object Function(T row)? id,
}) {
  if (list.failed) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: MsgEmptyState(
        icon: Icons.error_outline_rounded,
        title: "Couldn't load this",
        description: 'Try again in a moment.',
        actionLabel: 'Retry',
        actionIcon: Icons.refresh_rounded,
        onAction: list.reload,
      ),
    );
  }
  if (!list.loaded) return const SliverToBoxAdapter(child: SizedBox.shrink());
  Widget paged(T r, int i, int count) {
    if (i >= count - 10) Future.microtask(list.more);
    // Slides in with the rest of Home's tab; elsewhere this is just the row.
    return SlideIn(child: StaggeredEntrance(index: i, animate: list.fresh, child: row(r, i, count)));
  }

  final none = SliverFillRemaining(hasScrollBody: false, child: SlideIn(child: empty));
  if (id != null) return MsgAnimatedRows<T>(rows: list.rows, id: id, row: paged, empty: none, animateAppends: false);
  if (list.rows.isEmpty) return none;
  return SliverList.builder(
    itemCount: list.rows.length,
    itemBuilder: (context, i) => paged(list.rows[i], i, list.rows.length),
  );
}

/// A piece of one bordered card drawn over lazy rows.
class CardSlice extends StatelessWidget {
  const CardSlice({super.key, required this.first, required this.last, required this.child});
  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const r = Radius.circular(MsgShape.largeIncreased);
    final radius = BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero);
    final line = BorderSide(color: cs.outlineVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          // One colour for every side, so that the corners can be round.
          decoration: ShapeDecoration(shape: _SliceBorder(line, first: first, last: last)),
          child: Material(color: cs.surfaceContainer, child: child),
        ),
      ),
    );
  }
}

class _SliceBorder extends ShapeBorder {
  const _SliceBorder(this.side, {required this.first, required this.last});
  final BorderSide side;
  final bool first;
  final bool last;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);
  @override
  ShapeBorder scale(double t) => this;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    // The outline of the whole card, stretched past the edges this slice does not have, then clipped.
    const reach = MsgShape.largeIncreased * 2;
    final full = Rect.fromLTRB(rect.left, rect.top - (first ? 0 : reach), rect.right, rect.bottom + (last ? 0 : reach));
    canvas
      ..save()
      ..clipRect(rect)
      ..drawRRect(
        RRect.fromRectAndRadius(full.deflate(0.5), const Radius.circular(MsgShape.largeIncreased)),
        side.toPaint(),
      );
    if (!first) canvas.drawLine(rect.topLeft + const Offset(0, 0.5), rect.topRight + const Offset(0, 0.5), side.toPaint());
    canvas.restore();
  }
}
