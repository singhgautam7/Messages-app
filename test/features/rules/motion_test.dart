import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/rules.g.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:messages/features/rules/rules_data.dart';
import 'package:messages/features/rules/rules_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';
import 'goldens_test.dart' as rules_board;
import 'goldens_test.dart' show api, sale;

void main() {
  setUpAll(() => registerFallbackValue(newRule()));

  Future<void> open(WidgetTester t, RulesApi a, String path, {Object? extra, String motion = 'expressive'}) async {
    await pumpApp(t, sampleEngine(), prefs: {'ui.motion': motion}, height: 950, overrides: [rulesApiProvider.overrideWithValue(a)]);
    GoRouter.of(t.element(find.byType(HomePage))).push(path, extra: extra);
    await settle(t);
  }

  Future<void> frames(WidgetTester t, int ms) async {
    await t.pump();
    await t.pump(Duration(milliseconds: ms));
  }

  testWidgets('a removed condition folds away; the card ends short', (t) async {
    await open(t, api(), ruleEditorPath, extra: rules_board.bank());
    double y() => t.getTopLeft(find.text('Add a condition')).dy;
    final before = y();
    await t.tap(find.byTooltip('Remove: Amount is above'));
    await frames(t, 60);
    final half = y();
    expect(find.text('Amount is above'), findsOneWidget);
    await settle(t);
    expect(find.text('Amount is above'), findsNothing);
    expect(half, allOf(lessThan(before), greaterThan(y())));
  });

  testWidgets('at Off the condition is gone on the next frame', (t) async {
    await open(t, api(), ruleEditorPath, extra: rules_board.bank(), motion: 'off');
    await t.tap(find.byTooltip('Remove: Amount is above'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1));
    expect(find.text('Amount is above'), findsNothing);
  });

  testWidgets('a deleted rule shrinks away and the next one moves up; a new one grows in', (t) async {
    await open(t, api(), Routes.rules);
    final rules = ProviderScope.containerOf(t.element(find.byType(Switch).first)).read(rulesProvider.notifier);
    double y() => t.getTopLeft(find.byType(Switch).last).dy;
    final two = y();
    rules.show([sale()]);
    for (var i = 0; i < 9; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(Switch), findsNWidgets(2));
    final half = y();
    await settle(t);
    expect(find.byType(Switch), findsOneWidget);
    final one = y();
    expect(half, allOf(lessThan(two), greaterThan(one)));
    rules.show([sale(), rules_board.bank()]);
    await frames(t, 60);
    expect(y(), allOf(greaterThan(one), lessThan(two + 40)));
    await settle(t);
    expect(find.byType(Switch), findsNWidgets(2));
  });

  testWidgets('check results come in one after another', (t) async {
    await pumpApp(t, sampleEngine(), prefs: {'ui.motion': 'expressive'}, height: 950, overrides: [rulesApiProvider.overrideWithValue(api())]);
    GoRouter.of(t.element(find.byType(HomePage))).push(Routes.checkNotifications);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    double opacity(String text) => [
      for (final o in t.widgetList<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)))) o.opacity,
    ].fold(1.0, (a, b) => a * b);
    expect(opacity('Notifications allowed'), greaterThan(opacity('Full screen alerts')));
    await settle(t);
    expect(opacity('Full screen alerts'), 1);
  });

  testWidgets('says when Android shows whole texts on a locked phone, unless that is what was chosen', (t) async {
    const line = 'Android shows whole texts on the lock screen.';
    for (final chosen in ['sender', 'full']) {
      final e = sampleEngine()..status.lockScreenShows = true;
      when(e.settings.getAll).thenAnswer((_) async => {'notify.lockScreen': chosen});
      await pumpApp(t, e, height: 950, overrides: [rulesApiProvider.overrideWithValue(api())]);
      GoRouter.of(t.element(find.byType(HomePage))).push(Routes.checkNotifications);
      await settle(t);
      expect(find.text(line), chosen == 'full' ? findsNothing : findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });
}
