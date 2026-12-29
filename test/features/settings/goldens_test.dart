import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/app.dart';
import 'package:messages/app/router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/features/settings/settings_model.dart';

import '../../helpers/golden_fonts.dart';
import 'support.dart';

/// Name, route, height of its board.
final pages = <(String, String, double)>[
  ('index', Routes.settings, 1620),
  ('appearance', Routes.settingsPage('Appearance'), 1374),
  ('theme', Routes.settingsPage(themePage), 1600),
  ('home', Routes.settingsPage('Home and chats'), 896),
  ('chips', Routes.settingsPage(chipsPage), 1180),
  ('swipe', Routes.settingsPage(swipePage), 780),
  ('notifications', Routes.settingsPage('Notifications'), 1130),
  ('buttons', Routes.settingsPage(buttonsPage), 900),
  ('sorting', Routes.settingsPage('Sorting'), 780),
  ('otp', Routes.settingsPage('OTP'), 780),
  ('delivery', Routes.settingsPage('Delivery'), 780),
  ('transactions', Routes.settingsPage('Transactions'), 780),
  ('sending', Routes.settingsPage('Sending and SIM'), 1098),
  ('pictures', Routes.settingsPage('Pictures, audio and groups'), 780),
  ('privacy', Routes.settingsPage('Privacy and security'), 780),
  ('blocked', Routes.settingsPage('Blocked and clean-up'), 780),
  ('backup', Routes.settingsPage('Backup'), 780),
];

/// Name, page, the row to tap: boards SetHeader, MotionSet, SetSim, SetSwipe, BinOffAsk.
final sheets = <(String, String, List<String>)>[
  ('sheet_header', 'Appearance', ['Header']),
  ('sheet_motion', 'Appearance', ['Motion']),
  ('sheet_floating', 'Appearance', ['Floating header']),
  ('sheet_sim', 'Sending and SIM', ['SIM for new chats']),
  ('sheet_swipe', swipePage, ['Change']),
  ('sheet_bin', 'Blocked and clean-up', ['Recycle bin', 'Off']),
];

Future<void> open(WidgetTester t, String route, double height, {Brightness b = Brightness.light, double scale = 1}) async {
  await loadGoldenFonts();
  useBoard(t, height);
  t.platformDispatcher.platformBrightnessTestValue = b;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(
    await scope(const MsgApp(), overrides: [simsProvider.overrideWith((ref) => ['+91 90000 00101', '+91 90000 00102'])]),
  );
  await t.pumpAndSettle();
  ProviderScope.containerOf(t.element(find.byType(MsgApp))).read(routerProvider).push(route);
  await t.pumpAndSettle();
}

/// Taps each in turn, bringing it on screen first: a tap that misses opens nothing.
Future<void> tapThrough(WidgetTester t, List<String> taps) async {
  for (final tap in taps) {
    await Scrollable.ensureVisible(t.element(find.text(tap).first), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text(tap).first);
    if (tap == 'Floating header') {
      // Its pages scroll for as long as it is open: 3.4 s in, a little way back up.
      for (var i = 0; i < 68; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      continue;
    }
    await t.pumpAndSettle();
  }
  expect(find.byType(BottomSheet), findsOneWidget);
}

Future<void> shot(WidgetTester t, String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));

void main() {
  for (final b in Brightness.values) {
    for (final (name, route, height) in pages) {
      testWidgets('$name ${b.name}', (t) async {
        await open(t, route, height, b: b);
        await shot(t, '$name.${b.name}');
      });
    }
    for (final (name, page, taps) in sheets) {
      testWidgets('$name ${b.name}', (t) async {
        await open(t, Routes.settingsPage(page), 780, b: b);
        await tapThrough(t, taps);
        await shot(t, '$name.${b.name}');
      });
    }
    for (final (name, query) in [('search', 'dark'), ('search_none', 'widget')]) {
      testWidgets('$name ${b.name}', (t) async {
        await open(t, Routes.settings, 780, b: b);
        await t.tap(find.bySemanticsLabel('Search settings'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), query);
        await t.pumpAndSettle();
        await shot(t, '$name.${b.name}');
      });
    }
  }

  // Text at twice the size: nothing overflows, anywhere down the page.
  for (final (name, route, _) in pages) {
    testWidgets('$name at text scale 2', (t) async {
      await open(t, route, 780, scale: 2);
      await shot(t, '$name.large');
      final scrollable = find.byType(Scrollable).last;
      for (var i = 0; i < 20; i++) {
        await t.drag(scrollable, const Offset(0, -500), warnIfMissed: false);
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
  for (final (name, page, taps) in sheets) {
    testWidgets('$name at text scale 2', (t) async {
      await open(t, Routes.settingsPage(page), 780, scale: 2);
      await tapThrough(t, taps);
      expect(t.takeException(), isNull);
    });
  }
}
