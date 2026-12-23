import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'settings_test.dart' show catalog;

/// Keys nothing acts on yet. Take a key out in the change that starts reading it.
const pending = <String>{
  'ui.header',
  'ui.fabSide',
  'ui.density',
  'ui.previewLines',
  'ui.contactPhotos',
  'ui.textSize',
  'ui.pinchZoom',
  'ui.timeFormat',
  'home.chips',
  'home.openChip',
  'home.chipBadges',
  'home.countLine',
  'home.keepArchived',
  'home.searchHistory',
  'home.swipeRight',
  'home.swipeLeft',
  'notify.personal',
  'notify.transactions',
  'notify.otp',
  'notify.delivery',
  'notify.promotional',
  'notify.government',
  'notify.others',
  'notify.lockScreen',
  'notify.lockCode',
  'sorting.scamWarnings',
  'otp.autoCopy',
  'otp.autoDelete',
  'otp.rowCopy',
  'otp.codeSize',
  'delivery.cards',
  'delivery.askArrived',
  'delivery.closeAfter',
  'delivery.hideFood',
  'money.balances',
  'money.upcomingReminder',
  'money.reminderTime',
  'money.travelReminders',
  'money.addToKuber',
  'send.simNewChats',
  'send.warnSim',
  'send.deliveryReports',
  'send.delay',
  'send.enterSends',
  'send.late',
  'send.counter',
  'send.plainChars',
  'send.signature',
  'mms.autoDownload',
  'mms.roaming',
  'mms.pictureSize',
  'mms.group',
  'privacy.appLock',
  'privacy.lockAfter',
  'privacy.secure',
  'privacy.shareTargets',
  'privacy.confirmLinks',
  'cleanup.binDays',
  'cleanup.oldPromo',
  'cleanup.oldBlocked',
  'backup.otp',
  'backup.media',
  'backup.settings',
};

/// A setting that is shown and read nowhere changes nothing.
void main() {
  test('every setting is read somewhere or listed as pending', () {
    final source = [
      for (final root in ['lib', 'android/app/src/main/kotlin'])
        for (final f in Directory(root).listSync(recursive: true).whereType<File>())
          // The settings code names keys to show them, which is not acting on them.
          if ((f.path.endsWith('.dart') || f.path.endsWith('.kt')) &&
              !f.path.endsWith('.g.dart') &&
              !f.path.endsWith('.g.kt') &&
              !f.path.startsWith('lib/features/settings') &&
              !f.path.startsWith('lib/core/settings'))
            f.readAsStringSync(),
    ].join('\n');
    bool read(String k) => source.contains("'$k'") || source.contains('"$k"');
    final keys = [for (final d in catalog.defs) if (d.hasValue) d.key];

    expect([for (final k in keys) if (!read(k) && !pending.contains(k)) k], isEmpty, reason: 'not read, not pending');
    expect([for (final k in pending) if (read(k) || !keys.contains(k)) k], isEmpty, reason: 'take out of pending');
  });
}
