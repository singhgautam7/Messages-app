import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/data/apis.dart';
import 'package:messages/core/settings/setting_def.dart';
import 'package:messages/core/settings/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

final catalog = SettingsCatalog.parse(File('assets/settings.json').readAsStringSync());

class RecordingApi extends SettingsApi {
  RecordingApi({this.accept = true});
  final bool accept;
  final sets = <String, Object?>{};

  @override
  Future<Map<String, Object?>> getAll() async => {'cleanup.binDays': 7, 'otp.codeSize': 'huge', 'ui.theme': 'dark'};

  @override
  Future<bool> set(String key, Object? value) async {
    sets[key] = value;
    return accept;
  }

  @override
  Future<void> resetAll() async {}
}

Future<ProviderContainer> container(RecordingApi api, [Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final c = ProviderContainer(
    overrides: [
      catalogProvider.overrideWithValue(catalog),
      prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
      settingsApiProvider.overrideWithValue(api),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('keys are unique and every default is valid', () {
    expect(catalog.byKey.length, catalog.defs.length);
    for (final d in catalog.defs) {
      expect(d.hasValue ? d.isValid(d.defaultValue) : d.defaultValue == null, isTrue, reason: d.key);
    }
  });

  test('fixed defaults and theme keys', () {
    const expected = {
      'ui.header': 'normal',
      'ui.theme': 'system',
      'ui.family': 'airmail',
      'ui.dynamicColor': false,
      'ui.expressive': true,
      'ui.black': false,
      'ui.motion': 'auto',
      'notify.lockScreen': 'sender',
      'notify.lockCode': false,
      'home.openChip': 'personal',
      'ui.previewLines': 1,
      'home.swipeRight': 'read',
      'home.swipeLeft': 'archive',
      'money.balances': false,
      'money.upcomingReminder': true,
      'money.reminderTime': 600,
      'money.travelReminders': true,
      'cleanup.binDays': 30,
      'delivery.cards': 'all',
      'delivery.closeAfter': 'endOfDay',
      'delivery.hideFood': 4,
    };
    expect({for (final k in expected.keys) k: catalog[k].defaultValue}, expected);
    for (final k in ['personal', 'otp', 'transactions', 'bills', 'delivery', 'government', 'promotional', 'others']) {
      expect(catalog['notify.$k'].defaultValue, true);
    }
  });

  test('an order saved before a chip existed keeps its order and gets the chip', () async {
    final c = await container(RecordingApi(), {
      'home.chips': ['personal', 'all', '-otp', '-transactions', 'delivery', 'promotional', 'government', 'others'],
    });
    expect(c.read(settingsProvider)['home.chips'],
        ['personal', 'all', '-otp', '-transactions', 'bills', 'delivery', 'promotional', 'government', 'others']);
  });

  test('no removed setting, no em dash', () {
    final text = [for (final d in catalog.defs) '${d.key} ${d.label}'].join('\n').toLowerCase();
    for (final gone in ['blocked words', 'buttons on', 'quiet hours', 'level', 'automatic backup', 'backup folder', 'bubble']) {
      expect(text, isNot(contains(gone)));
    }
    expect(File('assets/settings.json').readAsStringSync(), isNot(contains('\u2014')));
  });

  test('search: titles first, then keywords; one letter only starts titles', () {
    List<String> keys(String q) => [for (final d in catalog.search(q)) d.key];
    expect(keys('dark'), ['ui.black', 'appearance.theme']);
    expect(keys('trash').first, startsWith('otp.'));
    expect(keys('trash'), contains('cleanup.binDays'));
    expect(keys('lock').first, 'notify.lockScreen');
    expect(keys('2fa'), contains('otp.autoCopy'));
    for (final d in catalog.search('s')) {
      expect(d.label.toLowerCase(), startsWith('s'));
    }
    // A page's own name finds its rows, in either spelling of colour.
    for (final (word, page) in [
      ('appearance', 'Appearance'),
      ('security', 'Privacy and security'),
      ('sending and sim', 'Sending and SIM'),
    ]) {
      final rows = {for (final d in catalog.defs) if (d.page == page) d.key};
      expect(rows, isNotEmpty);
      expect(keys(word), containsAll(rows), reason: word);
    }
    expect(keys('color'), containsAll(['ui.expressive', 'ui.dynamicColor']));
    expect(keys('  '), isEmpty);
    expect(keys('widget'), isEmpty);
  });

  test('chip order validation', () {
    final d = catalog['home.chips'];
    final all = (d.defaultValue! as List).cast<String>();
    expect(d.isValid(all.reversed.toList()), isTrue);
    expect(d.isValid(['-all', ...all.skip(1)]), isTrue);
    expect(d.isValid([for (final c in all) '-$c']), isFalse);
    expect(d.isValid(all.skip(1).toList()), isFalse);
    expect(d.isValid([...all.skip(1), all.last]), isFalse);
  });

  test('first frame reads the theme and header keys from preferences', () async {
    SharedPreferences.setMockInitialValues({'ui.theme': 'light', 'ui.header': 'normal', 'ui.family': 'mull'});
    final boot = Boot(catalog, await SharedPreferences.getInstance());
    expect(boot.first.length, 8);
    expect(boot.first['ui.theme'], 'light');
    expect(boot.first['ui.header'], 'normal');
    expect(boot.first['ui.floatingHeader'], 'always');
  });

  test('engine values load; bad ones and ui keys are ignored', () async {
    final c = await container(RecordingApi());
    c.read(settingsProvider);
    await Future<void>.delayed(Duration.zero);
    final m = c.read(settingsProvider);
    expect(m['cleanup.binDays'], 7);
    expect(m['otp.codeSize'], 'large');
    expect(m['ui.theme'], 'system');
  });

  test('a refused engine write is undone; ui writes go to preferences', () async {
    final api = RecordingApi(accept: false);
    final c = await container(api);
    final n = c.read(settingsProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(await n.setSetting('cleanup.binDays', 90), isFalse);
    expect(c.read(settingProvider('cleanup.binDays')), 7);
    expect(await n.setSetting('home.chips', (catalog['home.chips'].defaultValue! as List).reversed.cast<String>().toList()), isTrue);
    expect(c.read(prefsProvider).getStringList('home.chips')!.first, 'others');
    expect(await n.setSetting('ui.previewLines', 9), isFalse);
    expect(api.sets.keys, ['cleanup.binDays']);
  });
}
