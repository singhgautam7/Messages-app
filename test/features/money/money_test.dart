import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/money.g.dart';
import 'package:messages/features/money/money_data.dart';
import 'package:messages/features/money/money_format.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';
import 'support.dart';

void main() {
  test('lakh grouping for rupees, thousands for others, decimals only when there are any', () {
    expect(moneyText(18579900, 'INR'), '₹1,85,799');
    expect(moneyText(245050, 'INR'), '₹2,450.50');
    expect(moneyText(123456700, 'USD'), r'$1,234,567');
    expect(moneyText(1800, 'JPY'), 'JPY 1,800');
    expect(signedMoney(4300, 'INR', false), '−₹43');
  });

  Future<MockMoneyApi> open(WidgetTester t, {MoneyHome? home, Map<String, Object> prefs = const {}}) async {
    final money = sampleMoney(home: home);
    await pumpApp(t, moneyEngine(), prefs: {...onTransactions, ...prefs}, overrides: [moneyApiProvider.overrideWithValue(money)]);
    return money;
  }

  testWidgets('the switch brings the banks in place of the chats, and is remembered', (t) async {
    final money = await open(t, home: sampleHome(group: false));
    expect(find.text('Meera'), findsOneWidget);
    expect(find.text('Northway Bank'), findsNothing);
    await t.tap(find.text('Group by bank'));
    await settle(t);
    expect(find.text('Meera'), findsNothing);
    expect(find.text('Northway Bank'), findsOneWidget);
    verify(() => money.setGroupByBank(true)).called(1);
  });

  testWidgets('no balance card unless "Show balances" is on', (t) async {
    await open(t);
    await t.tap(find.text('Northway Bank'));
    await settle(t);
    await t.tap(find.text('Account XX4821'));
    await settle(t);
    expect(find.text('Balance'), findsNothing);
    expect(find.text('₹430 left this account without an SMS'), findsOneWidget);
  });

  testWidgets('"Fix wrong items" moves the ticked rows, with Undo', (t) async {
    final money = await open(t);
    when(() => money.moveRows(any(), any())).thenAnswer((_) async {});
    await t.tap(find.text('Northway Bank'));
    await settle(t);
    await t.tap(find.text('Account XX4821'));
    await settle(t);
    await t.tap(find.byIcon(Icons.more_vert_rounded).last);
    await settle(t);
    await t.tap(find.text('Fix wrong items'));
    await settle(t);
    await t.tap(find.text('Blue Lotus Cafe'));
    await t.tap(find.text('City Power'));
    await settle(t);
    await t.tap(find.text('Move to account'));
    await settle(t);
    await t.tap(find.text('New account'));
    await settle(t);
    await t.enterText(find.byType(TextField), '7777');
    await t.pump();
    await t.tap(find.text('Move here'));
    await settle(t);
    expect(verify(() => money.moveRows(captureAny(), '7777')).captured.single, [1, 3]);
    await t.tap(find.text('Undo'));
    await settle(t);
    verify(money.undo).called(1);
    await drainSnack(t);
  });

  testWidgets('excluding offers Undo, and a foreign payment has no Add to Kuber', (t) async {
    final money = await open(t);
    await t.tap(find.text('Northway Bank'));
    await settle(t);
    await t.tap(find.text('Blue Lotus Cafe'));
    await settle(t);
    await t.ensureVisible(find.text('Exclude'));
    await t.tap(find.text('Exclude'));
    await settle(t);
    await t.tap(find.text('Undo'));
    await settle(t);
    verify(() => money.setExcluded(1, true)).called(1);
    verify(money.undo).called(1);
    await drainSnack(t);

    final foreign = detail()..row = (tx(1, 'Blue Lotus Cafe', 20, 8)..currency = 'USD');
    when(() => money.details(any())).thenAnswer((_) async => foreign);
    await t.tap(find.text('Blue Lotus Cafe'));
    await settle(t);
    expect(find.text('View original message'), findsOneWidget);
    expect(find.text('Add to Kuber'), findsNothing);
  });
}
