import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/money.g.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class MockMoneyApi extends Mock implements MoneyApi {}

int day(int d, [int month = 1, int year = 2027]) => DateTime.utc(year, month, d).difference(DateTime.utc(1970)).inDays;
int ms(int d, int h, [int m = 0]) => DateTime(2027, 1, d, h, m).millisecondsSinceEpoch;

MoneyTotals inr(int out, int inn) => MoneyTotals(currency: 'INR', out: out * 100, inn: inn * 100);

MoneyRow tx(
  int id,
  String? who,
  int rupees,
  int d, {
  bool incoming = false,
  MoneyStatus status = MoneyStatus.paid,
  MoneyReason reason = MoneyReason.counted,
  String? means,
  String ending = '4821',
  bool edited = false,
  bool duplicate = false,
  List<MoneyTotals> month = const [],
  int? gap,
}) => MoneyRow(
  id: id, merchant: who, means: means, amount: rupees * 100, currency: 'INR', incoming: incoming, timeMs: ms(d, 13, 12), day: day(d),
  ending: ending, status: status, reason: reason, edited: edited, duplicate: duplicate, inBin: false, month: 202701, monthTotals: month,
  gap: gap == null ? null : gap * 100,
);

final coffee = tx(1, 'Blue Lotus Cafe', 2450, 8, means: 'UPI');
final refund = tx(2, 'BlueKart', 799, 6, incoming: true, status: MoneyStatus.refund);

List<MoneyRow> accountRows() => [
  tx(1, 'Blue Lotus Cafe', 2450, 8, means: 'UPI', month: [inr(3690, 85799)]),
  tx(2, 'BlueKart', 799, 6, incoming: true, status: MoneyStatus.refund, gap: 430),
  tx(3, 'City Power', 1240, 5),
  tx(4, 'Salary', 85000, 1, incoming: true),
];

List<MoneyRow> bankRows() => [
  tx(1, 'Blue Lotus Cafe', 2450, 8, means: 'UPI', month: [inr(10689, 85799)]),
  tx(5, 'BlueKart', 6999, 7, ending: '2291'),
  refund,
  tx(3, 'City Power', 1240, 5),
  tx(4, 'Salary', 85000, 1, incoming: true),
];

List<MoneyRow> labelRows() => [
  coffee,
  refund,
  tx(6, 'City Power', 1240, 4, incoming: true, status: MoneyStatus.reversed),
  tx(7, 'City Power', 1240, 4, status: MoneyStatus.failed, reason: MoneyReason.failed),
  tx(8, 'To Harbour XX7730', 18500, 3, status: MoneyStatus.ownTransfer, reason: MoneyReason.ownTransfer),
  tx(9, 'Northway card', 9200, 2, reason: MoneyReason.cardBill),
  tx(10, 'Corner Store', 620, 2, edited: true),
  tx(11, 'Sunil', 2000, 2, reason: MoneyReason.excluded),
  tx(12, 'Corner Store', 150, 1, duplicate: true),
];

MoneyAccount account(String ending, MoneyKind kind, MoneyTotals totals, {MoneyStated? balance}) => MoneyAccount(
  bank: 'Northway Bank', ending: ending, kind: kind, totals: [totals], balance: balance, merged: [],
);

final northway = MoneyBank(
  name: 'Northway Bank',
  kind: 1,
  accounts: [
    account('4821', MoneyKind.account, inr(3690, 85799), balance: MoneyStated(amount: 4621000, currency: 'INR', atMs: ms(8, 13, 12), chatId: 3, messageId: 30)),
    account('2291', MoneyKind.creditCard, inr(6999, 0)),
  ],
  totals: [inr(10689, 85799)],
);
final harbour = MoneyBank(name: 'Harbour Bank', kind: 1, accounts: [account('7730', MoneyKind.account, inr(18000, 0))], totals: [inr(18000, 0)]);

MoneyDue due(int id, String payee, int rupees, int d, {bool card = false, bool autopay = false, int state = 1, int? paidOn, String? ending}) => MoneyDue(
  id: id, payee: payee, autopay: autopay, card: card, ending: ending, amount: rupees * 100, currency: 'INR', dueDay: day(d), state: state,
  paidOnDay: paidOn == null ? null : day(paidOn), paid: 0, chatId: 3, messageId: id, sender: 'VM-NRWYBK-S',
);

final stream = due(21, 'StreamBox', 649, 11, autopay: true);
final cardBill = due(22, 'Northway card bill', 12480, 14, card: true, ending: '2291');
final power = due(23, 'City Power', 1240, 5, state: 2, paidOn: 5);

MoneyHome sampleHome({bool group = true, bool empty = false, bool reading = false}) => MoneyHome(
  groupByBank: group,
  month: 202701,
  months: [202701, 202612],
  totals: reading ? [inr(20450, 799)] : [inr(28689, 85799)],
  upcoming: reading || empty ? [] : [stream, cardBill],
  banks: empty ? [] : [northway, harbour],
  notUnderstood: 0,
  hidden: 0,
  empty: empty,
  readingDone: reading ? 6200 : null,
  readingTotal: reading ? 20000 : null,
);

MoneyDetail detail({bool cardBill = false}) => MoneyDetail(
  row: cardBill ? tx(9, 'Northway card bill', 9200, 2, reason: MoneyReason.cardBill, status: MoneyStatus.cardBillDebit) : coffee,
  bank: 'Northway', kind: MoneyKind.account, reference: cardBill ? null : '700812450913', sender: 'VM-NRWYBK-S', simSlot: 1, chatId: 3,
  links: cardBill ? [MoneyLink(id: 50, kind: 3, unlinked: false, text: 'Payment received on card XX2291', chatId: 3, messageId: 50)] : [],
);

MockMoneyApi sampleMoney({MoneyHome? home, List<MoneyRow>? rows, MoneyDetail? details}) {
  registerFallbackValue(MoneyFilter.all);
  registerFallbackValue(MoneyKind.account);
  registerFallbackValue(MoneyEdit(renameAll: false));
  final m = MockMoneyApi();
  when(() => m.home(any())).thenAnswer((_) async => home ?? sampleHome());
  when(() => m.setGroupByBank(any())).thenAnswer((_) async {});
  when(() => m.bank(any(), any())).thenAnswer((_) async => northway);
  when(() => m.rows(any(), any(), any(), any(), any())).thenAnswer((i) async => MoneyPage(rows: rows ?? (i.positionalArguments[2] as bool ? accountRows() : bankRows())));
  when(() => m.details(any())).thenAnswer((_) async => details ?? detail());
  when(() => m.label(any())).thenAnswer((_) async => MoneyLabel(id: 1, amount: 245000, currency: 'INR', incoming: false, merchant: 'Blue Lotus Cafe', ending: '4821', status: MoneyStatus.paid));
  when(m.upcoming).thenAnswer((_) async => [stream, cardBill, power]);
  when(m.notUnderstood).thenAnswer((_) async => [
    MoneyUnread(id: 61, sender: 'VM-NRWYBK-S', text: 'Txn of 18.0 processed on your account', timeMs: ms(3, 10), chatId: 3),
    MoneyUnread(id: 62, sender: 'AD-HRBRBK-S', text: 'Your request for amt 2500 is noted', timeMs: ms(2, 10), chatId: 4),
  ]);
  when(m.hidden).thenAnswer((_) async => MoneyHidden(
    excluded: [tx(11, 'Sunil', 2000, 2, reason: MoneyReason.excluded)],
    notTransactions: [],
    edited: [],
    accounts: [account('9999', MoneyKind.account, inr(0, 0))],
    renames: [MoneyRename(from: 'corner st', to: 'Corner Store')],
  ));
  when(m.bankNames).thenAnswer((_) async => ['Harbour Bank', 'Northway Bank']);
  when(() => m.setExcluded(any(), any())).thenAnswer((_) async => true);
  when(m.undo).thenAnswer((_) async {});
  when(m.kuberInstalled).thenAnswer((_) async => true);
  return m;
}

/// Home with the Transactions chip open.
const onTransactions = {'home.openChip': 'transactions', 'ui.header': 'normal'};

FakeEngine moneyEngine() => sampleEngine(rows: {Chip.transactions: sample[Chip.all]!.take(2).toList()});
