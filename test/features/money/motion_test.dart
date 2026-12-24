import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/features/money/money_home.dart';
import 'package:messages/features/money/money_widgets.dart';

import '../../helpers/harness.dart';
import 'support.dart';

/// [build] under the level, rebuilt by the returned setter.
Future<StateSetter> pump(WidgetTester t, MotionLevel level, Widget Function() build) async {
  late StateSetter set;
  await t.pumpWidget(themed(
    StatefulBuilder(builder: (_, s) {
      set = s;
      return build();
    }),
    level: level,
    boundary: false,
  ));
  await t.pumpAndSettle();
  return set;
}

Future<void> frames(WidgetTester t, int ms) async {
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
}

void main() {
  for (final (month, side) in [(202702, 1), (202612, -1)]) {
    testWidgets('month $month: the banks come from its side and end in place', (t) async {
      var shown = 202701;
      final set = await pump(t, MotionLevel.expressive, () => MonthShift(month: shown, child: Text('$shown')));
      final rest = t.getTopLeft(find.text('202701')).dx;
      set(() => shown = month);
      await frames(t, 40);
      expect(find.text('202701'), findsOneWidget);
      expect((t.getTopLeft(find.text('$month')).dx - rest) * side, greaterThan(0));
      await t.pumpAndSettle();
      expect(find.text('202701'), findsNothing);
      expect(t.getTopLeft(find.text('$month')).dx, rest);
    });
  }

  Widget list(List<int> ids, {EntranceOnce? entrance}) => CustomScrollView(
    slivers: [
      MoneyCardSliver<int>(rows: ids, id: (i) => i, row: (i, _) => SizedBox(height: 40, child: Text('row $i')), entrance: entrance),
      const SliverToBoxAdapter(child: Text('below')),
    ],
  );

  testWidgets('a row taken out shrinks away, one added grows in', (t) async {
    var ids = [1, 2, 3];
    final set = await pump(t, MotionLevel.expressive, () => list(ids));
    double y() => t.getTopLeft(find.text('below')).dy;
    final three = y();
    set(() => ids = [1, 3]);
    await frames(t, 100);
    await t.pump(const Duration(milliseconds: 40));
    expect(find.text('row 2'), findsOneWidget);
    expect(y(), lessThan(three));
    await t.pumpAndSettle();
    expect(find.text('row 2'), findsNothing);
    final two = y();
    set(() => ids = [1, 4, 3]);
    await frames(t, 50);
    expect(y(), allOf(greaterThan(two), lessThan(three)));
    await t.pumpAndSettle();
    expect(y(), three);
  });

  testWidgets('rows paged in at the end are just there', (t) async {
    var ids = [1, 2];
    final set = await pump(t, MotionLevel.expressive, () => list(ids));
    set(() => ids = [1, 2, 3]);
    await t.pump();
    final at = t.getTopLeft(find.text('below')).dy;
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('below')).dy, at);
  });

  testWidgets('the first rows rise in once; Off has them at once', (t) async {
    for (final level in [MotionLevel.expressive, MotionLevel.off]) {
      final once = EntranceOnce();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(themed(list([1], entrance: once), level: level, boundary: false));
      await t.pump(const Duration(milliseconds: 20));
      final opacity = find.ancestor(of: find.text('row 1'), matching: find.byType(Opacity));
      final values = [for (final o in t.widgetList<Opacity>(opacity)) o.opacity];
      expect(values.any((v) => v < 1), level != MotionLevel.off, reason: '$level $values');
      await t.pumpAndSettle();
    }
  });

  testWidgets('a tick slides in before a row, and at Off is there on the next frame', (t) async {
    for (final level in [MotionLevel.expressive, MotionLevel.off]) {
      bool? picked;
      await t.pumpWidget(const SizedBox());
      final set = await pump(t, level, () => MoneyRowTile(coffee, picked: picked));
      double x() => t.getTopLeft(find.byIcon(Icons.north_east_rounded)).dx;
      final rest = x();
      set(() => picked = false);
      await frames(t, level == MotionLevel.off ? 1 : 60);
      final half = x();
      await t.pumpAndSettle();
      expect(x(), greaterThan(rest));
      expect(half, level == MotionLevel.off ? x() : allOf(greaterThan(rest), lessThan(x())));
    }
  });

  testWidgets('an excluded row turns into the grey one', (t) async {
    var row = coffee;
    final set = await pump(t, MotionLevel.expressive, () => MoneyRowTile(row));
    set(() => row = tx(1, 'Blue Lotus Cafe', 2450, 8, means: 'UPI', edited: true));
    await frames(t, 40);
    expect(find.text('Blue Lotus Cafe'), findsNWidgets(2));
    await t.pumpAndSettle();
    expect(find.text('Blue Lotus Cafe'), findsOneWidget);
  });
}
