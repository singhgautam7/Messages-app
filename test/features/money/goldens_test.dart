import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/core/channel/money.g.dart';
import 'package:messages/core/data/apis.dart';
import 'package:messages/features/money/money_data.dart';
import 'package:messages/features/money/money_home.dart';
import 'package:messages/features/money/money_label.dart';
import 'package:messages/features/money/money_widgets.dart';

import 'package:mocktail/mocktail.dart';

import '../../helpers/golden_fonts.dart';
import '../../helpers/harness.dart';
import '../home/support.dart';
import 'support.dart';

/// Light and dark of the app on the Transactions chip, after [open].
void board(
  String name, {
  MockMoneyApi Function()? money,
  String? route,
  double height = 780,
  Map<String, Object> prefs = const {},
  Future<void> Function(WidgetTester)? open,
  Future<void> Function(WidgetTester)? after,
}) {
  for (final mode in const ['light', 'dark']) {
    testWidgets('$name $mode', (t) async {
      await pumpApp(
        t,
        moneyEngine(),
        prefs: {...onTransactions, ...prefs, 'ui.theme': mode},
        height: height,
        overrides: [moneyApiProvider.overrideWithValue((money ?? sampleMoney)())],
      );
      if (route != null) {
        GoRouter.of(t.element(find.byType(MoneyGroupSwitch))).push(route).ignore();
        await settle(t);
      }
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
      await after?.call(t);
    });
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.tap(f.first);
  await settle(t);
}

void main() {
  board('transactions_chats', money: () => sampleMoney(home: sampleHome(group: false)));
  board('transactions');
  board('tx_empty', money: () => sampleMoney(home: sampleHome(empty: true)));
  board('tx_parsing', money: () => sampleMoney(home: sampleHome(reading: true)));
  board('bank_page', route: '/money/bank?name=Northway%20Bank');
  board('account_page', route: '/money/account?bank=Northway%20Bank&ending=4821', prefs: {'money.balances': true});
  board('fix_wrong', route: '/money/account?bank=Northway%20Bank&ending=4821', open: (t) async {
    await tap(t, find.byIcon(Icons.more_vert_rounded).last);
    await tap(t, find.text('Fix wrong items'));
    await tap(t, find.text('Blue Lotus Cafe'));
  });
  board('tx_details', route: '/money/bank?name=Northway%20Bank', open: (t) => tap(t, find.text('Blue Lotus Cafe')));
  board('tx_excluded', money: () => sampleMoney(details: detail(cardBill: true)), route: '/money/bank?name=Northway%20Bank', open: (t) => tap(t, find.text('Blue Lotus Cafe')));
  board('tx_excl_undo', route: '/money/bank?name=Northway%20Bank', open: (t) async {
    await tap(t, find.text('Blue Lotus Cafe'));
    await t.ensureVisible(find.text('Exclude'));
    await tap(t, find.text('Exclude'));
  }, after: drainSnack);
  board('tx_edit', route: '/money/edit/1', height: 884);
  board('add_kuber', route: '/money/bank?name=Northway%20Bank', open: (t) async {
    await tap(t, find.text('Blue Lotus Cafe'));
    await t.ensureVisible(find.text('Add to Kuber'));
    await tap(t, find.text('Add to Kuber'));
  });
  board('kuber_get', money: () {
    final m = sampleMoney();
    when(m.kuberInstalled).thenAnswer((_) async => false);
    return m;
  }, route: '/money/bank?name=Northway%20Bank', open: (t) async {
    await tap(t, find.text('Blue Lotus Cafe'));
    await t.ensureVisible(find.text('Add to Kuber'));
    await tap(t, find.text('Add to Kuber'));
  });
  board('why_small', open: (t) => tap(t, find.text('From bank SMS')));
  board('upcoming', route: '/money/upcoming');
  board('upcoming_item', route: '/money/upcoming', open: (t) => tap(t, find.text('Northway card bill')));
  board('not_understood', route: '/money/unread');
  board('add_tx', route: '/money/unread', open: (t) => tap(t, find.text('VM-NRWYBK-S')));
  board('unknown_bank', money: () {
    final m = sampleMoney(home: MoneyHome(
      groupByBank: true, month: 202701, months: [202701], totals: [], upcoming: [], notUnderstood: 2, hidden: 1, empty: false,
      banks: [MoneyBank(name: 'ABCDEF', header: 'QX-ABCDEF-S', hint: 'Harbour Bank', kind: 3, accounts: [], totals: [])],
    ));
    return m;
  }, open: (t) => tap(t, find.text('Set bank')));
  board('hidden_money', route: '/money/hidden');

  for (final b in Brightness.values) {
    testWidgets('label_states ${b.name}', (t) async {
      await loadGoldenFonts();
      t.view.physicalSize = const Size(720, 1560);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [moneyApiProvider.overrideWithValue(sampleMoney()), eventsApiProvider.overrideWithValue(FakeEngine().events)],
        child: themed(
          Column(
            spacing: 12,
            children: [
              const MoneyChatLabel(1),
              for (final r in labelRows()) MoneyRowTile(r),
            ],
          ),
          brightness: b,
          boundary: false,
        ),
      ));
      await settle(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/label_states.${b.name}.png'));
    });
  }
}
