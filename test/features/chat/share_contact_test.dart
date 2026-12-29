import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/features/chat/widgets/share_contact_sheet.dart';
import 'package:messages/shared/widgets/app_button.dart';

import 'support.dart';

ComposeContact contact(int numbers) => ComposeContact(
  uri: 'content://contact/7',
  name: 'Ravi Kumar',
  numbers: [
    for (final (n, l) in const [('+91 90000 00131', 'Mobile'), ('080 4000 0101', 'Work'), ('+91 90000 00132', 'Home')].take(numbers))
      ComposeNumber(number: n, label: l),
  ],
);

TextEditingValue _value(String text, [int? at]) => TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at ?? text.length));

void main() {
  setUpAll(loadChatFonts);

  test('the lines go in at the cursor', () {
    for (final (value, text, cursor) in [
      (_value(''), 'A\n1', 3),
      (_value('Here:'), 'Here:\nA\n1', 9),
      (_value('Here:\n'), 'Here:\nA\n1', 9),
      (_value('one two', 3), 'one\nA\n1\n two', 7),
      (const TextEditingValue(text: 'x'), 'x\nA\n1', 5),
    ]) {
      final out = insertLines(value, 'A\n1');
      expect(out.text, text);
      expect(out.selection, TextSelection.collapsed(offset: cursor));
    }
  });

  Future<FakeEngine> open(WidgetTester t, ComposeContact picked, {bool mms = true}) async {
    usePhone(t);
    final e = engineWith([msg(1, 'Send me his number')], info: chat(draft: 'Here it is'));
    when(() => e.compose.limits(any())).thenAnswer((_) async => ComposeLimits(maxBytes: 300 * 1024, allowed: mms));
    when(() => e.compose.pickContact()).thenAnswer((_) async => picked);
    when(() => e.compose.contactCard(any(), any())).thenAnswer((_) async => ComposePick(files: []));
    await pumpChat(t, e);
    await t.tap(find.bySemanticsLabel('Attach'));
    await t.pumpAndSettle();
    if (!mms) {
      expect(find.text("Your network doesn't allow picture messages."), findsOneWidget);
      await t.tap(find.text('Photos'), warnIfMissed: false);
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Contact'));
    await t.pumpAndSettle();
    return e;
  }

  TextField field(WidgetTester t) => t.widget<TextField>(find.byType(TextField));
  List<bool?> ticks(WidgetTester t) => [for (final b in t.widgetList<Checkbox>(find.byType(Checkbox))) b.value];

  testWidgets('a contact saved without a name is its number once', (t) async {
    const number = '+919000000999';
    await open(t, ComposeContact(uri: 'content://contact/8', name: number, numbers: [ComposeNumber(number: number, label: 'Mobile')]));
    await t.tap(find.text('Add as text'));
    await t.pumpAndSettle();
    expect(field(t).controller!.text, 'Here it is\n$number');
  });

  testWidgets('two numbers are ticked, one is unticked, the rest goes into the field', (t) async {
    final e = await open(t, contact(2));
    expect(ticks(t), [true, true]);
    await t.tap(find.text('080 4000 0101'));
    await t.pump();
    await t.tap(find.text('Add as text'));
    await t.pumpAndSettle();
    expect(find.text('Share contact'.toUpperCase()), findsNothing);
    expect(field(t).controller!.text, 'Here it is\nRavi Kumar\n+91 90000 00131');
    expect(field(t).controller!.selection.baseOffset, field(t).controller!.text.length);
    expect(field(t).focusNode!.hasFocus, isTrue);
    verifyNever(() => e.send.send(any(), any(), any(), any()));
    verifyNever(() => e.compose.contactCard(any(), any()));
  });

  testWidgets('with three only the first is ticked, and nothing ticked adds nothing', (t) async {
    await open(t, contact(3));
    expect(ticks(t), [true, false, false]);
    await t.tap(find.text('+91 90000 00131'));
    await t.pump();
    await t.tap(find.text('Add as text'));
    await t.pumpAndSettle();
    expect(find.text('Add as text'), findsOneWidget);
  });

  testWidgets('where the network takes no MMS a contact still goes as text', (t) async {
    final e = await open(t, contact(2), mms: false);
    verifyNever(() => e.compose.pick(any(), any()));
    expect(find.text('Attach contact card'), findsNothing);
    await t.tap(find.text('Add as text'));
    await t.pumpAndSettle();
    expect(field(t).controller!.text, contains('Here it is\n'));
  });

  testWidgets('without a number only the card can be attached', (t) async {
    final e = await open(t, contact(0));
    expect(find.text('This contact has no number.'), findsOneWidget);
    expect(find.text('Add as text'), findsNothing);
    await t.tap(find.text('Attach contact card'));
    await t.pumpAndSettle();
    verify(() => e.compose.contactCard('content://contact/7', 2)).called(1);
  });

  testWidgets('a SIM without a number takes a typed one', (t) async {
    usePhone(t);
    final sims = [twoSims.first, Sim(subId: 2, slot: 2, label: 'SIM 2')];
    final e = engineWith([msg(1, 'Hello')], info: chat(draft: 'Okay'), sims: sims);
    when(() => e.send.setSimNumber(any(), any())).thenAnswer((i) async => sims[1].number = i.positionalArguments[1] as String);
    await pumpChat(t, e);
    await typeDraft(t);
    await t.tap(find.text('SIM 2'));
    await t.pumpAndSettle();
    expect(find.text('Number not known'), findsOneWidget);
    await t.tap(find.text('Add number'));
    await t.pumpAndSettle();
    bool canSave() => t.widget<AppButton>(find.widgetWithText(AppButton, 'Save')).onPressed != null;
    for (final (typed, ok) in const [('1234', false), ('98450x12345', false), (' +91 98450-12345 ', true)]) {
      await t.enterText(find.byType(TextField).last, typed);
      await t.pump();
      expect(canSave(), ok, reason: typed);
    }
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    verify(() => e.send.setSimNumber(2, '+91 98450-12345')).called(1);
    expect(find.text('+91 98450-12345'), findsOneWidget);
    expect(find.text('Add number'), findsNothing);
    // The row was not picked.
    expect(find.text('Send from'), findsOneWidget);
  });

  testWidgets('a typed number can be changed, and an empty one takes it back', (t) async {
    usePhone(t);
    final sims = [twoSims.first, Sim(subId: 2, slot: 2, label: 'SIM 2', number: '+919845012345', typed: true)];
    final e = engineWith([msg(1, 'Hello')], info: chat(draft: 'Okay'), sims: sims);
    when(() => e.send.setSimNumber(any(), any())).thenAnswer((i) async {
      final number = i.positionalArguments[1] as String;
      sims[1] = Sim(subId: 2, slot: 2, label: 'SIM 2', number: number.isEmpty ? null : number, typed: number.isNotEmpty);
    });
    await pumpChat(t, e);
    await typeDraft(t);
    await t.tap(find.text('SIM 2'));
    await t.pumpAndSettle();
    // Only the typed one: SIM 1 carries its own.
    expect(find.text('Change'), findsOneWidget);
    for (final number in ['+919845054321', '']) {
      await t.tap(find.text('Change'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, number);
      await t.pump();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      verify(() => e.send.setSimNumber(2, number)).called(1);
    }
    expect(find.text('Number not known'), findsOneWidget);
    expect(find.text('Add number'), findsOneWidget);
  });

  testWidgets('the SIM sheet: the last message has its own line, and all fits at the largest text', (t) async {
    for (final scale in [1.0, 2.0]) {
      usePhone(t);
      final sims = [Sim(subId: 1, slot: 1, label: 'Work', number: '+91 90000 00101'), Sim(subId: 2, slot: 2, label: 'Airtel')];
      await pumpChat(t, engineWith([msg(1, 'Hello')], info: chat(draft: 'Okay', last: 2), sims: sims), textScale: scale);
      await typeDraft(t);
      await t.tap(find.textContaining('SIM 2').last);
      await t.pumpAndSettle();
      final last = find.text('Last message came here');
      expect(t.widget<Text>(last).style!.color, Theme.of(t.element(last)).colorScheme.primary);
      expect(t.getTopLeft(last).dy, greaterThanOrEqualTo(t.getBottomLeft(find.text('Number not known')).dy));
      expect(find.text('Add number'), findsOneWidget);
      expect(t.takeException(), isNull, reason: '$scale');
      await t.pumpWidget(const SizedBox());
    }
  });
}
