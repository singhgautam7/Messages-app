import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/features/compose/compose_api.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/features/settings/settings_model.dart' show tourPage;
import 'package:messages/features/setup/tour_beat.dart';
import 'package:messages/features/setup/tour_scenes.dart';
import 'package:messages/features/setup/welcome_tour.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';

class _MockCompose extends Mock implements ComposeApi {}

FakeEngine _noRole({bool was = false}) {
  final e = sampleEngine();
  e.status
    ..isDefault = false
    ..wasDefault = was;
  when(e.system.requestRole).thenAnswer((_) async => false);
  when(() => e.system.declinePermission(any())).thenAnswer((_) async {});
  when(() => e.system.requestPermission(any())).thenAnswer((_) async => false);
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
  await settle(t);
}

void main() {
  for (final mode in ['light', 'dark']) {
    Future<void> golden(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));

    testWidgets('first run $mode', (t) async {
      final e = _noRole();
      e.status
        ..contacts = false
        ..phone = false
        ..notifications = false;
      await pumpApp(t, e, prefs: {'ui.theme': mode});
      await _icon(t);
      // The tour, every page at rest (motion is off). Next to the end.
      for (var i = 1; i <= 7; i++) {
        await golden('tour_$i');
        expect(find.text('Skip'), i < 7 ? findsOneWidget : findsNothing);
        // The button's ripple over, nothing is left to draw.
        await settle(t, 30);
        expect(t.binding.hasScheduledFrame, isFalse);
        if (i < 7) await _tap(t, 'Next');
      }
      await _tap(t, 'Get started');
      await golden('before_switch');
      await _tap(t, 'Done, continue');
      await golden('setup_permissions');
      await _tap(t, 'Continue');
      await golden('make_default');
      await _tap(t, 'Set as default');
      await golden('default_refused');
      await _tap(t, 'Not now');
      _grant(e);
      await _tap(t, 'Set as default');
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

  testWidgets('permissions come before the role, and Back walks the same way', (t) async {
    final e = _noRole();
    await pumpApp(t, e, prefs: {'setup.step': 1});
    await _tap(t, 'Done, continue');
    expect(find.text('Three permissions'), findsOneWidget);
    await _tap(t, 'Continue');
    expect(find.text('Make Messages your SMS app'), findsOneWidget);
    for (final title in ['Three permissions', 'Before you switch']) {
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text(title), findsOneWidget);
    }
  });

  testWidgets('a restart at every step lands on a page that goes on', (t) async {
    const pages = {
      0: ('Every SMS, in its place', 'One last thing'),
      1: ('Before you switch', 'One last thing'),
      2: ('Make Messages your SMS app', 'One last thing'),
      3: ('Three permissions', 'One last thing'),
      4: ('Make Messages your SMS app', 'One last thing'),
    };
    for (final MapEntry(key: step, value: (without, with_)) in pages.entries) {
      for (final role in [false, true]) {
        await t.pumpWidget(const SizedBox());
        await pumpApp(t, role ? sampleEngine() : _noRole(), prefs: {'setup.step': step});
        expect(find.text(role ? with_ : without), findsOneWidget, reason: 'step $step, role $role');
      }
    }
    // The role given some other way while the permissions page shows.
    final e = _noRole();
    await t.pumpWidget(const SizedBox());
    await pumpApp(t, e, prefs: {'setup.step': 3});
    e.status.isDefault = true;
    e.emit(StatusEvent(reason: 'role'));
    await settle(t);
    expect(find.text('One last thing'), findsOneWidget);
  });

  testWidgets('Continue declines what was skipped and asks for notifications once', (t) async {
    final e = _noRole();
    e.status
      ..contacts = false
      ..phone = true
      ..microphone = false
      ..notifications = false;
    await pumpApp(t, e, prefs: {'setup.step': 3});
    await _tap(t, 'Continue');
    verify(() => e.system.declinePermission(Permission.contacts)).called(1);
    verify(() => e.system.declinePermission(Permission.microphone)).called(1);
    verifyNever(() => e.system.declinePermission(Permission.phone));
    verifyNever(() => e.system.declinePermission(Permission.notifications));
    verify(() => e.system.requestPermission(Permission.notifications)).called(1);
    expect(find.text('Make Messages your SMS app'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    await _tap(t, 'Continue');
    verifyNever(() => e.system.requestPermission(any()));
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
      expect(find.text('Next'), findsOneWidget);
    }

    testWidgets('the picture plays only for the page in view, and only while it can be seen', (t) async {
      await welcome(t, 'expressive');
      await t.pump(const Duration(seconds: 1));
      Animation<double> of(int page) => t.widget<TourScene>(find.byWidgetPredicate((w) => w is TourScene && w.page == page)).t;
      expect((of(0) as AnimationController).value, closeTo(tourStart + 1 / 8, .03));
      expect(t.binding.hasScheduledFrame, isTrue);

      // A swipe that has not reached the next page: nothing plays, and that page shows its first elements.
      final drag = await t.startGesture(t.getCenter(find.byType(PageView)));
      await drag.moveBy(const Offset(-40, 0));
      await drag.moveBy(const Offset(-60, 0));
      await t.pump();
      expect((of(0) as AnimationController).isAnimating, isFalse);
      expect(of(1).value, tourStart);
      final held = of(0).value;
      // Past half way it is the current one and plays at once. The one left keeps its picture.
      await drag.moveBy(const Offset(-160, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect((of(1) as AnimationController).isAnimating, isTrue);
      expect(of(0).value, held);
      await drag.up();
      await settle(t, 30);
      expect((of(1) as AnimationController).isAnimating, isTrue);
      expect(t.getSize(find.byKey(const ValueKey('dot1'))).width, 24);
      expect(t.getSize(find.byKey(const ValueKey('dot0'))).width, 8);

      // The app away, then something over the tour.
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect((of(1) as AnimationController).isAnimating, isFalse);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect((of(1) as AnimationController).isAnimating, isTrue);
      showDialog<void>(context: t.element(find.byType(PageView)), builder: (_) => const SizedBox());
      await settle(t);
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('Skip goes to Before you switch, and Back from there to the tour', (t) async {
      await welcome(t, 'expressive');
      await t.tap(find.text('Skip'));
      await settle(t);
      expect(find.text('Before you switch'), findsOneWidget);
      expect(find.byType(WelcomeTour), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
      await t.tap(find.byTooltip('Back'));
      await t.pump();
      await settle(t);
      expect(find.byType(WelcomeTour), findsOneWidget);
    });

    testWidgets('Android back goes to the page before', (t) async {
      await welcome(t, 'off');
      await _tap(t, 'Next');
      expect(find.text('Your code, big and ready'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('Every SMS, in its place'), findsOneWidget);
    });

    testWidgets('Subtle: the pictures stand still', (t) async {
      await welcome(t, 'subtle');
      await settle(t, 20);
      expect(t.widget<TourScene>(find.byType(TourScene)).t.value, tourRest);
      expect(t.binding.hasScheduledFrame, isFalse);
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

    testWidgets('the largest text fits a small phone', (t) async {
      await pumpApp(t, _noRole(), width: 320, height: 640, textScale: 2);
      for (var i = 1; i <= 7; i++) {
        expect(t.takeException(), isNull);
        expect(t.getRect(find.text(i < 7 ? 'Next' : 'Get started')).bottom, lessThan(640));
        if (i < 7) await _tap(t, 'Next');
      }
    });
  });

  for (final mode in ['light', 'dark']) {
    testWidgets('the tour again $mode', (t) async {
      await pumpApp(t, sampleEngine(), prefs: {'ui.theme': mode});
      GoRouter.of(t.element(find.byType(HomePage))).push(Routes.settingsPage(tourPage));
      await settle(t);
      await _icon(t);
      expect(find.text('Skip'), findsNothing);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tour_replay.$mode.png'));
      for (var i = 1; i < 7; i++) {
        await _tap(t, 'Next');
      }
      expect(find.text('Close'), findsOneWidget);
      await _tap(t, 'Done');
      expect(find.text('Meera'), findsOneWidget);
      GoRouter.of(t.element(find.byType(HomePage))).push(Routes.settingsPage(tourPage));
      await settle(t);
      await _tap(t, 'Next');
      await _tap(t, 'Close');
      expect(find.byType(WelcomeTour), findsNothing);
    });
  }

  testWidgets('no page of the tour is ever empty for long', (t) async {
    await pumpApp(t, _noRole(), prefs: {'ui.motion': 'expressive'}, settled: false);
    await t.pump();
    await t.pump();
    for (var page = 0; page < tourPages.length; page++) {
      final scene = find.byWidgetPredicate((w) => w is TourScene && w.page == page);
      final loop = t.widget<TourScene>(scene).t as AnimationController;
      // The elements themselves, not what fades inside them.
      final fades = find.descendant(of: scene, matching: find.byType(FadeTransition)).evaluate().where((e) {
        var inner = false;
        e.visitAncestorElements((a) {
          inner = a.widget is FadeTransition;
          return !inner && a.widget is! TourScene;
        });
        return !inner;
      }).map((e) => (e.widget as FadeTransition).opacity).toList();
      var empty = 0;
      // One round at 100 ms marks, and into the next.
      final marks = [for (var v = tourStart; v < tourEnd; v += .1 / 8) v, tourEnd, tourStart];
      for (final v in marks) {
        loop.value = v;
        empty = fades.any((o) => o.value >= .1) ? 0 : empty + 1;
        expect(empty, lessThanOrEqualTo(2), reason: 'page $page at $v');
      }
      expect((loop..value = tourStart).isAnimating, isFalse);
      expect(fades.any((o) => o.value > .5), isTrue, reason: 'page $page starts with something there');
      if (page < tourPages.length - 1) {
        await t.tap(find.text('Next'));
        for (var f = 0; f < 12; f++) {
          await t.pump(const Duration(milliseconds: 50));
        }
      }
    }
  });

  testWidgets('the loop half way: page 1 at 1.6 s, page 4 at 3 s', (t) async {
    await pumpApp(t, _noRole(), prefs: {'ui.motion': 'expressive'}, settled: false);
    await t.pump();
    await t.pump();
    AnimationController loop(int page) =>
        t.widget<TourScene>(find.byWidgetPredicate((w) => w is TourScene && w.page == page)).t as AnimationController;
    loop(0)
      ..stop()
      ..value = 1.6 / 8;
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tour_mid_1.png'));
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('Next'));
      for (var f = 0; f < 12; f++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
    loop(3)
      ..stop()
      ..value = 3 / 8;
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tour_mid_4.png'));
  });
}
