import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../core/channel/api.g.dart';
import '../../../core/motion/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/msg_app_bar.dart' show MsgHeaderPage;
import 'chat_tokens.dart';
import 'message_bubble.dart';
import 'thread_controller.dart';

/// The messages, newest at the bottom. A centre sliver keeps the position still while
/// rows arrive at either end.
class MessageList extends StatefulWidget {
  const MessageList({
    required this.controller,
    required this.actions,
    required this.scroll,
    required this.h24,
    required this.highlightId,
    required this.lift,
    required this.liftFrom,
    required this.scrollable,
    this.topInset = 0,
    this.header,
    this.footer,
    this.selected,
    this.onToggle,
    super.key,
  });

  final ThreadController controller;
  final BubbleActions actions;
  final ScrollController scroll;
  final bool h24;
  final int? highlightId;

  /// The bubble that has just left the composer, and where the composer's field is.
  final ValueNotifier<MessageRow>? lift;
  final Rect? Function() liftFrom;

  /// Off while two fingers pinch.
  final bool scrollable;

  /// The page's header lies over the list, this high.
  final double topInset;

  /// Above the oldest message (the scam box).
  final Widget? header;

  /// Under the newest message (what is scheduled).
  final Widget? footer;

  /// Not null while messages are being selected.
  final Set<int>? selected;
  final void Function(int id)? onToggle;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> {
  static const _centre = ValueKey('older');

  /// Between the newest message and the composer.
  static const _gap = MsgSpace.md;

  /// Tiles are reused while their layout holds, so a list change does not rebuild them.
  final _tiles = <ValueNotifier<MessageRow>, (Object, Widget)>{};
  final _target = GlobalKey();
  bool _centred = false;

  /// One per row, so that a wrapper that comes or goes keeps the bubble's state.
  final _keys = Expando<GlobalKey>();

  /// The send that has already had its lift.
  ValueNotifier<MessageRow>? _lifted;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.scroll.addListener(_page);
    _afterFrame();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.scroll.removeListener(_page);
    super.dispose();
  }

  void _changed() {
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    // A row that is not built has nothing to show on its way out.
    for (final n in widget.controller.leaving.toList()) {
      if (off || _keys[n]?.currentContext == null) widget.controller.remove(n.value.id, notify: false);
    }
    setState(() {});
    _afterFrame();
  }

  void _afterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // What was not built by now arrives by scrolling, without motion.
    widget.controller.arrived.clear();
    final target = _target.currentContext;
    if (!_centred && target != null) {
      _centred = true;
      Scrollable.ensureVisible(target, alignment: 0.5);
    }
    _page();
  });

  void _page() {
    if (!widget.scroll.hasClients) return;
    final p = widget.scroll.position;
    if (p.extentAfter < p.viewportDimension) widget.controller.loadOlder();
    if (p.extentBefore < p.viewportDimension) widget.controller.loadNewer();
  }

  static bool _quiet(MessageState s) => s == MessageState.received || s == MessageState.sent || s == MessageState.delivered;

  /// Same sender, SIM, state and minute: one group, with one time under it.
  static bool _together(MessageRow a, MessageRow b) =>
      a.incoming == b.incoming &&
      a.senderName == b.senderName &&
      a.simSlot == b.simSlot &&
      a.state == b.state &&
      _quiet(a.state) &&
      a.timeMs ~/ 60000 == b.timeMs ~/ 60000;

  static DateTime _day(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return DateTime(d.year, d.month, d.day);
  }

  Widget _tile(List<ValueNotifier<MessageRow>> all, int i) {
    final c = widget.controller;
    final n = all[i];
    final row = n.value;
    final older = i + 1 < all.length ? all[i + 1].value : null;
    final newer = i > 0 ? all[i - 1].value : null;
    final newDay = older == null ? c.olderCursor == null : _day(older.timeMs) != _day(row.timeMs);
    final joins = !newDay && older != null && _together(older, row);
    final group = c.info?.kind == SenderKind.group;
    final layout = (
      joinsAbove: joins,
      showMeta: newer == null || !_together(row, newer),
      sender: group && row.incoming && !joins ? row.senderName : null,
      h24: widget.h24,
      scam: row.scam,
    );
    final day = newDay ? dayLabel(row.timeMs, widget.actions.now()) : null;
    final gap = older != null && !newDay && !joins;
    final highlight = row.id == widget.highlightId;
    final lift = n == widget.lift;
    final chosen = widget.selected?.contains(row.id);
    final arriving = c.arrived.contains(n) && MsgMotion.levelOf(context) != MotionLevel.off;
    final leaving = c.leaving.contains(n);
    final flags = (layout, day, gap, highlight, lift, chosen, arriving, leaving);
    final cached = _tiles[n];
    if (cached != null && cached.$1 == flags) return cached.$2;

    Widget bubble = ValueListenableBuilder<MessageRow>(
      valueListenable: n,
      builder: (context, r, _) => MessageBubble(row: r, layout: layout, actions: widget.actions, lifted: lift),
    );
    bubble = KeyedSubtree(key: _keys[n] ??= GlobalKey(), child: bubble);
    if (highlight) bubble = HighlightFade(key: _target, child: bubble);
    // Once only: a row scrolled back to is just there.
    if (lift) {
      bubble = _Lift(
        from: widget.liftFrom,
        play: () {
          if (_lifted == n) return false;
          _lifted = n;
          return true;
        },
        child: bubble,
      );
    }
    bubble = _Selectable(chosen: chosen, onTap: () => widget.onToggle?.call(row.id), child: bubble);
    final tile = KeyedSubtree(
      key: ObjectKey(n),
      child: MsgAnimatedListItem(
        animateIn: arriving,
        present: !leaving,
        onRemoved: () => c.remove(n.value.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.xs, MsgSpace.lg, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (day != null) _DayHeader(day),
              if (gap) const SizedBox(height: ChatSize.tail),
              bubble,
            ],
          ),
        ),
      ),
    );
    _tiles[n] = (flags, tile);
    return tile;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final all = c.all;
    final newerCount = c.newer.length;
    final at = {for (var i = 0; i < all.length; i++) all[i]: i};

    SliverList sliver({Key? key, required int count, required int Function(int) index, required int? Function(int) childOf}) => SliverList(
      key: key,
      delegate: SliverChildBuilderDelegate(
        (context, i) => _tile(all, index(i)),
        childCount: count,
        findChildIndexCallback: (k) {
          final i = at[(k as ObjectKey).value];
          return i == null ? null : childOf(i);
        },
      ),
    );

    final slivers = [
      const SliverToBoxAdapter(child: SizedBox(height: _gap)),
      SliverToBoxAdapter(child: widget.footer),
      // Before the centre: grows towards the bottom, index 0 at the centre.
      sliver(count: newerCount, index: (i) => newerCount - 1 - i, childOf: (i) => i < newerCount ? newerCount - 1 - i : null),
      sliver(key: _centre, count: c.older.length, index: (i) => newerCount + i, childOf: (i) => i >= newerCount ? i - newerCount : null),
      if (widget.header != null && c.olderCursor == null) SliverToBoxAdapter(child: widget.header),
      SliverToBoxAdapter(child: SizedBox(key: MsgHeaderPage.endKeyOf(context), height: widget.topInset)),
    ];
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) => CustomScrollView(
              controller: widget.scroll,
              reverse: true,
              center: _centre,
              // What comes before the centre starts below the screen. This lifts it by the gap, so the gap is seen on opening.
              anchor: box.maxHeight <= _gap ? 0 : _gap / box.maxHeight,
              // At the newest message the list stays there, so that what grows at the bottom pushes the rest up.
              physics: widget.scrollable ? _PinNewest(() => c.newerCursor == null) : const NeverScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              slivers: slivers,
            ),
          ),
        ),
        // Messages melt into the composer, as under the save button of a form.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: MsgSpace.xl,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  // Slow at first: the newest message rests in the upper half and stays readable.
                  colors: [for (final a in const [0.0, 0.06, 0.25, 0.56, 1.0]) surface.withValues(alpha: a)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Stays at the newest message while the list grows or shrinks there.
class _PinNewest extends ScrollPhysics {
  const _PinNewest(this.pin, {super.parent});
  final bool Function() pin;

  @override
  _PinNewest applyTo(ScrollPhysics? ancestor) => _PinNewest(pin, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (pin() && oldPosition.pixels <= oldPosition.minScrollExtent + 0.5 && oldPosition.minScrollExtent != newPosition.minScrollExtent) {
      return newPosition.minScrollExtent;
    }
    return super.adjustPositionForNewDimensions(oldPosition: oldPosition, newPosition: newPosition, isScrolling: isScrolling, velocity: velocity);
  }
}

/// A bubble while selecting: a tap anywhere on the row ticks it (board SelectMessages). The tick's place opens
/// and closes; [chosen] is null when nothing is being selected.
class _Selectable extends StatelessWidget {
  const _Selectable({required this.chosen, required this.onTap, required this.child});
  final bool? chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    final selecting = chosen != null;
    final on = chosen == true;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selecting ? 1 : 0),
      duration: off ? Duration.zero : MsgMotion.reflow,
      curve: MsgMotion.curveEffects,
      child: child,
      builder: (context, v, child) {
        if (!selecting && v == 0) return child!;
        final cs = Theme.of(context).colorScheme;
        // One node: the tick and what it ticks.
        return MergeSemantics(
          child: Semantics(
            checked: selecting ? on : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: selecting ? onTap : null,
              child: AnimatedContainer(
                duration: off ? Duration.zero : MsgMotion.fast,
                constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
                decoration: BoxDecoration(color: on ? cs.secondaryContainer : cs.secondaryContainer.withValues(alpha: 0), borderRadius: MsgShape.largeR),
                child: Row(
                  children: [
                    ClipRect(
                      child: Align(
                        alignment: Alignment.centerRight,
                        widthFactor: v,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.xs),
                          child: AnimatedSwitcher(
                            duration: off ? Duration.zero : MsgMotion.fast,
                            child: Icon(
                              on ? Icons.check_circle_rounded : Icons.circle_outlined,
                              key: ValueKey(on),
                              color: on ? cs.primary : cs.outline,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: AbsorbPointer(absorbing: selecting, child: child)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: MsgSpace.sm, bottom: MsgSpace.xs),
    child: Semantics(
      header: true,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall!.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// The message a link opened the chat at (board ChatBalance): a band round the bubble and its time, 10 dp wider on
/// both sides. Fade in 150 ms, hold 2 s, fade out 300 ms. Its room stays, so that the list does not move.
class HighlightFade extends StatefulWidget {
  const HighlightFade({required this.child, super.key});
  final Widget child;

  static const fadeIn = MsgMotion.fast;
  static const hold = Duration(seconds: 2);
  static const fadeOut = Duration(milliseconds: 300);

  @override
  State<HighlightFade> createState() => _HighlightFadeState();
}

class _HighlightFadeState extends State<HighlightFade> {
  double _alpha = 0;
  Duration _duration = HighlightFade.fadeIn;
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    if (off) {
      _alpha = 1;
      _duration = Duration.zero;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _alpha = 1);
      });
    }
    _timer = Timer((off ? Duration.zero : HighlightFade.fadeIn) + HighlightFade.hold, () {
      setState(() {
        _alpha = 0;
        if (!off) _duration = HighlightFade.fadeOut;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primaryContainer;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: -ChatSize.padV,
          right: -ChatSize.padV,
          child: AnimatedContainer(
            key: const ValueKey('highlight'),
            duration: _duration,
            curve: MsgMotion.curveEffects,
            decoration: BoxDecoration(color: color.withValues(alpha: _alpha), borderRadius: MsgShape.cardR),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(vertical: MsgSpace.sm), child: widget.child),
      ],
    );
  }
}

/// The sent text lifts out of the field into its place (HANDOFF section 9): the spring at
/// Expressive, a 150 ms fade at Subtle, nothing at Off.
class _Lift extends StatefulWidget {
  const _Lift({required this.from, required this.play, required this.child});
  final Rect? Function() from;
  final bool Function() play;
  final Widget child;

  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> with SingleTickerProviderStateMixin {
  late final _c = AnimationController.unbounded(vsync: this);
  double _dy = 0;

  /// Where it starts is known after its first layout. Until then it is not painted, or it would flash in its place.
  bool _placed = true;
  MotionLevel? _level;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_level != null) return;
    final level = _level = MsgMotion.levelOf(context);
    if (!widget.play()) {
      _c.value = 1;
      return;
    }
    switch (level) {
      case MotionLevel.off:
        _c.value = 1;
      case MotionLevel.subtle:
        _c.animateTo(1, duration: MsgMotion.fast, curve: MsgMotion.curveEffects);
      case MotionLevel.expressive:
        _placed = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final field = widget.from();
          final box = context.findRenderObject() as RenderBox?;
          if (field != null && box != null && box.attached) _dy = field.top - box.localToGlobal(Offset.zero).dy;
          setState(() => _placed = true);
          _c.animateWith(SpringSimulation(MsgMotion.springDefault, 0, 1, 0));
        });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) => _level == MotionLevel.expressive
        ? Opacity(opacity: _placed ? 1 : 0, child: Transform.translate(offset: Offset(0, _dy * (1 - _c.value)), child: child))
        : Opacity(opacity: _c.value.clamp(0, 1), child: child),
  );
}
