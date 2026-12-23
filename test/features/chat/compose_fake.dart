import 'package:messages/core/channel/compose.g.dart';
import 'package:mocktail/mocktail.dart';

import '../../fakes/fake_engine.dart';

class MockCompose extends Mock implements ComposeApi {}

/// One per engine, so chat tests can stub what they need.
final _composes = Expando<MockCompose>();

extension ComposeOfEngine on FakeEngine {
  MockCompose get compose => _composes[this] ??= fakeCompose();
  set compose(MockCompose value) => _composes[this] = value;
}

MockCompose fakeCompose() {
  registerFallbackValue(ComposeSource.photos);
  final c = MockCompose();
  when(() => c.scheduled(any())).thenAnswer((_) async => []);
  when(() => c.limits(any())).thenAnswer((_) async => ComposeLimits(maxBytes: 300 * 1024, allowed: true));
  when(() => c.takeShared(any())).thenAnswer((_) async => ComposePick(files: []));
  when(() => c.stopPlaying()).thenAnswer((_) async {});
  when(() => c.stopDictation()).thenAnswer((_) async {});
  return c;
}
