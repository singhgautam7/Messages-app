import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import 'tour_beat.dart';
import 'tour_scenes.dart';

/// Boards `Welcome` to `Welcome7` and `WelcomeReplay`: seven pages, each with a picture that loops.
///
/// One controller plays the current page, at Expressive only, from the moment it is the current one. It
/// stands still while a swipe has not yet reached another page, the app is away or something covers the
/// tour. Subtle and Off show each picture at rest.
class WelcomeTour extends StatefulWidget {
  /// The first run: [onSkip] is Skip and Get started alike.
  const WelcomeTour({super.key, required VoidCallback this.onSkip});

  /// Opened again later: Close in place of Skip, and the last page closes it.
  const WelcomeTour.replay({super.key}) : onSkip = null;

  final VoidCallback? onSkip;

  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: tourLoop, value: tourStart);
  late final AppLifecycleListener _app;
  final _pages = PageController();

  /// The page the dots and buttons are for, and the one whose picture the controller plays. A page left
  /// half way through a swipe keeps its picture ([left], [leftAt]) until the pages stand still.
  final _page = ValueNotifier(0);
  final _playing = ValueNotifier<({int page, int? left, double leftAt})>((page: 0, left: null, leftAt: 0));

  bool _motion = false;
  bool _moving = false;
  bool _away = false;
  bool _covered = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(
      onStateChange: (s) {
        _away = s != AppLifecycleState.resumed;
        _run();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = MsgMotion.levelOf(context) == MotionLevel.expressive;
    _covered = !(ModalRoute.isCurrentOf(context) ?? true);
    _run();
  }

  @override
  void dispose() {
    _app.dispose();
    _loop.dispose();
    _pages.dispose();
    _page.dispose();
    _playing.dispose();
    super.dispose();
  }

  void _run() {
    final play = _motion && !_moving && !_away && !_covered && !_left;
    if (play && !_loop.isAnimating) _loop.repeat(min: tourStart, max: tourEnd, period: tourLoop * (tourEnd - tourStart));
    if (!play && _loop.isAnimating) _loop.stop();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification) {
      _moving = true;
      _run();
    } else if (n is ScrollEndNotification) {
      _moving = false;
      _show(_pages.page!.round());
      _playing.value = (page: _playing.value.page, left: null, leftAt: 0);
      _run();
    }
    return false;
  }

  /// [page] is the current one: its picture starts, also while the pages still move.
  void _show(int page) {
    final old = _playing.value.page;
    if (page == old) return;
    final at = _loop.value;
    _loop
      ..stop()
      ..value = tourStart;
    _playing.value = (page: page, left: old, leftAt: at);
  }

  void _go(int page) {
    switch (MsgMotion.levelOf(context)) {
      case MotionLevel.off:
        _pages.jumpToPage(page);
      case final level:
        _pages.animateToPage(page, duration: level == MotionLevel.subtle ? MsgMotion.fast : MsgMotion.tabSlide, curve: MsgMotion.curveEffects);
    }
  }

  void _leave() {
    final skip = widget.onSkip;
    if (skip == null) return Navigator.of(context).pop();
    // Nothing is left half way behind the next step.
    _left = true;
    _run();
    _loop.value = tourRest;
    skip();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final replay = widget.onSkip == null;
    final padding = MediaQuery.paddingOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    return ValueListenableBuilder(
      valueListenable: _page,
      builder: (context, page, child) => PopScope(
        canPop: page == 0,
        onPopInvokedWithResult: (popped, _) => popped ? null : _go(page - 1),
        child: child!,
      ),
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) {
            // Skip's row above the picture; the dots, the button and 24 below the words.
            const top = 56.0, bottom = 32 + 8 + 56 + 24.0;
            // The words at this text size: the picture gives way to them, down to a point, then they scroll.
            final words = 24 + scaler.scale(124);
            final room = box.maxHeight - padding.vertical - top - bottom - words;
            final scene = math.max(140.0, math.min(tourSceneSize.height * box.maxWidth / tourSceneSize.width, room));
            final header = padding.top + top + scene;
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: header,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40))),
                  ),
                ),
                Positioned.fill(
                  bottom: padding.bottom + bottom,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: tourPages.length,
                      onPageChanged: (p) {
                        _page.value = p;
                        _moving = false;
                        _show(p);
                        _run();
                      },
                      itemBuilder: (context, i) => _TourPage(index: i, header: header, scene: scene, playing: _playing, loop: _loop, motion: _motion),
                    ),
                  ),
                ),
                Positioned(
                  right: MsgSpace.sm,
                  top: padding.top + 4,
                  child: ValueListenableBuilder(
                    valueListenable: _page,
                    builder: (context, page, _) => !replay && page == tourPages.length - 1
                        ? const SizedBox.shrink()
                        : TextButton(
                            onPressed: _leave,
                            style: TextButton.styleFrom(
                              foregroundColor: cs.onPrimaryContainer,
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg),
                              textStyle: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600),
                            ),
                            child: Text(replay ? 'Close' : 'Skip'),
                          ),
                  ),
                ),
                Positioned(
                  left: MsgSpace.screenMargin,
                  right: MsgSpace.screenMargin,
                  bottom: padding.bottom + MsgSpace.xl,
                  child: ValueListenableBuilder(
                    valueListenable: _page,
                    builder: (context, page, _) {
                      final last = page == tourPages.length - 1;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: MsgSpace.sm,
                        children: [
                          _Dots(page: page),
                          AppButton(
                            label: !last ? 'Next' : (replay ? 'Done' : 'Get started'),
                            type: AppButtonType.primary,
                            fullWidth: true,
                            onPressed: last ? _leave : () => _go(page + 1),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One page: the picture in the coloured top, its title and line under it.
class _TourPage extends StatelessWidget {
  const _TourPage({required this.index, required this.header, required this.scene, required this.playing, required this.loop, required this.motion});
  final int index;
  final double header, scene;
  final ValueNotifier<({int page, int? left, double leftAt})> playing;
  final Animation<double> loop;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, line, picture) = tourPages[index];
    return Column(
      children: [
        SizedBox(
          height: header,
          width: double.infinity,
          child: ClipRect(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: scene,
                width: double.infinity,
                child: Semantics(
                  image: true,
                  label: picture,
                  child: ExcludeSemantics(
                    child: FittedBox(
                      // A picture: the phone's text size leaves it alone.
                      child: MediaQuery.withNoTextScaling(
                        child: RepaintBoundary(
                          child: ValueListenableBuilder(
                            valueListenable: playing,
                            builder: (context, at, _) => TourScene(
                              page: index,
                              t: !motion
                                  ? const AlwaysStoppedAnimation(tourRest)
                                  : at.page == index
                                  ? loop
                                  : AlwaysStoppedAnimation(at.left == index ? at.leftAt : tourStart),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, MsgSpace.xl, MsgSpace.screenMargin, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.sm,
              children: [
                Semantics(
                  header: true,
                  child: _Balanced(
                    title,
                    theme.textTheme.headlineMedium!.copyWith(
                      fontSize: 28,
                      height: 34 / 28,
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation('wght', 700)],
                      letterSpacing: -.6,
                    ),
                  ),
                ),
                _Balanced(line, theme.textTheme.bodyLarge!.copyWith(height: 24 / 16, letterSpacing: 0, color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Centred text with lines of much the same length (the board's `text-wrap: balance`).
class _Balanced extends StatelessWidget {
  const _Balanced(this.text, this.style);
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: box.maxWidth);
      final lines = painter.computeLineMetrics().length;
      // The narrowest width that needs no extra line.
      var low = 0.0, high = box.maxWidth;
      for (var i = 0; i < 8; i++) {
        final mid = (low + high) / 2;
        painter.layout(maxWidth: mid);
        painter.computeLineMetrics().length > lines ? low = mid : high = mid;
      }
      painter.dispose();
      return Center(
        child: SizedBox(width: high.ceilToDouble(), child: Text(text, textAlign: TextAlign.center, style: style)),
      );
    },
  );
}

/// Where the tour is: the current page is a wide pill.
class _Dots extends StatelessWidget {
  const _Dots({required this.page});
  final int page;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    return Semantics(
      label: 'Page ${page + 1} of ${tourPages.length}',
      child: SizedBox(
        height: 32,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: MsgSpace.sm,
          children: [
            for (var i = 0; i < tourPages.length; i++)
              AnimatedContainer(
                key: ValueKey('dot$i'),
                duration: off ? Duration.zero : MsgMotion.reflow,
                curve: MsgMotion.curveEffects,
                width: i == page ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(color: i == page ? cs.primary : cs.outline, borderRadius: BorderRadius.circular(MsgShape.extraSmall)),
              ),
          ],
        ),
      ),
    );
  }
}
