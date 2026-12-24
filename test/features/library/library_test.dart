import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/features/library/actions.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/library/search_page.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

Future<void> go(WidgetTester t, String route) async {
  GoRouter.of(t.element(find.byType(Scaffold).first)).push(route);
  await settle(t);
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await settle(t);
}

void main() {
  testWidgets('delete on a chip asks, deletes only that chip and offers Undo', (t) async {
    final e = libraryEngine();
    when(() => e.chats.deleteChats(any(), any())).thenAnswer((_) async => Result(ok: true, id: 9));
    when(() => e.chats.undoDelete(any())).thenAnswer((_) async => FakeEngine.ok);
    await pumpApp(t, e, prefs: {'home.openChip': 'promotional'});
    await t.longPress(find.text('VM-SHOPZY-P'));
    await settle(t);
    await tap(t, find.bySemanticsLabel('Delete'));
    await tap(t, find.text('Only the Promotional messages'));
    verify(() => e.chats.deleteChats([shop.chatId], Chip.promotional)).called(1);
    await tap(t, find.text('Undo'));
    verify(() => e.chats.undoDelete(9)).called(1);
    await drainSnack(t);
  });

  testWidgets('Cancel deletes nothing', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e, prefs: {'home.openChip': 'promotional'});
    await t.longPress(find.text('VM-SHOPZY-P'));
    await settle(t);
    await tap(t, find.bySemanticsLabel('Delete'));
    await tap(t, find.text('Cancel'));
    verifyNever(() => e.chats.deleteChats(any(), any()));
  });

  testWidgets('Move to sends the chats and the chip', (t) async {
    final e = libraryEngine();
    when(() => e.chats.moveChats(any(), any())).thenAnswer((_) async => Result(ok: true, id: 3));
    await pumpApp(t, e);
    await t.longPress(find.text('Meera'));
    await settle(t);
    await tap(t, find.bySemanticsLabel('More'));
    await tap(t, find.text('Move to'));
    await tap(t, find.descendant(of: find.byType(MoveSheet), matching: find.text('Others')));
    await tap(t, find.text('Move'));
    verify(() => e.chats.moveChats([meera.chatId], Chip.others)).called(1);
    await drainSnack(t);
  });

  testWidgets('search waits for typing to stop and drops a slow old answer', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e);
    await go(t, Routes.search);
    await t.enterText(find.byType(TextField), 'b');
    await t.pump(const Duration(milliseconds: 20));
    await t.enterText(find.byType(TextField), 'bl');
    await t.pump(kSearchDebounce ~/ 2);
    verifyNever(() => e.thread.search(any(), any(), any()));
    await settle(t);
    final sent = verify(() => e.thread.search(captureAny(), null, 30)).captured.single as SearchQuery;
    expect(sent.text, 'bl');

    // The next answer comes late, after the box was cleared.
    when(() => e.thread.search(any(), any(), any())).thenAnswer(
      (_) => Future.delayed(const Duration(seconds: 1), () => FoundPage(rows: [found(otp, 1, 'stale', 0)], total: 1)),
    );
    await t.enterText(find.byType(TextField), 'bla');
    await t.pump(kSearchDebounce);
    await t.enterText(find.byType(TextField), '');
    await t.pump(const Duration(seconds: 2));
    expect(find.textContaining('stale', findRichText: true), findsNothing);
    expect(find.text('RECENT'), findsOneWidget);
  });

  testWidgets('with history off nothing is shown or kept', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e, prefs: {'home.searchHistory': false});
    await go(t, Routes.search);
    expect(find.text('gate code'), findsNothing);
    await t.enterText(find.byType(TextField), 'gate');
    await settle(t);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle(t);
    verifyNever(() => e.chats.addSearch(any()));
    verify(() => e.chats.removeSearch(null)).called(1);
  });

  testWidgets('the bin restores what is held', (t) async {
    final e = libraryEngine();
    when(() => e.chats.restore(any())).thenAnswer((_) async => FakeEngine.ok);
    await pumpApp(t, e);
    await go(t, Routes.bin);
    await t.longPress(find.text('VM-SHOPZY-P'));
    await settle(t);
    await tap(t, find.text('Restore'));
    verify(() => e.chats.restore([shop.chatId])).called(1);
    await drainSnack(t);
  });

  testWidgets('pages fit at large text', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e, textScale: 2, width: 320);
    for (final route in [
      Routes.search, Routes.starred, Routes.archived, Routes.spam, Routes.bin, Routes.senderRules, //
      Routes.movedMessages, Routes.analytics,
    ]) {
      await go(t, route);
      expect(t.takeException(), isNull, reason: route);
      GoRouter.of(t.element(find.byType(Scaffold).last)).pop();
      await settle(t);
    }
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    expect(t.takeException(), isNull);
  });

  testWidgets('the Bank and Tracking ID filters ask for what was picked', (t) async {
    final e = libraryEngine();
    when(() => e.thread.searchBanks()).thenAnswer((_) async => ['Northway Bank']);
    await pumpApp(t, e);
    await go(t, Routes.search);
    SearchQuery last() => verify(() => e.thread.search(captureAny(), null, 30)).captured.last as SearchQuery;
    await t.tap(find.text('Bank'));
    await settle(t);
    await t.tap(find.text('Northway Bank'));
    await settle(t);
    expect(last().bank, 'Northway Bank');
    await t.scrollUntilVisible(find.text('Tracking ID'), 200, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)));
    await settle(t);
    await t.tap(find.text('Tracking ID'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'sw 00-9');
    await t.pump(kSearchDebounce);
    await settle(t);
    await t.tap(find.textContaining('Show '));
    await settle(t);
    expect(last().tracking, 'SW009');
  });
}
