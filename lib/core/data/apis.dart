import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channel/api.g.dart';

/// The host APIs as providers, so tests can override them.
final chatsApiProvider = Provider<ChatsApi>((ref) => ChatsApi());
final threadApiProvider = Provider<ThreadApi>((ref) => ThreadApi());
final sendApiProvider = Provider<SendApi>((ref) => SendApi());
final systemApiProvider = Provider<SystemApi>((ref) => SystemApi());
final settingsApiProvider = Provider<SettingsApi>((ref) => SettingsApi());
final eventsApiProvider = Provider<EventsApi>((ref) => EventsApi());
