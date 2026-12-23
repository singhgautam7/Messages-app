import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/features/safety/about_page.dart';
import 'package:messages/features/safety/permissions_page.dart';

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
      final safety = FakeSafety();
      final engine = sampleEngine();
      set?.call(safety, engine);
      await pumpApp(t, engine, prefs: {...prefs, 'ui.theme': mode}, height: height, overrides: safety.overrides);
      if (path != null) {
        await goTo(t, path);
        // The icon is decoded off the fake clock.
        await t.runAsync(() => precacheImage(const AssetImage('assets/legal/icon.png'), t.element(find.byType(MaterialApp))));
        await settle(t);
      }
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
    });
  }
}

void main() {
  // The one serif line of About, which the shared golden fonts leave out.
  setUpAll(() => (FontLoader('InstrumentSerif')..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Italic.ttf'))).load());
  board('permissions', Routes.permissions, height: 929, set: (s, e) => e.status
    ..exactAlarms = false
    ..microphone = false
    ..backgroundRestricted = true);
  board('full_explain', fullScreenPath);
  board('faq', Routes.faq, open: (t) async {
    await t.tap(find.text('Why no chat features (RCS)?'));
    await settle(t);
  });
  board('about', Routes.about, height: 883);
  board('whats_new', whatsNewPath);
  board('licences', Routes.licences);
  board('report', Routes.report, height: 860, open: (t) async {
    await t.tap(find.text('Wrong amount or account'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'The amount shows twice.');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  board('password', Routes.settingsPage('Backup'), open: (t) async {
    await t.tap(find.text('Export'));
    await settle(t);
  });
  board('progress', Routes.backup,
      set: (s, e) => s.status = backupStatus(SafetyPhase.restoring, done: 6240, total: 10000, preview: preview..fromXml = true));
  board('restore_preview', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.preview, preview: preview..fromXml = false));
  board('restore_skipped', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.restored, added: 9906, failed: 82));
  board('bad_file', Routes.backup, set: (s, e) => s.status = backupStatus(SafetyPhase.failed, error: SafetyError.cantRead));
  board('app_lock', null, prefs: {'safety.appLock': true}, set: (s, e) {
    s.lock = SafetyLock(enabled: true, locked: true, deviceSecure: true);
  }, open: (t) async {
    await t.runAsync(() => precacheImage(const AssetImage('assets/legal/icon.png'), t.element(find.byType(MaterialApp))));
    await settle(t);
  });
}
