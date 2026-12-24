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
