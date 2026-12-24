import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/features/chat/recipients_page.dart';
import 'package:messages/features/chat/widgets/grow.dart';
import 'package:messages/features/compose/schedule_sheet.dart';
import 'package:messages/features/compose/scheduled_page.dart';

import '../chat/support.dart';

ComposeScheduled _later(int id) => ComposeScheduled(
  colorSeed: 0, id: id, chatId: 1, title: 'Meera', text: 'Happy birthday $id', atMs: at(9, 9), subId: 1, simSlot: 1, missed: false,
);

ComposeFile _file(String name) => ComposeFile(path: '/none/$name', mime: 'application/pdf', name: name, bytes: 1024);

Future<void> _part(WidgetTester t, [int ms = 60]) async {
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
}

void main() {
  setUpAll(loadChatFonts);

  for (final level in [MotionLevel.expressive, MotionLevel.off]) {
    final moving = level == MotionLevel.expressive;

    testWidgets('a recipient chip grows in and shrinks out, ${level.name}', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([]), page: const RecipientsPage(), level: level);
      double width() => t.getSize(find.byType(Grow)).width;
      await t.enterText(find.byType(TextField), '+91 90000 00164');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await _part(t);
      final mid = width();
      await t.pumpAndSettle();
      final end = width();
      moving ? expect(mid, inExclusiveRange(0, end)) : expect(mid, end);

      t.widget<InputChip>(find.byType(InputChip)).onDeleted!();
      await _part(t);
      moving ? expect(width(), inExclusiveRange(0, end)) : expect(find.byType(InputChip), findsNothing);
      await t.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
    });

    testWidgets('an attached file grows in and shrinks out, ${level.name}', (t) async {
      usePhone(t);
      final e = engineWith([]);
      var next = _file('a.pdf');
      when(() => e.compose.pick(any(), any())).thenAnswer((_) async => ComposePick(files: [next]));
      await pumpChat(t, e, level: level);
      Future<void> attach() async {
        await t.tap(find.bySemanticsLabel('Attach'));
        await t.pumpAndSettle();
        await t.tap(find.text('File'));
      }

      await attach();
      await t.pumpAndSettle();
      next = _file('b.pdf');
      await attach();
      // The sheet closes, then the second one grows beside the first.
      final widths = <double>[];
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 20));
        if (find.byType(Grow).evaluate().length == 2) widths.add(t.getSize(find.byType(Grow).last).width);
      }
      await t.pumpAndSettle();
      final end = t.getSize(find.byType(Grow).last).width;
      expect(widths.any((w) => w > 0 && w < end), moving);

      await t.tap(find.bySemanticsLabel('Remove a.pdf'));
      await _part(t);
      expect(find.byType(Grow), findsNWidgets(moving ? 2 : 1));
      await t.pumpAndSettle();
      expect(find.byType(Grow), findsOneWidget);
    });

    testWidgets('scheduled rows fade in once, ${level.name}', (t) async {
      usePhone(t);
      final e = engineWith([]);
      when(() => e.compose.scheduled(any())).thenAnswer((_) async => [_later(1)]);
      await pumpChat(t, e, page: ScheduledPage(now: () => boardNow), level: level, settle: false);
      await _part(t);
      final opacity = find.ancestor(of: find.text('Happy birthday 1'), matching: find.byType(Opacity));
      expect(opacity.evaluate().any((w) => (w.widget as Opacity).opacity < 1), moving);
      await t.pumpAndSettle();
      expect(opacity.evaluate().every((w) => (w.widget as Opacity).opacity == 1), isTrue);
    });

    testWidgets('a new time cross-fades in the schedule sheet, ${level.name}', (t) async {
      usePhone(t);
      await pumpChat(t, engineWith([]), level: level);
      showScheduleSheet(t.element(find.byType(TextField)), text: 'x', to: 'To Meera', now: () => boardNow, h24: false, exactAllowed: true, allowAlarms: () {});
      await t.pumpAndSettle();
      await t.tap(find.text('Tonight, 9 PM'));
      await _part(t, 40);
      // 7 AM (the default) is still leaving while 9 PM arrives.
      expect(find.textContaining('7:00'), moving ? findsOneWidget : findsNothing);
      expect(find.textContaining('9:00'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.textContaining('7:00'), findsNothing);
    });
  }
}
