import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/library/analytics_page.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

FakeEngine _engine({int sims = 2, Future<Analytics> Function(Chip? chip, int? sim)? answer}) {
  final e = libraryEngine();
  e.status = Status(
    isDefault: true, wasDefault: true, sms: true, contacts: true, phone: true, microphone: true, notifications: true, //
    exactAlarms: true, fullScreen: true, backgroundRestricted: false, storageFull: false, sims: sims, importDone: 0, importTotal: 0,
  );
  if (answer != null) {
    when(() => e.chats.analytics(any(), any(), any(), any(), any(), any()))
        .thenAnswer((i) => answer(i.positionalArguments[4] as Chip?, i.positionalArguments[5] as int?));
  }
  return e;
}

Future<void> _open(WidgetTester t, FakeEngine e, {Map<String, Object> prefs = const {}, double height = 1900, double textScale = 1}) async {
  await pumpApp(t, e, prefs: prefs, height: height, textScale: textScale);
  GoRouter.of(t.element(find.byType(Scaffold).first)).push(Routes.analytics);
  await settle(t);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await settle(t);
}

int _ms(int y, int m, [int d = 1, int h = 0, int min = 0]) => DateTime(y, m, d, h, min).millisecondsSinceEpoch;

void main() {
  test('the period before has the same days, and a short month ends', () {
    expect(Period.month.previous(DateTime(2027, 1, 8, 18, 40)), (DateTime(2026, 12), DateTime(2026, 12, 8, 18, 40)));
    expect(Period.month.previous(DateTime(2027, 3, 31, 9)), (DateTime(2027, 2), DateTime(2027, 3)));
    expect(Period.quarter.previous(DateTime(2027, 5, 31, 9)), (DateTime(2026, 12), DateTime(2027, 3)));
    expect(Period.year.previous(DateTime(2028, 2, 29, 9)), (DateTime(2027), DateTime(2027, 3)));
  });

  test('the comparison in words', () {
    String say(int now, int before, [String of = 'November']) => comparison(now, before, of).$2;
    expect(say(112, 100), '12% more than the same days in November');
    expect(say(92, 100), '8% fewer than the same days in November');
    expect(say(100, 100), 'As many as in the same days in November');
    expect(say(1001, 1000), '1% more than the same days in November');
    expect(say(5, 0), 'None in the same days of November');
    expect(say(5, 4, 'the 3 months before'), '25% more than the same days of the 3 months before');
    expect(comparison(3, 9, 'May').$1, Icons.arrow_downward_rounded);
  });

  test('the busiest hour and day in words', () {
    List<int> peak(int at, int n) => [for (var i = 0; i < n; i++) i == at ? 5 : 1];
    expect(busiest(peak(10, 24), peak(0, 7), h24: false), 'Most arrive between 10 and 11 AM, and on Mondays');
    expect(busiest(peak(11, 24), peak(6, 7), h24: false), 'Most arrive between 11 AM and 12 PM, and on Sundays');
    expect(busiest(peak(23, 24), peak(4, 7), h24: false), 'Most arrive between 11 PM and 12 AM, and on Fridays');
    expect(busiest(peak(10, 24), peak(0, 7), h24: true), 'Most arrive between 10:00 and 11:00, and on Mondays');
  });

  testWidgets('filters ask the engine for what they show, and clear', (t) async {
    final e = _engine();
    await _open(t, e);
    List<dynamic> asked() =>
        verify(() => e.chats.analytics(captureAny(), captureAny(), captureAny(), captureAny(), captureAny(), captureAny())).captured;

    final month = [_ms(2027, 1), 'day', _ms(2026, 12), _ms(2026, 12, 8, 18, 40)];
    expect(asked(), [...month, null, null]);
    expect(find.text('13% more than the same days in December'), findsOneWidget);
    expect(find.text('parcels received'), findsOneWidget);

    await _tap(t, find.text('All categories'));
    await _tap(t, find.text('Personal').last);
    expect(asked(), [...month, Chip.personal, null]);
    expect(find.text('parcels received'), findsNothing);

    await _tap(t, find.text('Both SIMs'));
    await _tap(t, find.text('SIM 2'));
    expect(asked(), [...month, Chip.personal, 2]);

    await _tap(t, find.bySemanticsLabel('Clear category Personal'));
    expect(asked(), [...month, null, 2]);
    await _tap(t, find.bySemanticsLabel('Clear SIM 2'));
    expect(asked(), [...month, null, null]);

    // A row of By category sets the filter, and takes it off again.
    await _tap(t, find.text('Delivery'));
    expect(asked(), [...month, Chip.delivery, null]);
    expect(find.text('parcels received'), findsOneWidget);
    await _tap(t, find.text('Delivery').last);
    expect(asked(), [...month, null, null]);

    await _tap(t, find.text('Year'));
    expect(asked(), [_ms(2027, 1), 'month', _ms(2026, 1), _ms(2026, 1, 8, 18, 40), null, null]);
  });

  testWidgets('one SIM has no SIM filter, and no history no comparison', (t) async {
    await _open(t, _engine(sims: 1, answer: (_, _) async => analytics(previous: null, scams: 0, media: 0)));
    expect(find.text('Both SIMs'), findsNothing);
    expect(find.textContaining('the same days'), findsNothing);
    expect(find.text('scam warnings'), findsNothing);
    expect(find.text('picture messages'), findsNothing);
  });

  testWidgets('a count in the thousands stays on one line', (t) async {
    await _open(t, _engine(answer: (_, _) async => analytics(promotional: 11937)));
    expect(t.getSize(find.text('11,937').last).height, t.getSize(find.text('28').last).height);
  });

  testWidgets('a filter that finds nothing can be cleared', (t) async {
    await _open(t, _engine(answer: (chip, _) async => chip == null ? analytics() : analytics(received: 0, sent: 0)));
    await _tap(t, find.text('Delivery'));
    expect(find.text('Nothing here'), findsOneWidget);
    await _tap(t, find.text('Clear filters'));
    expect(find.text('Busiest times'), findsOneWidget);
  });

  testWidgets('a late answer to an earlier filter is dropped, the old numbers stay meanwhile', (t) async {
    final slow = Completer<Analytics>();
    await _open(t, _engine(answer: (chip, sim) => chip == null ? Future.value(analytics()) : (sim == null ? slow.future : Future.value(analytics(received: 7)))));
    await _tap(t, find.text('Personal'));
    expect(find.text('107'), findsOneWidget);
    await _tap(t, find.text('Both SIMs'));
    await _tap(t, find.text('SIM 1'));
    expect(find.text('7'), findsWidgets);
    slow.complete(analytics(received: 555));
    await settle(t);
    expect(find.text('555'), findsNothing);
  });

  for (final mode in ['light', 'dark']) {
    Future<void> golden(WidgetTester t, String name) =>
        expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));

    testWidgets('analytics $mode', (t) async {
      await _open(t, _engine(), prefs: {'ui.theme': mode}, height: 1900);
      await golden(t, 'analytics');
    });

    testWidgets('analytics filtered $mode', (t) async {
      await _open(t, _engine(answer: (_, _) async => analytics(previous: 120)), prefs: {'ui.theme': mode}, height: 1750);
      await _tap(t, find.text('Personal'));
      await _tap(t, find.text('Both SIMs'));
      await _tap(t, find.text('SIM 1'));
      await golden(t, 'analytics_filtered');
    });

    testWidgets('analytics at the largest text $mode', (t) async {
      await _open(t, _engine(), prefs: {'ui.theme': mode}, height: 3300, textScale: 2);
      await golden(t, 'analytics_large');
    });
  }
}
