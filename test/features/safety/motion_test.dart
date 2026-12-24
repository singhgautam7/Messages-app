import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/features/safety/lock_gate.dart';
import 'package:messages/features/safety/lock_screen.dart';
import 'package:messages/shared/widgets/msg_progress.dart';

import '../home/support.dart';
import 'support.dart';

void main() {
  Future<FakeSafety> open(WidgetTester t, String motion, String? path, {void Function(FakeSafety)? set, Map<String, Object> prefs = const {}}) async {
    final safety = FakeSafety();
    set?.call(safety);
    await pumpApp(t, sampleEngine(), prefs: {'ui.motion': motion, ...prefs}, overrides: safety.overrides);
    if (path != null) await goTo(t, path);
    return safety;
  }

  /// How solid [of] is: every fade above it, multiplied.
  double solid(WidgetTester t, Finder of) => [
    for (final f in t.widgetList<FadeTransition>(find.ancestor(of: of, matching: find.byType(FadeTransition)))) f.opacity.value,
  ].fold(1.0, (a, b) => a * b);

  for (final level in ['expressive', 'off']) {
    testWidgets('app lock covers in one frame and leaves with a fade ($level)', (t) async {
      final safety = await open(t, level, null, prefs: {lockPref: true}, set: (s) {
        s.lock = SafetyLock(enabled: true, locked: false, deviceSecure: true);
      });
      expect(find.byType(LockScreen), findsNothing);
      safety.lock = SafetyLock(enabled: true, locked: true, deviceSecure: true);
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await t.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      // Opaque from its first frame: only what is on it rises in.
      expect(solid(t, find.byType(LockScreen)), 1);
      await settle(t);
      safety.pass = true;
      await t.tap(find.byIcon(Icons.fingerprint_rounded));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      if (level == 'off') {
        expect(find.byType(LockScreen), findsNothing);
      } else {
        expect(solid(t, find.byType(LockScreen)), allOf(greaterThan(0), lessThan(1)));
        await settle(t);
        expect(find.byType(LockScreen), findsNothing);
      }
    });
  }

  testWidgets('a permission row turns from its button into OK', (t) async {
    final engine = sampleEngine();
    Status status(bool mic) {
      return Status(
        isDefault: true, wasDefault: true, sms: true, storageFull: false, sims: 1, importDone: 0, importTotal: 0, contacts: true, phone: true, notifications: true,
        fullScreen: true, exactAlarms: true, backgroundRestricted: false, microphone: mic,
      );
    }

    engine.status = status(false);
    await pumpApp(t, engine, prefs: {'ui.motion': 'expressive'}, height: 1000, overrides: FakeSafety().overrides);
    await goTo(t, Routes.permissions);
    engine.status = status(true);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(find.text('Allow'), findsOneWidget);
    await settle(t);
    expect(find.text('Allow'), findsNothing);
  });

  testWidgets('an answer opens with a turning chevron', (t) async {
    await open(t, 'expressive', Routes.faq);
    await t.tap(find.text('Why are small payments missing?'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    final turn = t.widgetList<Transform>(find.descendant(of: find.byType(ChevronTurn).at(1), matching: find.byType(Transform))).first;
    expect(turn.transform.entry(0, 0), allOf(lessThan(1), greaterThan(-1)));
    await settle(t);
    expect(t.widget<ChevronTurn>(find.byType(ChevronTurn).at(1)).expanded, isTrue);
  });

  testWidgets('a backup phase turns into the next', (t) async {
    final safety = await open(t, 'expressive', Routes.backup, set: (s) {
      s.status = backupStatus(SafetyPhase.writing, done: 10, total: 100);
    });
    safety.status = backupStatus(SafetyPhase.saved, done: 100);
    await t.tap(find.text('Cancel'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(MsgLinearProgress), findsOneWidget);
    expect(find.text('Backup saved'), findsOneWidget);
    await settle(t);
    expect(find.byType(MsgLinearProgress), findsNothing);
  });
}
