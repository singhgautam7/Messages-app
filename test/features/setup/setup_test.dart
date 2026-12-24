import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/features/compose/compose_api.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/safety/about_page.dart' show AppIcon;
import 'package:messages/shared/widgets/category_icon.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class _MockCompose extends Mock implements ComposeApi {}

FakeEngine _noRole({bool was = false}) {
  final e = sampleEngine();
  e.status
    ..isDefault = false
    ..wasDefault = was;
  when(e.system.requestRole).thenAnswer((_) async => false);
  return e;
}

void _grant(FakeEngine e) => when(e.system.requestRole).thenAnswer((_) async {
  e.status.isDefault = true;
  return true;
});

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text));
  await settle(t);
}

Future<void> _icon(WidgetTester t) async {
  await t.runAsync(() => precacheImage(const AssetImage('assets/legal/icon.png'), t.element(find.byType(MaterialApp))));
  await settle(t);
}

void main() {
  for (final mode in ['light', 'dark']) {
    Future<void> golden(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));

    testWidgets('first run $mode', (t) async {
      final e = _noRole();
      e.status
        ..phone = false
        ..notifications = false;
      await pumpApp(t, e, prefs: {'ui.theme': mode});
      await _icon(t);
      await golden('welcome');
      await _tap(t, 'Get started');
      await golden('before_switch');
      await _tap(t, 'Done, continue');
      await golden('make_default');
      await _tap(t, 'Set as default');
      await golden('default_refused');
      await _tap(t, 'Not now');
      _grant(e);
      await _tap(t, 'Set as default');
      await golden('setup_permissions');
      await _tap(t, 'Continue');
      await golden('terms');
      // Nothing until all three are ticked.
      await _tap(t, 'Agree and continue');
      expect(find.text('Meera'), findsNothing);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byType(Checkbox).at(i));
      }
      await settle(t);
      await _tap(t, 'Agree and continue');
      expect(find.text('Meera'), findsOneWidget);
    });

    testWidgets('role lost and storage full $mode', (t) async {
      final e = _noRole(was: true);
      final compose = _MockCompose();
      when(() => compose.scheduled(any())).thenAnswer(
        (_) async => [ComposeScheduled(id: 1, chatId: 1, title: 'Meera', text: 'See you', atMs: 0, missed: false)],
      );
      await pumpApp(t, e, prefs: {'ui.theme': mode}, overrides: [composeApiProvider.overrideWithValue(compose)]);
      await settle(t);
      await golden('role_lost');
      e.status
        ..isDefault = true
        ..storageFull = true;
      e.emit(StatusEvent(reason: 'storage'));
      await settle(t);
      await golden('storage_full');
      await _tap(t, 'Read my messages');
      expect(find.text('Meera'), findsOneWidget);
    });
  }

  testWidgets('a first run goes on where it stopped', (t) async {
    final e = sampleEngine();
    await pumpApp(t, e, prefs: {'setup.step': 4});
    expect(find.text('One last thing'), findsOneWidget);
  });

  testWidgets('whoever already had the role sees Home', (t) async {
    await pumpApp(t, sampleEngine());
    expect(find.text('Meera'), findsOneWidget);
  });

  group('motion', () {
    Future<void> welcome(WidgetTester t, String motion, [FakeEngine? e]) async {
      await pumpApp(t, e ?? _noRole(), prefs: {'ui.motion': motion}, settled: false);
      await t.pump();
      await t.pump();
      expect(find.text('Get started'), findsOneWidget);
    }

    testWidgets('the welcome flies its tiles into the icon, once', (t) async {
      await welcome(t, 'expressive');
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(CategoryIcon), findsNWidgets(6));
      final apart = (t.getCenter(find.byType(CategoryIcon).first) - t.getCenter(find.byType(AppIcon))).distance;
      expect(apart, greaterThan(100));
      await t.pump(const Duration(milliseconds: 500));
      expect((t.getCenter(find.byType(CategoryIcon).first) - t.getCenter(find.byType(AppIcon))).distance, lessThan(apart / 2));
      await settle(t, 16);
      expect(find.byType(CategoryIcon), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
      await _tap(t, 'Get started');
      await t.tap(find.byTooltip('Back'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(CategoryIcon), findsNothing);
    });

    testWidgets('Get started works from the first frame, and the next step comes from the right', (t) async {
      await welcome(t, 'expressive');
      await t.tap(find.text('Get started'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      final half = t.getTopLeft(find.text('Before you switch')).dx;
      final button = t.getRect(find.byType(Scaffold).last);
      await settle(t);
      final end = t.getTopLeft(find.text('Before you switch')).dx;
      expect(half, greaterThan(end + 20));
      expect(t.getRect(find.byType(Scaffold).last), button);
      await t.tap(find.byTooltip('Back'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(t.getTopLeft(find.text('Before you switch')).dx, greaterThan(end + 20));
      expect(t.getTopLeft(find.text('Every text, in its place')).dx, lessThan(end));
      await settle(t);
      expect(find.text('Before you switch'), findsNothing);
    });

    testWidgets('setup fades through to Home', (t) async {
      final e = sampleEngine();
      await pumpApp(t, e, prefs: {'ui.motion': 'expressive', 'setup.step': 4});
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byType(Checkbox).at(i));
      }
      await settle(t);
      await t.tap(find.text('Agree and continue'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(find.text('One last thing'), findsOneWidget);
      expect(find.byType(HomePage), findsOneWidget);
      await settle(t);
      expect(find.text('One last thing'), findsNothing);
    });

    testWidgets('Off: everything is at its end on the next frame', (t) async {
      await welcome(t, 'off');
      expect(find.byType(CategoryIcon), findsNothing);
      await t.tap(find.text('Get started'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 1));
      expect(find.text('Every text, in its place'), findsNothing);
      final at = t.getTopLeft(find.text('Before you switch'));
      await settle(t);
      expect(t.getTopLeft(find.text('Before you switch')), at);
    });
  });
}
