/// Display formatting. Sizes are counted in 1024s and labelled KB, MB, GB.
/// `h24` is the phone's 24-hour setting (or the app's Time format).
library;

const _units = ['B', 'KB', 'MB', 'GB', 'TB'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "412 MB": one decimal under 10 ("1.4 MB"), and under 100 from gigabytes up.
/// Negative means unknown.
String formatBytes(int bytes) {
  if (bytes < 0) return 'Unknown';
  var u = 0;
  var v = bytes.toDouble();
  while (u < _units.length - 1 && v >= 1023.5) {
    v /= 1024;
    u++;
  }
  var s = v.toStringAsFixed(v >= (u >= 3 ? 99.95 : 9.95) ? 0 : 1);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return '$s ${_units[u]}';
}

/// Minutes after midnight as "2:00 AM", or "02:00" with [h24].
String formatMinutes(int m, {bool h24 = false}) {
  final h = (m ~/ 60) % 24;
  final mm = (m % 60).toString().padLeft(2, '0');
  if (h24) return '${h.toString().padLeft(2, '0')}:$mm';
  return '${h % 12 == 0 ? 12 : h % 12}:$mm ${h < 12 ? 'AM' : 'PM'}';
}

String formatClock(int epochMs, {bool h24 = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return formatMinutes(d.hour * 60 + d.minute, h24: h24);
}

/// Calendar days from [d] to [now] (UTC, so a clock change is no matter).
int _daysAgo(DateTime d, DateTime now) =>
    DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;

String _date(DateTime d, DateTime now) =>
    '${d.day} ${_months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';

/// For chat rows: the time today, the weekday for the six days before, else the
/// date ("18 Dec", with the year when it is not this year).
String formatRowDate(int epochMs, {DateTime? now, bool h24 = false}) {
  final n = now ?? DateTime.now();
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return switch (_daysAgo(d, n)) {
    0 => formatClock(epochMs, h24: h24),
    > 0 && < 7 => _weekdays[d.weekday - 1],
    _ => _date(d, n),
  };
}

/// "Today, 8:32 PM" or "18 Dec, 8:32 PM".
String formatDate(int epochMs, {DateTime? now, bool h24 = false}) {
  final n = now ?? DateTime.now();
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${_daysAgo(d, n) == 0 ? 'Today' : _date(d, n)}, ${formatClock(epochMs, h24: h24)}';
}

/// The day alone, inside a sentence: "today" or "18 Dec".
String formatDay(int epochMs, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return _daysAgo(d, n) == 0 ? 'today' : _date(d, n);
}

/// "1 message", "3 messages". Pass [plural] for irregular words.
String countWord(int n, String one, {String? plural}) => '$n ${n == 1 ? one : (plural ?? '${one}s')}';

/// "Sat 9 Jan, 9:00 AM".
String formatScheduled(int epochMs, {bool h24 = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}, ${formatClock(epochMs, h24: h24)}';
}

/// "12,000".
String formatCount(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
