import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/rules.g.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:messages/features/rules/rule_editor.dart';
import 'package:messages/features/rules/rules_data.dart';
import 'package:messages/features/rules/rules_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class _Api extends Mock implements RulesApi {}

RulesRule bank() => newRule()
  ..id = 1
  ..sender = 'NORTHWAY'
  ..senderName = 'Northway Bank'
  ..amountAbove = 1000000
  ..style = RulesStyle.fullScreen
  ..note = 'Check this with Asha first';

RulesRule sale() => newRule()
  ..id = 2
  ..words = 'sale'
  ..style = RulesStyle.none
  ..exceptContacts = true;

_Api api({List<RulesRule>? rules, bool fullScreen = true}) {
  final a = _Api();
  when(a.load).thenAnswer((_) async => RulesData(rules: rules ?? [bank(), sale()], sims: [], fullScreenAllowed: fullScreen));
  when(a.check).thenAnswer(
    (_) async => RulesCheck(
      notificationsAllowed: true,
      defaultApp: true,
      kindsOff: ['otp'],
      channelsOff: [],
      exactAlarms: false,
      fullScreenAllowed: true,
    ),
  );
  when(() => a.silencesCodes(any())).thenAnswer((_) async => true);
  when(() => a.delete(any())).thenAnswer((_) async {});
  when(() => a.save(any(), any())).thenAnswer((i) async => i.positionalArguments[0] as RulesRule);
  return a;
}

Future<void> openPage(WidgetTester t, _Api a, String path, {Object? extra, String mode = 'light', double height = 780, double scale = 1}) async {
  await pumpApp(
    t,
    sampleEngine(),
    prefs: {'ui.theme': mode},
    height: height,
    textScale: scale,
    overrides: [rulesApiProvider.overrideWithValue(a)],
  );
  GoRouter.of(t.element(find.byType(HomePage))).push(path, extra: extra);
  await settle(t);
}

void board(String name, _Api Function() a, String path, {Object? Function()? extra, double height = 780, Future<void> Function(WidgetTester)? open}) {
  for (final mode in ['light', 'dark']) {
    testWidgets('$name $mode', (t) async {
      await openPage(t, a(), path, extra: extra?.call(), mode: mode, height: height);
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
    });
  }
}

void main() {
  setUpAll(() => registerFallbackValue(newRule()));

  board('rules', api, Routes.rules);
  board('rules_empty', () => api(rules: []), Routes.rules);
  board('editor', api, ruleEditorPath, extra: bank, height: 950);
  board('add_condition', api, ruleEditorPath, extra: bank, open: (t) async {
    await t.tap(find.text('Add a condition'));
    await settle(t);
  });
  board('warning', api, ruleEditorPath, extra: sale, open: (t) async {
    await t.tap(find.text('Save rule'));
    await settle(t);
  });
  board('full_explain', () => api(fullScreen: false), fullScreenPath);
  board('full_denied', () => api(fullScreen: false), '$fullScreenPath?asked=1');
  board('check', api, Routes.checkNotifications);

  testWidgets('leaving codes out is what the main button saves', (t) async {
    final a = api();
    await openPage(t, a, ruleEditorPath, extra: sale());
    await t.tap(find.text('Save rule'));
    await settle(t);
    await t.tap(find.text('Leave codes and bank texts out').last);
    await settle(t);
    final saved = verify(() => a.save(captureAny(), any())).captured.single as RulesRule;
    expect(saved.keepCodes, isTrue);
    expect(find.byType(RuleEditorPage), findsNothing);
  });

  testWidgets('a rule can be saved only with a condition, at the largest text', (t) async {
    final a = api(rules: []);
    await openPage(t, a, ruleEditorPath, scale: 2);
    await t.tap(find.text('Save rule'));
    await settle(t);
    verifyNever(() => a.save(any(), any()));
    expect(t.takeException(), isNull);
  });

  testWidgets('every condition is offered, even one the rule already has', (t) async {
    await openPage(t, api(), ruleEditorPath, extra: bank());
    await t.tap(find.text('Add a condition'));
    await settle(t);
    for (final name in ['Sender is', "Sender's category is", 'Text contains', 'Amount is above', 'From SIM', 'Time is between']) {
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(name)), findsOneWidget);
    }
  });

  test('a rule reads as a sentence', () {
    String words(RulesRule r) => ruleSentence(r).map((p) => p.$1).join();
    expect(words(bank()), 'When Northway Bank sends an amount above ₹10,000, show it full screen.');
    expect(words(sale()), 'When a message contains sale, do not notify.');
    expect(formatAmount(123456789, 'INR'), '₹12,34,567.89');
  });
}
