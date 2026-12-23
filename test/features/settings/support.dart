import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/app/app.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/data/apis.dart';
import 'package:messages/core/settings/setting_def.dart';
import 'package:messages/core/settings/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_engine.dart';

final catalog = SettingsCatalog.parse(File('assets/settings.json').readAsStringSync());

class FakeSettingsApi extends SettingsApi {
  @override
  Future<Map<String, Object?>> getAll() async => {};

  @override
  Future<bool> set(String key, Object? value) async => true;

  @override
  Future<void> resetAll() async {}
}

List<Override> _engine() {
  final e = FakeEngine();
  return [
    chatsApiProvider.overrideWithValue(e.chats),
    systemApiProvider.overrideWithValue(e.system),
    eventsApiProvider.overrideWithValue(e.events),
    settingsApiProvider.overrideWithValue(FakeSettingsApi()),
  ];
}

Future<Widget> scope(Widget child, {Map<String, Object> prefs = const {}, List<Override> overrides = const []}) async {
  SharedPreferences.setMockInitialValues(prefs);
  return ProviderScope(
    overrides: [
      ..._engine(),
      catalogProvider.overrideWithValue(catalog),
      prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
      wallpaperSeedProvider.overrideWith((ref) => null),
      ...overrides,
    ],
    child: child,
  );
}

/// A 360 dp phone with a status bar and a gesture bar.
void useBoard(WidgetTester t, double height) {
  t.view.physicalSize = Size(360 * 2, height * 2);
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 64, bottom: 48);
  t.view.viewPadding = const FakeViewPadding(top: 64, bottom: 48);
  addTearDown(t.view.reset);
}
