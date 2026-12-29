import 'package:messages/core/channel/api.g.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

export '../home/support.dart';

SenderEntry entry(ChatRow r, {String? address, Chip? chip, int count = 0}) => SenderEntry(
  chatId: r.chatId,
  senderKey: r.title,
  title: r.title,
  kind: r.kind,
  colorSeed: r.colorSeed,
  isContact: r.isContact,
  address: address ?? r.title,
  chip: chip,
  count: count,
);

Found found(ChatRow from, int id, String text, int time, {Chip chip = Chip.others}) => Found(
  from: entry(from),
  message: MessageRow(
    id: id,
    incoming: true,
    text: text,
    timeMs: time,
    sentMs: time,
    chip: chip,
    state: MessageState.values.first,
    starred: true,
    scam: false,
    mms: false,
    picture: PictureState.values.first,
    attachments: [],
  ),
);

final _results = [
  found(otp, 1, '482913 is your OTP to pay Rs.1,299 at BlueKart. Do not share it.', at(18, 38)),
  found(swift, 2, 'Your BlueKart order is out for delivery today', at(14, 10)),
  found(bank, 3, 'Rs.2,450.00 debited from A/c XX4821 at BlueKart', at(13, 12)),
];

BinRow _binned(ChatRow r, int days, {bool code = false}) => BinRow(
  binId: r.chatId,
  title: r.title,
  kind: r.kind,
  colorSeed: r.colorSeed,
  isContact: r.isContact,
  text: code ? 'OTP message' : r.preview,
  otp: code,
  timeMs: r.timeMs,
  daysLeft: days,
);

/// Board BlockedContacts: a contact, a number and a business sender, the last two without a chat.
final blockedContacts = [
  SenderEntry(
    chatId: 21, senderKey: 'vikram', title: 'Vikram Loans', kind: SenderKind.number, colorSeed: 0, isContact: true, //
    address: '+91 90000 00162', count: 0,
  ),
  SenderEntry(
    chatId: 0, senderKey: '145', title: '+91 90000 00145', kind: SenderKind.number, colorSeed: 0, isContact: false, //
    address: '+91 90000 00145', count: 0,
  ),
  SenderEntry(
    chatId: 0, senderKey: 'LKYWIN', title: 'AD-LKYWIN-P', kind: SenderKind.letters, colorSeed: 0, isContact: false, //
    address: 'AD-LKYWIN-P', count: 0,
  ),
];

/// Board Drafts; the last has no message yet.
List<ChatRow> draftRows() => [
  row(5, 'Weekend trek', '', at(18, 36), kind: SenderKind.group, color: 4, draft: 'I can bring the tent'),
  row(31, 'Asha Verma', '', at(9, 0, 7), color: 4, isContact: true, draft: 'Please send the rent receipt'),
  row(32, 'Rahul', '', at(9, 0, 6), color: 3, isContact: true, draft: 'Are you free on Sunday?')..messageId = 0,
];

/// The boards' sample world with something on every page of the library.
FakeEngine libraryEngine() {
  final e = sampleEngine();
  when(e.chats.libraryCounts)
      .thenAnswer((_) async => LibraryCounts(drafts: 3, scheduled: 1, starred: 3, archived: 2, spam: 1, blocked: 3, bin: 4));
  when(() => e.chats.otherMessages(any(), any())).thenAnswer((_) async => 3);
  when(() => e.chats.listed(any(), any(), any())).thenAnswer((i) async => ChatPage(
    rows: i.positionalArguments[0] == true ? [scam] : [amma, trek],
  ));
  when(() => e.chats.binPage(any(), any())).thenAnswer((_) async => BinPage(
    rows: [_binned(shop, 29), _binned(otp, 29, code: true), _binned(gate, 22), _binned(swift, 3)],
    total: 4,
  ));
  when(e.chats.senderRules).thenAnswer((_) async => [
    entry(shop, chip: Chip.promotional),
    entry(swift, chip: Chip.delivery),
  ]);
  when(e.chats.blockedSenders).thenAnswer((_) async => blockedContacts);
  // New each time: the page strips what a draft row doesn't show.
  when(e.chats.drafts).thenAnswer((_) async => draftRows());
  when(e.chats.searchHistory).thenAnswer((_) async => ['bluekart', 'electricity bill', 'gate code']);
  when(() => e.chats.senders(any())).thenAnswer((i) async => i.positionalArguments[0] == 'bluekart'
      ? [entry(otp, address: 'VM-BLUKRT-S and 1 more')]
      : <SenderEntry>[]);
  when(() => e.thread.search(any(), any(), any())).thenAnswer((i) async {
    final q = i.positionalArguments[0] as SearchQuery;
    final rows = q.text == 'zzz' ? <Found>[] : _results;
    return FoundPage(rows: rows, total: rows.length);
  });
  when(() => e.thread.starred(any(), any())).thenAnswer((_) async => FoundPage(rows: _results));
  when(() => e.thread.moved(any(), any())).thenAnswer((_) async => FoundPage(rows: [
    found(swift, 7, 'Your parcel reaches the hub tonight', at(14, 10), chip: Chip.delivery),
    found(shop, 8, 'Your order has been packed', at(11, 0), chip: Chip.delivery),
  ]));
  when(() => e.chats.analytics(any(), any(), any(), any(), any(), any())).thenAnswer((_) async => analytics());
  return e;
}


const _hours = [1, 0, 0, 0, 0, 1, 2, 4, 6, 9, 14, 8, 7, 6, 5, 4, 6, 7, 9, 8, 5, 3, 1, 1];

/// Invented numbers for January 2027 up to the 8th: 107 messages received.
Analytics analytics({
  int received = 107,
  int? previous = 95,
  int sent = 23,
  int unread = 12,
  int scams = 2,
  int media = 3,
  int promotional = 41,
}) => Analytics(
  days: [
    if (received > 0)
      for (var d = 1; d <= 8; d++) DayCount(startMs: at(0, 0, d), count: [9, 14, 11, 22, 8, 17, 12, 14][d - 1]),
  ],
  chips: [
    ChipTotal(chip: Chip.promotional, count: promotional),
    ChipTotal(chip: Chip.personal, count: 28),
    ChipTotal(chip: Chip.transactions, count: 19),
    ChipTotal(chip: Chip.otp, count: 13),
    ChipTotal(chip: Chip.delivery, count: 6),
  ],
  codes: received == 0 ? 0 : 13,
  parcels: 6,
  late: 1,
  top: received == 0 ? [] : [entry(shop, count: 31), entry(meera, count: 19), entry(bank, count: 14)],
  received: received,
  previous: previous,
  sent: sent,
  unread: unread,
  scams: scams,
  media: media,
  hours: received == 0 ? List.filled(24, 0) : _hours,
  weekdays: received == 0 ? List.filled(7, 0) : const [22, 14, 11, 12, 21, 15, 12],
);
