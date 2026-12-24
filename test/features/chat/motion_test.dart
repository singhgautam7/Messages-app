import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' hide ChatPage;
import 'package:messages/core/motion/motion.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/features/chat/widgets/select_text_page.dart';

import 'support.dart';

const _on = MotionLevel.expressive;

Finder _say(String s) => find.textContaining(s, findRichText: true);

/// Two frames: one that takes the change, one part of the way through it.
Future<void> _part(WidgetTester t, [int ms = 60]) async {
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
}

Future<void> _end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

List<MessageRow> _many() => [for (var i = 1; i <= 30; i++) msg(i, 'message $i', time: at(1, 0) + i * 60000)];

/// How tall the row of [text] is drawn, whatever is inside it.
double _rowHeight(WidgetTester t, String text) => t.getSize(find.ancestor(of: _say(text), matching: find.byType(MsgAnimatedListItem))).height;

void main() {
  setUpAll(loadChatFonts);

  for (final level in [_on, MotionLevel.off]) {
    testWidgets('a received text grows in and pushes the rest up, ${level.name}', (t) async {
      usePhone(t);
      final rows = _many();
      final e = engineWith(rows);
      await pumpChat(t, e, level: level);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      final before = t.getTopLeft(_say('message 30')).dy;
      rows.add(msg(31, 'arriving now', time: at(1, 0) + 31 * 60000));
      e.emit(ThreadEvent(chatId: 1, messageIds: [31]));
      await t.pump();
      await _part(t);
      final mid = (_rowHeight(t, 'arriving now'), t.getTopLeft(_say('message 30')).dy);
      await settleChat(t);
      final end = (_rowHeight(t, 'arriving now'), t.getTopLeft(_say('message 30')).dy);
      expect(scroll.pixels, scroll.minScrollExtent);
      expect(end.$2, lessThan(before));
      if (level == _on) {
        expect(mid.$1, inExclusiveRange(0, end.$1));
        expect(mid.$2, inExclusiveRange(end.$2, before));
      } else {
        expect(mid, end);
      }
      await _end(t);
    });

    testWidgets('a deleted message shrinks away, ${level.name}', (t) async {
      usePhone(t);
      final rows = _many();
      final e = engineWith(rows);
      await pumpChat(t, e, level: level);
      final height = _rowHeight(t, 'message 29');
      rows.removeWhere((r) => r.id == 29);
      e.emit(ThreadEvent(chatId: 1, messageIds: [29]));
      await t.pump();
      await _part(t, 100);
      await t.pump(const Duration(milliseconds: 100));
      if (level == _on) expect(_rowHeight(t, 'message 29'), inExclusiveRange(0, height));
      if (level == MotionLevel.off) expect(_say('message 29'), findsNothing);
      await settleChat(t);
      expect(_say('message 29'), findsNothing);
      await _end(t);
    });

    testWidgets('the send state cross-fades, ${level.name}', (t) async {
      usePhone(t);
      final rows = [msg(1, 'first'), msg(2, 'going', mine: true, state: MessageState.sending)];
      final e = engineWith(rows);
      await pumpChat(t, e, level: level);
      rows[1] = msg(2, 'going', mine: true, state: MessageState.delivered);
      e.emit(ThreadEvent(chatId: 1, messageIds: [2]));
      await t.pump();
      await _part(t, 40);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Sending'), level == _on ? findsOneWidget : findsNothing);
      await settleChat(t);
      expect(find.text('Sending'), findsNothing);
      await _end(t);
    });

    testWidgets('selection opens a place for the ticks and search changes the header, ${level.name}', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'first'), msg(2, 'second')]);
      await pumpChat(t, e, level: level);
      final left = t.getTopLeft(_say('second')).dx;
      await t.longPress(_say('first'));
      await t.pumpAndSettle();
      await t.tap(find.text('Select more messages'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      final mid = t.getTopLeft(_say('second')).dx;
      await t.pumpAndSettle();
      final end = t.getTopLeft(_say('second')).dx;
      expect(end, greaterThan(left));
      level == _on ? expect(mid, inExclusiveRange(left, end)) : expect(mid, end);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      await t.tap(find.bySemanticsLabel('Stop selecting'));
      await _part(t, 40);
      // The header and the bar are leaving, the composer is coming back.
      expect(find.text('1 selected'), level == _on ? findsOneWidget : findsNothing);
      await t.pumpAndSettle();
      expect(t.getTopLeft(_say('second')).dx, left);
      expect(find.byType(TextField), findsOneWidget);
      await _end(t);
    });

    testWidgets('Copy turns into Copied, ${level.name}', (t) async {
      usePhone(t);
      final e = engineWith([msg(1, 'Code 482913', otp: '482913', chip: Chip.otp)]);
      when(() => e.system.copy(any(), any())).thenAnswer((_) async {});
      await pumpChat(t, e, level: level);
      await t.tap(find.text('Copy'));
      await _part(t, 40);
      expect(find.text('Copied'), findsOneWidget);
      expect(find.text('Copy'), level == _on ? findsOneWidget : findsNothing);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.text('Copied'), findsNothing);
      await _end(t);
    });

    testWidgets('the first page fades in from the page colour, ${level.name}', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([msg(1, 'first')]), level: level, settle: false);
      await _part(t, 60);
      expect(find.byKey(const ValueKey('veil')), level == _on ? findsOneWidget : findsNothing);
      await settleChat(t);
      expect(find.byKey(const ValueKey('veil')), findsNothing);
      await _end(t);
    });
  }

  testWidgets('a sent bubble starts in the colour of the field', (t) async {
    usePhone(t);
    final e = engineWith([msg(1, 'first')]);
    when(() => e.send.send(any(), any(), any(), any())).thenAnswer((_) async => Result(ok: true));
    await pumpChat(t, e, level: _on);
    await t.enterText(find.byType(TextField), 'On my way');
    await t.pump();
    await t.tap(find.bySemanticsLabel('Send'));
    // Before the lift knows where it starts, the bubble is not painted: it used to flash in its final place.
    for (var i = 0; i < 5 && _say('On my way').evaluate().isEmpty; i++) {
      await t.pump();
    }
    expect(t.widgetList<Opacity>(find.ancestor(of: _say('On my way'), matching: find.byType(Opacity))).map((o) => o.opacity), contains(0));
    await _part(t);
    Color fill() => t.widget<Material>(find.ancestor(of: _say('On my way'), matching: find.byType(Material)).first).color!;
    final context = t.element(_say('On my way'));
    final mid = fill();
    expect(mid, isNot(Theme.of(context).colorScheme.surfaceContainerHigh));
    expect(mid, isNot(context.msg.sent));
    await settleChat(t);
    await t.pump(const Duration(seconds: 1));
    expect(fill(), context.msg.sent);
    await _end(t);
  });

  testWidgets('New messages grows in and out', (t) async {
    usePhone(t);
    final rows = _many();
    final e = engineWith(rows);
    await pumpChat(t, e, level: _on);
    t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(600);
    await t.pump();
    rows.add(msg(31, 'message 31', time: at(1, 0) + 31 * 60000));
    e.emit(ThreadEvent(chatId: 1, messageIds: [31]));
    await t.pump();
    await _part(t);
    Size button() => t.getSize(find.ancestor(of: find.text('New messages'), matching: find.byType(MsgReveal)));
    final mid = button().height;
    await t.pumpAndSettle();
    expect(mid, inExclusiveRange(0, button().height));
    await t.tap(find.text('New messages'));
    await _part(t, 40);
    expect(find.text('New messages'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('New messages'), findsNothing);
    await _end(t);
  });

  testWidgets('a pushed page uses the app transition', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([msg(1, 'first')]), level: _on);
    await t.longPress(_say('first'));
    await t.pumpAndSettle();
    await t.tap(find.text('Copy a part'));
    await _part(t, 80);
    // It grows from 96%, which the platform's page does not.
    final scale = find.ancestor(of: find.byType(SelectTextPage), matching: find.byType(ScaleTransition));
    expect(t.widget<ScaleTransition>(scale.first).scale.value, inExclusiveRange(0.96, 1.0));
    await t.pumpAndSettle();
    await _end(t);
  });
}
