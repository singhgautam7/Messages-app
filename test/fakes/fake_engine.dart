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
    when(events.events).thenAnswer((_) => _events.stream);
    when(system.status).thenAnswer((_) async => status);
    when(system.takeLaunch).thenAnswer((_) async => null);
    when(system.timings).thenAnswer((_) async => []);
    when(system.listShown).thenAnswer((_) async {});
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
    when(() => thread.info(any())).thenAnswer((_) async => null);
    when(() => thread.page(any(), any(), any(), any())).thenAnswer((_) async => ThreadPage(rows: []));
    when(() => thread.rows(any())).thenAnswer((_) async => []);
    when(() => thread.saveDraft(any(), any())).thenAnswer((_) async {});
    when(() => thread.setStarred(any(), any())).thenAnswer((_) async => ok);
    when(send.sims).thenAnswer((_) async => []);
    when(() => send.count(any())).thenAnswer((_) async => PartCount(parts: 1, left: 160, unicode: false));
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
