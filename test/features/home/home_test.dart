import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/chat/chat_page.dart' as chat;
import 'package:messages/features/home/chip_bar.dart';
import 'package:messages/features/home/home_page.dart';
import 'package:messages/features/home/home_providers.dart';
import 'package:messages/features/home/home_states.dart';
import 'package:messages/core/settings/settings_store.dart';
import 'package:messages/features/home/home_tab.dart';
import 'package:messages/features/home/swipe_row.dart';
import 'package:messages/features/library/bin_page.dart';
import 'package:messages/features/settings/settings_pages.dart';
import 'package:messages/shared/widgets/msg_extended_fab.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

HomeState home(WidgetTester t) => ProviderScope.containerOf(t.element(find.byType(HomePage))).read(homeProvider);

/// Rows 1 to [n], served 30 at a time with a cursor.
List<ChatRow> many(int n) => [for (var i = 1; i <= n; i++) row(100 + i, 'Chat $i', 'Hello $i', at(12, 0))];

void main() {
  testWidgets('a chip switch is timed, and going back is instant', (t) async {
    final e = sampleEngine();
    await pumpApp(t, e);
    verify(e.system.listShown).called(1);

    await t.tap(find.text('All'));
    await settle(t);
    expect(find.text('VM-SHOPZY-P'), findsOneWidget);
    verify(() => e.system.addTiming('chip', any())).called(1);

    // The engine no longer answers: the kept page is still there on the next frame.
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) => Completer<ChatPage>().future);
    await t.tap(find.text('Personal'));
    await t.pump();
    expect(find.text('Ravi Kumar'), findsOneWidget);
    expect(find.text('VM-SHOPZY-P'), findsNothing);
    verifyNever(e.system.listShown);
  });

  testWidgets('a refresh keeps every loaded chat, past what one page can hold', (t) async {
    final e = FakeEngine();
    final all = many(400);
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((i) async {
      final from = int.parse(i.positionalArguments[2] as String? ?? '0');
      final limit = (i.positionalArguments[3] as int).clamp(1, 100);
      return ChatPage(rows: all.skip(from).take(limit).toList(), cursor: from + limit < all.length ? '${from + limit}' : null);
    });
    await pumpApp(t, e, prefs: {'home.openChip': 'all'});
    while (home(t).list.rows.length < 150) {
      await t.drag(find.byType(CustomScrollView), const Offset(0, -1600));
      await settle(t, 4);
    }
    final loaded = home(t).list.rows.length;
    e.emit(ChatsEvent(chatIds: [], chips: []));
    await settle(t, 6);
    expect(home(t).list.rows, hasLength(loaded));
  });

  testWidgets('a first page that failed is asked for again', (t) async {
    final e = FakeEngine();
    var calls = 0;
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) async {
      if (calls++ == 0) throw StateError('not ready');
      return ChatPage(rows: many(3));
    });
    await pumpApp(t, e, prefs: {'home.openChip': 'all'});
    expect(home(t).list.loaded, isFalse);
    await t.pump(kRetry);
    await settle(t);
    expect(home(t).list.rows, hasLength(3));
  });

  testWidgets('the chip it opens on is in view', (t) async {
    await pumpApp(t, FakeEngine(), prefs: {'home.openChip': 'others'});
    await settle(t);
    final chip = t.getRect(find.text('Others').first);
    expect(chip.left, greaterThan(0));
    // Clear of the category button and its fade.
    expect(chip.right, lessThan(360 - 72));
  });

  testWidgets('pages do not repeat rows while events arrive', (t) async {
    final e = FakeEngine();
    var all = many(70);
    Completer<void>? hold;
    var running = 0, most = 0;
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((i) async {
      most = ++running > most ? running : most;
      final from = int.parse(i.positionalArguments[2] as String? ?? '0');
      final limit = i.positionalArguments[3] as int;
      final rows = all.skip(from).take(limit).toList();
      if (hold != null) await hold.future;
      running--;
      return ChatPage(rows: rows, cursor: from + limit < all.length ? '${from + limit}' : null);
    });
    await pumpApp(t, e, prefs: {'home.openChip': 'all'});
    expect(home(t).list.rows, hasLength(30));

    hold = Completer();
    await t.drag(find.byType(CustomScrollView), const Offset(0, -1600));
    await t.pump();
    // Two new chats push the rest down while the next page is on its way.
    all = [...many(72).skip(70), ...all];
    e.emit(ChatsEvent(chatIds: [], chips: []));
    e.emit(ChatsEvent(chatIds: [], chips: []));
    await t.pump();
    hold.complete();
    hold = null;
    await settle(t);
    for (var i = 0; i < 6; i++) {
      await t.drag(find.byType(CustomScrollView), const Offset(0, -1600));
      await settle(t, 4);
    }
    final ids = [for (final r in home(t).list.rows) r.chatId];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, hasLength(72));
    expect(most, 1);
  });

  for (final (action, id, word) in [
    ('read', 2, 'marked read'),
    ('archive', 3, 'archived'),
    ('pin', 3, 'pinned'),
    ('mute', 3, 'muted'),
  ]) {
    testWidgets('a swipe to $action can be undone', (t) async {
      final e = sampleEngine();
      await pumpApp(t, e, prefs: {'home.swipeRight': action});
      final name = id == 2 ? 'Ravi Kumar' : 'Amma';
      await t.drag(find.text(name), const Offset(220, 0));
      await settle(t);
      expect(find.text('$name $word'), findsOneWidget);
      await t.tap(find.text('Undo'));
      await settle(t);
      verifyInOrder(switch (action) {
        'read' => [
          () => e.chats.setRead([id], Chip.personal, true),
          () => e.chats.setRead([id], Chip.personal, false),
        ],
        'archive' => [
          () => e.chats.setArchived([id], true),
          () => e.chats.setArchived([id], false),
        ],
        'pin' => [
          () => e.chats.setPinned([id], true),
          () => e.chats.setPinned([id], false),
        ],
        _ => [
          () => e.chats.setMuted([id], -1),
          () => e.chats.setMuted([id], 0),
        ],
      });
      await drainSnack(t);
    });
  }

  testWidgets('a short flick on a chat does nothing, a real one does', (t) async {
    final e = sampleEngine();
    await pumpApp(t, e, prefs: {'home.swipeRight': 'archive'});
    // Both far quicker than a flick has to be.
    await t.fling(find.text('Amma'), const Offset(70, 0), 2000);
    await settle(t);
    verifyNever(() => e.chats.setArchived(any(), any()));
    await t.fling(find.text('Amma'), const Offset(130, 0), 2000);
    await settle(t);
    verify(() => e.chats.setArchived([3], true)).called(1);
    await drainSnack(t);
  });

  testWidgets('with the tall header, chats stay where they are when one is selected', (t) async {
    await pumpApp(t, sampleEngine(), prefs: {'ui.header': 'tall'});
    final at = t.getTopLeft(find.text('Amma'));
    await t.longPress(find.text('Amma'));
    await settle(t);
    expect(find.text('1 selected').hitTestable(), findsWidgets);
    expect(t.getTopLeft(find.text('Amma')), at);
    // It shrinks under a selection too.
    await t.drag(find.text('Amma'), const Offset(0, -260));
    await settle(t);
    expect(t.getCenter(find.bySemanticsLabel('Delete')).dy, lessThan(100));
  });

  testWidgets('a refused action says why and offers no Undo', (t) async {
    final e = sampleEngine();
    when(() => e.chats.setPinned(any(), any())).thenAnswer((_) async => Result(ok: false, errorId: 'E-33'));
    await pumpApp(t, e, prefs: {'home.swipeRight': 'pin'});
    await t.drag(find.text('Amma'), const Offset(220, 0));
    await settle(t);
    expect(find.text('Undo'), findsNothing);
    await drainSnack(t);
  });

  testWidgets('Back leaves selecting first', (t) async {
    final e = sampleEngine();
    await pumpApp(t, e);
    await t.longPress(find.text('Amma'));
    await settle(t);
    await t.tap(find.text('Ravi Kumar'));
    await settle(t);
    expect(find.text('2 selected'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('2 selected'), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);

    await t.longPress(find.text('Amma'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('Pin'));
    await settle(t);
    verify(() => e.chats.setPinned([3], true)).called(1);
    expect(home(t).selected, isEmpty);
    await drainSnack(t);
  });

  testWidgets('no empty state while loading: skeleton after 150 ms', (t) async {
    final e = FakeEngine();
    final page = Completer<ChatPage>();
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) => page.future);
    await pumpApp(t, e, settled: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(HomeEmpty), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(HomeSkeleton), findsOneWidget);
    expect(find.byType(HomeEmpty), findsNothing);
    page.complete(ChatPage(rows: []));
    await settle(t);
    expect(find.byType(HomeEmpty), findsOneWidget);
  });

  testWidgets('no empty state while older messages are sorted', (t) async {
    final e = FakeEngine();
    e.status = e.status
      ..importDone = 1
      ..importTotal = 10;
    await pumpApp(t, e);
    expect(find.text('Sorting older messages, 1 of 10'), findsOneWidget);
    expect(find.byType(HomeEmpty), findsNothing);
    e.emit(ImportEvent(done: 10, total: 10));
    await settle(t);
    expect(find.byType(HomeEmpty), findsOneWidget);
  });

  testWidgets('Unread only', (t) async {
    await pumpApp(t, sampleEngine());
    await t.tap(find.text('Unread only'));
    await settle(t);
    expect(find.text('Ravi Kumar'), findsOneWidget);
    expect(find.text('Amma'), findsNothing);
  });

  testWidgets('the unread line says nothing once every chat is read', (t) async {
    final e = sampleEngine();
    await pumpApp(t, e);
    expect(find.textContaining('unread out of'), findsOneWidget);
    when(e.chats.counts).thenAnswer((_) async => [for (final c in Chip.values) ChipCount(chip: c, unreadChats: 0, totalChats: 5)]);
    e.emit(ChatsEvent(chatIds: [], chips: []));
    await settle(t);
    expect(find.textContaining('unread out of'), findsNothing);
    expect(find.text('Unread only'), findsOneWidget);
  });

  testWidgets('Government is hidden while it has no chats', (t) async {
    await pumpApp(t, FakeEngine());
    await t.tap(find.bySemanticsLabel(RegExp('^All categories')));
    await settle(t);
    expect(find.byType(CategorySheet), findsOneWidget);
    expect(find.text('Promotional'), findsWidgets);
    expect(find.text('Government'), findsNothing);
  });

  testWidgets('a launch opens its chat, at the start and again on LaunchEvent', (t) async {
    final e = sampleEngine();
    var launch = Launch(chatId: 3);
    when(e.system.takeLaunch).thenAnswer((_) async => launch);
    await pumpApp(t, e);
    expect(t.widget<chat.ChatPage>(find.byType(chat.ChatPage)).chatId, 3);
    await t.binding.handlePopRoute();
    await settle(t);
    launch = Launch(chatId: 2, messageId: 20);
    e.emit(LaunchEvent(atMs: 1));
    await settle(t);
    expect(t.widget<chat.ChatPage>(find.byType(chat.ChatPage)).chatId, 2);
  });

  testWidgets('the button folds on scroll', (t) async {
    await pumpApp(t, sampleEngine(rows: {Chip.personal: many(30)}));
    final button = find.bySemanticsLabel('New message');
    expect(t.getSize(button).width, greaterThan(150));
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await settle(t);
    expect(t.getSize(button).width, 56);
  });

  testWidgets('targets are 48 dp and every control and row has a label', (t) async {
    final semantics = t.ensureSemantics();
    await pumpApp(t, sampleEngine());
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    expect(find.bySemanticsLabel('Profile and settings'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Meera.*Reached', dotAll: true)), findsOneWidget);
    await t.longPress(find.text('Amma'));
    await settle(t);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the three count tiles are equally tall when the largest text shrinks one label', (t) async {
    await pumpApp(t, sampleEngine(), textScale: 2);
    await t.tap(find.bySemanticsLabel('Profile and settings'));
    await settle(t);
    double tall(String label) =>
        t.getSize(find.ancestor(of: find.text(label), matching: find.byType(Material)).first).height;
    expect(tall('Scheduled'), tall('Drafts'));
    expect(tall('Starred'), tall('Drafts'));
  });

  testWidgets('the Recycle bin is the last category and the other folders start hidden', (t) async {
    await pumpApp(t, sampleEngine());
    final tabs = t.widget<ChipBar>(find.byType(ChipBar)).chips;
    expect(tabs.last, HomeTab.bin);
    expect(tabs.where((c) => c.isFolder), [HomeTab.bin]);
  });

  Future<void> openBin(WidgetTester t) async {
    await pickTab(t, 'Recycle bin');
    await settle(t);
  }

  FakeEngine binEngine() {
    final e = sampleEngine();
    when(() => e.chats.binPage(any(), any())).thenAnswer(
      (_) async => BinPage(
        rows: [
          BinRow(binId: 7, title: 'VM-SHOPZY-P', kind: SenderKind.letters, colorSeed: 0, isContact: false, text: 'Weekend sale', otp: false, timeMs: at(9, 0), daysLeft: 30),
        ],
        total: 1,
      ),
    );
    when(() => e.chats.restore(any())).thenAnswer((_) async => FakeEngine.ok);
    return e;
  }

  testWidgets('the bin category is read when picked, has no swipes, restores, and is not remembered', (t) async {
    final e = binEngine();
    await pumpApp(t, e);
    verifyNever(() => e.chats.binPage(any(), any()));
    await openBin(t);
    expect(find.text('Deleted messages are kept for 30 days'), findsOneWidget);
    expect(find.text('Unread only'), findsNothing);
    expect(find.byType(SwipeRow), findsNothing);
    expect(t.widget<ChipBar>(find.byType(ChipBar)).selected, HomeTab.bin);
    final prefs = ProviderScope.containerOf(t.element(find.byType(HomePage))).read(prefsProvider);
    expect(prefs.getString('home.lastChip'), isNot('bin'));

    await t.tap(find.text('VM-SHOPZY-P'));
    await settle(t);
    await t.tap(find.text('Restore'));
    await settle(t);
    verify(() => e.chats.restore([7])).called(1);
    expect(find.text('1 message restored'), findsOneWidget);
    await drainSnack(t);

    await t.tap(find.text('Manage'));
    await settle(t);
    expect(find.byType(BinPageView), findsOneWidget);
  });

  testWidgets('Back from a scrolled category shows All from its top', (t) async {
    final many = [for (var i = 1; i < 40; i++) row(i, 'Sender $i', 'Hello', at(18, 0))];
    await pumpApp(t, sampleEngine(rows: {Chip.all: many, Chip.personal: many}), prefs: {'ui.motion': 'expressive'});
    await t.drag(find.text('Sender 5'), const Offset(0, -900));
    await settle(t, 30);
    expect(find.text('Personal').hitTestable(), findsNothing);
    await t.binding.handlePopRoute();
    await settle(t, 30);
    expect(find.text('All').hitTestable(), findsOneWidget);
    expect(find.text('Sender 1').hitTestable(), findsOneWidget);
  });

  testWidgets('Back goes to All, also from the category it opened on, and only then leaves', (t) async {
    await pumpApp(t, binEngine());
    // The PopScope of Home says whether Back would leave the app.
    bool leaves() => (t.widget(find.ancestor(of: find.byType(MsgFabScroll), matching: find.byWidgetPredicate((w) => w is PopScope)).first) as PopScope).canPop;
    expect(home(t).tab, HomeTab.personal);
    expect(leaves(), isFalse);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(home(t).tab, HomeTab.all);
    expect(leaves(), isTrue);
    await openBin(t);
    expect(leaves(), isFalse);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(home(t).tab, HomeTab.all);
  });

  testWidgets('with All hidden, Back goes to the first one shown', (t) async {
    await pumpApp(t, sampleEngine(), prefs: {'home.chips': ['-all', 'otp', 'personal']});
    expect(home(t).tab, HomeTab.personal);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(home(t).tab, HomeTab.otp);
  });

  testWidgets('the unread count sits on the avatar, and SIMs are named', (t) async {
    final e = sampleEngine(
      rows: {
        Chip.personal: [row(1, 'Meera', 'x ' * 60, at(18, 32), unread: 120, sims: [1, 2], isContact: true, otp: '482913')],
      },
    );
    await pumpApp(t, e, width: 360);
    final badge = t.getRect(find.text('99+'));
    final avatar = t.getRect(find.byType(AnimatedSwitcher).first);
    expect(badge.center.dx, lessThan(avatar.center.dx));
    expect(badge.center.dy, lessThan(avatar.center.dy));
    expect(badge.overlaps(avatar), isTrue);
    expect(find.text('SIM 1'), findsOneWidget);
    expect(find.text('SIM 2'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Copy leaves the SIM in sight, and a long preview fits at the largest text', (t) async {
    final e = sampleEngine(
      rows: {
        Chip.personal: [row(1, 'Meera', 'x ' * 60, at(18, 32), unread: 3, sims: [1, 2], otp: '482913')],
      },
    );
    for (final scale in [1.0, 1.4, 2.0]) {
      await pumpApp(t, e, width: 360, textScale: scale);
      for (final word in ['Copy', 'SIM 1', 'SIM 2']) {
        expect(find.text(word).hitTestable(), findsOneWidget, reason: '$word $scale');
      }
      expect(t.takeException(), isNull, reason: '$scale');
    }
  });

  testWidgets('Back from a page returns to the profile sheet as it was', (t) async {
    await pumpApp(t, sampleEngine());
    await t.tap(find.bySemanticsLabel('Profile and settings'));
    await settle(t);
    await t.drag(find.text('Archived'), const Offset(0, -900));
    await settle(t, 30);
    await t.drag(find.text('Settings'), const Offset(0, -200));
    await settle(t, 30);
    final at = t.getTopLeft(find.text('Settings'));
    await t.tap(find.text('Settings'));
    await t.tap(find.text('Settings'), warnIfMissed: false);
    await settle(t);
    expect(find.byType(SettingsIndexPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(SettingsIndexPage), findsNothing);
    expect(t.getTopLeft(find.text('Settings')), at);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
  });

  group('motion', () {
    const moving = {'ui.motion': 'expressive'};
    double x(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dx;
    double y(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dy;
    Future<void> half(WidgetTester t, [int ms = 60]) async {
      await t.pump();
      await t.pump();
      await t.pump(Duration(milliseconds: ms));
    }

    testWidgets('a chip change slides in from its side', (t) async {
      await pumpApp(t, sampleEngine(), prefs: moving);
      await t.tap(find.text('All'));
      await half(t);
      final from = x(t, 'VM-SHOPZY-P');
      await settle(t);
      expect(from, lessThan(x(t, 'VM-SHOPZY-P') - 4));
      await t.tap(find.text('Personal'));
      await half(t);
      final back = x(t, 'Ravi Kumar');
      await settle(t);
      expect(back, greaterThan(x(t, 'Ravi Kumar') + 4));
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a folder slides in too', (t) async {
      await pumpApp(t, binEngine(), prefs: {...moving, 'home.openChip': 'all'});
      await pickTab(t, 'Recycle bin');
      await half(t);
      final from = x(t, 'VM-SHOPZY-P');
      await settle(t);
      expect(from, greaterThan(x(t, 'VM-SHOPZY-P') + 4));
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the category row glides to the one picked', (t) async {
      await pumpApp(t, sampleEngine(), prefs: moving);
      final start = x(t, 'Transactions');
      await t.tap(find.text('Transactions'));
      await t.pump();
      await t.pump();
      expect(x(t, 'Transactions'), closeTo(start, 1));
      await t.pump(const Duration(milliseconds: 60));
      final mid = x(t, 'Transactions');
      await settle(t);
      final end = x(t, 'Transactions');
      expect(mid, lessThan(start - 1));
      expect(mid, greaterThan(end + 1));
    });

    Future<FakeEngine> reorder(WidgetTester t, String motion) async {
      final e = sampleEngine();
      await pumpApp(t, e, prefs: {'ui.motion': motion});
      when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) async => ChatPage(rows: [amma, meera, gate, trek]));
      e.emit(ChatsEvent(chatIds: [], chips: []));
      return e;
    }

    testWidgets('a row moved to the top grows there and one removed shrinks away', (t) async {
      await reorder(t, 'expressive');
      await half(t);
      expect(find.text('Amma'), findsNWidgets(2));
      expect(find.text('Ravi Kumar'), findsOneWidget);
      final below = y(t, '+91 90000 00127');
      await settle(t, 20);
      expect(find.text('Amma'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsNothing);
      expect(y(t, 'Amma'), lessThan(y(t, 'Meera')));
      expect(below, greaterThan(y(t, '+91 90000 00127')));
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('Off: rows are in their places on the next frame', (t) async {
      await reorder(t, 'off');
      await half(t, 1);
      expect(find.text('Amma'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsNothing);
      expect(y(t, 'Amma'), lessThan(y(t, 'Meera')));
    });

    testWidgets('the first rows loaded after a wait stagger in', (t) async {
      final e = sampleEngine();
      final page = Completer<ChatPage>();
      when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) => page.future);
      await pumpApp(t, e, prefs: moving);
      page.complete(ChatPage(rows: [meera, ravi]));
      await half(t, 30);
      double shown() => t.widget<Opacity>(find.ancestor(of: find.text('Ravi Kumar'), matching: find.byType(Opacity)).first).opacity;
      expect(shown(), lessThan(.9));
      await settle(t);
      expect(find.ancestor(of: find.text('Ravi Kumar'), matching: find.byType(HomeSkeleton)), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('selecting draws the row in, and Copy turns into Copied', (t) async {
      await pumpApp(t, sampleEngine(), prefs: moving);
      final left = x(t, 'Meera');
      double width() => t.getSize(find.ancestor(of: find.text('Meera'), matching: find.byType(Material)).first).width;
      final full = width();
      await t.longPress(find.text('Meera'));
      await half(t);
      expect(width(), inExclusiveRange(full - 16, full));
      await settle(t);
      expect(width(), full - 16);
      expect(x(t, 'Meera'), left);
      await t.tap(find.bySemanticsLabel('Close'));
      await settle(t);
      await t.tap(find.text('All'));
      await settle(t);
      await t.tap(find.text('Copy'));
      await half(t);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Copied'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(find.text('Copied'), findsNothing);
    });
  });
}
