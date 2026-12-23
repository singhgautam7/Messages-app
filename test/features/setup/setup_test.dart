import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/features/compose/compose_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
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
}
