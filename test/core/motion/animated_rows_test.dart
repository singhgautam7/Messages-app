import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/motion/motion.dart';

void main() {
  Widget list(List<int> rows, MotionLevel level) => MaterialApp(
    home: MotionScope(
      level: level,
      systemOff: false,
      child: CustomScrollView(
        slivers: [
          MsgAnimatedRows<int>(
            rows: rows,
            id: (r) => r,
            row: (r, _, _) => SizedBox(height: 50, child: Text('row $r')),
            empty: const SliverToBoxAdapter(child: Text('none')),
          ),
        ],
      ),
    ),
  );

  testWidgets('a removed row shrinks away, then the empty state shows; an added one grows in', (t) async {
    await t.pumpWidget(list([1, 2], MotionLevel.expressive));
    double top(int r) => t.getTopLeft(find.text('row $r')).dy;
    expect(top(2), 50);

    await t.pumpWidget(list([2], MotionLevel.expressive));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('row 1'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('row 1'), findsNothing);
    expect(top(2), 0);

    await t.pumpWidget(list([1, 2], MotionLevel.expressive));
    await t.pump();
    expect(top(2), lessThan(50));
    await t.pumpAndSettle();
    expect(top(2), 50);

    await t.pumpWidget(list([], MotionLevel.expressive));
    expect(find.text('none'), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('none'), findsOneWidget);
  });

  testWidgets('at Off nothing moves', (t) async {
    await t.pumpWidget(list([1], MotionLevel.off));
    await t.pumpWidget(list([3, 1], MotionLevel.off));
    await t.pump();
    expect(t.getTopLeft(find.text('row 1')).dy, 50);
    await t.pumpAndSettle();
  });
}
