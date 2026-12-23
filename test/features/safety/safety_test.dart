import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';
import 'support.dart';

void main() {
  testWidgets('a locked app hides Home until the prompt is passed, and again after it left', (t) async {
    final safety = FakeSafety()..lock = SafetyLock(enabled: true, locked: true, deviceSecure: true);
    await pumpApp(t, sampleEngine(), prefs: {'safety.appLock': true}, overrides: safety.overrides);
    expect(find.text('Messages is locked'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Meera')), findsNothing);
    verify(safety.api.unlock).called(1);

    safety.pass = true;
    await t.tap(find.byIcon(Icons.fingerprint_rounded));
    await settle(t);
    expect(find.text('Messages is locked'), findsNothing);
    expect(find.text('Meera'), findsOneWidget);
  });

  testWidgets('without app lock nothing is asked', (t) async {
    final safety = FakeSafety();
    await pumpApp(t, sampleEngine(), overrides: safety.overrides);
    expect(find.text('Meera'), findsOneWidget);
    verifyNever(safety.api.lockState);
    verifyNever(safety.api.unlock);
  });

  testWidgets('a password has to be typed twice; without one the file is open', (t) async {
    final safety = FakeSafety();
    await pumpApp(t, sampleEngine(), overrides: safety.overrides);
    await goTo(t, Routes.settingsPage('Backup'));
    await t.tap(find.text('Export'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'secret');
    await t.enterText(find.byType(TextField).last, 'secreT');
    await settle(t);
    expect(find.text("Passwords don't match."), findsOneWidget);
    await t.tap(find.text('Choose where to save'));
    await settle(t);
    verifyNever(() => safety.api.export(any(), any()));
    await t.enterText(find.byType(TextField).last, 'secret');
    await settle(t);
    await t.tap(find.text('Choose where to save'));
    await settle(t);
    final ui = verify(() => safety.api.export('secret', captureAny())).captured.single as String;
    expect(ui, contains('"ui.theme":"light"'));
  });

  testWidgets('a restore follows the engine to its end and takes the screen settings', (t) async {
    final safety = FakeSafety()..status = backupStatus(SafetyPhase.preview, preview: preview);
    final engine = sampleEngine();
    await pumpApp(t, engine, overrides: safety.overrides);
    await goTo(t, Routes.backup);
    expect(find.text('Restore 9,788 messages'), findsOneWidget);
    await t.tap(find.text('Restore 9,788 messages'));
    safety.status = SafetyBackupStatus(
      phase: SafetyPhase.restored, done: 1, total: 1, error: SafetyError.none, added: 9788, failed: 0, lastExportMs: 0,
      uiSettings: '{"ui.fabSide":"left"}',
    );
    engine.emit(DataEvent(what: 'backup'));
    await settle(t);
    expect(find.text('Restored 9,788 messages'), findsOneWidget);
    verify(safety.api.confirmRestore).called(1);
  });

  testWidgets('a report holds the version and the phone, and nothing from a message', (t) async {
    final safety = FakeSafety();
    await pumpApp(t, sampleEngine(), overrides: safety.overrides);
    await goTo(t, Routes.report);
    await t.tap(find.text('Open email'));
    await settle(t);
    final sent = verify(() => safety.api.sendMail('Messages: Other', captureAny())).captured.single as String;
    expect(sent, 'Other\n\n\nMessages 1.0.0\nGoogle Pixel 8\nAndroid 16');
  });

  testWidgets('permissions are read again on coming back from Android settings', (t) async {
    final safety = FakeSafety();
    final engine = sampleEngine();
    engine.status.microphone = false;
    await pumpApp(t, engine, height: 929, overrides: safety.overrides);
    await goTo(t, Routes.permissions);
    expect(find.text('Allow'), findsOneWidget);
    engine.status.microphone = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t);
    expect(find.text('Allow'), findsNothing);
  });
}
