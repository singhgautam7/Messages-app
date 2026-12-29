import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/features/safety/about_page.dart';
import 'package:messages/features/safety/rate_sheet.dart';
import 'package:messages/features/settings/settings_model.dart';
import 'package:messages/shared/widgets/msg_list.dart';
import 'package:mocktail/mocktail.dart';

import '../home/support.dart';
import 'support.dart';

void board(
  String name,
  String? path, {
  void Function(FakeSafety, FakeEngine)? set,
  double height = 780,
  Map<String, Object> prefs = const {},
  Future<void> Function(WidgetTester)? open,
}) {
  for (final mode in ['light', 'dark']) {
    testWidgets('$name $mode', (t) async {
      // A text loaded by the last test would never arrive in this one.
      rootBundle.clear();
      final safety = FakeSafety();
      final engine = sampleEngine();
      set?.call(safety, engine);
      await pumpApp(t, engine, prefs: {...prefs, 'ui.theme': mode}, height: height, overrides: safety.overrides);
      if (path != null) {
        await goTo(t, path);
        await settle(t);
      }
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
    });
  }
}

void main() {
  // The serif line of About and the preview of a report, which the shared golden fonts leave out.
  setUpAll(() async {
    await (FontLoader('InstrumentSerif')..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Italic.ttf'))).load();
    await (FontLoader('JetBrainsMono')..addFont(rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'))).load();
  });
  board('permissions', Routes.permissions, height: 929, set: (s, e) => e.status
    ..exactAlarms = false
    ..microphone = false
    ..backgroundRestricted = true);
  board('faq', Routes.faq, open: (t) async {
    await t.tap(find.text('Why no chat features (RCS)?'));
    await settle(t);
  });
  board('about', Routes.about);
  board('whats_new', whatsNewPath, height: 1420, set: (s, e) => when(s.api.appInfo).thenAnswer(
    (_) async => SafetyAppInfo(version: '1.1.0', model: 'Google Pixel 8', android: '16'),
  ));
  board('privacy_policy', privacyPath, height: 1900);
  board('terms', termsPath);
  board('licences', Routes.licences, height: 2000);
  board('licence_open', Routes.licences, open: (t) async {
    final card = find.widgetWithText(MsgListRow, 'fl_chart');
    await t.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).last);
    await Scrollable.ensureVisible(t.element(card), alignment: 0.3);
    await settle(t);
    await t.tap(card);
    await settle(t);
  });
  for (final (name, path) in [('whats new', whatsNewPath), ('privacy', privacyPath), ('licences', Routes.licences)]) {
    testWidgets('$name at text scale 2', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearAllTestValues);
      rootBundle.clear();
      await pumpApp(t, sampleEngine(), overrides: FakeSafety().overrides);
      await goTo(t, path);
      await settle(t);
      for (var i = 0; i < 20; i++) {
        await t.drag(find.byType(Scrollable).last, const Offset(0, -500), warnIfMissed: false);
        await t.pump();
      }
      await settle(t);
      expect(t.takeException(), isNull);
    });
  }
  board('report', Routes.reportFrom(1), height: 834, open: (t) async {
    await t.tap(find.text('Other'));
    await settle(t);
    await t.tap(find.text('Wrong amount or account'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'The amount shows twice when I open the transaction. It should be 1,299 only.');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  board('report_pick', Routes.reportFrom(1), open: (t) async {
    await t.tap(find.text('Other'));
    await settle(t);
  });
  board('backup', Routes.settingsPage('Backup'));
  board('export', Routes.settingsPage(exportPage));
  board('password', Routes.settingsPage(exportPage), open: (t) async {
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'secret123456');
    await t.enterText(find.byType(TextField).last, 'secret123456');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  board('feedback', Routes.feedback, open: (t) async {
    await t.tap(find.text('Feature request'));
    await t.enterText(find.byType(TextField), 'Please let me pick the colour of each category.');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  board('feedback_empty', Routes.feedback, open: (t) async {
    await t.tap(find.text('Send feedback'));
    await settle(t);
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  board('rate_sheet', null, open: (t) async {
    showRateSheet(t.element(find.byType(Scaffold).first));
    await settle(t);
    await settle(t);
  });
  board('restored', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.restored, added: 9980, failed: 20));
  board('progress', Routes.backup,
      set: (s, e) => s.status = backupStatus(SafetyPhase.restoring, done: 6240, total: 10000, preview: preview..fromXml = true));
  board('restore_preview', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.preview, preview: preview..fromXml = false));
  board('bad_file', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.failed, error: SafetyError.cantRead));
  board('app_lock', null, prefs: {'safety.appLock': true}, set: (s, e) {
    s.lock = SafetyLock(enabled: true, locked: true, deviceSecure: true);
  }, open: (t) async {
    await settle(t);
  });
}
