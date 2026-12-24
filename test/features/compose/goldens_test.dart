import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' hide ChatPage;
import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/features/chat/chat_page.dart';
import 'package:messages/features/compose/schedule_sheet.dart';
import 'package:messages/features/compose/scheduled_page.dart';

import '../chat/support.dart';

List<MessageRow> _rows() => [
  msg(1, 'Did you eat something?', time: at(8, 13, 48), mine: true, state: MessageState.delivered),
  msg(2, 'Yes, had lunch before leaving', time: at(8, 18, 32)),
];

ComposeScheduled _later({String? error}) => ComposeScheduled(
  colorSeed: 0,
  id: 1,
  chatId: 1,
  title: 'Meera',
  text: 'Happy birthday!',
  atMs: at(9, 9),
  subId: 1,
  simSlot: 1,
  errorId: error,
  missed: false,
);

FakeEngine _engine() {
  final e = engineWith(_rows());
  registerFallbackValue(SearchQuery(text: '', unread: false, starred: false, hasLink: false, hasAttachment: false));
  return e;
}

Future<void> _golden(WidgetTester t, String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));

Future<void> _attach(WidgetTester t, FakeEngine e, ComposePick pick) async {
  when(() => e.compose.pick(any(), any())).thenAnswer((_) async => pick);
  await t.tap(find.bySemanticsLabel('Attach'));
  await t.pumpAndSettle();
  await t.tap(find.text('File'));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadChatFonts);

  for (final b in Brightness.values) {
    testWidgets('attach sheet ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, _engine(), brightness: b);
      await t.tap(find.bySemanticsLabel('Attach'));
      await t.pumpAndSettle();
      await _golden(t, 'attach_sheet.${b.name}');
    });

    testWidgets('attached and too big ${b.name}', (t) async {
      usePhone(t);
      final e = _engine();
      await pumpChat(t, e, brightness: b);
      await _attach(t, e, ComposePick(files: [ComposeFile(path: '/none/a.pdf', mime: 'application/pdf', name: 'ticket.pdf', bytes: 212 * 1024)]));
      await _golden(t, 'compose_mms.${b.name}');
      await _attach(t, e, ComposePick(files: [], errorId: 'E-43', args: ['300 KB']));
      expect(find.text('File too big. Your network allows up to 300 KB.'), findsOneWidget);
      await _golden(t, 'compose_too_big.${b.name}');
    });

    testWidgets('schedule sheet ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, _engine(), brightness: b);
      final context = t.element(find.byType(TextField));
      showScheduleSheet(context, text: 'Okay, eat well', to: 'To Meera, from SIM 2', now: () => boardNow, h24: false, exactAllowed: true, allowAlarms: () {});
      await t.pumpAndSettle();
      await _golden(t, 'schedule_sheet.${b.name}');
    });

    testWidgets('scheduled ${b.name}', (t) async {
      usePhone(t);
      final e = _engine();
      when(() => e.compose.scheduled(any())).thenAnswer((_) async => [_later()]);
      await pumpChat(t, e, page: ScheduledPage(now: () => boardNow), brightness: b);
      await _golden(t, 'scheduled.${b.name}');
      await t.longPress(find.text('Happy birthday!'));
      await t.pumpAndSettle();
      await _golden(t, 'scheduled_menu.${b.name}');
    });

    testWidgets('scheduled empty ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, _engine(), page: ScheduledPage(now: () => boardNow), brightness: b);
      await _golden(t, 'scheduled_empty.${b.name}');
    });

    testWidgets('scheduled row in the chat ${b.name}', (t) async {
      usePhone(t);
      final e = _engine();
      when(() => e.compose.scheduled(any())).thenAnswer((_) async => [_later()]);
      await pumpChat(t, e, brightness: b);
      await t.pumpAndSettle();
      expect(find.text('Happy birthday!'), findsOneWidget);
      await _golden(t, 'chat_scheduled.${b.name}');
    });

    testWidgets('menu, selecting and details ${b.name}', (t) async {
      usePhone(t);
      await pumpChat(t, _engine(), brightness: b);
      await t.longPress(find.text('Yes, had lunch before leaving'));
      await t.pumpAndSettle();
      await _golden(t, 'message_menu.${b.name}');
      await t.ensureVisible(find.text('Select more messages'));
      await t.tap(find.text('Select more messages'));
      await t.pumpAndSettle();
      await t.tap(find.text('Did you eat something?'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await _golden(t, 'select_messages.${b.name}');
      await t.tap(find.bySemanticsLabel('Stop selecting'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('More'));
      await t.pumpAndSettle();
      await _golden(t, 'chat_menu.${b.name}');
      await t.tap(find.text('Chat details'));
      await t.pumpAndSettle();
      await _golden(t, 'chat_details.${b.name}');
    });
  }

  for (final b in Brightness.values) {
    testWidgets('search, media, move, why, recording ${b.name}', (t) async {
      usePhone(t);
      final e = _engine();
      final from = SenderEntry(chatId: 1, senderKey: 'm', title: 'Meera', kind: SenderKind.number, colorSeed: 1, isContact: true, address: '+91 90000 00156', count: 1);
      when(() => e.thread.search(any(), any(), any())).thenAnswer(
        (i) async => FoundPage(
          rows: (i.positionalArguments[0] as SearchQuery).hasLink
              ? [Found(message: msg(3, 'Tickets: https://example.net/t/42', time: at(8, 12)), from: from)]
              : [Found(message: _rows().last, from: from)],
          total: 1,
        ),
      );
      await pumpChat(t, e, brightness: b);
      Future<void> menu(String item) async {
        await t.tap(find.bySemanticsLabel('More'));
        await t.pumpAndSettle();
        await t.tap(find.text(item));
        await t.pumpAndSettle();
      }

      await menu('Search in chat');
      await t.enterText(find.byType(TextField), 'lunch');
      await t.pumpAndSettle();
      expect(find.text('1 of 1 in this chat'), findsOneWidget);
      await _golden(t, 'chat_search.${b.name}');
      await t.tap(find.bySemanticsLabel('Close search'));
      await t.pumpAndSettle();
      await menu('Move to');
      await _golden(t, 'move_to.${b.name}');
      await t.tapAt(const Offset(10, 60));
      await t.pumpAndSettle();
      // The menu is still open behind the sheet.
      await t.tap(find.text('Media and links'));
      await t.pumpAndSettle();
      await t.tap(find.text('Links'));
      await t.pumpAndSettle();
      await _golden(t, 'media_links.${b.name}');
    });

    testWidgets('a recording to listen to takes the composer\'s place ${b.name}', (t) async {
      usePhone(t);
      final e = _engine();
      when(() => e.compose.startRecording(any())).thenAnswer((_) async => true);
      when(() => e.compose.stopRecording(any())).thenAnswer((_) async => ComposeFile(path: '/none/v.amr', mime: 'audio/amr', name: 'v.amr', bytes: 65536));
      await pumpChat(t, e, brightness: b);
      final hold = await t.startGesture(t.getCenter(find.bySemanticsLabel(RegExp('Dictate|voice|microphone', caseSensitive: false))));
      await t.pump(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 1300));
      await hold.up();
      await t.pumpAndSettle();
      expect(find.text('Discard'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await _golden(t, 'record_review.${b.name}');
    });

    testWidgets('why and recording ${b.name}', (t) async {
      usePhone(t);
      final e = engineWith(
        [msg(1, 'SwiftEx: delivery failed. Pay Rs.25 to reschedule: http://swiftex-help.example.net', time: at(8, 11, 42), scam: true)],
        info: chat(title: '+91 90000 00113', address: '+91 90000 00113', isContact: false),
      );
      when(() => e.thread.scamReasons(any())).thenAnswer(
        (_) async => [ScamReason(id: 'number'), ScamReason(id: 'link'), ScamReason(id: 'pressure', quote: '"delivery failed", "reschedule"')],
      );
      when(() => e.compose.startRecording(any())).thenAnswer((_) async => true);
      when(() => e.compose.stopRecording(any())).thenAnswer((_) async => null);
      await pumpChat(t, e, brightness: b);
      await t.tap(find.text('Why'));
      await t.pumpAndSettle();
      await _golden(t, 'scam_why.${b.name}');
      await t.tapAt(const Offset(10, 60));
      await t.pumpAndSettle();
      final hold = await t.startGesture(t.getCenter(find.bySemanticsLabel(RegExp('Dictate|voice|microphone', caseSensitive: false))));
      await t.pump(const Duration(milliseconds: 700));
      await t.pump(const Duration(milliseconds: 300));
      await _golden(t, 'recording.${b.name}');
      await hold.up();
      await t.pumpAndSettle();
      // The microphone stays under the finger, so letting go is heard.
      verify(() => e.compose.stopRecording(true)).called(1);
      expect(find.text('Let go to stop'), findsNothing);
    });
  }

  testWidgets('a share fills the composer and brings its files', (t) async {
    usePhone(t);
    final e = _engine();
    when(() => e.compose.takeShared(any())).thenAnswer((_) async => ComposePick(files: [ComposeFile(path: '/none/a.pdf', mime: 'application/pdf', name: 'ticket.pdf', bytes: 1024)]));
    await pumpChat(t, e, page: const ChatPage(chatId: 1, text: 'look at this'));
    expect(find.text('look at this'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove ticket.pdf'), findsOneWidget);
  });
}
