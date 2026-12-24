import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' show SenderKind, ThreadEvent;
import 'package:messages/features/chat/chat_page.dart';
import 'package:messages/shared/widgets/app_icon_button.dart';
import 'package:messages/shared/widgets/msg_app_bar.dart';
import 'package:messages/shared/widgets/person_avatar.dart';

import 'support.dart';

void main() {
  double left(WidgetTester t) => t.getTopLeft(find.widgetWithIcon(AppIconButton, Icons.arrow_back_rounded)).dx;

  ScrollPosition list(WidgetTester t) =>
      t.state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first).position;
  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('the header is a pill at the newest message, and at rest at the oldest', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([for (var i = 1; i < 60; i++) msg(i, 'message $i')]));
    await t.pumpAndSettle();
    final pill = left(t);
    // The messages go on under the pill.
    expect(t.getTopLeft(find.byType(CustomScrollView)).dy, MediaQueryData.fromView(t.view).padding.top);

    list(t).jumpTo(list(t).maxScrollExtent);
    await t.pumpAndSettle();
    expect(left(t), lessThan(pill));

    list(t).jumpTo(list(t).minScrollExtent);
    await t.pumpAndSettle();
    expect(left(t), moreOrLessEquals(pill, epsilon: .1));
    await end(t);
  });

  testWidgets('a chat that fits the screen has nothing behind its header, which is at rest', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([for (var i = 1; i < 60; i++) msg(i, 'message $i')]));
    await t.pumpAndSettle();
    final pill = left(t);
    await end(t);
    await pumpChat(t, engineWith([msg(1, 'only one')]));
    await t.pumpAndSettle();
    expect(left(t), lessThan(pill));
    await end(t);
  });

  testWidgets('messages that arrive make it a pill only once they are behind it', (t) async {
    usePhone(t);
    final rows = [msg(1, 'first', time: at(8, 1))];
    final e = engineWith(rows);
    await pumpChat(t, e);
    await t.pumpAndSettle();
    final rest = left(t);
    Future<void> arrive(int from, int to) async {
      rows.addAll([for (var i = from; i <= to; i++) msg(i, 'message $i', time: at(8, 1) + i * 60000)]);
      e.emit(ThreadEvent(chatId: 1, messageIds: [for (var i = from; i <= to; i++) i]));
      await t.pumpAndSettle();
    }

    await arrive(2, 4);
    expect(find.textContaining('message 4', findRichText: true), findsOneWidget);
    expect(left(t), rest);
    await arrive(5, 30);
    expect(left(t), greaterThan(rest));
    await end(t);
  });

  testWidgets('When scrolling up: hides towards newer messages, but not at the newest', (t) async {
    usePhone(t);
    Finder hidden(bool on) => find.byWidgetPredicate((w) => w is ExcludeSemantics && w.excluding == on && w.child is SizedBox && (w.child! as SizedBox).child is MsgCustomHeader);
    await pumpChat(t, engineWith([for (var i = 1; i < 90; i++) msg(i, 'message $i')]), page: const HeaderSettings(mode: FloatingHeaderMode.scrollUp, child: ChatPage(chatId: 1)));
    await t.pumpAndSettle();
    expect(hidden(false), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await t.pumpAndSettle();
    expect(hidden(false), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(hidden(true), findsOneWidget);
    list(t).jumpTo(list(t).minScrollExtent);
    await t.pumpAndSettle();
    expect(hidden(false), findsOneWidget);
    await end(t);
  });

  testWidgets('the oldest message ends below the header', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([for (var i = 1; i < 30; i++) msg(i, 'message $i')]));
    await t.pumpAndSettle();
    final list = t.state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
    list.position.jumpTo(list.position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.textContaining('message 1', findRichText: true).last).dy, greaterThanOrEqualTo(64 + MediaQueryData.fromView(t.view).padding.top));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  test('a business is an icon in a circle, however its sender id is written', () {
    PersonAvatar of(String title) => PersonAvatar.sender(title: title, kind: SenderKind.letters, colorSeed: 1, isContact: false);
    for (final title in ['JZ-JioPay-S', 'JK-JIOSVC-S']) {
      expect(of(title).icon, Icons.storefront_rounded, reason: title);
    }
  });
}
