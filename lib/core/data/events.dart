import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channel/api.g.dart';
import 'apis.dart';

/// The one subscription to the engine. Events say what changed; whoever shows it reads it again.
final engineEventsProvider = Provider<Stream<EngineEvent>>(
  (ref) => ref.watch(eventsApiProvider).events().asBroadcastStream(),
);

/// Role, permissions, SIMs and import progress. Read again whenever the engine says so.
final statusProvider = AsyncNotifierProvider<StatusNotifier, Status>(StatusNotifier.new);

class StatusNotifier extends AsyncNotifier<Status> {
  @override
  Future<Status> build() {
    final sub = ref.watch(engineEventsProvider).listen((e) {
      if (e is StatusEvent) refresh();
    });
    ref.onDispose(sub.cancel);
    return ref.watch(systemApiProvider).status();
  }

  /// Keeps the old value on screen while the new one loads.
  Future<void> refresh() async {
    state = await AsyncValue.guard(ref.read(systemApiProvider).status);
  }
}
