import 'dart:convert';

import 'package:flutter/services.dart';

import '../format/format.dart';

/// `screen` and `action` rows hold no value: they open something.
enum SettingType { toggle, slider, choice, time, text, order, screen, action }

enum SettingStore { engine, ui }

class SettingOption {
  const SettingOption(this.value, this.label, [this.sub, this.all = false]);
  final Object value;
  final String label;

  /// A second line, where the list shows one.
  final String? sub;

  /// Fits every message, so its second line stands out.
  final bool all;
}

/// One row of assets/settings.json. Defaults and limits live there and nowhere else.
class SettingDef {
  SettingDef.fromJson(Map<String, dynamic> j)
    : key = j['key'] as String,
      label = j['label'] as String,
      sub = j['sub'] as String?,
      type = SettingType.values.byName(j['type'] as String),
      defaultValue = j['default'],
      options = [
        for (final o in (j['options'] as List?) ?? const []) SettingOption(o['v'] as Object, o['l'] as String, o['s'] as String?, o['all'] == true),
      ],
      min = j['min'] as num?,
      max = j['max'] as num?,
      step = j['step'] as num?,
      unit = (j['unit'] as String?) ?? '',
      maxLength = j['maxLength'] as int?,
      page = j['page'] as String,
      group = j['group'] as String,
      store = SettingStore.values.byName(j['store'] as String),
      keywords = (j['keywords'] as String?) ?? '',
      needs = j['needs'] as String?;

  final String key;
  final String label;
  final String? sub;
  final SettingType type;
  final Object? defaultValue;
  final List<SettingOption> options;
  final num? min;
  final num? max;
  final num? step;

  /// "" or "%".
  final String unit;
  final int? maxLength;

  /// "Appearance › Theme".
  final String page;

  /// A heading, or an unshown name when it starts with "_".
  final String group;
  final SettingStore store;

  /// Extra words search finds the row by.
  final String keywords;

  /// The permission the row needs, if any.
  final String? needs;

  bool get hasValue => type != SettingType.action && type != SettingType.screen;

  List<String> get pagePath => page.split(' › ');

  /// Whether [v] is allowed: the type, the options and the limits.
  bool isValid(Object? v) => switch (type) {
    SettingType.toggle => v is bool,
    SettingType.slider => v is int && v >= min! && v <= max!,
    SettingType.choice => options.any((o) => o.value == v),
    SettingType.time => v is int && v >= 0 && v < 1440,
    SettingType.text => v is String && (maxLength == null || v.length <= maxLength!),
    SettingType.order => _isOrder(v),
    SettingType.action || SettingType.screen => false,
  };

  /// Every option once, in any order, hidden ones written "-name", at least one shown.
  bool _isOrder(Object? v) {
    if (v is! List || v.any((e) => e is! String)) return false;
    final names = {for (final e in v.cast<String>()) e.startsWith('-') ? e.substring(1) : e};
    return v.length == options.length &&
        names.length == options.length &&
        options.every((o) => names.contains(o.value)) &&
        v.any((e) => !(e as String).startsWith('-'));
  }

  /// [v] with the options that came after it was saved, each behind the one it follows by default
  /// and hidden when it starts out hidden.
  Object? upgraded(Object? v) {
    if (type != SettingType.order || v is! List || v.any((e) => e is! String)) return v;
    String bare(String e) => e.startsWith('-') ? e.substring(1) : e;
    final out = v.cast<String>().toList(), all = (defaultValue as List).cast<String>();
    int at(String e) => out.indexWhere((o) => bare(o) == bare(e));
    for (final (i, e) in all.indexed) {
      if (at(e) >= 0) continue;
      // Those the table ends with stay last, wherever the one before them was moved to.
      final last = all.skip(i + 1).every((next) => at(next) < 0);
      out.insert(last ? out.length : (i == 0 ? 0 : at(all[i - 1]) + 1), e);
    }
    return out;
  }

  /// The value as the row shows it.
  String display(Object? v) => switch (type) {
    SettingType.toggle => v == true ? 'On' : 'Off',
    SettingType.slider => '$v$unit',
    SettingType.choice => options.where((o) => o.value == v).map((o) => o.label).firstOrNull ?? '$v',
    SettingType.time => v is int ? formatMinutes(v) : '',
    SettingType.text => v is String && v.isNotEmpty ? v : 'None',
    SettingType.order || SettingType.action || SettingType.screen => '',
  };
}

class SettingsCatalog {
  SettingsCatalog._(this.defs) : byKey = {for (final d in defs) d.key: d};

  /// The rows as in the file, in order.
  final List<SettingDef> defs;
  final Map<String, SettingDef> byKey;

  static Future<SettingsCatalog> load([AssetBundle? bundle]) async =>
      parse(await (bundle ?? rootBundle).loadString('assets/settings.json'));

  static SettingsCatalog parse(String json) => SettingsCatalog._([
    for (final raw in (jsonDecode(json) as List).cast<Map<String, dynamic>>()) SettingDef.fromJson(raw),
  ]);

  SettingDef operator [](String key) => byKey[key] ?? (throw ArgumentError('Unknown setting $key'));

  /// Rows whose title holds every word of [query], then rows that need their
  /// keywords for it, then the rest of a page named like it ("Privacy").
  /// A single letter only matches the start of a title.
  List<SettingDef> search(String query) {
    final q = query.trim().toLowerCase().replaceAll('color', 'colour');
    if (q.isEmpty) return const [];
    if (q.length == 1) return [for (final d in defs) if (d.label.toLowerCase().startsWith(q)) d];
    final words = q.split(RegExp(r'\s+'));
    final titles = <SettingDef>[], others = <SettingDef>[], paged = <SettingDef>[];
    for (final d in defs) {
      final label = d.label.toLowerCase();
      final all = '$label ${d.keywords} ${d.sub ?? ''}'.toLowerCase();
      if (words.every(label.contains)) {
        titles.add(d);
      } else if (words.every(all.contains)) {
        others.add(d);
      } else if (words.every('$all ${d.page.toLowerCase()}'.contains)) {
        paged.add(d);
      }
    }
    return [...titles, ...others, ...paged];
  }
}
