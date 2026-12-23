// Delivery cards. Regenerate with tool/pigeon.sh.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/parcels.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/parcels/ParcelsChannel.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel.parcels', errorClassName: 'ParcelsError'),
  ),
)
/// The order is that of `CardState` in the engine.
enum ParcelsState { open, asking, closed, history }

enum ParcelsAction { delivered, close, reopen, separate, mute, unmute, notYet }

class ParcelsCard {
  ParcelsCard({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.state,
    required this.status,
    required this.statusText,
    required this.statusMs,
    required this.lastMs,
    this.closedMs = 0,
    required this.done,
    required this.steps,
    this.expectedDay,
    this.code,
    this.cashMinor,
    this.currency,
    this.tracking,
    this.order,
    this.shop,
    this.link,
    this.senders,
    this.linked = false,
    this.food = false,
    this.muted = false,
    this.texts = 1,
    this.senderCount = 1,
    this.chatId = 0,
    this.messageId = 0,
    this.maybeId,
    this.maybeText,
  });
  int id;
  String title;

  /// "BlueKart by SwiftEx".
  String subtitle;
  ParcelsState state;

  /// `ParcelStatus.id`.
  int status;
  String statusText;

  /// Time of the message the status came from.
  int statusMs;
  int lastMs;
  int closedMs;
  int done;

  /// 6, or 3 for a return pickup.
  int steps;

  /// Days since 1970 in the phone's zone.
  int? expectedDay;
  String? code;
  int? cashMinor;
  String? currency;
  String? tracking;
  String? order;
  String? shop;

  /// A link found in its texts. Shown before it is opened.
  String? link;

  /// "BlueKart and SwiftEx".
  String? senders;

  /// Linked by shop or courier name only, so the card says so and offers Separate.
  bool linked;
  bool food;
  bool muted;
  int texts;
  int senderCount;

  /// Where "See messages" goes.
  int chatId;
  int messageId;

  /// "Same parcel?"
  int? maybeId;
  String? maybeText;
}

class ParcelsStep {
  ParcelsStep({required this.statusText, required this.atMs, required this.body, required this.sender, required this.chatId, required this.messageId});
  String statusText;
  int atMs;
  String body;
  String sender;
  int chatId;
  int messageId;
}

class ParcelsDetails {
  ParcelsDetails({required this.card, required this.timeline});
  ParcelsCard card;

  /// Newest first.
  List<ParcelsStep> timeline;
}

/// The status under one text in a chat.
class ParcelsLine {
  ParcelsLine({required this.parcelId, required this.statusText, required this.title, this.expectedDay, required this.atMs});
  int parcelId;
  String statusText;
  String title;
  int? expectedDay;
  int atMs;
}

@HostApi()
abstract class ParcelsApi {
  @async
  List<ParcelsCard> open();

  /// Newest closed first, after the given card.
  @async
  List<ParcelsCard> closed(int? beforeMs, int? beforeId, int limit);

  @async
  ParcelsDetails? details(int id);

  @async
  ParcelsLine? line(int messageId);

  /// The token for [undo], or 0 when nothing changed.
  @async
  int act(int id, ParcelsAction action);

  @async
  int same(int id, int otherId);

  /// "Same parcel?" answered No.
  @async
  int notSame(int id, int otherId);

  /// Parcels that "Same parcel as…" can pick.
  @async
  List<ParcelsCard> candidates(int id);

  @async
  void undo(int token);
}
