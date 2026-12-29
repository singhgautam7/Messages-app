import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/app.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/home/home_providers.dart';
import 'package:mocktail/mocktail.dart';

import '../../fakes/fake_engine.dart';
import '../../helpers/golden_fonts.dart';
import '../settings/support.dart';

export '../../fakes/fake_engine.dart';
export '../settings/support.dart' show useBoard;

/// Scene time of the boards: Fri 8 Jan 2027, 6:40 PM.
final now = DateTime(2027, 1, 8, 18, 40);

int at(int h, int m, [int day = 8]) => DateTime(2027, 1, day, h, m).millisecondsSinceEpoch;

ChatRow row(
  int id,
  String title,
  String preview,
  int time, {
  SenderKind kind = SenderKind.number,
  int color = 0,
  int unread = 0,
  List<int> sims = const [1],
  bool pinned = false,
  bool muted = false,
  bool scam = false,
  bool isContact = false,
  String? draft,
  String? errorId,
  int? scheduledMs,
  String? otp,
  String? sender,
  String? photo,
  Chip chip = Chip.personal,
}) => ChatRow(
  chatId: id,
  title: title,
  kind: kind,
  colorSeed: color,
  photoUri: photo,
  isContact: isContact,
  preview: preview,
  previewSender: sender,
  draft: draft,
  timeMs: time,
  unread: unread,
  simSlots: sims,
  pinned: pinned,
  muted: muted,
  scam: scam,
  errorId: errorId,
  scheduledMs: scheduledMs,
  otpCode: otp,
  messageId: id * 10,
  chip: chip,
);

final meera = row(1, 'Meera', 'Reached! Call you after dinner', at(18, 32), color: 0, unread: 2, isContact: true);
final meeraScheduled = row(1, 'Meera', 'Reached! Call you after dinner', at(18, 32),
    color: 0, unread: 2, isContact: true, scheduledMs: at(9, 0, 9));
final ravi = row(2, 'Ravi Kumar', 'Can you send the address again?', at(17, 58), color: 2, unread: 1, isContact: true);
final amma = row(3, 'Amma', 'Bring curd on the way home', at(16, 15), color: 1, isContact: true);
final gate = row(4, '+91 90000 00127', "I'm at the gate with your parcel", at(15, 20), color: 3, sims: [2]);
final trek = row(5, 'Weekend trek', 'I will drive', at(13, 5),
    kind: SenderKind.group, color: 4, sims: [], draft: 'I can bring the tent');

final otp = row(6, 'VM-BLUKRT-S', '482913, to pay Rs.1,299 at BlueKart', at(18, 38),
    kind: SenderKind.letters, color: 4, unread: 1, otp: '482913', chip: Chip.otp);
final shop = row(7, 'VM-SHOPZY-P', 'Weekend sale: flat 40% off on shoes', at(17, 45),
    kind: SenderKind.letters, color: 0, unread: 1, chip: Chip.promotional);
final alert = row(8, 'VM-NDMAAL-G', 'Heavy rain likely in your district tonight', at(17, 10),
    kind: SenderKind.letters, color: 2, unread: 1, chip: Chip.government);
final swift = row(9, 'VM-SWFTEX-S', 'Out for delivery today before 8 PM', at(14, 10),
    kind: SenderKind.letters, color: 2, unread: 1, chip: Chip.delivery);
final bank = row(10, 'Northway Bank', 'Rs.2,450.00 debited from A/c XX4821', at(13, 12),
    kind: SenderKind.letters, color: 2, unread: 1, chip: Chip.transactions);
final scam = row(14, '+91 90000 00113', 'SwiftEx: delivery failed', at(11, 42), color: 0, unread: 1, sims: [2], scam: true, chip: Chip.others);

final sample = <Chip, List<ChatRow>>{
  Chip.personal: [meeraScheduled, ravi, amma, gate, trek],
  Chip.all: [
    otp, meera, ravi, shop, alert, amma, swift, bank, //
  ],
  Chip.otp: [otp],
  Chip.promotional: [
    shop,
    row(11, 'AD-BLUKRT-P', 'New year offers on kitchen range', at(14, 30), kind: SenderKind.letters, color: 4, unread: 1, chip: Chip.promotional),
    row(12, 'JK-STRMBX-P', '3 months for Rs.399. T&C apply', at(12, 5), kind: SenderKind.letters, color: 1, unread: 1, chip: Chip.promotional),
    row(13, 'VM-SHOPZY-S', 'Your coupon ends on Sunday', at(10, 0, 7), kind: SenderKind.letters, color: 0, chip: Chip.promotional),
  ],
  Chip.government: [alert],
  Chip.others: [
    scam,
    row(15, 'VK-RAILWY-S', 'Mysuru, Sat 16 Jan, 6:15 AM. Coach C2 seat 41', at(9, 0, 7), kind: SenderKind.letters, color: 3, chip: Chip.others),
  ],
  Chip.bills: [
    row(17, 'AD-AIRFON-S', 'Your plan ends tomorrow. Recharge to keep it', at(12, 20), kind: SenderKind.letters, color: 4, unread: 1, chip: Chip.bills),
    row(16, 'VM-CTYPWR-S', 'Bill of Rs.1,240 received. Thank you', at(9, 0, 5), kind: SenderKind.letters, color: 1, chip: Chip.bills),
  ],
  Chip.transactions: [bank],
  Chip.delivery: [swift],
};

const _unread = {
  Chip.all: (10, 19),
  Chip.personal: (2, 5),
  Chip.transactions: (1, 1),
  Chip.otp: (1, 1),
  Chip.delivery: (1, 1),
  Chip.promotional: (3, 4),
  Chip.government: (1, 1),
  Chip.others: (1, 2),
  // The boards are older than Bills, which hides while empty.
  Chip.bills: (0, 0),
};

/// A fake engine holding the boards' sample world.
FakeEngine sampleEngine({Map<Chip, List<ChatRow>>? rows, bool bills = false}) {
  final e = FakeEngine();
  final data = rows ?? sample;
  when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((i) async {
    final chip = i.positionalArguments[0] as Chip;
    final unreadOnly = i.positionalArguments[1] as bool;
    return ChatPage(rows: [for (final r in data[chip] ?? const <ChatRow>[]) if (!unreadOnly || r.unread > 0) r]);
  });
  when(e.chats.counts).thenAnswer((_) async => [
    for (final c in Chip.values)
      if (bills && c == Chip.bills)
        ChipCount(chip: c, unreadChats: 1, totalChats: 2)
      else
        ChipCount(chip: c, unreadChats: _unread[c]!.$1, totalChats: _unread[c]!.$2),
  ]);
  return e;
}

Future<void> settle(WidgetTester t, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// The whole app on a phone with a status bar and a gesture bar, on [engine].
Future<void> pumpApp(
  WidgetTester t,
  FakeEngine engine, {
  Map<String, Object> prefs = const {},
  double width = 360,
  double height = 780,
  double textScale = 1,
  bool settled = true,
  List<Override> overrides = const [],
}) async {
  await loadGoldenFonts();
  useBoard(t, height);
  t.view.physicalSize = Size(width * 2, height * 2);
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(await scope(
    const MsgApp(),
    prefs: {'ui.motion': 'off', 'ui.theme': 'light', 'home.firstCardSeen': true, ...prefs},
    overrides: [
      ...engine.overrides,
      clockProvider.overrideWithValue(() => now),
      errorTextProvider.overrideWithValue((id) => 'Not sent. No signal.'),
      ...overrides,
    ],
  ));
  if (settled) await settle(t);
}

/// Scrolls the category row, and only it, to [label] and taps it.
Future<void> pickTab(WidgetTester t, String label) async {
  final el = t.element(find.text(label));
  await Scrollable.of(el).position.ensureVisible(el.renderObject!, alignment: .5);
  await settle(t, 2);
  await t.tap(find.text(label));
}

/// Lets a snackbar's timer run out before the test ends.
Future<void> drainSnack(WidgetTester t) async {
  await t.pump(const Duration(seconds: 8));
  await settle(t, 4);
}
