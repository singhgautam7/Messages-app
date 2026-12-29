import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/core/data/apis.dart';
import 'package:mocktail/mocktail.dart';

class MockChatsApi extends Mock implements ChatsApi {}

class MockThreadApi extends Mock implements ThreadApi {}

class MockSendApi extends Mock implements SendApi {}

class MockSystemApi extends Mock implements SystemApi {}

class MockSettingsApi extends Mock implements SettingsApi {}

class MockEventsApi extends Mock implements EventsApi {}

/// Every host API faked, with calm answers: default SMS app, all allowed, one SIM, nothing to show.
/// A test overrides what it is about with `when(...)` and calls [emit] for events.
class FakeEngine {
  FakeEngine() {
    registerFallbackValue(Chip.all);
    registerFallbackValue(Permission.contacts);
    registerFallbackValue(SystemPage.app);
    registerFallbackValue(SearchQuery(text: '', unread: false, starred: false, hasLink: false, hasAttachment: false));
    when(events.events).thenAnswer((_) => _events.stream);
    when(system.status).thenAnswer((_) async => status);
    when(system.takeLaunch).thenAnswer((_) async => null);
    when(system.timings).thenAnswer((_) async => []);
    when(system.listShown).thenAnswer((_) async {});
    when(() => send.onScreen(any())).thenAnswer((_) async {});
    when(() => system.addTiming(any(), any())).thenAnswer((_) async {});
    when(() => system.copy(any(), any())).thenAnswer((_) async {});
    when(settings.getAll).thenAnswer((_) async => {});
    when(() => settings.set(any(), any())).thenAnswer((_) async => true);
    when(() => chats.page(any(), any(), any(), any())).thenAnswer((_) async => ChatPage(rows: []));
    when(chats.counts).thenAnswer((_) async => [for (final c in Chip.values) ChipCount(chip: c, unreadChats: 0, totalChats: 0)]);
    when(() => chats.setPinned(any(), any())).thenAnswer((_) async => ok);
    when(() => chats.setArchived(any(), any())).thenAnswer((_) async => ok);
    when(() => chats.setMuted(any(), any())).thenAnswer((_) async => ok);
    when(() => chats.setRead(any(), any(), any())).thenAnswer((_) async => ok);
    _library();
    when(() => thread.info(any())).thenAnswer((_) async => null);
    when(() => thread.page(any(), any(), any(), any())).thenAnswer((_) async => ThreadPage(rows: []));
    when(() => thread.rows(any())).thenAnswer((_) async => []);
    when(() => thread.saveDraft(any(), any())).thenAnswer((_) async {});
    when(() => thread.setStarred(any(), any())).thenAnswer((_) async => ok);
    when(send.sims).thenAnswer((_) async => []);
    when(() => send.count(any())).thenAnswer((_) async => PartCount(parts: 1, left: 160, unicode: false));
  }

  /// Delete, the bin, block, move, the lists, search and analytics.
  void _library() {
    when(() => chats.otherMessages(any(), any())).thenAnswer((_) async => 0);
    when(() => chats.deleteChats(any(), any())).thenAnswer((_) async => Result(ok: true, id: 1));
    when(() => chats.undoDelete(any())).thenAnswer((_) async => ok);
    when(() => chats.binPage(any(), any())).thenAnswer((_) async => BinPage(rows: [], total: 0));
    when(() => chats.restore(any())).thenAnswer((_) async => ok);
    when(() => chats.binDelete(any())).thenAnswer((_) async => ok);
    when(chats.emptyBin).thenAnswer((_) async => ok);
    when(() => chats.markAllRead(any())).thenAnswer((_) async => Result(ok: true, id: 1, args: ['0']));
    when(() => chats.undoMarkRead(any())).thenAnswer((_) async => ok);
    when(() => chats.setBlocked(any(), any())).thenAnswer((_) async => ok);
    when(() => chats.blockAddress(any())).thenAnswer((_) async => ok);
    when(chats.blockedSenders).thenAnswer((_) async => []);
    when(chats.drafts).thenAnswer((_) async => []);
    when(() => chats.unblock(any())).thenAnswer((_) async => Result(ok: true));
    when(() => chats.setNotScam(any())).thenAnswer((_) async => ok);
    when(() => chats.moveChats(any(), any())).thenAnswer((_) async => Result(ok: true, id: 1));
    when(() => chats.undoMove(any())).thenAnswer((_) async => ok);
    when(chats.senderRules).thenAnswer((_) async => []);
    when(() => chats.removeSenderRule(any())).thenAnswer((_) async => ok);
    when(chats.sortAgain).thenAnswer((_) async => ok);
    when(() => chats.listed(any(), any(), any())).thenAnswer((_) async => ChatPage(rows: []));
    when(chats.libraryCounts)
        .thenAnswer((_) async => LibraryCounts(drafts: 0, scheduled: 0, starred: 0, archived: 0, spam: 0, blocked: 0, bin: 0));
    when(() => chats.analytics(any(), any(), any(), any(), any(), any())).thenAnswer(
      (_) async => Analytics(
        days: [], chips: [], codes: 0, parcels: 0, late: 0, top: [], //
        received: 0, sent: 0, unread: 0, scams: 0, media: 0, hours: List.filled(24, 0), weekdays: List.filled(7, 0),
      ),
    );
    when(() => chats.senders(any())).thenAnswer((_) async => []);
    when(chats.searchHistory).thenAnswer((_) async => []);
    when(() => chats.addSearch(any())).thenAnswer((_) async {});
    when(() => chats.removeSearch(any())).thenAnswer((_) async {});
    when(() => thread.deleteMessages(any())).thenAnswer((_) async => Result(ok: true, id: 1));
    when(() => thread.moveMessage(any(), any(), any())).thenAnswer((_) async => Result(ok: true, id: 1));
    when(() => thread.scamReasons(any())).thenAnswer((_) async => []);
    when(() => thread.searchContacts(any())).thenAnswer((_) async => []);
    when(thread.contacts).thenAnswer((_) async => []);
    when(() => thread.contactPhoto(any(), any())).thenAnswer((_) async => null);
    when(() => thread.starred(any(), any())).thenAnswer((_) async => FoundPage(rows: []));
    when(() => thread.moved(any(), any())).thenAnswer((_) async => FoundPage(rows: []));
    when(() => thread.undoMoved(any())).thenAnswer((_) async => ok);
    when(() => thread.search(any(), any(), any())).thenAnswer((_) async => FoundPage(rows: [], total: 0));
  }

  final chats = MockChatsApi();
  final thread = MockThreadApi();
  final send = MockSendApi();
  final system = MockSystemApi();
  final settings = MockSettingsApi();
  final events = MockEventsApi();
  final _events = StreamController<EngineEvent>.broadcast();

  static Result get ok => Result(ok: true);

  Status status = Status(
    isDefault: true, wasDefault: true, sms: true, contacts: true, phone: true, microphone: true, notifications: true, //
    exactAlarms: true, fullScreen: true, backgroundRestricted: false, storageFull: false, sims: 1, importDone: 0, importTotal: 0,
  );

  void emit(EngineEvent e) => _events.add(e);

  List<Override> get overrides => [
    chatsApiProvider.overrideWithValue(chats),
    threadApiProvider.overrideWithValue(thread),
    sendApiProvider.overrideWithValue(send),
    systemApiProvider.overrideWithValue(system),
    settingsApiProvider.overrideWithValue(settings),
    eventsApiProvider.overrideWithValue(events),
  ];
}
