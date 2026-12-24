import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/apis.dart';
import 'setting_def.dart';

/// Overridden in main with the values from [bootSettings].
final catalogProvider = Provider<SettingsCatalog>((ref) => throw UnimplementedError('override catalogProvider'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override prefsProvider'));

const _first = [
  'ui.theme', 'ui.family', 'ui.dynamicColor', 'ui.expressive', 'ui.black', 'ui.motion', //
  'ui.header', 'ui.floatingHeader',
];

/// What the first frame needs, read before runApp. Engine settings load after.
class Boot {
  Boot(this.catalog, this.prefs);
  final SettingsCatalog catalog;
  final SharedPreferences prefs;

  /// The six theme keys, header mode and floating header mode.
  late final Map<String, Object?> first = {
    for (final k in _first) k: _readPref(prefs, catalog[k]) ?? catalog[k].defaultValue,
  };

  List<Override> get overrides => [catalogProvider.overrideWithValue(catalog), prefsProvider.overrideWithValue(prefs)];
}

Future<Boot> bootSettings({AssetBundle? bundle}) async =>
    Boot(await SettingsCatalog.load(bundle), await SharedPreferences.getInstance());

Object? _readPref(SharedPreferences prefs, SettingDef d) {
  final raw = prefs.get(d.key);
  final v = d.upgraded(raw is List ? raw.cast<String>() : raw);
  return v != null && d.isValid(v) ? v : null;
}

Future<void> _writePref(SharedPreferences prefs, String key, Object? v) => switch (v) {
  bool() => prefs.setBool(key, v),
  int() => prefs.setInt(key, v),
  double() => prefs.setDouble(key, v),
  String() => prefs.setString(key, v),
  List() => prefs.setStringList(key, v.cast<String>()),
  _ => prefs.remove(key),
};

/// Every value by key, readable at once after boot. `ui` keys come from SharedPreferences,
/// `engine` keys from Kotlin once [loadEngine] finishes.
class SettingsNotifier extends Notifier<Map<String, Object?>> {
  var _disposed = false;

  SettingsCatalog get _cat => ref.read(catalogProvider);

  @override
  Map<String, Object?> build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final prefs = ref.read(prefsProvider);
    final m = {
      for (final d in _cat.byKey.values)
        if (d.hasValue) d.key: d.store == SettingStore.ui ? _readPref(prefs, d) ?? d.defaultValue : d.defaultValue,
    };
    Future.microtask(loadEngine);
    return m;
  }

  Future<void> loadEngine() async {
    if (_disposed) return;
    final Map<String, Object?> all;
    try {
      all = await ref.read(settingsApiProvider).getAll();
    } catch (e) {
      debugPrint('Settings: engine values not read (${e.runtimeType})');
      return;
    }
    if (_disposed) return;
    state = {
      ...state,
      for (final e in all.entries)
        if (_cat.byKey[e.key] case final d? when d.store == SettingStore.engine && d.isValid(e.value))
          e.key: e.value,
    };
  }

  /// Updates at once and undoes the change when Kotlin refuses it. False when the value
  /// is not allowed or was refused.
  Future<bool> setSetting(String key, Object? value) async {
    final d = _cat.byKey[key];
    if (d == null || !d.hasValue || !d.isValid(value)) return false;
    final old = state[key];
    state = {...state, key: value};
    if (d.store == SettingStore.ui) {
      await _writePref(ref.read(prefsProvider), key, value);
      return true;
    }
    var ok = false;
    try {
      ok = await ref.read(settingsApiProvider).set(key, value);
    } catch (e) {
      debugPrint('Settings: $key not saved (${e.runtimeType})');
    }
    if (!ok && !_disposed && identical(state[key], value)) state = {...state, key: old};
    return ok;
  }

  Future<void> resetAll() async {
    final prefs = ref.read(prefsProvider);
    state = {
      for (final d in _cat.byKey.values)
        if (d.hasValue) d.key: d.defaultValue,
    };
    for (final d in _cat.byKey.values) {
      if (d.store == SettingStore.ui) await prefs.remove(d.key);
    }
    await ref.read(settingsApiProvider).resetAll();
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Map<String, Object?>>(SettingsNotifier.new);

/// One value. Only rebuilds when this key changes.
final settingProvider = Provider.family<Object?, String>(
  (ref, key) => ref.watch(settingsProvider.select((m) => m[key])),
);
