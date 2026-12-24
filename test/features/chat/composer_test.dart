import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/features/chat/widgets/composer.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('the microphone turns into Send, and the plus stays on the last line at $scale', (t) async {
      final field = TextEditingController();
      var sent = 0, dictated = 0, held = 0;
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: field, fieldKey: GlobalKey(), enterSends: false, canSend: true, maxFieldHeight: 400,
                onSend: () => sent++, onAttach: () {}, onMic: () => dictated++, onHoldMic: () => held++, onReleaseMic: () {},
              ),
            ),
          ),
        ),
      ));
      double lastLine() {
        final e = t.state<EditableTextState>(find.byType(EditableText)).renderEditable;
        return e.localToGlobal(e.getLocalRectForCaret(TextPosition(offset: field.text.length)).center).dy;
      }

      final mic = find.bySemanticsLabel(RegExp('^Microphone'));
      expect(find.byIcon(Icons.send_rounded), findsNothing);
      await t.tap(mic);
      await t.longPress(mic);
      expect((dictated, held), (1, 1));
      for (final text in ['Hi', 'One line that is long enough to wrap over to a second and a third line of the field']) {
        field.text = text;
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
        expect(t.getCenter(find.byIcon(Icons.add_rounded)).dy, closeTo(lastLine(), 1.5));
        expect(t.getCenter(find.byIcon(Icons.send_rounded)).dy, closeTo(lastLine(), 1.5));
      }
      await t.tap(find.bySemanticsLabel('Send'));
      expect(sent, 1);
    });
  }
}
