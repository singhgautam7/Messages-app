import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/features/settings/settings_model.dart';

import '../home/support.dart';
import '../safety/support.dart' show FakeSafety, goTo;

void main() {
  Future<void> open(WidgetTester t, String path, {String motion = 'expressive'}) async {
    await pumpApp(t, sampleEngine(), prefs: {'ui.motion': motion}, height: 900, overrides: FakeSafety().overrides);
    await goTo(t, path);
  }

  testWidgets('a choice sheet slides up from the bottom', (t) async {
    await open(t, Routes.settingsPage('Appearance'));
    await t.ensureVisible(find.text('Motion'));
    await settle(t);
    await t.tap(find.text('Motion'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final half = t.getTopLeft(find.text('Auto').last).dy;
    await settle(t);
    expect(half, greaterThan(t.getTopLeft(find.text('Auto').last).dy));
  });

  for (final motion in ['expressive', 'off']) {
    testWidgets('the pages turn into what the search found ($motion)', (t) async {
      await open(t, Routes.settings, motion: motion);
      await t.tap(find.byIcon(Icons.search_rounded));
      await settle(t);
      await t.enterText(find.byType(TextField), 'pinch');
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      final old = find.text(settingsIndex.values.first.values.first.line);
      expect(old, motion == 'off' ? findsNothing : findsOneWidget);
      await settle(t);
      expect(old, findsNothing);
      expect(find.text('Pinch to zoom text'), findsOneWidget);
    });
  }

  testWidgets('a value at the end of a row turns into the new one', (t) async {
    await open(t, Routes.settingsPage('Appearance'));
    await t.ensureVisible(find.text('Motion'));
    await settle(t);
    await t.tap(find.text('Motion'));
    await settle(t);
    await t.tap(find.text('Subtle'));
    await t.pump();
    // The sheet leaves and the row's words change under it.
    var both = false;
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
      both = both || (find.text('Expressive').evaluate().isNotEmpty && find.text('Subtle').evaluate().isNotEmpty);
    }
    expect(both, isTrue);
    await settle(t);
    expect(find.text('Expressive'), findsNothing);
  });
}
