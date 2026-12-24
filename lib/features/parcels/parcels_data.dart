import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/channel/parcels.g.dart';
import '../../core/data/events.dart';
import '../../core/format/format.dart';
import '../../core/settings/settings_store.dart';

final parcelsApiProvider = Provider<ParcelsApi>((ref) => ParcelsApi());

/// Bumped by every "parcels" event, so each reader reads again.
final parcelsVersionProvider = StateProvider<int>((ref) {
  final sub = ref.watch(engineEventsProvider).listen((e) {
    if (e is DataEvent && e.what == 'parcels') ref.controller.state++;
  });
  ref.onDispose(sub.cancel);
  return 0;
});

/// Open cards. Keeps the old ones on screen while it reads.
final openParcelsProvider = FutureProvider<List<ParcelsCard>>((ref) {
  ref.watch(parcelsVersionProvider);
  return ref.watch(parcelsApiProvider).open();
});

final parcelDetailsProvider = FutureProvider.autoDispose.family<ParcelsDetails?, int>((ref, id) {
  ref.watch(parcelsVersionProvider);
  return ref.watch(parcelsApiProvider).details(id);
});

final parcelLineProvider = FutureProvider.autoDispose.family<ParcelsLine?, int>((ref, messageId) {
  ref.watch(parcelsVersionProvider);
  return ref.watch(parcelsApiProvider).line(messageId);
});

/// Newest closed first, a page at a time.
final closedParcelsProvider = AsyncNotifierProvider.autoDispose<ClosedParcels, List<ParcelsCard>>(ClosedParcels.new);

class ClosedParcels extends AutoDisposeAsyncNotifier<List<ParcelsCard>> {
  static const page = 30;
  bool _more = true;
  bool _loading = false;

  @override
  Future<List<ParcelsCard>> build() async {
    ref.watch(parcelsVersionProvider);
    // As many as were on screen, so a change doesn't lose the place.
    final want = (state.valueOrNull?.length ?? 0) < page ? page : state.value!.length;
    final rows = await ref.watch(parcelsApiProvider).closed(null, null, want);
    _more = rows.length == want;
    return rows;
  }

  Future<void> loadMore() async {
    final have = state.valueOrNull;
    if (!_more || _loading || have == null || have.isEmpty) return;
    _loading = true;
    try {
      final rows = await ref.read(parcelsApiProvider).closed(have.last.closedMs, have.last.id, page);
      _more = rows.length == page;
      state = AsyncData([...have, ...rows]);
    } finally {
      _loading = false;
    }
  }
}

bool parcelsH24(BuildContext context, WidgetRef ref) {
  final format = ref.watch(settingProvider('ui.timeFormat'));
  return format == 'h24' || (format == 'system' && MediaQuery.alwaysUse24HourFormatOf(context));
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

int _dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

/// "Sat 9 Jan".
String weekDate(int epochMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

String _weekDay(int day) {
  final d = DateTime.fromMillisecondsSinceEpoch(day * Duration.millisecondsPerDay, isUtc: true);
  return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

/// "2:10 PM", "yesterday, 7:42 PM", "Thu 7 Jan".
String statusTime(int epochMs, {required DateTime now, required bool h24}) {
  final days = _dayOf(now) - _dayOf(DateTime.fromMillisecondsSinceEpoch(epochMs));
  return switch (days) {
    0 => formatClock(epochMs, h24: h24),
    1 => 'yesterday, ${formatClock(epochMs, h24: h24)}',
    _ => weekDate(epochMs),
  };
}

/// `ParcelStatus.id` of the engine.
abstract final class ParcelStatusId {
  static const readyForPickup = 6, delivered = 7, delayed = 8, failed = 9, cancelled = 11, returning = 12, returned = 13, pickupBooked = 14;
}

/// The line under the status, or null.
String? expectedLine(ParcelsCard c, {required DateTime now, required bool h24}) {
  switch (c.status) {
    case ParcelStatusId.delivered:
      final days = _dayOf(now) - _dayOf(DateTime.fromMillisecondsSinceEpoch(c.statusMs));
      final day = days == 0 ? 'Today' : (days == 1 ? 'Yesterday' : weekDate(c.statusMs));
      return '$day, ${formatClock(c.statusMs, h24: h24)}';
    case ParcelStatusId.cancelled:
      return 'Refund not mentioned yet';
    case ParcelStatusId.returning:
      return c.shop == null ? null : 'Going back to ${c.shop}';
  }
  final day = c.expectedDay;
  if (day == null) return null;
  final until = day - _dayOf(now);
  return switch (c.status) {
    ParcelStatusId.delayed => 'Now by ${_weekDay(day)}',
    ParcelStatusId.readyForPickup => 'Collect by ${_weekDay(day)}',
    ParcelStatusId.pickupBooked => until == 1 ? 'Tomorrow, ${_weekDay(day)}' : (until == 0 ? 'Today' : _weekDay(day)),
    _ => until == 0 ? 'Arrives today' : (until == 1 ? 'Arrives tomorrow' : 'Arrives by ${_weekDay(day)}'),
  };
}

/// Cash to pay, as the card shows it.
String cashText(int minor, String? currency) {
  final amount = minor % 100 == 0 ? '${minor ~/ 100}' : (minor / 100).toStringAsFixed(2);
  return currency == null || currency == 'INR' ? '₹$amount' : '$currency $amount';
}
