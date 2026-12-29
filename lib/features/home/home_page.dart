import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/contact_photo.dart';
import '../../core/data/events.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/msg_icons.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_extended_fab.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../library/actions.dart';
import '../safety/about_page.dart' show AppIcon;
import 'chat_tile.dart';
import 'chip_bar.dart';
import 'first_card.dart';
import 'folders.dart';
import 'home_motion.dart';
import 'home_providers.dart';
import 'home_states.dart';
import 'home_tab.dart';
import 'profile_sheet.dart';
import 'selection.dart';
import 'swipe_row.dart';

/// The chat list (boards Home and its states).
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();

  /// Far enough down, and still going: the way back to the top is offered.
  final _up = ValueNotifier(false);

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final delta = n.scrollDelta ?? 0;
    if (n.metrics.extentBefore < n.metrics.viewportDimension / 3 || delta < -2) {
      _up.value = false;
    } else if (delta > 2) {
      _up.value = true;
    }
    return false;
  }

  void _toTop() {
    _up.value = false;
    if (MsgMotion.levelOf(context) == MotionLevel.off) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: MsgMotion.tabSlide, curve: MsgMotion.curveEffects);
    }
  }

  /// The chip's content, on its way in from the side the chip is on.
  late final _slide = AnimationController.unbounded(vsync: this);

  /// One widget per chat, so a row rebuilds only when its own data does.
  final _rows = <int, Widget>{};
  StreamSubscription<EngineEvent>? _events;
  bool _listShown = false;

  HomeController get _home => ref.read(homeProvider.notifier);

  @override
  void initState() {
    super.initState();
    _events = ref.read(engineEventsProvider).listen((e) {
      if (e is LaunchEvent) _launch();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _launch());
  }

  @override
  void dispose() {
    _events?.cancel();
    _scroll.dispose();
    _slide.dispose();
    _up.dispose();
    super.dispose();
  }

  /// What a notification, link or share asked for.
  Future<void> _launch() async {
    final launch = await ref.read(systemApiProvider).takeLaunch();
    if (launch == null || !mounted) return;
    if (launch.chip != null) _home.select(HomeTab.of(launch.chip!), tap: false);
    if (launch.chatId != null) {
      context.push(Routes.chat(launch.chatId!, messageId: launch.messageId), extra: launch.text);
    } else if (launch.text != null) {
      context.push(Routes.newMessage, extra: launch.text);
    }
  }

  Future<void> _act(RowAction action, List<ChatRow> rows) async {
    if (rows.isEmpty) return;
    if (action == RowAction.delete) {
      await deleteChats(context, ref, rows, ref.read(homeProvider).chip, hide: _home.removing);
      return;
    }
    if (action == RowAction.move) {
      final moved = await moveTo(
        context,
        ref,
        chatIds: [for (final r in rows) r.chatId],
        mobile: rows.any((r) => r.kind == SenderKind.number && !r.isContact),
        current: ref.read(homeProvider).chip,
      );
      if (moved) _home.clearSelection();
      return;
    }
    final done = await _home.apply(action, rows);
    if (!mounted) return;
    if (done.errorId != null) {
      showMsgSnackBar(context, ref.read(errorTextProvider)(done.errorId!), isError: true);
      return;
    }
    showMsgSnackBar(context, done.message, actionLabel: 'Undo', onAction: done.undo);
  }

  Future<void> _block() async {
    final rows = _home.selectedRows;
    if (rows.isEmpty) return;
    final who = rows.length == 1 ? rows.single.title : '${rows.length} chats';
    if (await blockChats(context, ref, [for (final r in rows) r.chatId], who)) _home.clearSelection();
  }

  void _slideFrom(HomeTab before, HomeTab after) {
    final level = MsgMotion.levelOf(context);
    if (level == MotionLevel.off) {
      _slide.value = 0;
      return;
    }
    final order = (ref.read(settingProvider('home.chips')) as List).cast<String>();
    final way = order.indexOf(after.name) > order.indexOf(before.name) ? 1.0 : -1.0;
    final subtle = level == MotionLevel.subtle;
    _slide
      ..value = way * (subtle ? MsgSpace.xl : MediaQuery.sizeOf(context).width / 4)
      ..animateTo(0, duration: subtle ? MsgMotion.fast : MsgMotion.tabSlide, curve: MsgMotion.curveEffects);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(homeProvider.select((s) => s.tab), (before, after) => _slideFrom(before!, after));
    final tab = ref.watch(homeProvider.select((s) => s.tab));
    final chip = tab.chip ?? Chip.all;
    final list = ref.watch(homeProvider.select((s) => s.list));
    final counts = ref.watch(homeProvider.select((s) => s.counts));
    final selected = ref.watch(homeProvider.select((s) => s.selected));
    final unreadOnly = ref.watch(homeProvider.select((s) => s.unreadOnly));
    final sorting = ref.watch(importProvider);
    final countLine = ref.watch(settingProvider('home.countLine')) == true;
    final chips = visibleChips((ref.watch(settingProvider('home.chips')) as List).cast<String>(), counts, tab);
    final badges = ref.watch(settingProvider('home.chipBadges')) == true;
    final tall = ref.watch(settingProvider('ui.header')) == 'tall';
    final firstCard = ref.watch(firstCardProvider);
    final side = switch (ref.watch(settingProvider('ui.fabSide'))) {
      'left' => MsgFabPosition.left,
      'centre' => MsgFabPosition.center,
      _ => MsgFabPosition.right,
    };
    final selecting = selected.isNotEmpty;
    // Where Back leads before it leaves the app.
    final home = chips.contains(HomeTab.all) ? HomeTab.all : chips.firstOrNull ?? tab;

    // A chip hidden in Settings gives way to the first one shown; so does the filter with its line.
    if (!chips.contains(tab) || (unreadOnly && !countLine)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!chips.contains(tab)) _home.select(chips.first, tap: false);
        if (!countLine) _home.setUnreadOnly(false);
      });
    }
    if (list.loaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!_listShown) {
          _listShown = true;
          ref.read(systemApiProvider).listShown();
        }
        _home.shown();
      });
    }

    final rows = list.rows;
    final busy = importing(sorting);
    final count = counts[chip];

    Widget? line;
    if (tab.isFolder) {
      final (words, page) = folderLine(tab, ref.watch(settingProvider('cleanup.binDays')));
      line = CountLine(
        text: words,
        action: AppButton(
          label: 'Manage',
          type: AppButtonType.text,
          height: 48,
          horizontalPadding: MsgSpace.xs,
          onPressed: () => context.push(page),
        ),
      );
    } else if (busy) {
      line = CountLine(
        text: 'Sorting older messages, ${formatCount(sorting.$1)} of ${formatCount(sorting.$2)}',
        progress: sorting.$1 / sorting.$2,
      );
    } else if (countLine) {
      line = CountLine(
        text: !list.loaded || count == null
            ? 'Loading chats'
            : count.unreadChats == 0
            ? null
            : '${formatCount(count.unreadChats)} unread out of ${formatCount(count.totalChats)} total',
        unreadOnly: unreadOnly,
        onUnreadOnly: _home.setUnreadOnly,
      );
    }

    final header = selecting
        ? selectionHeader(
            context,
            tall: tall,
            count: selected.length,
            rows: _home.selectedRows,
            onClose: _home.clearSelection,
            onSelectAll: _home.selectAll,
            onAction: (a) => _act(a, _home.selectedRows),
            onBlock: _block,
          )
        : MsgAppBar(
            title: 'Messages',
            tall: tall,
            tallIcon: const AppIcon(size: 48),
            onTitleLongPress: () => context.push(Routes.timings),
            actions: [
              AppIconButton(
                icon: Icons.search_rounded,
                semanticLabel: 'Search',
                onPressed: () => context.push(Routes.search),
              ),
              ProfileButton(onPressed: () => showProfileSheet(context, ref)),
            ],
          );

    final content = DiffRows<ChatRow>(
      // A list of its own for each chip: only changes within one are told row by row.
      key: ValueKey(chip),
      rows: rows,
      id: (r) => r.chatId,
      loaded: list.loaded && !(busy && rows.isEmpty),
      row: (r, i, n) {
        if (i >= n - 10 && list.cursor != null) Future.microtask(_home.loadMore);
        return _rows[r.chatId] ??= _HomeRow(key: ValueKey(r.chatId), first: r, onAction: _act);
      },
      loading: const SliverToBoxAdapter(child: SlideIn(child: HomeSkeleton())),
      empty: SliverFillRemaining(
        hasScrollBody: false,
        child: SlideIn(
          key: ValueKey((chip, unreadOnly)),
          child: HomeEmpty(chip: chip, unreadOnly: unreadOnly),
        ),
      ),
    );

    // The card takes the count line's place until it is closed (board HomeFirstCard).
    final head = !tab.isFolder && !busy && !selecting && rows.isNotEmpty && firstCard ? const FirstCard() : line;
    final extra = tab.isFolder ? null : chipUi(chip);
    final instead = tab.isFolder
        ? [folderSliver(tab, now: ref.read(clockProvider))]
        : extra?.instead?.call(context, ref);
    final off = MsgMotion.levelOf(context) == MotionLevel.off;
    return PopScope(
      canPop: !selecting && tab == home,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (selecting) {
          _home.clearSelection();
        } else {
          _home.select(home, tap: false);
          // Else the category row, out of sight, would be all that changed.
          _toTop();
        }
      },
      child: MsgFabScroll(
        child: Scaffold(
          floatingActionButtonLocation: selecting ? FloatingActionButtonLocation.centerFloat : msgFabLocation,
          floatingActionButtonAnimator: off ? FloatingActionButtonAnimator.noAnimation : null,
          floatingActionButton: selecting
              ? SelectionBar(rows: _home.selectedRows, onAction: (a) => _act(a, _home.selectedRows))
              : MsgExtendedFab(
                  icon: MsgIcons.editSquare,
                  label: 'New message',
                  position: side,
                  collapsed: largeText(context) ? true : null,
                  onPressed: () => context.push(Routes.newMessage),
                ),
          body: Stack(
          children: [
          NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: MsgHeaderPage(
            header: header,
            body: HomeSlide(
              dx: _slide,
              child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                MsgHeaderPage.sliverGap(),
                SliverToBoxAdapter(
                  child: ChipBar(
                    chips: chips,
                    selected: tab,
                    counts: counts,
                    badges: badges,
                    onSelected: _home.select,
                  ),
                ),
                ...?extra?.above?.call(context, ref),
                SliverToBoxAdapter(child: MsgReveal(child: head is CountLine && !busy && !tab.isFolder && instead != null ? null : head)),
                ...instead ?? [content],
                const SliverToBoxAdapter(child: SizedBox(height: MsgExtendedFab.clearance)),
                MsgHeaderPage.sliverRoom(),
              ],
              ),
            ),
          ),
          ),
          Positioned(
            left: MsgSpace.screenMargin,
            right: MsgSpace.screenMargin,
            bottom: math.max(MediaQuery.viewPaddingOf(context).bottom, 22) + MsgSpace.xs,
            child: Align(
              // A centred New message button keeps the middle.
              alignment: side == MsgFabPosition.center ? Alignment.centerRight : Alignment.center,
              child: ValueListenableBuilder(
                valueListenable: _up,
                builder: (context, up, _) => MsgReveal(
                  child: !up || selecting
                      ? null
                      : AppIconButton(
                          icon: Icons.keyboard_arrow_up_rounded,
                          semanticLabel: 'Back to top',
                          size: 48,
                          onTint: true,
                          onPressed: _toTop,
                        ),
                ),
              ),
            ),
          ),
          ],
          ),
        ),
      ),
    );
  }
}

/// One row with its taps and swipes. Watches only its own chat.
class _HomeRow extends ConsumerStatefulWidget {
  const _HomeRow({super.key, required this.first, required this.onAction});
  final ChatRow first;
  final Future<void> Function(RowAction, List<ChatRow>) onAction;

  @override
  ConsumerState<_HomeRow> createState() => _HomeRowState();
}

class _HomeRowState extends ConsumerState<_HomeRow> {
  /// What it last showed, drawn while the row shrinks away.
  late ChatRow _last = widget.first;

  @override
  Widget build(BuildContext context) {
    final chatId = widget.first.chatId;
    final (current, selected, selecting) = ref.watch(
      homeProvider.select(
        (s) => (s.list.byId[chatId], s.selected.contains(chatId), s.selected.isNotEmpty),
      ),
    );
    final row = _last = current ?? _last;
    final home = ref.read(homeProvider.notifier);
    final format = ref.watch(settingProvider('ui.timeFormat'));
    final tile = ChatTile(
      row: row,
      now: ref.watch(clockProvider)(),
      errorText: ref.watch(errorTextProvider),
      compact: ref.watch(settingProvider('ui.density')) == 'compact',
      previewLines: ref.watch(settingProvider('ui.previewLines')) as int,
      photo: contactPhoto(ref, row.photoUri, 48),
      rowCopy: ref.watch(settingProvider('otp.rowCopy')) == true,
      warnScam: ref.watch(settingProvider('sorting.scamWarnings')) == true,
      h24: format == 'h24' || (format == 'system' && MediaQuery.alwaysUse24HourFormatOf(context)),
      selected: selected,
      onTap: selecting
          ? () => home.toggle(chatId)
          : () => context.push(Routes.chat(chatId)),
      onLongPress: () => home.toggle(chatId),
      onCopy: (code) => ref.read(systemApiProvider).copy(code, true),
    );
    return SwipeRow(
      right: selecting ? null : _side(context, ref.watch(settingProvider('home.swipeRight')), row),
      left: selecting ? null : _side(context, ref.watch(settingProvider('home.swipeLeft')), row),
      gone: current == null,
      child: tile,
    );
  }

  SwipeSide? _side(BuildContext context, Object? setting, ChatRow row) {
    final action = RowAction.values.asNameMap()[setting];
    if (action == null) return null;
    final cs = Theme.of(context).colorScheme;
    final back = HomeController.reverses(action, [row]);
    final (icon, label, color, onColor) = switch (action) {
      RowAction.read => (
        back ? Icons.mark_chat_unread_outlined : Icons.mark_chat_read_outlined,
        back ? 'Mark unread' : 'Mark read',
        cs.primaryContainer,
        cs.onPrimaryContainer,
      ),
      RowAction.delete => (Icons.delete_outlined, 'Delete', cs.errorContainer, cs.onErrorContainer),
      RowAction.move => (
        Icons.drive_file_move_outlined,
        'Move to',
        cs.tertiaryContainer,
        cs.onTertiaryContainer,
      ),
      RowAction.archive => (
        Icons.archive_outlined,
        'Archive',
        context.msg.moneyInContainer,
        context.msg.onMoneyInContainer,
      ),
      RowAction.pin => (
        Icons.push_pin_outlined,
        back ? 'Unpin' : 'Pin',
        cs.secondaryContainer,
        cs.onSecondaryContainer,
      ),
      RowAction.mute => (
        back ? Icons.notifications_outlined : Icons.notifications_off_outlined,
        back ? 'Unmute' : 'Mute',
        cs.surfaceContainerHighest,
        cs.onSurface,
      ),
    };
    return SwipeSide(
      icon: icon,
      label: label,
      color: color,
      onColor: onColor,
      removes: action == RowAction.archive,
      onSwiped: () => widget.onAction(action, [row]),
    );
  }
}
