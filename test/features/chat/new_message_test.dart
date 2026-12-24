import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/motion/motion.dart';
import 'package:messages/features/chat/recipients_page.dart';
import 'package:messages/features/chat/widgets/favourites.dart';
import 'package:messages/shared/widgets/app_button.dart';
import 'package:messages/shared/widgets/msg_list.dart';

import 'support.dart';

ContactHit _c(String name, int n, {bool favourite = false}) => ContactHit(name: name, number: '+91 90000 00$n', favourite: favourite, colorSeed: n);

/// The board's people.
final _book = [
  _c('Amma', 118, favourite: true),
  _c('Asha Verma', 146, favourite: true),
  _c('Meera', 155, favourite: true),
  _c('Priya', 139),
  _c('Rahul', 171),
  _c('Ravi Kumar', 164, favourite: true),
  _c('Sunil', 182, favourite: true),
];

FakeEngine _engine([List<ContactHit>? book]) {
  final e = engineWith([]);
  when(e.thread.contacts).thenAnswer((_) async => book ?? _book);
  return e;
}

ChatRow _recent(int id, String title) => ChatRow(
  chatId: id, title: title, kind: SenderKind.number, colorSeed: id, isContact: true, preview: 'x', timeMs: 0, unread: 0, //
  simSlots: [1], pinned: false, muted: false, scam: false, messageId: id,
);

Finder _favourite(String name) => find.descendant(of: find.byType(FavouriteStrip), matching: find.text(name));
bool _nextEnabled(WidgetTester t) => t.widget<AppButton>(find.byType(AppButton)).onPressed != null;

Future<void> _open(WidgetTester t, FakeEngine e, {String? text, MotionLevel level = MotionLevel.off, double width = 360, double height = 780, double scale = 1}) async {
  usePhone(t, width: width, height: height);
  await pumpChat(t, e, page: RecipientsPage(text: text), level: level, textScale: scale);
}

void main() {
  setUpAll(loadChatFonts);

  testWidgets('a favourite is picked and unpicked, and the strip does not move', (t) async {
    await _open(t, _engine());
    expect(find.text('Next'), findsNothing);
    final x = t.getTopLeft(_favourite('Meera')).dx;

    await t.tap(_favourite('Meera'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Meera'), findsOneWidget);
    expect(find.descendant(of: find.byType(FavouriteStrip), matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    expect(t.getSemantics(find.descendant(of: find.byType(FavouriteStrip), matching: find.bySemanticsLabel('Meera'))), isSemantics(isSelected: true));
    expect(t.getTopLeft(_favourite('Meera')).dx, x);
    expect(_nextEnabled(t), isTrue);

    await t.tap(_favourite('Meera'));
    await t.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('the shape morphs on a spring, and at once at Off', (t) async {
    for (final level in [MotionLevel.expressive, MotionLevel.off]) {
      await _open(t, _engine(), level: level);
      double progress() => (t.widget<ClipPath>(find.descendant(of: find.byType(FavouriteStrip), matching: find.byType(ClipPath)).first).clipper! as ShapeClipper).t;
      expect(progress(), 0);
      await t.tap(_favourite('Amma'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      level == MotionLevel.off ? expect(progress(), 1) : expect(progress(), inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(progress(), closeTo(1, 0.01));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('New group needs two, and back leaves it', (t) async {
    await _open(t, _engine(), height: 1000);
    await t.tap(find.text('New group'));
    await t.pumpAndSettle();
    expect(find.text('Pick two or more people'), findsOneWidget);
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    expect(_nextEnabled(t), isFalse);
    await t.tap(find.text('Priya'));
    await t.pumpAndSettle();
    expect(_nextEnabled(t), isFalse);
    await t.tap(find.text('Rahul'));
    await t.pumpAndSettle();
    expect(_nextEnabled(t), isTrue);
    expect(find.text('Send as a group'), findsOneWidget);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('New message'), findsOneWidget);
    expect(find.byType(InputChip), findsNWidgets(2));
  });

  testWidgets('without contacts the recent chats show, and no strip', (t) async {
    final e = _engine([]);
    when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) async => ChatPage(rows: [_recent(1, 'Meera')]));
    await _open(t, e);
    expect(find.text('RECENT'), findsOneWidget);
    expect(find.byType(FavouriteStrip), findsNothing);
    expect(find.text('ALL CONTACTS'), findsNothing);
  });

  testWidgets('without favourites the strip is left out', (t) async {
    await _open(t, _engine([_c('Priya', 139)]));
    expect(find.text('FAVOURITES'), findsNothing);
    expect(find.text('ALL CONTACTS'), findsOneWidget);
  });

  testWidgets('3000 contacts build only what is in view', (t) async {
    await _open(t, _engine([for (var i = 0; i < 3000; i++) ContactHit(name: 'Person $i', number: '9$i', favourite: i < 500, colorSeed: i)]));
    expect(find.byType(MsgListRow, skipOffstage: false).evaluate().length, lessThan(30));
    expect(find.descendant(of: find.byType(FavouriteStrip), matching: find.byType(ClipPath, skipOffstage: false)).evaluate().length, lessThan(12));
  });

  testWidgets('the keypad button switches the keyboard, keeping the text and the focus', (t) async {
    await _open(t, _engine());
    await t.enterText(find.byType(TextField), '900');
    await t.pumpAndSettle();
    String type() => (t.testTextInput.setClientArgs!['inputType'] as Map)['name'] as String;
    expect(type(), 'TextInputType.text');
    for (final (label, want) in [('Use the number keypad', 'TextInputType.phone'), ('Use the keyboard', 'TextInputType.text')]) {
      await t.tap(find.bySemanticsLabel(label));
      await t.pumpAndSettle();
      expect(type(), want);
      expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(t.testTextInput.isVisible, isTrue);
      expect(find.text('900'), findsOneWidget);
    }
  });

  testWidgets('a shared text goes on to the chat', (t) async {
    final e = _engine();
    when(() => e.thread.chatFor(any())).thenAnswer((_) async => 7);
    Object? extra;
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(path: '/new', builder: (_, _) => const RecipientsPage(text: 'shared words')),
        GoRoute(
          path: '/chat/:id',
          builder: (_, s) {
            extra = s.extra;
            return const Scaffold();
          },
        ),
      ],
    );
    usePhone(t);
    await pumpChat(t, e, page: Router.withConfig(config: router));
    await t.tap(_favourite('Meera'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    verify(() => e.thread.chatFor(['+91 90000 00155'])).called(1);
    expect(extra, 'shared words');
  });

  testWidgets('large letters on a narrow phone do not overflow, and targets are 48', (t) async {
    await _open(t, _engine(), width: 320, scale: 2);
    final handle = t.ensureSemantics();
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await t.tap(_favourite('Amma'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Ra');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    handle.dispose();
  });

  for (final b in Brightness.values) {
    Future<void> golden(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.${b.name}.png'));
    Future<void> show(WidgetTester t, FakeEngine e, {double height = 815}) async {
      usePhone(t, height: height);
      await pumpChat(t, e, page: const RecipientsPage(), brightness: b);
    }

    testWidgets('new_message ${b.name}', (t) async {
      await show(t, _engine());
      await golden('new_message');
    });

    testWidgets('new_message_picked ${b.name}', (t) async {
      await show(t, _engine(), height: 961);
      await t.tap(_favourite('Meera'));
      await t.pumpAndSettle();
      await golden('new_message_picked');
    });

    testWidgets('recipients ${b.name}', (t) async {
      final e = _engine();
      when(() => e.thread.searchContacts(any())).thenAnswer((_) async => [_c('Ravi Kumar', 164), _c('Rahul', 171)]);
      await show(t, e, height: 780);
      await t.tap(find.text('Asha Verma'));
      await t.pumpAndSettle();
      await t.tap(find.text('+91 90000 00118'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Ra');
      await settleChat(t);
      await golden('recipients');
    });

    testWidgets('new_message_no_contacts ${b.name}', (t) async {
      final e = _engine([]);
      when(() => e.chats.page(any(), any(), any(), any())).thenAnswer((_) async => ChatPage(rows: [_recent(1, 'Meera'), _recent(2, 'Ravi Kumar')]));
      await show(t, e, height: 780);
      await golden('new_message_no_contacts');
    });
  }
}
