import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'settings_test.dart' show catalog;

/// Keys nothing acts on yet. Take a key out in the change that starts reading it.
const pending = <String>{
  'home.searchHistory',
  'notify.personal',
  'notify.transactions',
  'notify.otp',
  'notify.delivery',
  'notify.promotional',
  'notify.government',
  'notify.others',
  'sorting.scamWarnings',
  'otp.autoCopy',
  'otp.autoDelete',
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
  'send.late',
  'mms.pictureSize',
  'privacy.lockAfter',
  'privacy.shareTargets',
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
