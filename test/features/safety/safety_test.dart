import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/features/safety/rate_sheet.dart';
import 'package:messages/features/settings/settings_model.dart';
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
    await t.tap(find.text('Continue'));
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

  String mailed(FakeSafety safety, String subject) =>
      verify(() => safety.api.sendMail(subject, captureAny())).captured.single as String;
  const versions = 'Messages 1.0.0\nGoogle Pixel 8\nAndroid 16';
  String preview_(WidgetTester t) => t.widget<TextField>(find.byType(TextField).last).controller!.text;

  Future<FakeSafety> at(WidgetTester t, String path, {void Function(FakeSafety)? set, FakeEngine? engine}) async {
    final safety = FakeSafety();
    set?.call(safety);
    await pumpApp(t, engine ?? sampleEngine(), overrides: safety.overrides);
    await goTo(t, path);
    return safety;
  }

  testWidgets('a report without a chat holds the description and the versions, and offers no message', (t) async {
    final safety = await at(t, Routes.report);
    expect(find.text('Add masked message'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'It is stuck.');
    await settle(t);
    expect(find.text('12 of 500'), findsOneWidget);
    await t.tap(find.text('Open email'));
    await settle(t);
    expect(mailed(safety, 'Messages: Other'), 'It is stuck.\n\n$versions');
    verifyNever(() => safety.api.maskedMessage(any()));
  });

  testWidgets('a chat without a message to mask offers none', (t) async {
    await at(t, Routes.reportFrom(1), set: (s) => s.masked = null);
    expect(find.text('Add masked message'), findsNothing);
    expect(preview_(t), versions);
  });

  testWidgets('from a chat the masked message goes in until it is switched off', (t) async {
    final safety = await at(t, Routes.reportFrom(1));
    expect(preview_(t), '${safety.masked}\n\n$versions');
    await t.tap(find.text('Add masked message'));
    await settle(t);
    expect(preview_(t), versions);
  });

  testWidgets('an edited preview is kept, and the switch takes only the message out of it', (t) async {
    final safety = await at(t, Routes.reportFrom(1));
    await t.enterText(find.byType(TextField).last, 'Mine.\n\n${safety.masked}\n\n$versions');
    await t.enterText(find.byType(TextField).first, 'Later words.');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await Scrollable.ensureVisible(t.element(find.text('Other')), alignment: 0.5);
    await settle(t);
    await t.tap(find.text('Other'));
    await settle(t);
    await t.tap(find.text('Missed transaction'));
    await settle(t);
    expect(preview_(t), 'Mine.\n\n${safety.masked}\n\n$versions');
    await t.ensureVisible(find.text('Add masked message'));
    await t.tap(find.text('Add masked message'));
    await settle(t);
    await t.tap(find.text('Open email'));
    await settle(t);
    expect(mailed(safety, 'Messages: Missed transaction'), 'Mine.\n\n$versions');
  });

  testWidgets('a masked message that was rewritten is not taken out behind the person\'s back', (t) async {
    await at(t, Routes.reportFrom(1));
    await t.enterText(find.byType(TextField).last, 'Rewritten.');
    await t.ensureVisible(find.text('Add masked message'));
    await t.tap(find.text('Add masked message'));
    await settle(t);
    expect(preview_(t), 'Rewritten.');
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('You changed that message. Delete it in the preview.'), findsOneWidget);
    await drainSnack(t);
  });

  testWidgets('empty feedback is not sent: the field says so and takes the keyboard', (t) async {
    final safety = await at(t, Routes.feedback);
    await t.enterText(find.byType(TextField), '  ');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await t.tap(find.text('Send feedback'));
    await settle(t);
    expect(find.text('Write your message first.'), findsOneWidget);
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    verifyNever(() => safety.api.sendMail(any(), any()));

    await t.enterText(find.byType(TextField), 'Colours, please.');
    await settle(t);
    expect(find.text('Write your message first.'), findsNothing);
    await t.tap(find.text('Send feedback'));
    await settle(t);
    expect(mailed(safety, 'Messages: Bug report'), 'Colours, please.\n\n$versions');
  });

  testWidgets('without an email app feedback says where to write', (t) async {
    await at(t, Routes.feedback, set: (s) => when(() => s.api.sendMail(any(), any())).thenAnswer((_) async => false));
    await t.enterText(find.byType(TextField), 'Hello');
    await t.tap(find.text('Send feedback'));
    await settle(t);
    expect(find.text('No email app found. Write to singhgautam.dev@gmail.com.'), findsOneWidget);
    await drainSnack(t);
  });

  testWidgets('the export page says what goes in', (t) async {
    await at(t, Routes.settingsPage(exportPage));
    expect(find.text('9,640 SMS and MMS, 2 Mar 2024 to 8 Jan 2027'), findsOneWidget);
    expect(find.text('360 codes you received'), findsOneWidget);
    expect(find.text('MMS attachments, 48 MB'), findsOneWidget);
  });

  testWidgets('without the numbers the export page has words, never zeros', (t) async {
    await at(t, Routes.settingsPage(exportPage), set: (s) => s.info = null);
    expect(find.text('SMS and MMS'), findsOneWidget);
    expect(find.text('Codes you received'), findsOneWidget);
    expect(find.text('MMS attachments'), findsOneWidget);
    expect(find.textContaining('0'), findsNothing);
  });

  testWidgets('the rate sheet opens the store from its stars and from its button, and asks nothing', (t) async {
    final engine = sampleEngine();
    when(() => engine.system.openLink(any())).thenAnswer((_) async => true);
    final safety = FakeSafety();
    await pumpApp(t, engine, overrides: safety.overrides);
    for (final target in [find.bySemanticsLabel('Five stars, rate on Google Play'), find.text('Rate on Google Play')]) {
      showRateSheet(t.element(find.byType(Scaffold).first));
      await settle(t);
      await t.tap(target);
      await settle(t);
      expect(find.text('Enjoying Messages?'), findsNothing);
    }
    verify(() => engine.system.openLink('https://play.google.com/store/apps/details?id=com.grs.sms')).called(2);

    showRateSheet(t.element(find.byType(Scaffold).first));
    await settle(t);
    await t.tap(find.text('Send feedback instead'));
    await settle(t);
    expect(find.text('Feedback type'.toUpperCase()), findsOneWidget);
  });

  testWidgets('About ends with the other apps in Google Play', (t) async {
    final engine = sampleEngine();
    when(() => engine.system.openLink(any())).thenAnswer((_) async => true);
    await at(t, Routes.about, engine: engine);
    await t.ensureVisible(find.text('More apps from me'));
    await t.tap(find.text('More apps from me'));
    verify(() => engine.system.openLink('https://play.google.com/store/apps/developer?id=Gautam+Rajeev+Singh')).called(1);
    expect(find.text('MORE FROM GAUTAM'), findsNothing);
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
