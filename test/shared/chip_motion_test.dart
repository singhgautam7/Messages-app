import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/shared/widgets/msg_chips.dart';

void main() {
  testWidgets('the label is never the colour of the fill behind it while the choice changes', (t) async {
    var on = true;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: Center(child: StatefulBuilder(builder: (context, s) {
        set = s;
        return MsgChip(label: 'OTP', selected: on, showCheck: false, emphasis: true, plainBadge: true, badge: '4', onTap: () {});
      }))),
    ));
    await t.pumpAndSettle();
    Color of(String text) => t.widget<Text>(find.text(text)).style!.color!;
    for (final next in [false, true]) {
      final before = (of('OTP'), of('4'));
      set(() => on = next);
      await t.pump();
      expect((of('OTP'), of('4')), before);
      await t.pumpAndSettle();
      expect(of('OTP'), isNot(before.$1));
    }
  });
}
