import 'package:flutter_test/flutter_test.dart';
import 'package:messages/core/channel/api.g.dart';
import 'package:messages/features/chat/widgets/thread_controller.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements ThreadApi {}

void main() {
  test('the event before the answer gives the stand-in its row, never a second bubble', () async {
    final api = _Api();
    MessageRow row(MessageState state) => MessageRow(
      id: 7, incoming: false, text: 'On my way', timeMs: 5, sentMs: 5, chip: Chip.personal, state: state,
      starred: false, scam: false, mms: false, picture: PictureState.none, attachments: [],
    );
    var state = MessageState.sending;
    when(() => api.rows(any())).thenAnswer((_) async => [row(state)]);
    final c = ThreadController(api, 1, null);
    final stand = c.addPending('On my way', 4, 1);
    await c.changed([7]);
    expect(c.all.map((n) => n.value.id), [7]);
    expect(c.all.single, same(stand));
    state = MessageState.sent;
    await c.confirm(stand, 7);
    expect((c.all.single.value.id, c.all.single.value.state), (7, MessageState.sent));
    c.dispose();
  });
}
