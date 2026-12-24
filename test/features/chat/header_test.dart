import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/shared/widgets/app_icon_button.dart';
import 'package:messages/shared/widgets/person_avatar.dart';

import 'support.dart';

void main() {
  double left(WidgetTester t) => t.getTopLeft(find.widgetWithIcon(AppIconButton, Icons.arrow_back_rounded)).dx;

  testWidgets('the header is at rest at the newest message, a pill further up, and comes back', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([for (var i = 1; i < 60; i++) msg(i, 'message $i')]));
    await t.pumpAndSettle();
    final rest = left(t);
    final list = t.state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await t.pumpAndSettle();
    expect(left(t), greaterThan(rest));
    // The messages go on under the pill.
    expect(t.getTopLeft(find.byType(CustomScrollView)).dy, MediaQueryData.fromView(t.view).padding.top);

    list.position.jumpTo(list.position.minScrollExtent);
    await t.pumpAndSettle();
    expect(left(t), moreOrLessEquals(rest, epsilon: .1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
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
