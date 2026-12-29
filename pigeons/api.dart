// The contract between Flutter and the Kotlin engine. How it behaves is in specs/channel-api.md.
// Regenerate with tool/pigeon.sh, never with pigeon directly.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/api.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/Api.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel'),
  ),
)
// ── Shared ───────────────────────────────────────────────────────────────

/// `index` is the stored category id. `all` is 0.
enum Chip { all, personal, transactions, delivery, otp, promotional, government, others, bills }

/// Expected problems come back here, with an id from specs/channel-api.md.
class Result {
  Result({required this.ok, this.errorId, this.args, this.id});
  bool ok;
  String? errorId;
  List<String>? args;

  /// What was made, for commands that make something.
  int? id;
}

// ── Chats ────────────────────────────────────────────────────────────────

enum SenderKind { number, shortCode, letters, group }

class ChatRow {
  ChatRow({
    required this.chatId,
    required this.title,
    required this.kind,
    required this.colorSeed,
    this.photoUri,
    required this.isContact,
    required this.preview,
    this.previewSender,
    this.draft,
    required this.timeMs,
    required this.unread,
    required this.simSlots,
    required this.pinned,
    required this.muted,
    required this.scam,
    this.errorId,
    this.scheduledMs,
    this.otpCode,
    required this.messageId,
    this.chip,
  });
  int chatId;
  String title;
  SenderKind kind;

  /// Stable per sender, for the avatar colour.
  int colorSeed;
  String? photoUri;
  bool isContact;
  String preview;

  /// Who wrote the last message, in a group.
  String? previewSender;
  String? draft;
  int timeMs;
  int unread;

  /// 1 and 2. Empty with one SIM in the phone.
  List<int> simSlots;
  bool pinned;
  bool muted;
  bool scam;

  /// Set when the last message failed.
  String? errorId;
  int? scheduledMs;
  String? otpCode;

  /// The message the row shows. Opening the chat scrolls to it.
  int messageId;

  /// Category of the newest message, for a business sender's icon.
  Chip? chip;
}

class ChatPage {
  ChatPage({required this.rows, this.cursor});
  List<ChatRow> rows;
  String? cursor;
}

class ChipCount {
  ChipCount({required this.chip, required this.unreadChats, required this.totalChats});
  Chip chip;
  int unreadChats;

  /// 0 keeps Bills and Government hidden.
  int totalChats;
}

// ── Library ──────────────────────────────────────────────────────────────

/// One sender, for the lists that name senders.
class SenderEntry {
  SenderEntry({
    required this.chatId,
    required this.senderKey,
    required this.title,
    required this.kind,
    required this.colorSeed,
    this.photoUri,
    required this.isContact,
    required this.address,
    this.chip,
    required this.count,
  });

  /// 0 when there is no chat yet.
  int chatId;
  String senderKey;
  String title;
  SenderKind kind;
  int colorSeed;
  String? photoUri;
  bool isContact;
  String address;

  /// The chip of a sender rule.
  Chip? chip;

  /// Messages, for the top senders.
  int count;
}

/// A message found outside its chat.
class Found {
  Found({required this.message, required this.from});
  MessageRow message;
  SenderEntry from;
}

class FoundPage {
  FoundPage({required this.rows, this.cursor, this.total});
  List<Found> rows;
  String? cursor;

  /// Matches in all, with the first page of a search.
  int? total;
}

class BinRow {
  BinRow({
    required this.binId,
    required this.title,
    required this.kind,
    required this.colorSeed,
    this.photoUri,
    required this.isContact,
    required this.text,
    required this.otp,
    required this.timeMs,
    this.daysLeft,
  });
  int binId;
  String title;
  SenderKind kind;
  int colorSeed;
  String? photoUri;
  bool isContact;
  String text;
  bool otp;
  int timeMs;

  /// Null while the bin is off.
  int? daysLeft;
}

class BinPage {
  BinPage({required this.rows, this.cursor, required this.total});
  List<BinRow> rows;
  String? cursor;
  int total;
}

class LibraryCounts {
  LibraryCounts({required this.drafts, required this.scheduled, required this.starred, required this.archived, required this.spam, required this.blocked, required this.bin});
  int drafts;
  int scheduled;
  int starred;
  int archived;

  /// Chats of blocked contacts.
  int spam;

  /// Blocked contacts, also those without a chat.
  int blocked;
  int bin;
}

class SearchQuery {
  SearchQuery({
    required this.text,
    this.chatId,
    this.fromMs,
    this.toMs,
    this.amountFrom,
    this.amountTo,
    this.simSlot,
    this.chip,
    this.incoming,
    required this.unread,
    required this.starred,
    required this.hasLink,
    required this.hasAttachment, this.bank, this.tracking,
  });
  String text;
  int? chatId;
  int? fromMs;

  /// Before this.
  int? toMs;
  double? amountFrom;
  double? amountTo;
  int? simSlot;
  Chip? chip;
  bool? incoming;
  bool unread;
  bool starred;
  bool hasLink;
  bool hasAttachment;

  /// As the money screens name it.
  String? bank;

  /// Part of a parcel's tracking ID, in any case, with or without spaces and hyphens.
  String? tracking;
}

/// `number`, `link`, `pressure` or `secret`, with the words that did it.
class ScamReason {
  ScamReason({required this.id, this.quote});
  String id;
  String? quote;
}

class ContactHit {
  ContactHit({required this.name, required this.number, this.photoUri, required this.favourite, required this.colorSeed});
  String name;
  String number;
  String? photoUri;

  /// Starred in the phone book.
  bool favourite;

  /// As in [ChatRow], so a person has one colour everywhere.
  int colorSeed;
}

/// One bar of "Messages each day": the start of its day, week or month.
class DayCount {
  DayCount({required this.startMs, required this.count});
  int startMs;
  int count;
}

class ChipTotal {
  ChipTotal({required this.chip, required this.count});
  Chip chip;
  int count;
}

/// The numbers of one period, for one category and SIM or for all.
class Analytics {
  Analytics({
    required this.days,
    required this.chips,
    required this.codes,
    required this.parcels,
    required this.late,
    required this.top,
    required this.received,
    this.previous,
    required this.sent,
    required this.unread,
    required this.scams,
    required this.media,
    required this.hours,
    required this.weekdays,
  });
  List<DayCount> days;

  /// Never narrowed by the category filter, so that another one can be picked from it.
  List<ChipTotal> chips;
  int codes;

  /// Parcels received in the period.
  int parcels;

  /// Parcels that arrived after their expected date, or are still on the way past it.
  int late;
  List<SenderEntry> top;
  int received;

  /// Received in the period before. Null when the messages don't go back that far.
  int? previous;
  int sent;

  /// Received in the period and still unread.
  int unread;
  int scams;

  /// Picture messages received.
  int media;

  /// Received in each hour of the day, 24 numbers from midnight.
  List<int> hours;

  /// Received on each day of the week, 7 numbers from Monday.
  List<int> weekdays;
}

@HostApi()
abstract class ChatsApi {
  /// Pinned chats come with the first page only.
  @async
  ChatPage page(Chip chip, bool unreadOnly, String? cursor, int limit);

  @async
  List<ChipCount> counts();

  @async
  Result setPinned(List<int> chatIds, bool pinned);

  @async
  Result setArchived(List<int> chatIds, bool archived);

  /// 0 turns it off, -1 is always.
  @async
  Result setMuted(List<int> chatIds, int untilMs);

  /// Only messages of [chip] change, `all` means every one.
  @async
  Result setRead(List<int> chatIds, Chip chip, bool read);

  /// Messages of these chats that are not under [chip], to ask before deleting.
  @async
  int otherMessages(List<int> chatIds, Chip chip);

  /// The messages of [chip] in these chats, `all` means the whole chats. `id` undoes it, null when the bin is off.
  @async
  Result deleteChats(List<int> chatIds, Chip chip);

  @async
  Result undoDelete(int batch);

  @async
  BinPage binPage(String? cursor, int limit);

  @async
  Result restore(List<int> binIds);

  @async
  Result binDelete(List<int> binIds);

  @async
  Result emptyBin();

  /// Every unread message of [chip]. `id` undoes it, `args` is the number of chats.
  @async
  Result markAllRead(Chip chip);

  @async
  Result undoMarkRead(int token);

  @async
  Result setBlocked(List<int> chatIds, bool blocked);

  @async
  Result blockAddress(String address);

  @async
  List<SenderEntry> blockedSenders();

  @async
  Result setNotScam(int chatId);

  /// A sender rule for each chat. `id` undoes it.
  @async
  Result moveChats(List<int> chatIds, Chip to);

  @async
  Result undoMove(int token);

  /// Also for one without a chat.
  @async
  Result unblock(String senderKey);

  @async
  List<SenderEntry> senderRules();

  @async
  Result removeSenderRule(String senderKey);

  /// Runs on after this returns.
  @async
  Result sortAgain();

  /// Archived chats, or those of blocked senders.
  @async
  ChatPage listed(bool blocked, String? cursor, int limit);

  @async
  LibraryCounts libraryCounts();

  /// Chats with a draft, the newest draft first. `messageId` is 0 when the chat has no message yet.
  @async
  List<ChatRow> drafts();

  /// `bucket` is `day`, `week` or `month`. The period before is [previousFromMs] to [previousToMs]. A null [chip] or
  /// [simSlot] is all of them.
  @async
  Analytics analytics(int fromMs, String bucket, int previousFromMs, int previousToMs, Chip? chip, int? simSlot);

  /// Senders whose name or address holds [query].
  @async
  List<SenderEntry> senders(String query);

  @async
  List<String> searchHistory();

  @async
  void addSearch(String query);

  /// Null removes all.
  @async
  void removeSearch(String? query);
}

// ── One chat ─────────────────────────────────────────────────────────────

enum MessageState { received, queued, sending, sent, delivered, notDelivered, failed, notConfirmed }

enum PictureState { none, waiting, downloading, failed, expired, ready }

class Attachment {
  Attachment({required this.partId, required this.mime, this.name, required this.bytes, this.width, this.height});
  int partId;
  String mime;
  String? name;
  int bytes;
  int? width;
  int? height;
}

class MessageRow {
  MessageRow({
    required this.id,
    required this.incoming,
    required this.text,
    required this.timeMs,
    required this.sentMs,
    required this.chip,
    required this.state,
    this.errorId,
    this.simSlot,
    this.senderName,
    required this.starred,
    required this.scam,
    this.otpCode,
    required this.mms,
    required this.picture,
    this.pictureBytes,
    this.expiresMs,
    required this.attachments,
    this.sendAtMs,
    this.rule,
    this.otpFor,
  });
  int id;
  bool incoming;
  String text;
  int timeMs;
  int sentMs;
  Chip chip;
  MessageState state;
  String? errorId;
  int? simSlot;

  /// Groups only.
  String? senderName;
  bool starred;
  bool scam;
  String? otpCode;
  bool mms;

  /// `none` for a text or an MMS already here with [attachments].
  PictureState picture;
  int? pictureBytes;
  int? expiresMs;
  List<Attachment> attachments;

  /// While the send delay runs.
  int? sendAtMs;

  /// Which row of specs/engine.md, "Sorting order", chose the category. Received messages only.
  int? rule;

  /// "₹1,299 at BlueKart", under a code that pays for something.
  String? otpFor;
}

class ThreadPage {
  ThreadPage({required this.rows, this.olderCursor, this.newerCursor});

  /// Newest first.
  List<MessageRow> rows;
  String? olderCursor;
  String? newerCursor;
}

class ChatInfo {
  ChatInfo({
    required this.chatId,
    required this.title,
    required this.address,
    required this.kind,
    required this.colorSeed,
    this.photoUri,
    required this.isContact,
    required this.members,
    required this.canReply,
    required this.pinned,
    required this.archived,
    required this.mutedUntilMs,
    required this.blocked,
    this.draft,
    required this.draftMs,
    required this.sim,
  });
  int chatId;
  String title;
  String address;
  SenderKind kind;
  int colorSeed;
  String? photoUri;
  bool isContact;

  /// Names in a group.
  List<String> members;
  bool canReply;
  bool pinned;
  bool archived;
  int mutedUntilMs;
  bool blocked;
  String? draft;

  /// When [draft] was saved.
  int draftMs;
  SimChoice sim;
}

@HostApi()
abstract class ThreadApi {
  @async
  ChatInfo? info(int chatId);

  /// The chat with these people, made if there is none.
  @async
  int chatFor(List<String> addresses);

  /// [around] opens at a message, with rows on both sides. Otherwise a cursor, or the newest.
  @async
  ThreadPage page(int chatId, int? around, String? cursor, int limit);

  /// Fresh rows after a ThreadEvent. Missing ones are gone.
  @async
  List<MessageRow> rows(List<int> messageIds);

  @async
  void saveDraft(int chatId, String text);

  @async
  Result setStarred(List<int> messageIds, bool starred);

  /// A file path to a picture made small enough for the screen.
  @async
  String? thumbnail(int messageId, int partId, int maxPx);

  @async
  Result download(int messageId);

  /// `id` undoes it, null when the bin is off.
  @async
  Result deleteMessages(List<int> messageIds);

  /// Only this message, or with [always] its sender. `id` undoes it with `ChatsApi.undoMove`.
  @async
  Result moveMessage(int messageId, Chip to, bool always);

  @async
  List<ScamReason> scamReasons(int messageId);

  @async
  List<ContactHit> searchContacts(String query);

  /// The whole phone book by name, one row for a number. Empty without the permission.
  @async
  List<ContactHit> contacts();

  /// The picture behind a `photoUri`, [large] for more than a small circle.
  @async
  Uint8List? contactPhoto(String uri, bool large);

  @async
  FoundPage starred(String? cursor, int limit);

  /// "Only this message" moves.
  @async
  FoundPage moved(String? cursor, int limit);

  @async
  Result undoMoved(List<int> messageIds);

  @async
  FoundPage search(SearchQuery query, String? cursor, int limit);

  /// The banks and senders that have a transaction, for the Bank filter.
  @async
  List<String> searchBanks();
}

// ── Sending ──────────────────────────────────────────────────────────────

class Sim {
  Sim({required this.subId, required this.slot, required this.label, this.number, this.typed});
  int subId;
  int slot;
  String label;
  String? number;

  /// True when the user typed [number], so they can change it.
  bool? typed;
}

/// Which SIM a chat sends from, and why.
class SimChoice {
  SimChoice({this.subId, this.slot, required this.locked, this.lastReceivedSlot, required this.ask, this.errorId});

  /// Null when there is none, or the user must pick.
  int? subId;
  int? slot;
  bool locked;
  int? lastReceivedSlot;
  bool ask;

  /// E-12 no SIM, E-13 PIN, E-17 the locked SIM is missing.
  String? errorId;
}

class PartCount {
  PartCount({required this.parts, required this.left, required this.unicode});
  int parts;
  int left;
  bool unicode;
}

@HostApi()
abstract class SendApi {
  /// The same [clientId] never sends twice. `id` is the new message.
  @async
  Result send(String clientId, int chatId, String text, int subId);

  /// Works only during the send delay. The text comes back as the draft.
  @async
  Result cancel(int messageId);

  /// For failed and not confirmed messages. The UI has warned about a duplicate.
  @async
  Result retry(int messageId, int subId);

  @async
  Result deleteUnsent(int messageId);

  @async
  List<Sim> sims();

  /// The number of a SIM that does not know its own, typed by the user. Empty takes it back.
  @async
  void setSimNumber(int subId, String number);

  /// The chat whose page is open, 0 for none. A failed send there posts no notification.
  void onScreen(int chatId);

  /// Null unlocks.
  @async
  SimChoice lockSim(int chatId, int? subId);

  @async
  PartCount count(String text);
}

// ── The app and the phone ────────────────────────────────────────────────

class Status {
  Status({
    required this.isDefault,
    required this.wasDefault,
    required this.sms,
    required this.contacts,
    required this.phone,
    required this.microphone,
    required this.notifications,
    required this.exactAlarms,
    required this.fullScreen,
    required this.backgroundRestricted,
    required this.storageFull,
    required this.sims,
    required this.importDone,
    required this.importTotal,
    this.lockScreenShows,
  });
  bool isDefault;

  /// True shows "role lost" instead of the first run.
  bool wasDefault;
  bool sms;
  bool contacts;
  bool phone;
  bool microphone;
  bool notifications;
  bool exactAlarms;
  bool fullScreen;
  bool backgroundRestricted;
  bool storageFull;
  int sims;
  int importDone;
  int importTotal;

  /// Android shows whole notifications on a locked phone. It decides, whatever an app asks for.
  bool? lockScreenShows;
}

enum Permission { contacts, phone, microphone, notifications }

enum SystemPage { app, notifications, channel, lockScreen, exactAlarms, fullScreen, sim, network, data, storage, battery }

class Launch {
  Launch({this.chatId, this.messageId, this.text, this.chip});
  int? chatId;
  int? messageId;

  /// From an `sms:` link or a share. Fills the composer and is never sent by itself.
  String? text;
  Chip? chip;
}

class Timing {
  Timing({required this.name, required this.lastMs, required this.medianMs, required this.count});
  String name;
  int lastMs;
  int medianMs;
  int count;
}

@HostApi()
abstract class SystemApi {
  @async
  Status status();

  /// Shows Android's dialog. True when Messages is the SMS app afterwards.
  @async
  bool requestRole();

  /// Shows Android's dialog, or opens the app's page when Android no longer asks.
  @async
  bool requestPermission(Permission permission);

  /// The user went on without allowing it. It then counts as not allowed, also when the SMS role grants it, until
  /// [requestPermission] is called for it.
  void declinePermission(Permission permission);

  void openPage(SystemPage page, String? channel);

  /// Marked sensitive, so Android hides it from the clipboard preview.
  void copy(String text, bool sensitive);

  void dial(String number);

  @async
  bool openLink(String url);

  /// What the app was opened with, once.
  @async
  Launch? takeLaunch();

  /// The list drew its first rows. Ends the start-up timing.
  void listShown();

  void addTiming(String name, int ms);

  @async
  List<Timing> timings();
}

/// Settings the engine owns (`"store": "engine"` in assets/settings.json).
@HostApi()
abstract class SettingsApi {
  /// Every engine setting by key, with defaults filled in.
  @async
  Map<String, Object?> getAll();

  /// False when the value is not allowed. Saved when it returns.
  @async
  bool set(String key, Object? value);

  @async
  void resetAll();
}

// ── Events ───────────────────────────────────────────────────────────────

sealed class EngineEvent {}

class ChatsEvent extends EngineEvent {
  ChatsEvent(this.chatIds, this.chips);

  /// Empty means everything.
  List<int> chatIds;
  List<Chip> chips;
}

class ThreadEvent extends EngineEvent {
  ThreadEvent(this.chatId, this.messageIds);
  int chatId;
  List<int> messageIds;
}

class ImportEvent extends EngineEvent {
  ImportEvent(this.done, this.total);
  int done;
  int total;
}

class StatusEvent extends EngineEvent {
  StatusEvent(this.reason);

  /// `role`, `permission`, `sim`, `storage` or `start`.
  String reason;
}

/// Something of one feature changed: `money`, `parcels`, `rules`, `scheduled`, `library` or `backup`.
class DataEvent extends EngineEvent {
  DataEvent(this.what);
  String what;
}

class LaunchEvent extends EngineEvent {
  LaunchEvent(this.atMs);
  int atMs;
}

@HostApi()
abstract class EventsApi {
  /// Listened to once, in lib/core/data/events.dart, and shared from there.
  Stream<EngineEvent> events();
}
