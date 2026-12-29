import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/core/channel/money.g.dart';
import 'package:messages/core/channel/parcels.g.dart';
import 'package:messages/features/money/money_data.dart';
import 'package:messages/features/parcels/parcels_data.dart';

import 'support.dart';

const _meera = [
  'What time is your train tomorrow?',
  '2:20. Reaching by half past six',
];

List<MessageRow> meeraChat() => [
  msg(1, _meera[0], time: at(7, 20, 14), mine: true, state: MessageState.delivered),
  msg(2, _meera[1], time: at(7, 20, 21)),
  msg(3, 'Did you eat something?', time: at(8, 13, 48), mine: true, state: MessageState.delivered),
  msg(4, 'Tell me once you reach', time: at(8, 13, 48), mine: true, state: MessageState.delivered),
  msg(5, 'Yes, had lunch before leaving', time: at(8, 18, 32), rule: 4),
  msg(6, 'Reached! Call you after dinner', time: at(8, 18, 32), rule: 4),
  msg(7, 'Happy birthday!', time: at(8, 18, 33), mine: true, state: MessageState.queued, sendAt: at(9, 9)),
];

FakeEngine _why(FakeEngine e) {
  when(() => e.thread.scamReasons(any())).thenAnswer((_) async => [ScamReason(id: 'number'), ScamReason(id: 'link')]);
  return e;
}

FakeEngine _bank() => engineWith(
  [
    msg(1, 'Rs.1,240.00 debited from A/c XX4821 to City Power.', time: at(5, 9, 2), chip: Chip.transactions),
    msg(2, 'Refund of Rs.799.00 from BlueKart credited to A/c XX4821.', time: at(6, 11, 18), chip: Chip.transactions),
    msg(3, 'Rs.2,450.00 debited from A/c XX4821 on 08/01/27 to Blue Lotus Cafe by UPI. Ref 700812450913. Avl Bal Rs.46,210.00', time: at(8, 13, 12), chip: Chip.transactions),
  ],
  info: chat(title: 'Northway Bank', address: 'VM-NRWYBK-S', kind: SenderKind.letters, canReply: false),
);

final _boards = <String, FakeEngine Function()>{
  'chat': () => engineWith(meeraChat(), info: chat(draft: 'Okay, eat well')),
  'chat_same_sim': () => engineWith(meeraChat(), info: chat(draft: 'Okay, eat well', sub: 1)),
  'chat_otp': () => engineWith(
    [msg(1, '482913 is your OTP to pay Rs.1,299 at BlueKart. Valid for 10 minutes. Do not share it with anyone.', time: at(8, 18, 38), otp: '482913', otpFor: '₹1,299 at BlueKart', chip: Chip.otp)],
    info: chat(title: 'VM-BLUKRT-S', address: 'VM-BLUKRT-S', kind: SenderKind.letters, canReply: false),
  ),
  'chat_bank': _bank,
  'chat_delivery': () => engineWith(
    [
      msg(1, 'Your parcel SW00098811 reached the city hub.', time: at(8, 6, 20), chip: Chip.delivery),
      msg(2, 'Out for delivery today before 8 PM. Code 7314. Pay Rs.349 in cash.', time: at(8, 14, 10), chip: Chip.delivery),
    ],
    info: chat(title: 'VM-SWFTEX-S', address: 'VM-SWFTEX-S', kind: SenderKind.letters, canReply: false),
  ),
  'chat_scam': () => _why(engineWith(
    [msg(1, 'SwiftEx: delivery failed. Pay Rs.25 to reschedule: http://swiftex-help.example.net', time: at(8, 11, 42), sim: 2, scam: true)],
    info: chat(title: '+91 90000 00113', address: '+91 90000 00113', last: 2, isContact: false),
  )),
  'chat_group': () => engineWith(
    [
      msg(1, 'I will drive', time: at(8, 12, 40), sender: 'Ravi Kumar'),
      msg(2, 'Who has a tent?', time: at(8, 12, 52), sender: 'Sunil'),
    ],
    info: chat(title: 'Weekend trek', kind: SenderKind.group, members: ['Ravi Kumar', 'Sunil', 'Asha'], sub: 1, draft: 'I can bring the tent'),
  ),
  'send_states': () => engineWith([
    msg(1, 'Did you eat something?', time: at(8, 13, 47), mine: true, state: MessageState.sending),
    msg(2, 'Tell me once you reach', time: at(8, 13, 48), mine: true),
    msg(3, 'Which platform?', time: at(8, 13, 50), mine: true, state: MessageState.delivered),
    msg(4, 'Are you home?', time: at(8, 13, 52), mine: true, state: MessageState.notDelivered),
    msg(5, 'Call me', time: at(8, 13, 53), mine: true, state: MessageState.failed, errorId: 'E-24'),
    msg(6, 'Hello?', time: at(8, 13, 54), mine: true, state: MessageState.failed, errorId: 'E-14'),
    msg(7, 'Reaching soon', time: at(8, 13, 55), mine: true, state: MessageState.notConfirmed),
    msg(8, 'Okay, eat well', time: at(8, 13, 56), mine: true, state: MessageState.queued, sendAt: at(9, 9)),
  ]),
  'picture_states': () => engineWith(
    [
      msg(1, '', picture: PictureState.waiting, pictureBytes: 180 * 1024, expires: at(10, 9)),
      msg(2, '', picture: PictureState.failed),
      msg(3, '', picture: PictureState.expired),
    ],
    info: chat(title: '+91 90000 00127', address: '+91 90000 00127', last: 2),
  ),
  'error_pattern': () => engineWith(
    [msg(1, 'On my way', mine: true, state: MessageState.failed, errorId: 'E-15')],
    info: chat(simError: 'E-12', sub: null),
    sims: [],
  ),
  'send_delay': () => engineWith([
    msg(1, 'Yes, had lunch before leaving', time: at(8, 18, 32), sim: null),
    msg(2, 'Okay, eat well', time: at(8, 18, 40), mine: true, state: MessageState.queued, sendAt: boardNow.millisecondsSinceEpoch + 4000),
  ]),
  'compose_counter': () {
    final e = engineWith(
      [msg(1, 'Yes, had lunch before leaving', time: at(8, 18, 32), sim: null)],
      info: chat(
        draft: 'I will reach the station by seven, then take an auto home. Keep the dal warm, and ask Ravi if he found the address. I also have the tickets for Mysuru, so no need to book again',
      ),
    );
    when(() => e.send.count(any())).thenAnswer((_) async => PartCount(parts: 2, left: 131, unicode: false));
    return e;
  },
};

Future<void> _golden(WidgetTester t, String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));

/// What the money and parcel features say over their texts.
final _lines = <String, List<Override>>{
  'chat_bank': [
    for (final (id, amount, incoming, merchant, status) in [
      (1, 124000, false, 'City Power', MoneyStatus.paid),
      (2, 79900, true, 'BlueKart', MoneyStatus.refund),
      (3, 245000, false, 'Blue Lotus Cafe', MoneyStatus.paid),
    ])
      moneyLabelProvider(id).overrideWith(
        (ref) => MoneyLabel(id: id, amount: amount, currency: 'INR', incoming: incoming, merchant: merchant, ending: '4821', status: status),
      ),
  ],
  'chat_delivery': [
    for (final (id, status) in [(1, 'In transit'), (2, 'Out for delivery')])
      parcelLineProvider(id).overrideWith((ref) => ParcelsLine(parcelId: 1, statusText: status, title: 'Desk lamp', atMs: at(8, 6, 20))),
  ],
};

void main() {
  setUpAll(loadChatFonts);

  for (final b in Brightness.values) {
    for (final board in _boards.entries) {
      testWidgets('${board.key} ${b.name}', (t) async {
        usePhone(t);
        await pumpChat(t, board.value(), brightness: b, overrides: _lines[board.key] ?? const []);
        if (const {'chat', 'chat_same_sim', 'chat_group', 'compose_counter'}.contains(board.key)) await typeDraft(t);
        await _golden(t, '${board.key}.${b.name}');
      });
    }

    for (final (name, on) in [('chat_menu', false), ('chat_menu_on', true)]) {
      testWidgets('$name ${b.name}', (t) async {
        usePhone(t);
        final info = chat(draft: 'Okay, eat well', isContact: false)
          ..pinned = on
          ..mutedUntilMs = on ? -1 : 0;
        await pumpChat(t, engineWith(meeraChat(), info: info), brightness: b);
        await typeDraft(t);
        await t.tap(find.bySemanticsLabel('More'));
        await t.pumpAndSettle();
        await _golden(t, '$name.${b.name}');
      });
    }

    testWidgets('draft_chat ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(
        t,
        engineWith(
          [
            msg(1, 'I will drive', time: at(8, 13, 5), sender: 'Ravi Kumar'),
            msg(2, 'Who is bringing food?', time: at(8, 13, 12), sender: 'Asha Verma'),
          ],
          info: chat(title: 'Weekend trek', kind: SenderKind.group, members: ['Ravi Kumar', 'Sunil', 'Asha'], sub: 1, draft: 'I can bring the tent', draftMs: at(8, 18, 36)),
          sims: [twoSims.first],
        ),
        brightness: b,
      );
      await _golden(t, 'draft_chat.${b.name}');
    });

    testWidgets('large_chat ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith(meeraChat().sublist(3, 6), info: chat(draft: 'Okay, eat well', last: 2)), brightness: b, textScale: 1.5);
      await typeDraft(t);
      await _golden(t, 'large_chat.${b.name}');
    });

    testWidgets('sim_sheet ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith(meeraChat(), info: chat(draft: 'Okay, eat well')), brightness: b);
      await typeDraft(t);
      await t.tap(find.text('SIM 2'));
      await t.pumpAndSettle();
      await _golden(t, 'sim_sheet.${b.name}');
    });

    testWidgets('sim_sheet_no_number ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(
        t,
        engineWith(meeraChat(), info: chat(draft: 'Okay, eat well'), sims: [twoSims.first, Sim(subId: 2, slot: 2, label: 'SIM 2')]),
        brightness: b,
      );
      await typeDraft(t);
      await t.tap(find.text('SIM 2'));
      await t.pumpAndSettle();
      await _golden(t, 'sim_sheet_no_number.${b.name}');
    });

    testWidgets('share_contact ${b.name}', (t) async {
      usePhone(t);
      final e = engineWith(meeraChat(), info: chat(draft: 'Okay, eat well'));
      when(() => e.compose.pickContact()).thenAnswer(
        (_) async => ComposeContact(
          uri: 'content://contact/7',
          name: 'Ravi Kumar',
          numbers: [ComposeNumber(number: '+91 90000 00131', label: 'Mobile'), ComposeNumber(number: '080 4000 0101', label: 'Work')],
        ),
      );
      await pumpChat(t, e, brightness: b);
      await t.tap(find.bySemanticsLabel('Attach'));
      await t.pumpAndSettle();
      await t.tap(find.text('Contact'));
      await t.pumpAndSettle();
      await _golden(t, 'share_contact.${b.name}');
    });

    for (final (name, label) in [('message_menu', null), ('message_info', 'Message info'), ('select_text', 'Copy a part')]) {
      testWidgets('$name ${b.name}', (t) async {
        usePhone(t);
        await pumpChat(t, engineWith(meeraChat(), info: chat(draft: 'Okay, eat well')), brightness: b);
        await typeDraft(t);
        await t.longPress(find.textContaining('Reached! Call'));
        await t.pumpAndSettle();
        if (label != null) {
          await t.tap(find.text(label));
          await t.pumpAndSettle();
        }
        if (name == 'select_text') {
          await t.tapAt(t.getCenter(find.byType(TextField)));
          final field = t.widget<TextField>(find.byType(TextField));
          await t.showKeyboard(find.byType(TextField));
          field.controller!.selection = const TextSelection(baseOffset: 9, extentOffset: 17);
          await t.pump();
        }
        await _golden(t, '$name.${b.name}');
      });
    }

    testWidgets('link_confirm ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, _boards['chat_scam']!(), brightness: b);
      await t.tapOnText(find.textRange.ofSubstring('http://swiftex-help.example.net'));
      await t.pumpAndSettle();
      await _golden(t, 'link_confirm.${b.name}');
    });

  }

  testWidgets('chat_black', (t) async {
    usePhone(t);
    await pumpChat(t, _boards['chat']!(), brightness: Brightness.dark, black: true);
    await typeDraft(t);
    await _golden(t, 'chat_black');
  });

  for (final width in [320.0, 360.0]) {
    for (final name in ['chat', 'compose_counter', 'send_states', 'error_pattern', 'chat_otp', 'picture_states']) {
      testWidgets('$name at font 2.0, $width wide, keyboard up', (t) async {
        usePhone(t, width: width, height: 640, keyboard: 280);
        await pumpChat(t, _boards[name]!(), textScale: 2);
        expect(t.takeException(), isNull);
        final field = find.byType(TextField);
        if (field.evaluate().isNotEmpty) {
          expect(t.getRect(find.bySemanticsLabel(RegExp(r'^(Send$|Microphone)'))).bottom, lessThanOrEqualTo(640 - 280));
        }
      });
    }
  }
}
