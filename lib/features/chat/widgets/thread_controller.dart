import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/channel/api.g.dart';

/// Rows of one chat as the engine pages them. Each row has its own notifier, so a bubble
/// rebuilds only when its row changes; this object notifies when the list's shape does.
///
/// The list is split at the row it opened on: [older] (newest first) holds that row and
/// everything before, [newer] (oldest first) everything after. Both only grow at their far end,
/// so the scroll position stays where it is.
class ThreadController extends ChangeNotifier {
  ThreadController(this.api, this.chatId, this.around);

  static const pageSize = 40;

  final ThreadApi api;
  final int chatId;
  final int? around;

  ChatInfo? info;
  final older = <ValueNotifier<MessageRow>>[];
  final newer = <ValueNotifier<MessageRow>>[];
  String? olderCursor;
  String? newerCursor;
  bool loaded = false;

  /// Called with incoming rows that arrived after the chat was opened.
  void Function()? onIncoming;

  /// Rows an event has just added at the new end: they grow in if they are built at once.
  final arrived = <ValueNotifier<MessageRow>>{};

  /// Rows on their way out. The list shrinks them and then calls [remove].
  final leaving = <ValueNotifier<MessageRow>>{};

  bool _busyOlder = false, _busyNewer = false, _disposed = false;
  int _pending = 0;
  Future<void> _events = Future.value();

  /// Info and the first page are asked for together; bubbles draw as soon as the page is here.
  Future<void> open() => Future.wait([loadInfo(), _openPage(around)]);

  Future<void> loadInfo() async {
    final i = await api.info(chatId);
    if (_disposed) return;
    info = i;
    notifyListeners();
  }

  Future<void> _openPage(int? at) async {
    final page = await api.page(chatId, at, null, pageSize);
    if (_disposed) return;
    final rows = page.rows; // Newest first.
    final split = at == null ? 0 : rows.indexWhere((r) => r.id == at).clamp(0, rows.length);
    older
      ..clear()
      ..addAll(rows.skip(split).map(ValueNotifier.new));
    newer
      ..clear()
      ..addAll(rows.take(split).toList().reversed.map(ValueNotifier.new));
    olderCursor = page.olderCursor;
    newerCursor = page.newerCursor;
    loaded = true;
    notifyListeners();
  }

  /// The page around a message found by search.
  Future<void> openAt(int id) => _openPage(id);

  /// Back to the newest page, from a chat opened in the middle.
  Future<void> openNewest() => _openPage(null);

  Future<void> loadOlder() async {
    final c = olderCursor;
    if (c == null || _busyOlder) return;
    _busyOlder = true;
    try {
      final page = await api.page(chatId, null, c, pageSize);
      if (_disposed || olderCursor != c) return;
      olderCursor = page.olderCursor;
      final known = _ids;
      older.addAll(page.rows.where((r) => !known.contains(r.id)).map(ValueNotifier.new));
      notifyListeners();
    } finally {
      _busyOlder = false;
    }
  }

  Future<void> loadNewer() async {
    final c = newerCursor;
    if (c == null || _busyNewer) return;
    _busyNewer = true;
    try {
      final page = await api.page(chatId, null, c, pageSize);
      if (_disposed || newerCursor != c) return;
      newerCursor = page.newerCursor;
      final known = _ids;
      newer.addAll(page.rows.reversed.where((r) => !known.contains(r.id)).map(ValueNotifier.new));
      notifyListeners();
    } finally {
      _busyNewer = false;
    }
  }

  Set<int> get _ids => {for (final n in older) n.value.id, for (final n in newer) n.value.id};

  /// Every row on screen or near it, newest first.
  List<ValueNotifier<MessageRow>> get all => [...newer.reversed, ...older];

  ValueNotifier<MessageRow>? find(int id) {
    for (final n in newer) {
      if (n.value.id == id) return n;
    }
    for (final n in older) {
      if (n.value.id == id) return n;
    }
    return null;
  }

  /// Reads only the changed rows. Events are handled one after another.
  Future<void> changed(List<int> ids) => _events = _events.then((_) => _read(ids)).catchError((Object _) {});

  Future<void> _read(List<int> ids) async {
    if (ids.isEmpty) ids = [for (final id in _ids) if (id > 0) id];
    if (ids.isEmpty) return _openPage(null);
    final rows = await api.rows(ids);
    if (_disposed) return;
    final back = {for (final r in rows) r.id};
    var shape = false, incoming = false;
    for (final id in ids) {
      if (!back.contains(id) && drop(id, notify: false)) shape = true;
    }
    for (final r in rows) {
      if (_adopt(r)) {
        shape = true;
        continue;
      }
      final added = put(r);
      shape |= added != null;
      incoming |= added == true && r.incoming;
      // Not one of ours that a stand-in already shows.
      if (added == true && (r.incoming || !_ids.any((i) => i < 0))) arrived.add(find(r.id)!);
    }
    if (shape) notifyListeners();
    if (incoming) onIncoming?.call();
  }

  /// The event about a sent text can come before the answer to the send: the stand-in takes its row, so there is
  /// never a second bubble.
  bool _adopt(MessageRow r) {
    if (r.incoming || r.mms || find(r.id) != null) return false;
    for (final n in all) {
      if (n.value.id < 0 && n.value.text == r.text && !leaving.contains(n)) {
        n.value = r;
        return true;
      }
    }
    return false;
  }

  /// Updates or inserts [r]. Null: updated in place without a change of shape. True: inserted
  /// at the new end. False: the list changed otherwise.
  bool? put(MessageRow r) {
    var have = find(r.id);
    // Back while it was leaving (Undo): a new row.
    if (have != null && leaving.contains(have)) {
      remove(r.id, notify: false);
      have = null;
    }
    if (have != null) {
      final old = have.value;
      have.value = r;
      // Grouping and the time line follow these.
      return old.state == r.state && old.timeMs == r.timeMs ? null : false;
    }
    final list = all;
    if (list.isNotEmpty) {
      // Not loaded yet: paging brings it.
      if (newerCursor != null && _after(r, list.first.value)) return null;
      if (olderCursor != null && _after(list.last.value, r)) return null;
    }
    final newest = list.isEmpty || _after(r, list.first.value);
    final pivot = older.isEmpty ? null : older.first.value;
    if (pivot != null && _after(r, pivot)) {
      final at = newer.indexWhere((n) => _after(n.value, r));
      newer.insert(at < 0 ? newer.length : at, ValueNotifier(r));
    } else {
      final at = older.indexWhere((n) => _after(r, n.value));
      older.insert(at < 0 ? older.length : at, ValueNotifier(r));
    }
    return newest;
  }

  static bool _after(MessageRow a, MessageRow b) => a.timeMs != b.timeMs ? a.timeMs > b.timeMs : a.id > b.id;

  /// Marks a row to leave.
  bool drop(int id, {bool notify = true}) {
    final n = find(id);
    if (n == null || !leaving.add(n)) return false;
    if (notify) notifyListeners();
    return true;
  }

  bool remove(int id, {bool notify = true}) {
    leaving.removeWhere((n) => n.value.id == id);
    final before = older.length + newer.length;
    older.removeWhere((n) => n.value.id == id);
    newer.removeWhere((n) => n.value.id == id);
    final gone = before != older.length + newer.length;
    if (gone && notify) notifyListeners();
    return gone;
  }

  /// A bubble for a message the engine has not answered about yet.
  ValueNotifier<MessageRow> addPending(String text, int nowMs, int? simSlot) {
    final id = -(++_pending);
    put(MessageRow(
      id: id, incoming: false, text: text, timeMs: nowMs, sentMs: 0, chip: Chip.personal, //
      state: MessageState.sending, simSlot: simSlot, starred: false, scam: false, mms: false,
      picture: PictureState.none, attachments: [],
    ));
    notifyListeners();
    return find(id)!;
  }

  /// Gives the stand-in the engine's row. The same notifier, so the bubble stays where it is.
  Future<void> confirm(ValueNotifier<MessageRow> stand, int? id) async {
    final rows = id == null ? const <MessageRow>[] : await api.rows([id]);
    // Without a row, the event that follows brings it.
    if (_disposed || rows.isEmpty) return;
    final have = find(rows.first.id);
    if (have == stand) {
      stand.value = rows.first;
    } else if (have != null) {
      remove(stand.value.id);
    } else {
      stand.value = rows.first;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
