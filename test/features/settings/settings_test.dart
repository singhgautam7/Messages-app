import 'package:messages/features/safety/about_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:messages/features/rules/rules_data.dart';
import 'package:messages/core/channel/rules.g.dart';
import 'package:messages/app/app.dart';
import 'package:messages/app/feature_ui.dart';
import 'package:messages/core/settings/setting_def.dart';
import 'package:messages/app/router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/core/data/apis.dart';
import 'package:messages/core/settings/settings_store.dart';
import 'package:messages/features/settings/settings_model.dart';
import 'package:messages/features/setup/welcome_tour.dart';
import 'package:messages/features/settings/floating_header_sheet.dart';
import 'package:messages/features/settings/swipe_picture.dart';
import 'package:messages/shared/widgets/msg_app_bar.dart';
import 'package:messages/shared/widgets/settings_anchor.dart';

import '../safety/support.dart' show FakeSafety;
import 'support.dart';

class _Rules extends Mock implements RulesApi {}

/// Keeps what is written to the engine.
class _Writes extends FakeSettingsApi {
  final sets = <String, Object?>{};

  @override
  Future<bool> set(String key, Object? value) async {
    sets[key] = value;
    return true;
  }
}

void main() {
  testWidgets('every shown row is on exactly one page and found by search', (t) async {
    final shown = <String>[];
    final pages = {for (final d in catalog.defs) d.page};
    for (final p in pages) {
      shown.addAll([for (final rows in groupsOn(catalog, p).values) ...rows.map((d) => d.key)]);
    }
    expect(shown, unorderedEquals(catalog.byKey.keys));
    for (final d in catalog.defs) {
      expect(catalog.search(d.label), contains(d), reason: d.key);
    }
    // Every page is reachable from the index or a built screen.
    final index = [for (final g in settingsIndex.values) for (final e in g.entries) if (e.value.route == null) e.key];
    expect(pages, unorderedEquals([...index, themePage, swipePage, exportPage]));
  });

  testWidgets('labels per page match the boards', (t) async {
    const boards = <String, List<String>>{
      'Appearance': [
        'Theme', 'Header', 'Floating header', 'New message button', 'List density', 'Preview lines', //
        'Contact photos', 'Message text size', 'Pinch to zoom text', 'Time format', 'Motion', 'Vibrate on touch',
      ],
      themePage: ['Mode', 'Pure black', 'Expressive colours', 'Wallpaper colours', 'Colour theme'],
      'Home and chats': [
        'Categories', 'Category on app open', 'Unread badges on categories', 'Unread count above the list', 'Swipe actions', //
        'Keep archived chats archived', 'Search history',
      ],
      swipePage: ['Swipe right', 'Swipe left'],
      'Notifications': [
        'Personal', 'OTP', 'Transactions', 'Bills', 'Delivery', 'Government', 'Promotional', 'Others', 'Rules', 'Notification buttons', //
        'On the lock screen', 'Show code on lock screen', 'Sound and vibration', 'Check notifications',
      ],
      'Sorting': ['Sender rules', 'Moved messages', 'Scam warnings', 'Sort all messages again'],
      'OTP': [
        'Copy code automatically', 'Delete OTP messages after 24 hours', 'Copy button on chat rows', //
        'Large code size',
      ],
      'Delivery': [
        'Show cards for', 'Ask "Did this arrive?"', 'Close delivered cards after', 'Hide food orders after', //
        'Closed deliveries',
      ],
      'Transactions': [
        'Show balances', 'Upcoming payment reminder', 'Reminder time', 'Travel reminders', 'Add to Kuber', //
        'Hidden and excluded',
      ],
      'Sending and SIM': [
        'SIM for new chats', 'Warn when the SIM differs', 'Delivery reports', 'Delay before sending', //
        'Enter key sends', 'Late scheduled messages', 'Character counter', 'Plain characters', 'Signature',
      ],
      'Pictures, audio and groups': [
        'Download MMS automatically', 'Download while roaming', 'Picture size', 'Group messages', //
      ],
      'Privacy and security': [
        'App lock', 'Lock after', 'Hide in recent apps and screenshots', //
        'Show chats in the share sheet and app shortcuts', 'Confirm links in suspicious messages',
      ],
      'Blocked and clean-up': [
        'Blocked contacts', 'Recycle bin', 'Delete old promotional messages', 'Delete old blocked messages', //
      ],
      'Backup': ['Export', 'Restore'],
      exportPage: ['OTP messages', 'Pictures and files', 'Settings, rules and blocks'],
    };
    final actual = {
      for (final p in boards.keys) p: [for (final rows in groupsOn(catalog, p).values) ...rows.map((d) => d.label)],
    };
    expect(actual, boards);
  });

  Future<ProviderContainer> app(WidgetTester t, {String? at, List<Override> overrides = const []}) async {
    useBoard(t, 780);
    await t.pumpWidget(await scope(const MsgApp(), overrides: overrides));
    await t.pumpAndSettle();
    final c = ProviderScope.containerOf(t.element(find.byType(MsgApp)));
    c.read(routerProvider).push(at ?? Routes.settings);
    await t.pumpAndSettle();
    return c;
  }

  testWidgets('a refused app lock says why and stays off', (t) async {
    const why = 'Set a screen lock on your phone first.';
    final safety = FakeSafety()..lock = SafetyLock(enabled: false, locked: false, deviceSecure: false, reason: why);
    final c = await app(t, at: Routes.settingsPage('Privacy and security'), overrides: safety.overrides);
    await t.tap(find.text('App lock'));
    // Not until settled: that runs the snackbar's time out.
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text(why), findsOneWidget);
    expect(c.read(settingProvider('privacy.appLock')), false);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('home opens settings', (t) async {
    useBoard(t, 780);
    await t.pumpWidget(await scope(const MsgApp()));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp('profile', caseSensitive: false)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    expect(find.text('What Messages sorts'.toUpperCase()), findsOneWidget);
  });

  testWidgets('the profile sheet\'s Backup opens the choices, not the progress page', (t) async {
    useBoard(t, 780);
    await t.pumpWidget(await scope(const MsgApp()));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp('profile', caseSensitive: false)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Backup'));
    await t.pumpAndSettle();
    await t.tap(find.text('Backup'));
    await t.pumpAndSettle();
    expect(find.text('Export'), findsOneWidget);
  });

  testWidgets('search opens in the header, jumps to the row and highlights it', (t) async {
    await app(t);
    await t.tap(find.bySemanticsLabel('Search settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'dark');
    await t.pumpAndSettle();
    expect(find.text('Appearance, Theme'), findsOneWidget);
    expect(t.getTopLeft(find.text('Pure black')).dy, lessThan(t.getTopLeft(find.text('Theme')).dy));
    await t.tap(find.text('Pure black'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.widget<SettingsHighlight>(find.byType(SettingsHighlight)).rowId, 'ui.black');
    expect(find.byWidgetPredicate((w) => w is ColoredBox && w.color.a > 0.1 && w.color.a < 0.2), findsOneWidget);
    await t.pumpAndSettle();

    await t.tap(find.bySemanticsLabel('Back'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'widget');
    await t.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('the rules row says how many rules there are', (t) async {
    final rules = _Rules();
    when(rules.load).thenAnswer((_) async => RulesData(rules: [newRule(), newRule()], sims: [], fullScreenAllowed: true));
    await app(t, at: Routes.settingsPage('Notifications'), overrides: [rulesApiProvider.overrideWithValue(rules)]);
    expect(find.textContaining('2 rules. '), findsOneWidget);
  });

  testWidgets('the theme page writes what is tapped', (t) async {
    final c = await app(t, at: Routes.settingsPage(themePage));
    Object? v(String k) => c.read(settingProvider(k));

    await t.tap(find.text('Light'));
    await t.pumpAndSettle();
    expect(v('ui.theme'), 'light');
    // Pure black does nothing in light, so it is off the table.
    await t.tap(find.text('Pure black'));
    expect(t.widget<Switch>(find.byType(Switch).first).onChanged, isNull);

    await Scrollable.ensureVisible(t.element(find.text('Mull')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text('Mull'));
    await t.pumpAndSettle();
    expect(v('ui.family'), 'mull');
    expect(v('ui.dynamicColor'), false);

    await Scrollable.ensureVisible(t.element(find.text('Expressive colours')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text('Expressive colours'));
    await t.pumpAndSettle();
    expect(v('ui.expressive'), false);
    expect(t.takeException(), isNull);
  });

  testWidgets('Floating header: small pages show each choice, and the sheet stays open', (t) async {
    await app(t, at: Routes.settingsPage('Appearance'));
    await Scrollable.ensureVisible(t.element(find.text('Floating header')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text('Floating header'));
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    // Slid in, and the pages scrolled down and stopped: a pill, none on the way down, a pill.
    await wait(1500);
    final sheet = find.byType(FloatingHeaderSheet);
    final pages = find.descendant(of: sheet, matching: find.byType(MsgHeaderPage));
    expect(pages, findsNWidgets(3));
    expect([for (final p in t.widgetList<MsgHeaderPage>(pages)) p.mode], [
      FloatingHeaderMode.always,
      FloatingHeaderMode.scrollUp,
      FloatingHeaderMode.scrollStop,
    ]);
    final list = t.state<ScrollableState>(find.descendant(of: pages.first, matching: find.byType(Scrollable)));
    expect(list.position.pixels, greaterThan(200));

    String now() => ProviderScope.containerOf(t.element(sheet)).read(settingProvider('ui.floatingHeader')) as String;
    await t.tap(find.text('When scrolling up'));
    await wait(100);
    expect(now(), 'scrollUp');
    await t.tap(find.descendant(of: sheet, matching: find.byType(Switch)));
    await wait(300);
    expect(now(), 'off');
    // Off: a card does nothing, and the switch goes back to what was chosen.
    await t.tap(find.text('Always').last);
    await wait(100);
    expect(now(), 'off');
    await t.tap(find.descendant(of: sheet, matching: find.byType(Switch)));
    await wait(100);
    expect(now(), 'scrollUp');
    expect(sheet, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the swipe picture follows the choice', (t) async {
    await app(t, at: Routes.settingsPage(swipePage));
    expect(find.text('Mark read'), findsOneWidget);
    await t.tap(find.text('Change').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(t.widgetList<SwipePicture>(find.byType(SwipePicture)).first.action, 'delete');
    expect(find.text('Mark read'), findsNothing);
  });

  testWidgets('chips: the last one stays on, hidden ones are not offered on opening', (t) async {
    final c = await app(t, at: Routes.settingsPage(chipsPage));
    await t.tap(find.byType(Switch).at(1));
    await t.pumpAndSettle();
    expect(c.read(settingProvider('home.chips')), contains('-personal'));
    await t.timedDrag(find.byIcon(Icons.drag_indicator_rounded).first, const Offset(0, 90), const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect((c.read(settingProvider('home.chips')) as List).first, '-personal');

    c.read(routerProvider).push(Routes.settingsPage('Home and chats'));
    await t.pumpAndSettle();
    await t.tap(find.text('Category on app open'));
    await t.pumpAndSettle();
    expect(find.text('Last used'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget); // the row's value, not a choice
  });

  testWidgets('notification buttons: switching off and dragging are written to the engine', (t) async {
    final api = _Writes();
    await app(t, at: Routes.settingsPage('Notifications'), overrides: [settingsApiProvider.overrideWithValue(api)]);
    await Scrollable.ensureVisible(t.element(find.text('Notification buttons')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text('Notification buttons'));
    await t.pumpAndSettle();
    expect(find.text('All messages'), findsNWidgets(2));

    Finder inRow(String id, Finder f) => find.descendant(of: find.byKey(ValueKey(id)), matching: f);
    Future<void> toggle(String id) async {
      await Scrollable.ensureVisible(t.element(inRow(id, find.byType(Switch))), alignment: 0.5);
      await t.pumpAndSettle();
      await t.tap(inRow(id, find.byType(Switch)));
      await t.pumpAndSettle();
    }

    await toggle('delete');
    expect(api.sets['notify.buttons'], ['copy', 'reply', 'details', 'delivered', 'read', '-delete', 'block']);
    await Scrollable.ensureVisible(t.element(find.byKey(const ValueKey('copy'))), alignment: 0.3);
    await t.pumpAndSettle();
    await t.timedDrag(inRow('copy', find.byIcon(Icons.drag_indicator_rounded)), const Offset(0, 90), const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(api.sets['notify.buttons'], ['reply', 'copy', 'details', 'delivered', 'read', '-delete', 'block']);

    for (final id in ['reply', 'copy', 'details', 'delivered', 'read']) {
      await toggle(id);
    }
    expect(t.widget<Switch>(inRow('block', find.byType(Switch))).onChanged, isNull);
    expect(t.widget<Switch>(inRow('delete', find.byType(Switch))).onChanged, isNotNull);
  });

  testWidgets('search finds restore by "import", the categories by "chips" and the tour by "tour"', (t) async {
    await app(t);
    await t.tap(find.bySemanticsLabel('Search settings'));
    await t.pumpAndSettle();
    for (final (query, label) in [('import', 'Restore'), ('chips', 'Categories'), ('tour', 'Welcome tour')]) {
      await t.enterText(find.byType(TextField), query);
      await t.pumpAndSettle();
      expect(find.text(label), findsWidgets, reason: query);
    }
    await t.tap(find.text('Welcome tour').last);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(WelcomeTour), findsOneWidget);
  });

  testWidgets('categories: folders can all be off, one category of messages stays', (t) async {
    final c = await app(t, at: Routes.settingsPage(chipsPage), overrides: const []);
    final off = [for (final v in c.read(settingProvider('home.chips')) as List) v == 'all' ? 'all' : '-${'$v'.replaceFirst('-', '')}'];
    await c.read(settingsProvider.notifier).setSetting('home.chips', off..[off.length - 1] = 'bin');
    await t.pumpAndSettle();
    Switch of(String id) =>
        t.widget<Switch>(find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(Switch), skipOffstage: false));
    expect(of('all').onChanged, isNull);
    expect(of('bin').onChanged, isNotNull);
    expect(of('archived').onChanged, isNotNull);
  });

  testWidgets('About, Licences and the rest are found by search and open', (t) async {
    for (final (query, name) in [
      ('license', 'Licences'),
      ('licence', 'Licences'),
      ('privacy', 'Privacy policy'),
      ('version', 'About'),
      ('whats new', 'About'),
      ('feedback', 'Feedback'),
    ]) {
      expect(pagesFor(query).map((e) => e.key), contains(name), reason: query);
    }
    await app(t, overrides: FakeSafety().overrides);
    await t.tap(find.bySemanticsLabel('Search settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'license');
    await t.pumpAndSettle();
    await t.tap(find.text('Licences'));
    await t.pumpAndSettle();
    expect(find.byType(TextPage), findsOneWidget);
  });

  testWidgets('search finds an export switch and opens the export page with it marked', (t) async {
    await app(t, overrides: FakeSafety().overrides);
    await t.tap(find.bySemanticsLabel('Search settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'OTP messages');
    await t.pumpAndSettle();
    expect(find.text('Backup, Export'), findsOneWidget);
    await t.tap(find.text('Backup, Export'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.widget<SettingsHighlight>(find.byType(SettingsHighlight)).rowId, 'backup.otp');
    expect(find.byWidgetPredicate((w) => w is ColoredBox && w.color.a > 0.1 && w.color.a < 0.2), findsOneWidget);
    await t.pumpAndSettle();
  });

  testWidgets('SIM rows hide with one SIM, on the page and in search', (t) async {
    await app(
      t,
      at: Routes.settingsPage('Sending and SIM'),
      overrides: [
        simsProvider.overrideWith((ref) => ['']),
      ],
    );
    expect(find.text('SIM for new chats'), findsNothing);
    expect(find.text('Delivery reports'), findsOneWidget);
    ProviderScope.containerOf(t.element(find.byType(MsgApp))).read(routerProvider).push(Routes.settings);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Search settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'dual sim');
    await t.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('turning the bin off asks', (t) async {
    final c = await app(t, at: Routes.settingsPage('Blocked and clean-up'));
    await t.tap(find.text('Recycle bin'));
    await t.pumpAndSettle();
    await t.tap(find.text('Off'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep it on'));
    await t.pumpAndSettle();
    expect(c.read(settingProvider('cleanup.binDays')), 30);
  });

  test('every screen and action row leads somewhere', () {
    expect([
      for (final d in catalog.defs)
        if ((d.type == SettingType.screen && settingScreen(d.key) == null && builtScreens[d.key] == null) ||
            (d.type == SettingType.action && settingAction(d.key) == null))
          d.key,
    ], isEmpty);
  });
}
