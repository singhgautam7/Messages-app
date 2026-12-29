/// Every screen and main sheet on a small phone, at font 1.0 and 2.0, light and dark:
/// nothing overflows or throws, targets are 48 dp and labelled, text has contrast.
library;

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:messages/app/routes.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/channel/compose.g.dart';
import 'package:messages/core/channel/safety.g.dart';
import 'package:messages/features/chat/widgets/chat_tokens.dart';
import 'package:messages/features/compose/compose_api.dart';
import 'package:messages/features/compose/schedule_sheet.dart';
import 'package:messages/features/money/money_data.dart';
import 'package:messages/features/parcels/parcels_data.dart';
import 'package:messages/features/rules/rules_data.dart';
import 'package:messages/features/rules/rules_ui.dart';
import 'package:messages/features/safety/about_page.dart';
import 'package:messages/features/settings/settings_model.dart';
import 'package:mocktail/mocktail.dart';

import '../features/chat/goldens_test.dart' show meeraChat;
import '../features/chat/support.dart' as chat;
import '../features/library/support.dart';
import '../features/money/support.dart' as money;
import '../features/parcels/goldens_test.dart' as parcels;
import '../features/rules/goldens_test.dart' as rules;
import '../features/safety/support.dart';

typedef Open = Future<void> Function(WidgetTester t);

/// Name, what to open on top of Home, and the world it needs.
class Screen {
  const Screen(this.name, {this.route, this.extra, this.open, this.prefs = const {}, this.world});
  final String name;
  final String? route;
  final Object? Function()? extra;
  final Open? open;
  final Map<String, Object> prefs;
  final void Function(World w)? world;
}

class World {
  final engine = libraryEngine();
  final safety = FakeSafety();
  final money_ = money.sampleMoney();
  final parcels_ = parcels.api([parcels.lamp(), parcels.kurta(), parcels.maybe(), parcels.quiet()]);
  final rules_ = rules.api();
  final compose = chat.fakeCompose();

  void chatOf(List<MessageRow> rows, [ChatInfo? info]) {
    when(() => engine.thread.info(any())).thenAnswer((_) async => info ?? chat.chat());
    when(() => engine.thread.page(any(), any(), any(), any())).thenAnswer((_) async => ThreadPage(rows: rows.reversed.toList()));
    when(() => engine.thread.rows(any())).thenAnswer((i) async {
      final ids = i.positionalArguments[0] as List<int>;
      return [for (final r in rows) if (ids.contains(r.id)) r];
    });
  }

  World() {
    registerFallbackValue(<int>[]);
    chatOf(meeraChat(), chat.chat(draft: 'Okay, eat well'));
    when(() => engine.thread.thumbnail(any(), any(), any())).thenAnswer((_) async => null);
    when(() => engine.thread.searchBanks()).thenAnswer((_) async => ['Northway Bank']);
    when(() => engine.send.sims()).thenAnswer((_) async => chat.twoSims);
    when(() => compose.scheduled(any())).thenAnswer(
      (_) async => [ComposeScheduled(colorSeed: 0, id: 1, chatId: 1, title: 'Meera', text: 'Happy birthday!', atMs: at(9, 0, 9), subId: 1, simSlot: 1, missed: false)],
    );
    when(() => compose.startRecording(any())).thenAnswer((_) async => true);
    engine.status.sims = 2;
  }
}

Future<void> tap(WidgetTester t, Object what, {bool long = false}) async {
  final shown = switch (what) {
    Finder f => f,
    IconData i => find.byIcon(i),
    RegExp r => find.bySemanticsLabel(r),
    _ => find.text(what as String),
  };
  Finder now_() => shown.evaluate().isEmpty && what is String ? find.bySemanticsLabel(what) : shown;
  var f = now_();
  // Lazy lists: not built until scrolled to.
  for (var i = 0; f.evaluate().isEmpty && i < 24; i++) {
    await t.drag(_lists.last, Offset(0, i < 12 ? -200 : 200), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 100));
    f = now_();
  }
  expect(f, findsWidgets, reason: 'nothing to tap: $what');
  // Mid-screen: at the top a floating header would take the tap.
  await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
  await settle(t, 4);
  long ? await t.longPress(f.first) : await t.tap(f.first);
  await settle(t);
}

/// The pages and sheets that scroll, a chat's too; not the text fields.
final _lists = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical && w.restorationId != 'editable');

/// Taps each in turn.
Open taps(List<Object> all) => (t) async {
  for (final one in all) {
    await tap(t, one);
  }
};

Open held(Object what, [List<Object> then = const []]) => (t) async {
  await tap(t, what, long: true);
  await taps(then)(t);
};

const _chat = '/chat/1';
const _account = '/money/account?bank=Northway%20Bank&ending=4821';
const _bank = '/money/bank?name=Northway%20Bank';
const _delivery = {'home.openChip': 'delivery'};

void _scamChat(World w) => w.chatOf(
  [chat.msg(1, 'SwiftEx: delivery failed. Pay Rs.25: http://swiftex-help.example.net', time: chat.at(8, 11, 42), scam: true)],
  chat.chat(title: '+91 90000 00113', address: '+91 90000 00113'),
);

void _noRole(World w, {bool was = false}) => w.engine.status
  ..isDefault = false
  ..wasDefault = was;

void _contacts(World w) => when(w.engine.thread.contacts).thenAnswer((_) async => [
  for (final (i, n) in ['Amma', 'Asha Verma', 'Meera', 'Priya'].indexed) ContactHit(name: n, number: '+91 90000 0011$i', favourite: i < 3, colorSeed: i),
]);

void _backup(World w, SafetyBackupStatus s) => w.safety.status = s;

final screens = <Screen>[
  // Home
  const Screen('home'),
  Screen('home chip all', prefs: {'home.openChip': 'all'}),
  Screen('home transactions', prefs: money.onTransactions),
  Screen('home transactions chats', prefs: money.onTransactions, world: (w) => when(() => w.money_.home(any())).thenAnswer((_) async => money.sampleHome(group: false))),
  const Screen('home delivery', prefs: _delivery),
  Screen('home delivery all', prefs: _delivery, open: taps(['Show all'])),
  Screen('home sorting', world: (w) => w.engine.status
    ..importDone = 12000
    ..importTotal = 20000),
  Screen('home empty', world: (w) => when(() => w.engine.chats.page(any(), any(), any(), any())).thenAnswer((_) async => ChatPage(rows: []))),
  Screen('chip sheet', open: taps([RegExp('^All categories')])),
  Screen('selection', open: held('Meera')),
  Screen('selection menu', open: held('Meera', [RegExp(r'^More$')])),
  Screen('move chats', open: held('+91 90000 00127', [RegExp(r'^More$'), 'Move to'])),
  Screen('delete ask', prefs: {'home.openChip': 'promotional'}, open: held('VM-SHOPZY-P', [RegExp(r'^Delete$')])),
  const Screen('first card', prefs: {'home.firstCardSeen': false}),
  Screen('profile sheet', open: taps([RegExp('^Profile and settings')])),
  Screen('profile icon sheet', open: taps([RegExp('^Profile and settings'), RegExp('^Change icon')])),
  Screen('timings', route: Routes.timings, world: (w) => when(w.engine.system.timings).thenAnswer((_) async => [Timing(name: 'start', lastMs: 512, medianMs: 498, count: 12)])),

  // Setup and gates
  Screen('welcome', world: _noRole),
  Screen('welcome last page', world: _noRole, open: taps(List.filled(6, 'Next'))),
  Screen('welcome tour again', route: Routes.settingsPage('Welcome tour')),
  Screen('before switch', world: _noRole, open: taps(['Skip'])),
  Screen('make default', world: _noRole, open: taps(['Skip', 'Done, continue'])),
  Screen('setup permissions', prefs: {'setup.step': 3}, world: _noRole),
  Screen('terms', prefs: {'setup.step': 4}),
  Screen('role lost', world: (w) => _noRole(w, was: true)),
  Screen('storage full', world: (w) => w.engine.status.storageFull = true),
  Screen('app lock', prefs: {'safety.appLock': true}, world: (w) => w.safety.lock = SafetyLock(enabled: true, locked: true, deviceSecure: true)),

  // Settings
  const Screen('settings', route: Routes.settings),
  for (final page in ['Appearance', themePage, 'Home and chats', chipsPage, swipePage, 'Notifications', buttonsPage, 'Sorting', 'OTP', 'Delivery', 'Transactions', 'Sending and SIM', 'Pictures, audio and groups', 'Privacy and security', 'Blocked and clean-up', 'Backup'])
    Screen('settings $page', route: Routes.settingsPage(page)),
  Screen('header sheet', route: Routes.settingsPage('Appearance'), open: taps(['Header'])),
  Screen('motion sheet', route: Routes.settingsPage('Appearance'), open: taps(['Motion'])),
  Screen('sim for new chats sheet', route: Routes.settingsPage('Sending and SIM'), open: taps(['SIM for new chats'])),
  Screen('swipe sheet', route: Routes.settingsPage(swipePage), open: taps(['Change'])),
  Screen('bin off ask', route: Routes.settingsPage('Blocked and clean-up'), open: taps(['Recycle bin', 'Off'])),
  Screen('settings search', route: Routes.settings, open: (t) async {
    await tap(t, RegExp('^Search settings'));
    await t.enterText(find.byType(TextField), 'dark');
    await settle(t);
  }),

  // Chat
  const Screen('chat', route: _chat),
  Screen('chat bank', route: _chat, world: (w) => w.chatOf(
    [chat.msg(1, 'Rs.2,450.00 debited from A/c XX4821 to Blue Lotus Cafe. Avl Bal Rs.46,210.00', chip: Chip.transactions)],
    chat.chat(title: 'Northway Bank', address: 'VM-NRWYBK-S', kind: SenderKind.letters, canReply: false),
  )),
  Screen('chat scam', route: _chat, world: _scamChat),
  Screen('chat group', route: _chat, world: (w) => w.chatOf(
    [chat.msg(1, 'I will drive', sender: 'Ravi Kumar'), chat.msg(2, 'Who has a tent?', sender: 'Sunil')],
    chat.chat(title: 'Weekend trek', kind: SenderKind.group, members: ['Ravi Kumar', 'Sunil']),
  )),
  Screen('chat send states', route: _chat, world: (w) => w.chatOf([
    chat.msg(1, 'Call me', mine: true, state: MessageState.failed, errorId: 'E-24'),
    chat.msg(2, 'Reaching soon', mine: true, state: MessageState.notConfirmed),
    chat.msg(3, '', picture: PictureState.waiting, pictureBytes: 180 * 1024, expires: chat.at(10, 9)),
    chat.msg(4, '', picture: PictureState.failed),
  ])),
  Screen('resend sheet', route: _chat, world: (w) => w.chatOf([chat.msg(1, 'Reaching soon', mine: true, state: MessageState.notConfirmed)]), open: taps(['Send again'])),
  Screen('sim sheet', route: _chat, world: (w) => w.chatOf(meeraChat(), chat.chat()), open: taps(['SIM 2'])),
  Screen('message menu', route: _chat, open: held(find.textContaining('Reached! Call'))),
  Screen('message info', route: _chat, open: held(find.textContaining('Reached! Call'), ['Message info'])),
  Screen('select text', route: _chat, open: held(find.textContaining('Reached! Call'), ['Copy a part'])),
  Screen('selecting messages', route: _chat, open: held(find.textContaining('Reached! Call'), ['Select more messages'])),
  Screen('link sheet', route: _chat, world: _scamChat, open: (t) async {
    await t.tapOnText(find.textRange.ofSubstring('http://swiftex-help.example.net'));
    await settle(t);
  }),
  Screen('scam why', route: _chat, world: _scamChat, open: taps(['Why'])),
  Screen('attach sheet', route: _chat, open: taps([RegExp('^Attach')])),
  Screen('schedule sheet', route: _chat, open: (t) async {
    showScheduleSheet(t.element(find.byType(TextField)), text: 'Okay, eat well', to: 'To Meera, from SIM 2', now: () => now, h24: false, exactAllowed: false, allowAlarms: () {}).ignore();
    await settle(t);
  }),
  Screen('chat menu', route: _chat, open: taps([RegExp(r'^More$')])),
  Screen('chat search', route: _chat, open: taps([RegExp(r'^More$'), 'Search in chat'])),
  Screen('chat move', route: _chat, open: taps([RegExp(r'^More$'), 'Move to'])),
  Screen('media and links', route: _chat, open: taps([RegExp(r'^More$'), 'Media and links'])),
  Screen('chat details', route: _chat, open: taps([RegExp(r'^More$'), 'Chat details'])),
  const Screen('recipients', route: Routes.newMessage),
  Screen('new message', route: Routes.newMessage, world: _contacts),
  Screen('new message picked', route: Routes.newMessage, world: _contacts, open: taps([RegExp('^Amma')])),
  Screen('new group', route: Routes.newMessage, world: _contacts, open: taps([RegExp('^New group')])),
  Screen('chat with a draft', route: _chat, world: (w) => w.chatOf([chat.msg(1, 'Reached!')], chat.chat(draft: 'On my way', draftMs: chat.at(8, 18, 36)))),
  const Screen('scheduled', route: Routes.scheduled),
  Screen('scheduled menu', route: Routes.scheduled, open: taps(['Happy birthday!'])),

  // Library
  const Screen('search', route: Routes.search),
  Screen('search results', route: Routes.search, open: (t) async {
    await t.enterText(find.byType(TextField), 'bluekart');
    await settle(t);
  }),
  Screen('search sender sheet', route: Routes.search, open: taps(['Sender'])),
  Screen('search date sheet', route: Routes.search, open: taps(['Date'])),
  Screen('search amount sheet', route: Routes.search, open: taps(['Amount'])),
  Screen('search category sheet', route: Routes.search, open: taps(['Category'])),
  Screen('search bank sheet', route: Routes.search, open: taps(['Bank'])),
  Screen('search tracking sheet', route: Routes.search, open: taps(['Tracking ID'])),
  const Screen('starred', route: Routes.starred),
  const Screen('archived', route: Routes.archived),
  const Screen('spam', route: Routes.spam),
  const Screen('drafts', route: Routes.drafts),
  Screen('drafts empty', route: Routes.drafts, world: (w) => when(w.engine.chats.drafts).thenAnswer((_) async => [])),
  const Screen('blocked senders', route: Routes.blocked),
  Screen('add sender sheet', route: Routes.blocked, open: taps([RegExp('^(Block|Add)')])),
  const Screen('bin', route: Routes.bin),
  Screen('bin selected', route: Routes.bin, open: held('VM-SHOPZY-P')),
  Screen('empty bin ask', route: Routes.bin, open: taps(['Empty recycle bin'])),
  const Screen('sender rules', route: Routes.senderRules),
  const Screen('moved', route: Routes.movedMessages),
  const Screen('analytics', route: Routes.analytics),

  // Money
  const Screen('bank page', route: _bank),
  const Screen('account page', route: _account, prefs: {'money.balances': true}),
  Screen('account menu', route: _account, open: taps([RegExp(r'^More')])),
  Screen('rename account', route: _account, open: taps([RegExp(r'^More'), 'Rename'])),
  Screen('fix wrong items', route: _account, open: taps([RegExp(r'^More'), 'Fix wrong items', 'Blue Lotus Cafe'])),
  Screen('move to account', route: _account, open: taps([RegExp(r'^More'), 'Fix wrong items', 'Blue Lotus Cafe', 'Move to account'])),
  Screen('new account', route: _account, open: taps([RegExp(r'^More'), 'Fix wrong items', 'Blue Lotus Cafe', 'Move to account', 'New account'])),
  Screen('transaction sheet', route: _bank, open: taps(['Blue Lotus Cafe'])),
  Screen('add to Kuber', route: _bank, open: taps(['Blue Lotus Cafe', 'Add to Kuber'])),
  Screen('get Kuber', route: _bank, world: (w) => when(w.money_.kuberInstalled).thenAnswer((_) async => false), open: taps(['Blue Lotus Cafe', 'Add to Kuber'])),
  Screen('why small', prefs: money.onTransactions, open: taps(['From bank SMS'])),
  const Screen('edit transaction', route: '/money/edit/1'),
  const Screen('upcoming', route: '/money/upcoming'),
  Screen('upcoming sheet', route: '/money/upcoming', open: taps(['Northway card bill'])),
  const Screen('not understood', route: '/money/unread'),
  Screen('add transaction sheet', route: '/money/unread', open: taps(['VM-NRWYBK-S'])),
  const Screen('hidden money', route: Routes.hiddenMoney),

  // Parcels
  const Screen('parcel details', route: '/deliveries/parcel/1'),
  const Screen('closed deliveries', route: Routes.closedDeliveries),
  Screen('parcel menu', prefs: _delivery, open: taps([RegExp('^Card actions')])),
  Screen('tracking link sheet', prefs: _delivery, open: taps([RegExp('^Card actions'), 'Open tracking link'])),

  // Rules
  const Screen('rules', route: Routes.rules),
  Screen('rules empty', route: Routes.rules, world: (w) => when(w.rules_.load).thenAnswer((_) async => (await rules.api(rules: []).load()))),
  Screen('rule editor', route: ruleEditorPath, extra: rules.bank),
  Screen('add condition sheet', route: ruleEditorPath, extra: rules.bank, open: taps(['Add a condition'])),
  Screen('text condition sheet', route: ruleEditorPath, extra: rules.bank, open: taps(['Add a condition', 'Text contains'])),
  Screen('rule warning sheet', route: ruleEditorPath, extra: rules.sale, open: taps(['Save rule'])),
  Screen('full screen explain', route: fullScreenPath),
  Screen('full screen refused', route: '$fullScreenPath?asked=1'),
  const Screen('check notifications', route: Routes.checkNotifications),

  // Safety
  Screen('permissions', route: Routes.permissions, world: (w) => w.engine.status
    ..exactAlarms = false
    ..microphone = false
    ..backgroundRestricted = true),
  const Screen('faq', route: Routes.faq),
  const Screen('about', route: Routes.about),
  const Screen('whats new', route: whatsNewPath),
  const Screen('privacy', route: privacyPath),
  const Screen('licences', route: Routes.licences),
  const Screen('report', route: Routes.report),
  Screen('report from chat', route: Routes.reportFrom(1), world: (w) => w.safety.masked = 'Sender: VM-NRWYBK-S\nRs.#,###.## debited'),
  Screen('report pick', route: Routes.report, open: taps([RegExp('^(What is it about|Other)')])),
  const Screen('feedback', route: Routes.feedback),
  Screen('feedback empty', route: Routes.feedback, open: taps(['Send feedback'])),
  Screen('rate sheet', open: taps([RegExp('^Profile and settings'), 'Rate the app'])),
  const Screen('backup', route: Routes.backup),
  Screen('export', route: Routes.settingsPage(exportPage)),
  Screen('password sheet', route: Routes.settingsPage('Backup'), open: taps(['Export', 'Continue'])),
  Screen('backup progress', route: Routes.backup, world: (w) => _backup(w, backupStatus(SafetyPhase.restoring, done: 6240, total: 10000, preview: preview))),
  Screen('restore preview', route: Routes.backup, world: (w) => _backup(w, backupStatus(SafetyPhase.preview, preview: preview))),
  Screen('restore done', route: Routes.backup, world: (w) => _backup(w, backupStatus(SafetyPhase.restored, added: 9906, failed: 82))),
  Screen('bad backup file', route: Routes.backup, world: (w) => _backup(w, backupStatus(SafetyPhase.failed, error: SafetyError.cantRead))),
];

/// [androidTapTargetGuideline], but a row cut off by the edge of a list is not small: scrolled, it is whole.
/// A message bubble is left out: holding it is a second way to what the board draws 42 dp tall.
class _TapTargets extends MinimumTapTargetGuideline {
  const _TapTargets() : super(size: const Size(48, 48), link: 'https://support.google.com/accessibility/android/answer/7101858');

  @override
  bool shouldSkipNode(SemanticsNode node) {
    if (super.shouldSkipNode(node)) return true;
    final data = node.getSemanticsData();
    if (!data.hasAction(SemanticsAction.tap) && RegExp(r'^(You|Received)\b').hasMatch(data.label)) return true;
    // Cut at the top by a list scrolled past it: the box no longer starts at its own zero.
    final clip = node.parentPaintClipRect;
    return clip != null && node.rect.top > 0.5 && (node.rect.top - clip.top).abs() < 0.5;
  }
}

/// `-DA11Y=name` runs the screens whose name holds it.
const _only = String.fromEnvironment('A11Y');

void main() {
  setUpAll(() async {
    registerFallbackValue(rules.bank());
    await chat.loadChatFonts();
    await (FontLoader('InstrumentSerif')..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Italic.ttf'))).load();
  });

  for (final s in screens.where((s) => s.name.contains(_only))) {
    testWidgets(s.name, (t) async {
      final semantics = t.ensureSemantics();
      final found = <String>{};
      // Twice the size first finds the overflows; contrast is measured at 1.0.
      for (final (scale, mode) in const [(1.0, 'light'), (1.0, 'dark'), (2.0, 'light'), (2.0, 'dark')]) {
        final at_ = '$scale $mode';
        final onError = FlutterError.onError;
        FlutterError.onError = (d) => found.add('$at_: ${d.exceptionAsString().split('\n').first} ${_where(d)}');
        try {
          await _check(t, s, scale, mode, (problem) => found.add('$at_: $problem'));
        } catch (e) {
          final said = '$e'.replaceAll(RegExp(r'\s+'), ' ');
          found.add('$at_: ${said.substring(0, said.length.clamp(0, 500))}');
        } finally {
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 10));
          FlutterError.onError = onError;
        }
      }
      semantics.dispose();
      expect(found, isEmpty, reason: found.join('\n'));
    });
  }
}

String _where(FlutterErrorDetails d) => RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(d.toString())?.group(0) ?? '';

Future<void> _check(WidgetTester t, Screen s, double scale, String mode, void Function(String) report) async {
  final w = World();
  s.world?.call(w);
  await pumpApp(
    t,
    w.engine,
    prefs: {'ui.theme': mode, ...s.prefs},
    height: 640,
    textScale: scale,
    overrides: [
      ...w.safety.overrides,
      moneyApiProvider.overrideWithValue(w.money_),
      parcelsApiProvider.overrideWithValue(w.parcels_),
      rulesApiProvider.overrideWithValue(w.rules_),
      composeApiProvider.overrideWithValue(w.compose),
      chatNowProvider.overrideWithValue(() => now),
      simsProvider.overrideWith((ref) => ['+91 90000 00101', '+91 90000 00102']),
    ],
  );
  if (s.route != null) {
    GoRouter.of(t.element(find.byType(Scaffold).first)).push(s.route!, extra: s.extra?.call()).ignore();
    await settle(t);
  }
  await s.open?.call(t);

  Future<void> meets(AccessibilityGuideline g) async {
    final r = await g.evaluate(t);
    if (r.passed) return;
    for (final one in r.reason!.split(RegExp(r'See also: \S+'))) {
      final flat = one.replaceAll('\n', ' ').trim();
      if (flat.isEmpty) continue;
      final rect = RegExp(r'Rect\.fromLTRB\(([^)]*)\)').firstMatch(flat)?.group(1);
      final label = RegExp(r'label: "([^"]{0,40})').firstMatch(flat)?.group(1);
      final what = RegExp(r'(expected .*|Expected .*)').firstMatch(flat)?.group(1) ?? flat;
      final colours = RegExp(r'red: ([\d.]+), green: ([\d.]+), blue: ([\d.]+)')
          .allMatches(what)
          .map((m) => '#${[1, 2, 3].map((i) => (double.parse(m[i]!) * 255).round().toRadixString(16).padLeft(2, '0')).join()}')
          .join(' ');
      report('[$rect] "$label" ${what.split(' The computed').first} $colours');
    }
  }

  Future<void> targets() async {
    await meets(const _TapTargets());
    await meets(labeledTapTargetGuideline);
  }

  await targets();
  if (scale == 1) {
    // Tall, so nothing is measured through the fade over a list that goes on.
    t.view.physicalSize = const Size(720, 4400);
    await settle(t, 6);
    await meets(textContrastGuideline);
    t.view.physicalSize = const Size(720, 1280);
    await settle(t, 6);
  }
  // Down the page, so lazy rows are built too.
  if (_lists.evaluate().isNotEmpty) {
    for (var i = 0; i < 6; i++) {
      await t.drag(_lists.last, const Offset(0, -400), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 50));
    }
    await settle(t, 4);
    await targets();
  }
}
