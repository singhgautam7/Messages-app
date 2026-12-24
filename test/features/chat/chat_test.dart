import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' hide ChatPage;
import 'package:messages/core/motion/motion.dart';
import 'package:messages/features/chat/chat_page.dart';

import 'support.dart';

final _ok = Result(ok: true, id: 100);

void _sends(FakeEngine e, {Future<Result>? answer}) {
  when(() => e.send.send(any(), any(), any(), any())).thenAnswer((_) => answer ?? Future.value(_ok));
  when(() => e.send.lockSim(any(), any())).thenAnswer((i) async => SimChoice(subId: i.positionalArguments[1] as int?, locked: true, ask: false));
}

final _field = find.byType(TextField);
Finder get _sendButton => find.bySemanticsLabel('Send');

Future<void> _type(WidgetTester t, String s) async {
  await t.enterText(_field, s);
  await t.pump();
}

String _text(WidgetTester t) => t.widget<TextField>(_field).controller!.text;

/// Lets the snackbar and other timers run out.
Future<void> _done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(loadChatFonts);

  group('sending', () {
    testWidgets('a double tap sends once, and the bubble is there at once', (t) async {
      usePhone(t);
      final answer = Completer<Result>();
      final e = engineWith([msg(1, 'Hi')]);
      _sends(e, answer: answer.future);
      await pumpChat(t, e);
      await _type(t, 'On my way');
      await t.tap(_sendButton);
      await t.tap(_sendButton);
      // One frame to build it, one to show it.
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(find.text('On my way'), findsOneWidget);
      expect(find.text('Sending'), findsOneWidget);
      expect(_text(t), '');
      // A second message typed while the first is in flight waits for it.
      await _type(t, 'x');
      await t.tap(_sendButton);
      expect(_text(t), 'x');
      answer.complete(_ok);
      await settleChat(t);
      verify(() => e.send.send(any(), 1, 'On my way', 2)).called(1);
      await _done(t);
    });

    testWidgets('each tap has its own clientId', (t) async {
      usePhone(t);
      final e = engineWith([]);
      _sends(e);
      await pumpChat(t, e);
      for (final s in ['a', 'b']) {
        await _type(t, s);
        await t.tap(_sendButton);
        await settleChat(t);
      }
      final ids = verify(() => e.send.send(captureAny(), any(), any(), any())).captured;
      expect(ids.toSet(), hasLength(2));
      await _done(t);
    });

    testWidgets('a refused send gives the text back and says why', (t) async {
      usePhone(t);
      final e = engineWith([]);
      _sends(e, answer: Future.value(Result(ok: false, errorId: 'E-12')));
      await pumpChat(t, e);
      await _type(t, 'Keep me');
      await t.tap(_sendButton);
      await settleChat(t);
      expect(_text(t), 'Keep me');
      expect(find.text('No SIM. You can read messages but not send.'), findsOneWidget);
      await _done(t);
    });

    testWidgets('cancel in the delay brings the text back', (t) async {
      usePhone(t);
      final queued = msg(100, 'Okay, eat well', mine: true, state: MessageState.queued, sendAt: boardNow.millisecondsSinceEpoch + 5000, time: boardNow.millisecondsSinceEpoch);
      final e = engineWith([queued]);
      when(() => e.send.cancel(any())).thenAnswer((_) async => Result(ok: true));
      await pumpChat(t, e);
      expect(find.text('Sending in 5 seconds'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await settleChat(t);
      verify(() => e.send.cancel(100)).called(1);
      expect(_text(t), 'Okay, eat well');
      expect(find.text('Sending in 5 seconds'), findsNothing);
      await _done(t);
    });

    testWidgets('a send that fails after leaving is kept as the draft', (t) async {
      usePhone(t);
      final answer = Completer<Result>();
      final e = engineWith([]);
      _sends(e, answer: answer.future);
      await pumpChat(t, e);
      await _type(t, 'Do not lose me');
      await t.tap(_sendButton);
      await t.pumpWidget(const SizedBox());
      answer.complete(Result(ok: false, errorId: 'E-33'));
      await t.pump();
      verify(() => e.thread.saveDraft(1, 'Do not lose me')).called(1);
      await _done(t);
    });

    for (final (errorId, state, button, warning) in [
      ('E-34', MessageState.failed, 'Retry', 'The other person may see part of it twice.'),
      ('E-35', MessageState.notConfirmed, 'Send again', 'The other person may get it twice.'),
    ]) {
      testWidgets('retry warns of a duplicate for $errorId', (t) async {
        usePhone(t);
        final e = engineWith([msg(5, 'Hello', mine: true, state: state, errorId: errorId)]);
        when(() => e.send.retry(any(), any())).thenAnswer((_) async => Result(ok: true));
        await pumpChat(t, e);
        await t.tap(find.text(button));
        await t.pumpAndSettle();
        expect(find.text(warning), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        verifyNever(() => e.send.retry(any(), any()));
        await t.tap(find.text(button));
        await t.pumpAndSettle();
        await t.tap(find.text('Send again').last);
        await t.pumpAndSettle();
        verify(() => e.send.retry(5, 1)).called(1);
        await _done(t);
      });
    }

    testWidgets('other failures retry at once, from the bubble or the sheet', (t) async {
      usePhone(t);
      final e = engineWith([msg(5, 'Hello', mine: true, state: MessageState.failed, errorId: 'E-24')]);
      when(() => e.send.retry(any(), any())).thenAnswer((_) async => Result(ok: true));
      when(() => e.send.deleteUnsent(any())).thenAnswer((_) async => Result(ok: true));
      await pumpChat(t, e);
      await t.tap(find.text('Retry'));
      await settleChat(t);
      await t.longPress(find.text('Hello'));
      await t.pumpAndSettle();
      await t.tap(find.text('Retry').last);
      await t.pumpAndSettle();
      verify(() => e.send.retry(5, 1)).called(2);
      await t.longPress(find.text('Hello'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete message'));
      await t.pumpAndSettle();
      verify(() => e.send.deleteUnsent(5)).called(1);
      await _done(t);
    });

    testWidgets('Enter sends only when the setting says so', (t) async {
      usePhone(t);
      final e = engineWith([]);
      _sends(e);
      await pumpChat(t, e, prefs: {'send.enterSends': true});
      await _type(t, 'hi');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await settleChat(t);
      verify(() => e.send.send(any(), any(), 'hi', 2)).called(1);
      await _done(t);
    });

    testWidgets('the counter follows its setting', (t) async {
      for (final (setting, parts, left, shown) in [
        ('near', 1, 150, null),
        ('near', 1, 12, '12 left'),
        ('near', 2, 131, '131 left'),
        ('always', 1, 150, '150 left'),
        ('never', 2, 131, null),
      ]) {
        usePhone(t);
        final e = engineWith([]);
        when(() => e.send.count(any())).thenAnswer((_) async => PartCount(parts: parts, left: left, unicode: false));
        await _done(t);
        await pumpChat(t, e, prefs: {'send.counter': setting});
        await _type(t, 'words');
        await settleChat(t);
        expect(find.textContaining(' left'), shown == null ? findsNothing : findsOneWidget, reason: '$setting $parts $left');
        expect(find.text('$parts SMS'), shown != null && parts > 1 ? findsOneWidget : findsNothing, reason: '$setting $parts $left');
        if (shown != null) expect(find.text(shown), findsOneWidget);
      }
      await _done(t);
    });
  });

  group('draft', () {
    testWidgets('text from a link goes below the draft', (t) async {
      final e = engineWith([], info: chat(draft: 'Half a thought'));
      await pumpChat(t, e, page: const ChatPage(chatId: 1, text: 'On my way'));
      expect(t.widget<EditableText>(find.byType(EditableText)).controller.text, 'Half a thought\nOn my way');
      verifyNever(() => e.send.send(any(), any(), any(), any()));
    });

    testWidgets('is restored, saved 500 ms after typing stops, on pause and on leaving', (t) async {
      usePhone(t);
      final e = engineWith([], info: chat(draft: 'Half a thought'));
      await pumpChat(t, e);
      expect(_text(t), 'Half a thought');
      await _type(t, 'Half a thought more');
      await t.pump(const Duration(milliseconds: 400));
      verifyNever(() => e.thread.saveDraft(any(), any()));
      await t.pump(const Duration(milliseconds: 150));
      verify(() => e.thread.saveDraft(1, 'Half a thought more')).called(1);

      await _type(t, 'paused');
      void go(List<AppLifecycleState> states) => states.forEach(t.binding.handleAppLifecycleStateChanged);
      go([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      verify(() => e.thread.saveDraft(1, 'paused')).called(1);
      go([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);

      await _type(t, 'leaving');
      await t.pumpWidget(const SizedBox());
      verify(() => e.thread.saveDraft(1, 'leaving')).called(1);
      await _done(t);
    });

    testWidgets('is not overwritten when the page never loaded it', (t) async {
      usePhone(t);
      final e = engineWith([]);
      when(() => e.thread.info(any())).thenAnswer((_) => Completer<ChatInfo?>().future);
      await pumpChat(t, e);
      await _done(t);
      verifyNever(() => e.thread.saveDraft(any(), any()));
    });

    testWidgets('survives rotation', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([]));
      await _type(t, 'still here');
      t.view.physicalSize = const Size(1560, 720);
      await settleChat(t);
      expect(_text(t), 'still here');
      expect(t.takeException(), isNull);
      await _done(t);
    });
  });

  group('sim', () {
    testWidgets('missing locked SIM: banner, and each send asks', (t) async {
      usePhone(t);
      final e = engineWith([], info: chat(sub: null, locked: true, simError: 'E-17'), sims: [twoSims.first]);
      _sends(e);
      await pumpChat(t, e);
      expect(find.text("This chat is set to use SIM 2, which isn't available."), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await _type(t, 'hi');
        await t.tap(_sendButton);
        await t.pumpAndSettle();
        expect(find.text('Send from'), findsOneWidget);
        await t.tap(find.text('SIM 1').last);
        await t.pumpAndSettle();
      }
      verify(() => e.send.send(any(), 1, 'hi', 1)).called(2);
      await _done(t);
    });

    testWidgets('no SIM: banner, no SIM line, nothing is sent', (t) async {
      usePhone(t);
      final e = engineWith([], info: chat(sub: null, simError: 'E-12'), sims: []);
      await pumpChat(t, e);
      expect(find.text('No SIM. You can read messages but not send.'), findsOneWidget);
      expect(find.textContaining('sending from'), findsNothing);
      await _type(t, 'hi');
      await t.tap(_sendButton);
      await settleChat(t);
      verifyNever(() => e.send.send(any(), any(), any(), any()));
      expect(_text(t), 'hi');
      await t.tap(find.text('SIM settings'));
      verify(() => e.system.openPage(SystemPage.sim, null)).called(1);
      await _done(t);
    });

    testWidgets('no SIM: the card can be closed, and is back when a chat is opened again', (t) async {
      const card = 'No SIM. You can read messages but not send.';
      usePhone(t);
      final e = engineWith([msg(1, 'hello')], info: chat(sub: null, simError: 'E-12'), sims: []);
      await pumpChat(t, e);
      await t.tap(find.byIcon(Icons.close_rounded));
      await settleChat(t);
      expect(find.text(card), findsNothing);
      await _done(t);
      await pumpChat(t, e);
      expect(find.text(card), findsOneWidget);
      await _done(t);
    });

    testWidgets('the newest message rests 12 dp above the field', (t) async {
      usePhone(t);
      final e = engineWith([for (var i = 1; i < 30; i++) msg(i, 'text $i')]);
      await pumpChat(t, e);
      final scroll = t.state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first).position;
      expect(scroll.pixels, scroll.minScrollExtent);
      final list = t.getRect(find.byType(CustomScrollView)).bottom;
      double lowest() => [for (final r in t.renderObjectList<RenderBox>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(MsgAnimatedListItem)))) r.localToGlobal(r.size.bottomLeft(Offset.zero)).dy].reduce((a, b) => a > b ? a : b);
      expect(list - lowest(), closeTo(12, 0.5));
      await _done(t);
    });

    testWidgets('ask each time: the sheet comes first, and dismissing it keeps the text', (t) async {
      usePhone(t);
      final e = engineWith([], info: chat(sub: null, ask: true, last: null));
      _sends(e);
      await pumpChat(t, e);
      expect(find.text('Choose SIM'), findsOneWidget);
      await _type(t, 'hi');
      await t.tap(_sendButton);
      await t.pumpAndSettle();
      await t.tapAt(const Offset(180, 60));
      await t.pumpAndSettle();
      expect(_text(t), 'hi');
      verifyNever(() => e.send.send(any(), any(), any(), any()));
      await t.tap(_sendButton);
      await t.pumpAndSettle();
      await t.tap(find.text('SIM 2').last);
      await t.pumpAndSettle();
      verify(() => e.send.send(any(), 1, 'hi', 2)).called(1);
      // The pill shows a real SIM from then on.
      expect(find.text('Choose SIM'), findsNothing);
      await _done(t);
    });

    testWidgets('always use this SIM here locks and unlocks', (t) async {
      usePhone(t);
      final e = engineWith([]);
      _sends(e);
      await pumpChat(t, e);
      await t.tap(find.text('SIM 2'));
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      verify(() => e.send.lockSim(1, 2)).called(1);
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      verify(() => e.send.lockSim(1, null)).called(1);
      await _done(t);
    });

    testWidgets('one SIM: no SIM line', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([], info: chat(sub: 1), sims: [twoSims.first]));
      expect(find.textContaining('ending from'), findsNothing);
      await _done(t);
    });

    testWidgets('role lost: says so and does not send', (t) async {
      usePhone(t);
      final e = engineWith([]);
      e.status.isDefault = false;
      when(() => e.system.requestRole()).thenAnswer((_) async => false);
      await pumpChat(t, e);
      expect(find.text('Messages is no longer your SMS app. Nothing is sent or received here.'), findsOneWidget);
      await _type(t, 'hi');
      await t.tap(_sendButton);
      await settleChat(t);
      verifyNever(() => e.send.send(any(), any(), any(), any()));
      await t.tap(find.text('Set as default'));
      verify(() => e.system.requestRole()).called(1);
      await _done(t);
    });
  });

  group('kinds of chat', () {
    testWidgets('a letter sender has no composer', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([msg(1, 'Sale')], info: chat(title: 'VM-BLUKRT-S', address: 'VM-BLUKRT-S', kind: SenderKind.letters, canReply: false)));
      expect(find.text("You can't reply to this sender."), findsOneWidget);
      expect(_field, findsNothing);
      expect(find.bySemanticsLabel('Call'), findsNothing);
      await _done(t);
    });

    testWidgets('a group names who wrote, once per run', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith(
        [
          msg(1, 'one', sender: 'Sunil', time: at(8, 12)),
          msg(2, 'two', sender: 'Sunil', time: at(8, 12)),
          msg(3, 'three', sender: 'Asha', time: at(8, 12)),
        ],
        info: chat(title: 'Trek', kind: SenderKind.group, members: ['Sunil', 'Asha']),
      ));
      expect(find.text('Sunil'), findsOneWidget);
      expect(find.text('Asha'), findsOneWidget);
      expect(find.text('3 people'), findsOneWidget);
      expect(find.text('Group MMS, sending from'), findsOneWidget);
      await _done(t);
    });
  });

  group('list', () {
    /// 200 messages, paged 40 at a time by id cursors.
    FakeEngine paged(List<Completer<void>> gates) {
      MessageRow row(int id) => msg(id, 'message $id', time: at(1, 0) + id * 60000);
      final e = engineWith([]);
      ThreadPage page(int lo, int hi) => ThreadPage(
        rows: [for (var i = hi; i >= lo; i--) row(i)],
        olderCursor: lo > 1 ? 'o$lo' : null,
        newerCursor: hi < 200 ? 'n$hi' : null,
      );
      when(() => e.thread.page(any(), any(), any(), any())).thenAnswer((i) async {
        final around = i.positionalArguments[1] as int?;
        final cursor = i.positionalArguments[2] as String?;
        if (cursor == null) return around == null ? page(161, 200) : page(around - 20, around + 19);
        final gate = Completer<void>();
        gates.add(gate);
        await gate.future;
        final at = int.parse(cursor.substring(1));
        return cursor.startsWith('o') ? page((at - 40).clamp(1, 200), at - 1) : page(at + 1, (at + 40).clamp(1, 200));
      });
      return e;
    }

    List<int> visible(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.textContaining('message '))) int.parse((w.textSpan?.toPlainText() ?? w.data!).split(' ').last),
    ];

    testWidgets('pages older rows without moving or repeating any', (t) async {
      usePhone(t);
      final gates = <Completer<void>>[];
      await pumpChat(t, paged(gates));
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      scroll.jumpTo(scroll.maxScrollExtent - 100);
      await t.pump();
      expect(gates, hasLength(1));
      final probe = find.textContaining('message ${visible(t).reduce((a, b) => a < b ? a : b) + 4}', findRichText: true);
      final before = t.getTopLeft(probe);
      gates.single.complete();
      await settleChat(t);
      expect(t.getTopLeft(probe), before);
      scroll.jumpTo(scroll.pixels + 600);
      await t.pump();
      final ids = visible(t);
      expect(ids.toSet().length, ids.length);
      expect(ids.any((i) => i < 161), isTrue);
      await _done(t);
    });

    testWidgets('opens at a message, highlights it, and pages both ways', (t) async {
      usePhone(t);
      final gates = <Completer<void>>[];
      await pumpChat(t, paged(gates), page: const ChatPage(chatId: 1, messageId: 100), level: MotionLevel.expressive, settle: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      final target = find.textContaining('message 100', findRichText: true);
      // Centred in the list.
      final list = t.getRect(find.byType(CustomScrollView));
      expect(t.getCenter(target).dy, closeTo(list.center.dy, 60));
      AnimatedContainer box() => t.widget(find.byKey(const ValueKey('highlight')));
      double alpha() => (box().decoration! as BoxDecoration).color!.a;
      expect(alpha(), greaterThan(0));
      expect(box().duration, const Duration(milliseconds: 150));
      await t.pump(const Duration(seconds: 2));
      expect(alpha(), 0);
      expect(box().duration, const Duration(milliseconds: 300));

      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      scroll.jumpTo(scroll.minScrollExtent + 100);
      await t.pump();
      expect(gates, hasLength(1));
      final probe = find.textContaining('message ${visible(t).reduce((a, b) => a > b ? a : b) - 3}', findRichText: true);
      final before = t.getTopLeft(probe);
      gates.first.complete();
      await t.pump();
      await t.pump();
      expect(t.getTopLeft(probe), before);
      scroll.jumpTo(scroll.pixels - 500);
      await t.pump();
      final ids = visible(t);
      expect(ids.toSet().length, ids.length);
      expect(ids.any((i) => i > 119), isTrue);
      await _done(t);
    });

    testWidgets('a new message while scrolled up offers a jump and keeps the place', (t) async {
      usePhone(t);
      final rows = [for (var i = 1; i <= 40; i++) msg(i, 'message $i', time: at(1, 0) + i * 60000)];
      final e = engineWith(rows);
      await pumpChat(t, e);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      scroll.jumpTo(600);
      await t.pump();
      final probe = find.textContaining('message ${visible(t)[visible(t).length ~/ 2]}', findRichText: true).first;
      final before = t.getTopLeft(probe);
      rows.add(msg(41, 'message 41', time: at(1, 0) + 41 * 60000));
      e.emit(ThreadEvent(chatId: 1, messageIds: [41]));
      await settleChat(t);
      expect(t.getTopLeft(probe), before);
      await t.tap(find.text('New messages'));
      await settleChat(t);
      expect(find.textContaining('message 41', findRichText: true), findsOneWidget);
      expect(find.text('New messages'), findsNothing);
      await _done(t);
    });

    testWidgets('an event reads only the changed rows, and marks read once per arrival', (t) async {
      usePhone(t);
      final rows = [msg(1, 'first'), msg(2, 'going', mine: true, state: MessageState.sending)];
      final e = engineWith(rows);
      await pumpChat(t, e);
      verify(() => e.chats.setRead([1], Chip.all, true)).called(1);
      verify(() => e.system.addTiming('chat', any())).called(1);

      rows[1] = msg(2, 'going', mine: true, state: MessageState.delivered);
      e.emit(ThreadEvent(chatId: 1, messageIds: [2]));
      await settleChat(t);
      expect(find.text('Delivered'), findsOneWidget);
      verify(() => e.thread.rows([2])).called(1);
      verifyNever(() => e.chats.setRead(any(), any(), any()));

      rows.add(msg(3, 'arrived', time: at(8, 13)));
      e.emit(ThreadEvent(chatId: 1, messageIds: [3]));
      await settleChat(t);
      expect(find.textContaining('arrived', findRichText: true), findsOneWidget);
      verify(() => e.chats.setRead([1], Chip.all, true)).called(1);

      rows.removeAt(0);
      e.emit(ThreadEvent(chatId: 1, messageIds: [1]));
      await settleChat(t);
      expect(find.textContaining('first', findRichText: true), findsNothing);
      verify(() => e.thread.page(any(), any(), any(), any())).called(1);
      await _done(t);
    });
  });

  group('message', () {
    testWidgets('characters of one message can be chosen and copied', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'Reached! Call you after dinner')]);
      await pumpChat(t, e);
      await t.longPress(find.textContaining('Reached!', findRichText: true));
      await t.pumpAndSettle();
      await t.tap(find.text('Copy a part'));
      await t.pumpAndSettle();
      // Dragging is Flutter's own; this checks what Copy takes.
      final field = t.widget<TextField>(_field);
      await t.longPressAt(t.getTopLeft(_field) + const Offset(20, 10));
      await t.pumpAndSettle();
      expect(field.controller!.selection.textInside(field.controller!.text), 'Reached');
      field.controller!.selection = const TextSelection(baseOffset: 9, extentOffset: 13);
      await t.tap(find.text('Copy'));
      await t.pumpAndSettle();
      verify(() => e.system.copy('Call', false)).called(1);
      await _done(t);
    });

    testWidgets('a code copies as sensitive, and the button says Copied', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, '482913 is your OTP', otp: '482913')]);
      await pumpChat(t, e);
      await t.tap(find.text('Copy'));
      await t.pump();
      verify(() => e.system.copy('482913', true)).called(1);
      expect(find.text('Copied'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 1600));
      expect(find.text('Copy'), findsOneWidget);
      // The full text stays under the header.
      expect(find.textContaining('is your OTP', findRichText: true), findsOneWidget);
      await _done(t);
    });

    testWidgets('with scam warnings off the warning goes and links are still confirmed', (t) async {
      usePhone(t);
      final e = engineWith([msg(2, 'Pay at http://bad.example.net', scam: true)]);
      when(e.settings.getAll).thenAnswer((_) async => {'sorting.scamWarnings': false});
      await pumpChat(t, e);
      expect(find.text('Looks like a scam'), findsNothing);
      await t.tapOnText(find.textRange.ofSubstring('http://bad.example.net'));
      await t.pumpAndSettle();
      expect(find.text('Open anyway'), findsOneWidget);
      await _done(t);
    });

    testWidgets('the code is drawn at the chosen size', (t) async {
      usePhone(t);
      for (final (value, size) in [('normal', 28.0), ('large', 34.0), ('xlarge', 45.0)]) {
        final e = engineWith([msg(1, '482913 is your OTP', otp: '482913')]);
        when(e.settings.getAll).thenAnswer((_) async => {'otp.codeSize': value});
        await pumpChat(t, e);
        expect(t.widget<Text>(find.text('482913')).style!.fontSize, size, reason: value);
        await _done(t);
      }
    });

    testWidgets('the engine is told which chat is on screen, and when it is left', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'hello')]);
      await pumpChat(t, e);
      verify(() => e.send.onScreen(1)).called(1);
      await _done(t);
      verify(() => e.send.onScreen(0)).called(1);
    });

    testWidgets('star asks the engine', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'keep this')]);
      await pumpChat(t, e);
      await t.longPress(find.textContaining('keep this', findRichText: true));
      await t.pumpAndSettle();
      await t.tap(find.text('Star'));
      await t.pumpAndSettle();
      verify(() => e.thread.setStarred([1], true)).called(1);
      await _done(t);
    });

    testWidgets('links open, dial, and ask first in a scam message', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'See bluekart.com or call 90000 00113'), msg(2, 'Pay at http://bad.example.net', scam: true)]);
      when(() => e.system.openLink(any())).thenAnswer((_) async => true);
      await pumpChat(t, e);
      await t.tapOnText(find.textRange.ofSubstring('bluekart.com'));
      verify(() => e.system.openLink('https://bluekart.com')).called(1);
      await t.tapOnText(find.textRange.ofSubstring('90000 00113'));
      verify(() => e.system.dial('9000000113')).called(1);
      await t.tapOnText(find.textRange.ofSubstring('http://bad.example.net'));
      await t.pumpAndSettle();
      expect(find.text('http://bad.example.net'), findsOneWidget);
      await t.tap(find.text("Don't open"));
      await t.pumpAndSettle();
      verifyNever(() => e.system.openLink('http://bad.example.net'));
      await t.tapOnText(find.textRange.ofSubstring('http://bad.example.net'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open anyway'));
      await t.pumpAndSettle();
      verify(() => e.system.openLink('http://bad.example.net')).called(1);
      await _done(t);
    });

    testWidgets('a picture to fetch', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, '', picture: PictureState.waiting, pictureBytes: 2048)]);
      when(() => e.thread.download(any())).thenAnswer((_) async => Result(ok: false, errorId: 'E-37', args: ['get']));
      await pumpChat(t, e);
      await t.tap(find.text('Download'));
      await settleChat(t);
      verify(() => e.thread.download(1)).called(1);
      expect(find.text('Turn on mobile data to get this.'), findsOneWidget);
      await _done(t);
    });

    testWidgets('a picture here is asked for at screen size', (t) async {
      usePhone(t);
      final e = engineWith([
        msg(1, 'look', picture: PictureState.ready, attachments: [Attachment(partId: 7, mime: 'image/jpeg', bytes: 10, width: 400, height: 300)]),
      ]);
      await pumpChat(t, e);
      verify(() => e.thread.thumbnail(1, 7, 544)).called(1);
      await _done(t);
    });
  });

  testWidgets('the round buttons of the overflow pin, mute and archive, and the menu stays and shows it', (t) async {
    usePhone(t);
    final e = engineWith([]);
    await pumpChat(t, e);
    await t.tap(find.bySemanticsLabel('More'));
    await t.pumpAndSettle();
    when(() => e.thread.info(1)).thenAnswer((_) async => chat(pinned: true));
    for (final label in ['Pin', 'Mute', 'Archive']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('msg-menu')), findsOneWidget);
    }
    // The engine tells of the change.
    e.emit(ChatsEvent(chatIds: [1], chips: []));
    await t.pumpAndSettle();
    verify(() => e.chats.setPinned([1], true)).called(1);
    verify(() => e.chats.setMuted([1], -1)).called(1);
    verify(() => e.chats.setArchived([1], true)).called(1);
    expect(find.text('Unpin'), findsOneWidget);
    // A row closes it.
    await t.tap(find.text('Search in chat'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('msg-menu')), findsNothing);
    await _done(t);
  });

  testWidgets('labels and 48 dp targets', (t) async {
    usePhone(t);
    final handle = t.ensureSemantics();
    await pumpChat(t, engineWith([
      msg(1, 'Hello'),
      msg(2, '482913 is your code', otp: '482913'),
      msg(3, 'Call me', mine: true, state: MessageState.failed, errorId: 'E-24'),
      msg(4, '', picture: PictureState.waiting),
    ]));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    for (final label in ['Back', 'Call', 'More', RegExp('^Microphone'), 'Copy code']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: '$label');
    }
    expect(find.bySemanticsLabel(RegExp(r'sending from SIM 2\. Change SIM')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('SIM 1')), findsWidgets);
    handle.dispose();
    await _done(t);
  });

  testWidgets('pinch changes the message text size, unless turned off', (t) async {
    for (final on in [true, false]) {
      usePhone(t);
      await _done(t);
      await pumpChat(t, engineWith([msg(1, 'Hello')]), prefs: {'ui.pinchZoom': on});
      double height() => t.getSize(find.textContaining('Hello', findRichText: true)).height;
      final before = height();
      final a = await t.startGesture(const Offset(150, 400));
      final b = await t.startGesture(const Offset(210, 400), pointer: 2);
      await a.moveTo(const Offset(120, 400));
      await b.moveTo(const Offset(240, 400));
      await t.pump();
      await a.up();
      await b.up();
      await t.pump();
      expect(height(), on ? greaterThan(before) : before);
    }
    await _done(t);
  });
}
