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
      Routes.search, Routes.starred, Routes.drafts, Routes.archived, Routes.spam, Routes.blocked, Routes.bin, Routes.senderRules, //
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

  testWidgets('the profile sheet lists the tiles and pages in order', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e, height: 891);
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    final order = [
      'Mark all as read', 'Drafts', 'Archived', 'Spam', 'Blocked contacts', 'Recycle bin', 'Settings', //
      'Permissions', 'Analytics', 'Backup', 'Rate the app', 'Feedback', 'Welcome tour', 'FAQ', 'About',
    ];
    // Home's own Recycle bin category is behind the sheet.
    final ys = [for (final label in order) t.getTopLeft(find.text(label).last).dy];
    expect(ys, [...ys]..sort());
    for (final tile in ['Drafts, 3', 'Scheduled, 1', 'Starred, 3']) {
      expect(find.bySemanticsLabel(tile), findsOneWidget);
    }
  });

  testWidgets('tiles and rows open their pages', (t) async {
    await pumpApp(t, libraryEngine(), height: 1400);
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    for (final (label, path) in [
      ('Drafts', Routes.drafts),
      ('Spam', Routes.spam),
      ('Blocked contacts', Routes.blocked),
      ('Welcome tour', Routes.settingsPage('Welcome tour')),
    ]) {
      // Back leaves the sheet open for the next one.
      await tap(t, find.text(label).last);
      final router = GoRouter.of(t.element(find.byType(Scaffold).last));
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation, Uri.parse(path).toString(), reason: label);
      router.pop();
      await settle(t);
    }
  });

  for (final motion in ['expressive', 'subtle']) {
    testWidgets('the profile sheet grows before it scrolls, folds back and closes ($motion)', (t) async {
      await pumpApp(t, libraryEngine(), prefs: {'ui.motion': motion});
      await tap(t, find.bySemanticsLabel('Profile and settings'));
      final title = find.byIcon(Icons.edit_outlined);
      final part = t.getTopLeft(title).dy;
      double markY() => t.getTopLeft(find.text('Mark all as read')).dy;
      final gap = markY() - part;
      expect(find.bySemanticsLabel('Close'), findsNothing);

      // Up: the sheet follows to the top; the list has not moved inside it.
      await t.drag(find.text('Archived'), const Offset(0, -130));
      await settle(t, 30);
      expect(t.getTopLeft(title).dy, lessThan(part - 100));
      expect(markY() - t.getTopLeft(title).dy, closeTo(gap, 1));
      expect(find.bySemanticsLabel('Close'), findsOneWidget);

      // Up again: now the list scrolls.
      await t.drag(find.text('Archived'), const Offset(0, -200));
      await settle(t, 30);
      expect(markY() - t.getTopLeft(title).dy, lessThan(gap - 50));
      await t.drag(find.text('Settings'), const Offset(0, 600));
      await settle(t, 30);

      // The handle, or the list at its top, folds it back and then closes it.
      await t.fling(title, const Offset(0, 100), 1500);
      await settle(t, 30);
      expect(t.getTopLeft(title).dy, closeTo(part, 1));
      expect(find.bySemanticsLabel('Close'), findsNothing);
      await t.fling(find.text('Archived'), const Offset(0, 200), 1500);
      await settle(t, 30);
      expect(title, findsNothing);
    });
  }

  testWidgets('with motion off the sheet opens full, and a tap outside is not needed to close it', (t) async {
    await pumpApp(t, libraryEngine());
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.bySemanticsLabel('Close'));
    expect(find.text('Mark all as read'), findsNothing);
  });

  testWidgets('a tap above the part-open sheet closes it', (t) async {
    await pumpApp(t, libraryEngine(), prefs: {'ui.motion': 'expressive'});
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await t.tapAt(const Offset(180, 80));
    await settle(t, 30);
    expect(find.text('Mark all as read'), findsNothing);
  });

  testWidgets('a draft is deleted by holding it, and Undo saves the text again', (t) async {
    final e = libraryEngine();
    when(() => e.thread.saveDraft(any(), any())).thenAnswer((_) async {});
    await pumpApp(t, e);
    await go(t, Routes.drafts);
    expect(find.text('New message, no chat yet'), findsOneWidget);
    await t.longPress(find.text('Asha Verma'));
    await settle(t);
    await tap(t, find.text('Delete'));
    verify(() => e.thread.saveDraft(31, '')).called(1);
    await tap(t, find.text('Undo'));
    verify(() => e.thread.saveDraft(31, 'Please send the rent receipt')).called(1);
    await drainSnack(t);
  });

  testWidgets('Delete all drafts asks, and Undo brings every one back', (t) async {
    final e = libraryEngine();
    when(() => e.thread.saveDraft(any(), any())).thenAnswer((_) async {});
    await pumpApp(t, e);
    await go(t, Routes.drafts);
    await tap(t, find.bySemanticsLabel('More'));
    await tap(t, find.text('Delete all drafts'));
    verifyNever(() => e.thread.saveDraft(any(), any()));
    await tap(t, find.text('Delete'));
    verify(() => e.thread.saveDraft(any(), '')).called(3);
    await tap(t, find.text('Undo'));
    verify(() => e.thread.saveDraft(32, 'Are you free on Sunday?')).called(1);
    await drainSnack(t);
  });

  testWidgets('a blocked sender without a chat is unblocked, and Undo blocks the address', (t) async {
    final e = libraryEngine();
    when(() => e.chats.blockAddress(any())).thenAnswer((_) async => FakeEngine.ok);
    await pumpApp(t, e);
    await go(t, Routes.blocked);
    await tap(t, find.bySemanticsLabel('Unblock AD-LKYWIN-P'));
    verify(() => e.chats.unblock('LKYWIN')).called(1);
    await tap(t, find.text('Undo'));
    verify(() => e.chats.blockAddress('AD-LKYWIN-P')).called(1);
    await drainSnack(t);
  });

  testWidgets('mark as read offers all categories in words', (t) async {
    final e = libraryEngine();
    await pumpApp(t, e, prefs: {'home.openChip': 'promotional'});
    await tap(t, find.bySemanticsLabel('Profile and settings'));
    await tap(t, find.text('Mark all as read'));
    expect(find.text('All messages across all categories'), findsOneWidget);
    expect(find.text('Promotional, 3 chats'), findsOneWidget);
  });
}
