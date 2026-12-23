import '../../core/channel/money.g.dart';
import '../../core/format/format.dart';

const _symbols = {'INR': '₹', 'USD': r'$', 'EUR': '€', 'GBP': '£'};
const _noDecimals = {'BIF', 'CLP', 'DJF', 'GNF', 'ISK', 'JPY', 'KMF', 'KRW', 'PYG', 'RWF', 'UGX', 'VND', 'VUV', 'XAF', 'XOF', 'XPF'};
const _threeDecimals = {'BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'};
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

int _places(String? currency) => _noDecimals.contains(currency) ? 0 : (_threeDecimals.contains(currency) ? 3 : 2);

/// "1,85,799" or "185,799.50": lakh grouping for rupees, decimals only when there are any.
String moneyNumber(int minor, String? currency, {bool grouped = true}) {
  final places = _places(currency);
  var unit = 1;
  for (var i = 0; i < places; i++) {
    unit *= 10;
  }
  final abs = minor.abs();
  var whole = '${abs ~/ unit}';
  if (grouped && whole.length > 3) {
    final size = currency == 'INR' ? 2 : 3;
    final head = whole.substring(0, whole.length - 3);
    final parts = <String>[for (var end = head.length; end > 0; end -= size) head.substring(end - size < 0 ? 0 : end - size, end)];
    whole = '${parts.reversed.join(',')},${whole.substring(whole.length - 3)}';
  }
  final part = abs % unit;
  return part == 0 ? whole : '$whole.${'$part'.padLeft(places, '0')}';
}

String moneyText(int minor, String? currency) =>
    '${_symbols[currency] ?? (currency == null ? '' : '$currency ')}${moneyNumber(minor, currency)}';

/// With the sign that says which way it went, so colour never does it alone.
String signedMoney(int? minor, String? currency, bool incoming) =>
    minor == null ? 'Amount not read' : '${incoming ? '+' : '−'}${moneyText(minor, currency)}';

/// "₹0" for a side with nothing, in the first currency's mark.
String sideText(List<MoneyTotals> totals, bool incoming) => totals.isEmpty
    ? '₹0'
    : totals.map((t) => moneyText(incoming ? t.inn : t.out, t.currency)).join(', ');

DateTime dayDate(int epochDay) => DateTime.utc(1970).add(Duration(days: epochDay));
int epochDay(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1970)).inDays;

/// "January 2027" from 202701.
String monthName(int yyyymm) => '${_months[yyyymm % 100 - 1]} ${yyyymm ~/ 100}';

/// "8 Jan", with [year] "8 Jan 2027".
String dayText(int epochDay, {bool year = false}) {
  final d = dayDate(epochDay);
  return '${d.day} ${_short[d.month - 1]}${year ? ' ${d.year}' : ''}';
}

/// "8 Jan, 1:12 PM" or with the year. The day is the transaction's, the time the text's.
String dayTimeText(int epochDay, int timeMs, {bool year = false, bool h24 = false}) =>
    '${dayText(epochDay, year: year)}, ${formatClock(timeMs, h24: h24)}';

String accountTitle(MoneyKind kind, String? ending) {
  if (ending == null) return 'Account not stated';
  final word = switch (kind) {
    MoneyKind.creditCard => 'Credit card',
    MoneyKind.debitCard => 'Debit card',
    MoneyKind.card => 'Card',
    MoneyKind.wallet => 'Wallet',
    _ => 'Account',
  };
  return '$word XX$ending';
}

String statusWord(MoneyStatus s, bool incoming) => switch (s) {
  MoneyStatus.paid => incoming ? 'Received' : 'Paid',
  MoneyStatus.failed => 'Failed',
  MoneyStatus.reversed => 'Reversed',
  MoneyStatus.refund => 'Refund',
  MoneyStatus.ownTransfer => 'Own transfer',
  MoneyStatus.cardBillReceived || MoneyStatus.cardBillDebit => 'Paid',
  MoneyStatus.upcoming || MoneyStatus.billDue || MoneyStatus.statement => 'Upcoming',
  _ => 'Not read',
};

/// Rows the totals leave out, drawn grey.
bool greyed(MoneyRow r) => r.reason != MoneyReason.counted;

String rowTitle(MoneyRow r) =>
    r.merchant ??
    switch (r.status) {
      MoneyStatus.ownTransfer => 'Own transfer',
      MoneyStatus.cardBillReceived || MoneyStatus.cardBillDebit => 'Card bill',
      _ => 'Unknown ${r.means == null ? '' : '${r.means} '}payment',
    };

List<String> rowLabels(MoneyRow r) => [
  if (r.status == MoneyStatus.refund) 'Refund',
  if (r.status == MoneyStatus.reversed || r.reason == MoneyReason.failedReversal) 'Reversal',
  if (r.reason == MoneyReason.failed) 'Failed',
  if (r.reason == MoneyReason.ownTransfer) 'Own transfer',
  if (r.reason == MoneyReason.cardBill) 'Card bill',
  if (r.duplicate) 'Possible duplicate',
  if (r.reason == MoneyReason.excluded) 'Excluded',
  if (r.edited) 'Edited',
  if (r.inBin) 'Message in Recycle bin',
];

/// "Why it isn't counted", or null when it is.
String? whyNotCounted(MoneyReason r) {
  final why = switch (r) {
    MoneyReason.counted => null,
    MoneyReason.failed => 'the payment failed.',
    MoneyReason.upcoming => 'it has not happened yet.',
    MoneyReason.statement => 'it is a card statement, not a payment.',
    MoneyReason.balanceOnly => 'it only states a balance.',
    MoneyReason.secondAlert => 'it is a second alert for a payment already counted.',
    MoneyReason.ownTransfer => 'the money moved between your own accounts.',
    MoneyReason.cardBill => 'this pays a card bill. The card purchases are already counted.',
    MoneyReason.notUnderstood => 'the amount or direction could not be read.',
    MoneyReason.unknownCurrency => 'the currency is not stated.',
    MoneyReason.excluded => 'you left it out.',
    MoneyReason.notTransaction => 'you said it is not a transaction.',
    MoneyReason.hidden => 'the account is hidden.',
    MoneyReason.failedReversal => 'no money left, because the payment had failed.',
    MoneyReason.notice => 'no money moved.',
  };
  return why == null ? null : "Why it isn't counted: $why";
}
