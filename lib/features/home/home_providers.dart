import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/errors/error_table.dart';
import '../../core/settings/settings_store.dart';
import 'home_tab.dart';

/// "Now" for row dates; tests pin it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The words for an error id, from the catalogue.
final errorTextProvider = Provider<String Function(String id)>((ref) => (id) => errorFor(id).message);

/// Sorting older messages: done of total.
final importProvider = NotifierProvider<ImportNotifier, (int, int)>(ImportNotifier.new);

class ImportNotifier extends Notifier<(int, int)> {
  (int, int)? _last;

  @override
  (int, int) build() {
    final sub = ref.watch(engineEventsProvider).listen((e) {
      if (e is ImportEvent) state = _last = (e.done, e.total);
    });
    ref.onDispose(sub.cancel);
    final s = ref.watch(statusProvider).valueOrNull;
    return _last ?? (s?.importDone ?? 0, s?.importTotal ?? 0);
  }
}

bool importing((int, int) p) => p.$1 < p.$2;

typedef ListKey = (Chip chip, bool unreadOnly);

/// The loaded pages of one chip.
class ChatList {
  ChatList({this.rows = const [], this.cursor, this.loaded = false});
  final List<ChatRow> rows;
  final String? cursor;
  final bool loaded;
  late final Map<int, ChatRow> byId = {for (final r in rows) r.chatId: r};
}

class HomeState {
  HomeState({
    required this.tab,
    this.unreadOnly = false,
    this.lists = const {},
    this.counts = const {},
    this.selected = const {},
  });
  final HomeTab tab;

  /// The category of [tab]; a folder counts as All.
  Chip get chip => tab.chip ?? Chip.all;
  final bool unreadOnly;
  final Map<ListKey, ChatList> lists;
  final Map<Chip, ChipCount> counts;
  final Set<int> selected;

  ListKey get key => (chip, unreadOnly);
  ChatList get list => lists[key] ?? ChatList();

  HomeState copyWith({
    HomeTab? tab,
    bool? unreadOnly,
    Map<ListKey, ChatList>? lists,
    Map<Chip, ChipCount>? counts,
    Set<int>? selected,
  }) => HomeState(
    tab: tab ?? this.tab,
    unreadOnly: unreadOnly ?? this.unreadOnly,
    lists: lists ?? this.lists,
    counts: counts ?? this.counts,
    selected: selected ?? this.selected,
  );
}

/// [delete] and [move] ask first, so the page does them.
enum RowAction { read, archive, pin, mute, delete, move }

/// What was done, in words, and how to take it back. [errorId] when it was refused.
typedef Done = ({String message, Future<void> Function()? undo, String? errorId});

const kPageSize = 30;

/// The most rows the engine gives in one page.
const kMaxPage = 100;

/// The wait before a first page that failed is asked for again.
const kRetry = Duration(seconds: 1);

const _lastChipKey = 'home.lastChip';

class HomeController extends Notifier<HomeState> {
  final _refresh = <ListKey>{};
  final _more = <ListKey>{};
  final _busy = <ListKey>{};

  /// Archived and waiting for the engine: a read already on its way may still hold them.
  final _hidden = <int>{};
  var _countsBusy = false, _countsAgain = false;
  var _disposed = false;
  Stopwatch? _tap;

  ChatsApi get _api => ref.read(chatsApiProvider);

  @override
  HomeState build() {
    _disposed = false;
    final sub = ref.watch(engineEventsProvider).listen((e) {
      if (e is ChatsEvent) reload();
    });
    ref.onDispose(() {
      _disposed = true;
      sub.cancel();
    });
    var open = ref.read(settingsProvider)['home.openChip'] as String;
    if (open == 'last') open = ref.read(prefsProvider).getString(_lastChipKey) ?? '';
    final chip = Chip.values.asNameMap()[open] ?? Chip.all;
    // Asked before the first frame is on screen.
    Future.microtask(reload);
    return HomeState(tab: HomeTab.of(chip));
  }

  /// Reads the shown list and the counts again.
  void reload() {
    if (_disposed) return;
    // A folder reads its own list.
    if (!state.tab.isFolder) {
      _refresh.add(state.key);
      _pump(state.key);
    }
    _readCounts();
  }

  void loadMore() {
    final key = state.key;
    if (state.list.cursor == null || _more.contains(key)) return;
    _more.add(key);
    _pump(key);
  }

  /// One request at a time for a list; whatever was asked meanwhile runs next.
  Future<void> _pump(ListKey key) async {
    if (!_busy.add(key)) return;
    try {
      while (!_disposed && (_refresh.contains(key) || _more.contains(key))) {
        final list = state.lists[key] ?? ChatList();
        final again = _refresh.remove(key);
        if (!again && list.cursor == null) {
          _more.remove(key);
          continue;
        }
        // A refresh reads as much as was loaded, so the list keeps its length and its place.
        final want = again ? max(kPageSize, list.rows.where((r) => !r.pinned).length) : kPageSize;
        final seen = <int>{if (!again) for (final r in list.rows) r.chatId, ..._hidden};
        final rows = [if (!again) ...list.rows];
        var cursor = again ? null : list.cursor;
        for (var got = 0; got < want;) {
          final page = await _api.page(key.$1, key.$2, cursor, min(want - got, kMaxPage));
          if (_disposed) return;
          rows.addAll(page.rows.where((r) => seen.add(r.chatId)));
          got += page.rows.length;
          cursor = page.cursor;
          if (cursor == null || page.rows.isEmpty) break;
        }
        if (!again) _more.remove(key);
        state = state.copyWith(lists: {...state.lists, key: ChatList(rows: rows, cursor: cursor, loaded: true)});
      }
    } catch (_) {
      // What is on screen stays; the next event reads again.
      _refresh.remove(key);
      _more.remove(key);
      // With nothing on screen there is nothing to keep: ask again soon.
      if (!(state.lists[key]?.loaded ?? false)) Timer(kRetry, reload);
    } finally {
      _busy.remove(key);
    }
  }

  Future<void> _readCounts() async {
    if (_countsBusy) {
      _countsAgain = true;
      return;
    }
    _countsBusy = true;
    try {
      do {
        _countsAgain = false;
        final counts = await _api.counts();
        if (_disposed) return;
        state = state.copyWith(counts: {for (final c in counts) c.chip: c});
      } while (_countsAgain);
    } catch (_) {
      // The old counts stay.
    } finally {
      _countsBusy = false;
    }
  }

  /// [tap] times the switch until [shown]. A folder is not remembered as the last one.
  void select(HomeTab tab, {bool tap = true}) {
    if (tab == state.tab) return;
    _tap = tap && !tab.isFolder ? (Stopwatch()..start()) : null;
    state = state.copyWith(tab: tab, selected: const {});
    if (!tab.isFolder) ref.read(prefsProvider).setString(_lastChipKey, tab.name);
    reload();
  }

  /// A frame with the chip's rows is on screen.
  void shown() {
    final t = _tap;
    if (t == null) return;
    _tap = null;
    ref.read(systemApiProvider).addTiming('chip', t.elapsedMilliseconds);
  }

  void setUnreadOnly(bool v) {
    if (v == state.unreadOnly) return;
    state = state.copyWith(unreadOnly: v);
    reload();
  }

  void toggle(int chatId) => state = state.copyWith(
    selected: state.selected.contains(chatId)
        ? ({...state.selected}..remove(chatId))
        : {...state.selected, chatId},
  );

  /// The loaded chats.
  void selectAll() => state = state.copyWith(selected: {for (final r in state.list.rows) r.chatId});

  void clearSelection() {
    if (state.selected.isNotEmpty) state = state.copyWith(selected: const {});
  }

  List<ChatRow> get selectedRows => [
    for (final r in state.list.rows)
      if (state.selected.contains(r.chatId)) r,
  ];

  /// Whether [action] on [rows] would do the opposite: mark unread, unpin, unmute.
  static bool reverses(RowAction action, List<ChatRow> rows) => switch (action) {
    RowAction.read => rows.every((r) => r.unread == 0),
    RowAction.pin => rows.every((r) => r.pinned),
    RowAction.mute => rows.every((r) => r.muted),
    RowAction.archive || RowAction.delete || RowAction.move => false,
  };

  Future<Done> apply(RowAction action, List<ChatRow> rows) async {
    final back = reverses(action, rows);
    final chip = state.chip;
    final changed = [
      for (final r in rows)
        if (switch (action) {
          RowAction.read => back || r.unread > 0,
          RowAction.pin => r.pinned == back,
          RowAction.mute => r.muted == back,
          RowAction.archive || RowAction.delete || RowAction.move => true,
        })
          r,
    ];
    final ids = [for (final r in changed) r.chatId];
    final who = rows.length == 1 ? rows.single.title : '${rows.length} chats';
    final (String message, Future<Result> Function() run, Future<void> Function() undo) = switch (action) {
      RowAction.read => (
        '$who marked ${back ? 'unread' : 'read'}',
        () => _api.setRead(ids, chip, !back),
        () => _api.setRead(ids, chip, back),
      ),
      RowAction.archive => (
        '$who archived',
        () => _api.setArchived(ids, true),
        () => _api.setArchived(ids, false),
      ),
      RowAction.pin => (
        '$who ${back ? 'unpinned' : 'pinned'}',
        () => _api.setPinned(ids, !back),
        () => _api.setPinned(ids, back),
      ),
      RowAction.mute => await _mute(who, ids, back),
      RowAction.delete || RowAction.move => throw ArgumentError.value(action),
    };
    if (action == RowAction.archive) _hide(ids);
    clearSelection();
    Result result;
    try {
      result = await run();
    } finally {
      _hidden.removeAll(ids);
      reload();
    }
    if (!result.ok) return (message: '', undo: null, errorId: result.errorId);
    return (
      message: message,
      undo: () async {
        await undo();
        reload();
      },
      errorId: null,
    );
  }

  /// Muting is "always". Unmuting keeps each chat's old time for Undo.
  Future<(String, Future<Result> Function(), Future<void> Function())> _mute(String who, List<int> ids, bool back) async {
    final until = <int, int>{
      if (back)
        for (final id in ids) id: (await ref.read(threadApiProvider).info(id))?.mutedUntilMs ?? -1,
    };
    return (
      '$who ${back ? 'unmuted' : 'muted'}',
      () => _api.setMuted(ids, back ? 0 : -1),
      () async {
        if (!back) {
          await _api.setMuted(ids, 0);
          return;
        }
        for (final e in until.entries) {
          await _api.setMuted([e.key], e.value == 0 ? -1 : e.value);
        }
      },
    );
  }

  /// Takes the rows away while [run] deletes them; a read already on its way may still hold them.
  Future<Result> removing(List<int> ids, Future<Result> Function() run) async {
    _hide(ids);
    clearSelection();
    try {
      return await run();
    } finally {
      _hidden.removeAll(ids);
      reload();
    }
  }

  void _hide(List<int> ids) {
    _hidden.addAll(ids);
    state = state.copyWith(
      lists: {
        for (final e in state.lists.entries)
          e.key: ChatList(
            rows: [
              for (final r in e.value.rows)
                if (!ids.contains(r.chatId)) r,
            ],
            cursor: e.value.cursor,
            loaded: e.value.loaded,
          ),
      },
    );
  }
}

final homeProvider = NotifierProvider<HomeController, HomeState>(HomeController.new);
