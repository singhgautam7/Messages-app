import 'dart:io';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart' hide ChatPage;
import 'package:messages/core/motion/motion.dart';
import 'package:messages/core/settings/setting_def.dart';
import 'package:messages/core/settings/settings_store.dart';
import 'package:messages/core/theme/app_theme.dart';
import 'package:messages/features/chat/chat_page.dart';
import 'package:messages/features/chat/widgets/chat_tokens.dart';
import 'package:messages/features/compose/compose_api.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fakes/fake_engine.dart';
import 'compose_fake.dart';
import '../../helpers/golden_fonts.dart';

export 'package:mocktail/mocktail.dart';
export '../../fakes/fake_engine.dart';
export 'compose_fake.dart';

/// The boards' "now": Fri 8 Jan 2027, 6:40 PM.
final boardNow = DateTime(2027, 1, 8, 18, 40);

int at(int day, int hour, [int minute = 0]) => DateTime(2027, 1, day, hour, minute).millisecondsSinceEpoch;

MessageRow msg(
  int id,
  String text, {
  int? time,
  bool mine = false,
  MessageState? state,
  int? sim = 1,
  String? errorId,
  String? sender,
  String? otp,
  bool scam = false,
  bool starred = false,
  PictureState picture = PictureState.none,
  int? pictureBytes,
  int? expires,
  int? sendAt,
  int? rule,
  String? otpFor,
  Chip chip = Chip.personal,
  List<Attachment>? attachments,
}) => MessageRow(
  id: id,
  incoming: !mine,
  text: text,
  timeMs: time ?? at(8, 12, id % 60),
  sentMs: time ?? at(8, 12, id % 60),
  chip: chip,
  state: state ?? (mine ? MessageState.sent : MessageState.received),
  errorId: errorId,
  simSlot: sim,
  senderName: sender,
  starred: starred,
  scam: scam,
  otpCode: otp,
  mms: picture != PictureState.none || attachments != null,
  picture: picture,
  pictureBytes: pictureBytes,
  expiresMs: expires,
  attachments: attachments ?? [],
  sendAtMs: sendAt,
  rule: rule,
  otpFor: otpFor,
);

ChatInfo chat({
  String title = 'Meera',
  String address = '+91 90000 00156',
  SenderKind kind = SenderKind.number,
  List<String> members = const [],
  bool canReply = true,
  bool blocked = false,
  bool pinned = false,
  String? draft,
  int? sub = 2,
  int? last = 1,
  bool locked = false,
  bool ask = false,
  String? simError,
  bool? isContact,
  int draftMs = 0,
}) => ChatInfo(
  chatId: 1,
  title: title,
  address: address,
  kind: kind,
  colorSeed: 0,
  isContact: isContact ?? kind == SenderKind.number,
  members: members,
  canReply: canReply,
  pinned: pinned,
  archived: false,
  mutedUntilMs: 0,
  blocked: blocked,
  draft: draft,
  draftMs: draftMs,
  sim: SimChoice(subId: sub, slot: sub, locked: locked, lastReceivedSlot: last, ask: ask, errorId: simError),
);

final twoSims = [
  Sim(subId: 1, slot: 1, label: 'SIM 1', number: '+91 90000 00101'),
  Sim(subId: 2, slot: 2, label: 'SIM 2', number: '+91 90000 00102'),
];

/// An engine holding one chat. [rows] are oldest first.
FakeEngine engineWith(List<MessageRow> rows, {ChatInfo? info, List<Sim>? sims}) {
  final e = FakeEngine();
  registerFallbackValue(<int>[]);
  e.compose = fakeCompose();
  when(() => e.thread.info(any())).thenAnswer((_) async => info ?? chat());
  when(() => e.thread.page(any(), any(), any(), any())).thenAnswer((_) async => ThreadPage(rows: rows.reversed.toList()));
  when(() => e.thread.rows(any())).thenAnswer((i) async {
    final ids = i.positionalArguments[0] as List<int>;
    return [for (final r in rows) if (ids.contains(r.id)) r];
  });
  when(() => e.thread.thumbnail(any(), any(), any())).thenAnswer((_) async => null);
  when(() => e.send.sims()).thenAnswer((_) async => sims ?? twoSims);
  registerFallbackValue(SystemPage.app);
  when(() => e.system.openPage(any(), any())).thenAnswer((_) async {});
  when(() => e.system.dial(any())).thenAnswer((_) async {});
  return e;
}

final _catalog = SettingsCatalog.parse(File('assets/settings.json').readAsStringSync());

Future<void> loadChatFonts() async {
  await loadGoldenFonts();
  final mono = FontLoader('JetBrainsMono')
    ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/JetBrainsMono-SemiBold.ttf').readAsBytesSync())));
  await mono.load();
}

/// A phone with a status bar and a gesture bar, [keyboard] dp of keyboard up.
void usePhone(WidgetTester t, {double width = 360, double height = 780, double keyboard = 0}) {
  t.view.physicalSize = Size(width * 2, height * 2);
  t.view.devicePixelRatio = 2;
  t.view.padding = FakeViewPadding(top: 64, bottom: keyboard > 0 ? 0 : 48);
  t.view.viewPadding = const FakeViewPadding(top: 64, bottom: 48);
  t.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
  addTearDown(t.view.reset);
}

/// [page] (the chat by default) as the app shows it.
Future<void> pumpChat(
  WidgetTester t,
  FakeEngine engine, {
  Widget page = const ChatPage(chatId: 1),
  Brightness brightness = Brightness.light,
  bool black = false,
  double textScale = 1,
  MotionLevel level = MotionLevel.off,
  Map<String, Object> prefs = const {},
  bool settle = true,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  final theme = brightness == Brightness.dark ? AppTheme.dark(ThemeVariant.airmail, black) : AppTheme.light();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        ...engine.overrides,
        composeApiProvider.overrideWithValue(engine.compose),
        catalogProvider.overrideWithValue(_catalog),
        prefsProvider.overrideWithValue(store),
        chatNowProvider.overrideWithValue(() => boardNow),
        ...overrides,
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: MotionScope(level: level, systemOff: false, child: c!),
        ),
        home: page,
      ),
    ),
  );
  if (settle) await settleChat(t);
}

/// The draft as if just typed: the SIM line is back in place of "Draft saved".
Future<void> typeDraft(WidgetTester t) async {
  final c = t.widget<TextField>(find.byType(TextField)).controller!;
  final v = c.value;
  c.text = '';
  c.value = v;
  await settleChat(t);
}

/// The page, the SIMs, the counter and the first layout.
Future<void> settleChat(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
