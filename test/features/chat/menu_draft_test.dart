import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' show SenderKind;
import 'package:messages/core/motion/motion.dart';

import 'support.dart';

FakeEngine _drafted({bool ask = false}) => engineWith(
  [msg(1, 'Did you eat?', time: at(8, 13))],
  info: chat(draft: 'I can bring the tent', draftMs: at(8, 18, 36), ask: ask, sub: ask ? null : 2),
);

String _field(WidgetTester t) => t.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  setUpAll(loadChatFonts);

  testWidgets('the draft line stands in for the SIM line until the text changes', (t) async {
    usePhone(t);
    await pumpChat(t, _drafted());
    expect(find.text('Draft saved, 6:36 PM'), findsOneWidget);
    expect(find.text('SIM 2'), findsNothing);
    expect(t.getSize(find.widgetWithText(TextButton, 'Delete draft')).height, greaterThanOrEqualTo(48));
    await t.enterText(find.byType(TextField), 'I can bring the tent!');
    await settleChat(t);
    expect(find.text('Draft saved, 6:36 PM'), findsNothing);
    expect(find.text('SIM 2'), findsOneWidget);
  });

  testWidgets('Delete draft empties the field and the saved draft, and Undo puts both back', (t) async {
    usePhone(t);
    final e = _drafted();
    await pumpChat(t, e);
    await t.tap(find.text('Delete draft'));
    await settleChat(t);
    expect(_field(t), '');
    verify(() => e.thread.saveDraft(1, '')).called(1);
    expect(find.text('Draft deleted'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(_field(t), 'I can bring the tent');
    verify(() => e.thread.saveDraft(1, 'I can bring the tent')).called(1);
    expect(find.text('Draft saved, 6:36 PM'), findsOneWidget);
  });

  testWidgets('a SIM that must be chosen wins over the draft line', (t) async {
    usePhone(t);
    await pumpChat(t, _drafted(ask: true));
    expect(find.text('Choose SIM'), findsOneWidget);
    expect(find.textContaining('Draft saved'), findsNothing);
  });

  testWidgets('the menu shows Pin and Mute as on, closes without the keyboard, and reports from this chat', (t) async {
    usePhone(t);
    final semantics = t.ensureSemantics();
    final info = chat()..pinned = true;
    await pumpChat(t, engineWith([msg(1, 'Hi')], info: info), level: MotionLevel.expressive);
    await t.showKeyboard(find.byType(TextField));
    await t.tap(find.bySemanticsLabel('More'));
    await t.pumpAndSettle();
    expect(t.getSemantics(find.text('Unpin')), isSemantics(label: 'Unpin', isButton: true, isToggled: true));
    expect(t.getSemantics(find.text('Mute')), isSemantics(label: 'Mute', isButton: true, hasToggledState: false));
    // Block and Delete chat come last.
    expect(t.getTopLeft(find.text('Report a problem')).dy, lessThan(t.getTopLeft(find.text('Block')).dy));
    expect(t.getTopLeft(find.text('Block')).dy, lessThan(t.getTopLeft(find.text('Delete chat')).dy));
    await t.tapAt(const Offset(10, 760));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('msg-menu')), findsNothing);
    expect(t.testTextInput.isVisible, isFalse);
    semantics.dispose();
  });

  testWidgets('a group has no Move to and no Block', (t) async {
    usePhone(t);
    await pumpChat(t, engineWith([msg(1, 'Hi')], info: chat(kind: SenderKind.group, members: ['A', 'B'])));
    await t.tap(find.bySemanticsLabel('More'));
    await t.pumpAndSettle();
    expect(find.text('Archive'), findsOneWidget);
    expect(find.text('Move to'), findsNothing);
    expect(find.text('Block'), findsNothing);
  });
}
