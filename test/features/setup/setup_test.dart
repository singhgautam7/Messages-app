import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

FakeEngine _noRole({bool was = false, bool grant = false}) {
  final e = sampleEngine();
  e.status
    ..isDefault = false
    ..wasDefault = was;
  when(e.system.requestRole).thenAnswer((_) async {
    e.status.isDefault = grant;
    return grant;
  });
  return e;
}

void main() {
  for (final mode in ['light', 'dark']) {
    for (final (name, was, refuse) in [('make_default', false, false), ('default_refused', false, true), ('role_lost', true, false)]) {
      testWidgets('$name $mode', (t) async {
        await pumpApp(t, _noRole(was: was), prefs: {'ui.theme': mode});
        if (refuse) {
          await t.tap(find.text('Set as default'));
          await settle(t);
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
      });
    }
  }

  testWidgets('first run: refused, not now, then granted shows Home', (t) async {
    final e = _noRole();
    await pumpApp(t, e);
    expect(find.text('Make Messages your SMS app'), findsOneWidget);
    await t.tap(find.text('Set as default'));
    await settle(t);
    expect(find.text('Set Messages as your SMS app to use it.'), findsOneWidget);
    await t.tap(find.text('Not now'));
    await settle(t);
    expect(find.text('Make Messages your SMS app'), findsOneWidget);
    when(e.system.requestRole).thenAnswer((_) async {
      e.status.isDefault = true;
      return true;
    });
    await t.tap(find.text('Set as default'));
    await settle(t);
    expect(find.text('Meera'), findsOneWidget);
  });

  testWidgets('role lost, and it comes back by an event', (t) async {
    final e = _noRole(was: true);
    await pumpApp(t, e);
    expect(find.textContaining('no longer your SMS app'), findsOneWidget);
    e.status.isDefault = true;
    e.emit(StatusEvent(reason: 'role'));
    await settle(t);
    expect(find.text('Meera'), findsOneWidget);
  });
}
