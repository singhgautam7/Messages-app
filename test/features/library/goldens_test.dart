import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/home/profile_sheet.dart';

import 'support.dart';

void board(
  String name, {
  String? route,
  Map<String, Object> prefs = const {},
  double height = 780,
  Future<void> Function(WidgetTester)? open,
  FakeEngine Function() engine = libraryEngine,
}) {
  for (final mode in const ['light', 'dark']) {
    testWidgets('$name $mode', (t) async {
      await pumpApp(t, engine(), height: height, prefs: {'ui.theme': mode, ...prefs});
      if (route != null) {
        GoRouter.of(t.element(find.byType(Scaffold).first)).push(route);
        await settle(t);
      }
      await open?.call(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.$mode.png'));
      await drainSnack(t);
    });
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await settle(t);
}

Future<void> type(WidgetTester t, String text) async {
  await t.enterText(find.byType(TextField), text);
  await settle(t);
}

void main() {
  board('first_card', prefs: {'home.firstCardSeen': false, 'ui.header': 'normal'});
  board('profile', prefs: {'ui.motion': 'expressive'}, open: (t) => tap(t, find.bySemanticsLabel('Profile and settings')));
  board('profile_full', height: 891, open: (t) => tap(t, find.bySemanticsLabel('Profile and settings')));
  board('drafts', route: Routes.drafts);
  board('drafts_empty', route: Routes.drafts, engine: sampleEngine);
  board('home_draft', engine: () => sampleEngine(rows: {
    Chip.personal: [
      row(5, 'Weekend trek', 'I will drive', at(18, 36), kind: SenderKind.group, color: 4, sims: [], draft: 'I can bring the tent'),
      meera, ravi, amma, gate,
    ],
  }));
  board('mark_read', prefs: {'home.openChip': 'promotional'}, open: (t) async {
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.text('Mark all as read'));
  });
  board('profile_icon', prefs: {'home.profileIcon': 'initial:G'}, open: (t) async {
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.bySemanticsLabel('Change icon'));
  });
  board('profile_icon_grid', prefs: {'home.profileIcon': 'icon:Rocket'}, open: (t) async {
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.bySemanticsLabel('Change icon'));
  });
  Future<String?> pick(WidgetTester t, String was, List<String> taps) async {
    await pumpApp(t, libraryEngine(), prefs: {'home.profileIcon': was});
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.bySemanticsLabel('Change icon'));
    for (final label in taps) {
      await tap(t, find.bySemanticsLabel(label));
      expect(t.takeException(), isNull);
    }
    await tap(t, find.text('Save'));
    return ProviderScope.containerOf(t.element(find.byType(ProfileAvatar).first)).read(profileIconProvider);
  }

  testWidgets('an icon is chosen from the grid', (t) async {
    expect(await pick(t, 'mark', ['Icon', 'Paw']), 'icon:Paw');
    expect(find.byIcon(Icons.pets_rounded), findsWidgets);
  });
  testWidgets('an initial is still typed', (t) async => expect(await pick(t, 'mark', ['Initial']), 'initial:M'));
  // From before there were icons.
  testWidgets('a saved emoji stays until an icon is chosen', (t) async => expect(await pick(t, 'emoji:🙂', []), 'emoji:🙂'));
  board('delete_ask', prefs: {'home.openChip': 'promotional'}, open: (t) async {
    await t.longPress(find.text('VM-SHOPZY-P'));
    await settle(t);
    await tap(t, find.bySemanticsLabel('Delete'));
  });
  board('move_to', open: (t) async {
    await t.longPress(find.text('+91 90000 00127'));
    await settle(t);
    await tap(t, find.bySemanticsLabel('More'));
    await tap(t, find.text('Move to'));
  });
  board('search_start', route: Routes.search);
  board('search_results', route: Routes.search, open: (t) => type(t, 'bluekart'));
  board('search_amount', route: Routes.search, open: (t) async {
    await type(t, 'bluekart');
    await t.ensureVisible(find.text('Amount'));
    await tap(t, find.text('Amount'));
    await tap(t, find.text('₹500 to ₹5,000'));
  });
  board('search_none', route: Routes.search, open: (t) => type(t, 'zzz'));
  board('starred', route: Routes.starred);
  board('archived', route: Routes.archived);
  board('spam', route: Routes.spam);
  board('blocked_contacts', route: Routes.blocked);
  board('bin', route: Routes.bin);
  board('bin_selected', route: Routes.bin, open: (t) async {
    await t.longPress(find.text('VM-SHOPZY-P'));
    await settle(t);
  });
  board('bin_empty_ask', route: Routes.bin, open: (t) => tap(t, find.text('Empty recycle bin')));
  board('sender_rules', route: Routes.senderRules);
  board('moved', route: Routes.movedMessages);
  board('analytics', route: Routes.analytics);
  board('not_default', route: Routes.starred, engine: () {
    final e = libraryEngine();
    e.status = Status(
      isDefault: false, wasDefault: true, sms: true, contacts: true, phone: true, microphone: true, notifications: true, //
      exactAlarms: true, fullScreen: true, backgroundRestricted: false, storageFull: false, sims: 1, importDone: 0, importTotal: 0,
    );
    return e;
  });
}
