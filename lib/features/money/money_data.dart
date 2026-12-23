import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/money.g.dart';
import '../../core/data/events.dart';

final moneyApiProvider = Provider<MoneyApi>((ref) => MoneyApi());

/// Bumped by every "money" event, and while history is being read, so each reader reads again.
final moneyVersionProvider = StateProvider<int>((ref) {
  final sub = ref.watch(engineEventsProvider).listen((e) {
    if ((e is DataEvent && e.what == 'money') || e is ImportEvent) ref.controller.state++;
  });
  ref.onDispose(sub.cancel);
  return 0;
});

/// The month the Transactions view shows, 0 for this one.
final moneyMonthProvider = StateProvider<int>((ref) => 0);

/// The grouped view. Keeps the old one on screen while it reads.
final moneyHomeProvider = FutureProvider<MoneyHome>((ref) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).home(ref.watch(moneyMonthProvider));
});

/// The "Group by bank" switch. Off until the engine says otherwise.
final moneyGroupProvider = NotifierProvider<MoneyGroup, bool>(MoneyGroup.new);

class MoneyGroup extends Notifier<bool> {
  var _set = false;

  @override
  bool build() {
    ref.read(moneyApiProvider).home(0).then((h) {
      if (!_set) state = h.groupByBank;
    }).ignore();
    return false;
  }

  void set(bool on) {
    _set = true;
    state = on;
    ref.read(moneyApiProvider).setGroupByBank(on);
  }
}

final moneyBankProvider = FutureProvider.autoDispose.family<MoneyBank?, String>((ref, name) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).bank(name, 0);
});

typedef MoneyRowsKey = ({String bank, String? ending, bool one, MoneyFilter filter});

final moneyRowsProvider = AsyncNotifierProvider.autoDispose.family<MoneyRows, MoneyPage, MoneyRowsKey>(MoneyRows.new);

/// One account's (or bank's) rows, a page at a time. After a change the same number of rows is read again.
class MoneyRows extends AutoDisposeFamilyAsyncNotifier<MoneyPage, MoneyRowsKey> {
  var _loading = false;

  Future<MoneyPage> _read(MoneyRowsKey k, String? cursor) =>
      ref.read(moneyApiProvider).rows(k.bank, k.ending, k.one, k.filter, cursor);

  @override
  Future<MoneyPage> build(MoneyRowsKey arg) async {
    ref.watch(moneyVersionProvider);
    final shown = state.valueOrNull?.rows.length ?? 0;
    var page = await _read(arg, null);
    while (page.next != null && page.rows.length < shown) {
      final more = await _read(arg, page.next);
      page = MoneyPage(rows: [...page.rows, ...more.rows], next: more.next);
    }
    return page;
  }

  Future<void> more() async {
    final now = state.valueOrNull;
    if (_loading || now?.next == null) return;
    _loading = true;
    try {
      final next = await _read(arg, now!.next);
      state = AsyncData(MoneyPage(rows: [...now.rows, ...next.rows], next: next.next));
    } finally {
      _loading = false;
    }
  }
}

final moneyDetailProvider = FutureProvider.autoDispose.family<MoneyDetail?, int>((ref, id) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).details(id);
});

final moneyLabelProvider = FutureProvider.autoDispose.family<MoneyLabel?, int>((ref, messageId) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).label(messageId);
});

final moneyUpcomingProvider = FutureProvider.autoDispose<List<MoneyDue>>((ref) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).upcoming();
});

final moneyUnreadProvider = FutureProvider.autoDispose<List<MoneyUnread>>((ref) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).notUnderstood();
});

final moneyHiddenProvider = FutureProvider.autoDispose<MoneyHidden>((ref) {
  ref.watch(moneyVersionProvider);
  return ref.watch(moneyApiProvider).hidden();
});
