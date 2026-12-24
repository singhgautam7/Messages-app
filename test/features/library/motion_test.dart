import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/features/chat/widgets/grow.dart';
import 'package:mocktail/mocktail.dart';

import 'support.dart';

Future<void> _open(WidgetTester t, String level, String route, [FakeEngine? e]) async {
  await pumpApp(t, e ?? libraryEngine(), prefs: {'ui.motion': level});
  GoRouter.of(t.element(find.byType(Scaffold).first)).push(route);
  await settle(t);
}

Future<void> _part(WidgetTester t, [int ms = 60]) async {
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
}

void main() {
  for (final level in ['expressive', 'off']) {
    final moving = level == 'expressive';

    testWidgets('a removed history row shrinks away, $level', (t) async {
      final e = libraryEngine();
      when(() => e.chats.removeSearch(any())).thenAnswer((_) async {});
      await _open(t, level, Routes.search, e);
      final row = find.ancestor(of: find.text('gate code'), matching: find.byType(Grow));
      final height = t.getSize(row).height;
      await t.tap(find.bySemanticsLabel('Remove gate code'));
      await _part(t);
      moving ? expect(t.getSize(row).height, inExclusiveRange(0, height)) : expect(find.text('gate code'), findsNothing);
      await settle(t);
      expect(find.text('gate code'), findsNothing);
      expect(find.text('bluekart'), findsOneWidget);
    });

    testWidgets('results fade in and a chosen filter grows into its place, $level', (t) async {
      await _open(t, level, Routes.search);
      await t.enterText(find.byType(TextField), 'bluekart');
      await t.pump(const Duration(milliseconds: 60));
      await _part(t, 40);
      final faded = find.ancestor(of: find.text('3 found'), matching: find.byType(CustomScrollView));
      final opacities = find.descendant(of: faded, matching: find.byType(Opacity));
      expect(opacities.evaluate().any((w) => (w.widget as Opacity).opacity < 1), moving);
      await settle(t);
      expect(opacities.evaluate().every((w) => (w.widget as Opacity).opacity == 1), isTrue);

      await t.drag(find.text('Sender'), const Offset(-600, 0));
      await settle(t);
      await t.tap(find.text('Has link'));
      await t.pump();
      // Back to the front, where it has moved to.
      final row = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal);
      t.state<ScrollableState>(find.descendant(of: row, matching: find.byType(Scrollable))).position.jumpTo(0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      final chip = find.ancestor(of: find.text('Has link'), matching: find.byType(Grow));
      final mid = t.getSize(chip).width;
      await settle(t);
      final end = t.getSize(chip).width;
      moving ? expect(mid, lessThan(end)) : expect(mid, end);
    });

    testWidgets('analytics bars draw in, $level', (t) async {
      await pumpApp(t, libraryEngine(), prefs: {'ui.motion': level});
      GoRouter.of(t.element(find.byType(Scaffold).first)).push(Routes.analytics);
      double? first() {
        final bars = find.byType(FractionallySizedBox);
        return bars.evaluate().isEmpty ? null : t.widget<FractionallySizedBox>(bars.first).widthFactor;
      }

      double? early;
      for (var i = 0; i < 20 && early == null; i++) {
        await t.pump(const Duration(milliseconds: 20));
        early = first();
      }
      await settle(t);
      expect(first(), 1);
      moving ? expect(early, lessThan(1)) : expect(early, 1);
    });

    testWidgets('the bin buttons change with the selection, $level', (t) async {
      await _open(t, level, Routes.bin);
      await t.longPress(find.text('VM-SHOPZY-P'));
      await _part(t, 40);
      expect(find.text('Restore'), findsOneWidget);
      // The old button is still fading out.
      expect(find.text('Empty recycle bin'), moving ? findsOneWidget : findsNothing);
      await settle(t);
      expect(find.text('Empty recycle bin'), findsNothing);
    });
  }
}
