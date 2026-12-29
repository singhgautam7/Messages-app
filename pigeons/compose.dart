// Picture messages, attachments, audio, dictation and scheduling. Regenerate with tool/pigeon.sh.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/compose.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/compose/ComposeChannel.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel.compose', errorClassName: 'ComposeError'),
  ),
)
enum ComposeSource { photos, camera, video, file }

enum ComposeDictation { onDevice, system, none }

/// A file in our cache, ready to be attached.
class ComposeFile {
  ComposeFile({required this.path, required this.mime, required this.name, required this.bytes});
  String path;
  String mime;
  String name;
  int bytes;
}

/// What came back from a picker or a share. [errorId] says what was left out.
class ComposePick {
  ComposePick({required this.files, this.errorId, this.args});
  List<ComposeFile> files;
  String? errorId;
  List<String>? args;
}

class ComposeNumber {
  ComposeNumber({required this.number, required this.label});
  String number;

  /// "Mobile", "Work" or the user's own word for it.
  String label;
}

/// A contact picked to be shared. [errorId] set: no contact, and why.
class ComposeContact {
  ComposeContact({required this.uri, required this.name, required this.numbers, this.errorId});
  String uri;
  String name;
  List<ComposeNumber> numbers;
  String? errorId;
}

class ComposeResult {
  ComposeResult({required this.ok, this.errorId, this.args, this.id});
  bool ok;
  String? errorId;
  List<String>? args;
  int? id;
}

class ComposeLimits {
  ComposeLimits({required this.maxBytes, required this.allowed});
  int maxBytes;

  /// False when the carrier turned picture messages off.
  bool allowed;
}

class ComposeScheduled {
  ComposeScheduled({
    required this.id,
    required this.chatId,
    required this.title,
    required this.text,
    required this.atMs,
    this.subId,
    this.simSlot,
    this.errorId,
    required this.missed,
    this.colorSeed,
  });
  int id;
  int chatId;

  /// The sender's avatar colour, as in the chat list.
  int? colorSeed;
  String title;
  String text;
  int atMs;
  int? subId;
  int? simSlot;

  /// Why it did not go.
  String? errorId;

  /// Its time passed and the user decides.
  bool missed;
}

class ComposePlayer {
  ComposePlayer({required this.positionMs, required this.durationMs, required this.playing});
  int positionMs;
  int durationMs;
  bool playing;
}

@HostApi()
abstract class ComposeApi {
  @async
  ComposeLimits limits(int subId);

  /// Android's picker or camera. Empty when the user backed out.
  @async
  ComposePick pick(ComposeSource source, int subId);

  /// Android's contact picker. Null when the user backed out.
  @async
  ComposeContact? pickContact();

  /// The card of a picked contact, to send as a picture message.
  @async
  ComposePick contactCard(String uri, int subId);

  /// Files another app shared, once.
  @async
  ComposePick takeShared(int subId);

  /// A picture message. The same [clientId] never sends twice.
  @async
  ComposeResult send(String clientId, int chatId, String text, List<String> paths, int subId);

  /// The files of a message still waiting out its send delay, to put back in the composer.
  @async
  List<ComposeFile> takeBack(int messageId);

  /// False without the microphone permission, which is asked for here.
  @async
  bool startRecording(int subId);

  /// Null when thrown away or too short.
  @async
  ComposeFile? stopRecording(bool keep);

  /// Starts, or pauses when this file is already playing. [path] is a file or `part:<id>`.
  @async
  ComposePlayer play(String path);

  @async
  ComposePlayer player();

  void stopPlaying();

  ComposeDictation dictationKind();

  /// Ends when the person stops speaking or [stopDictation] is called. Null: nothing heard.
  @async
  String? dictate();

  void stopDictation();

  /// A copy of a received or sent attachment in our cache.
  @async
  String? attachment(int messageId, int partId);

  /// A frame of a video, made small.
  @async
  String? videoFrame(int messageId, int partId, int maxPx);

  /// Another app shows it: video, file, contact card.
  @async
  ComposeResult open(int messageId, int partId);

  /// To Pictures, Movies, Music or Downloads.
  @async
  ComposeResult save(int messageId, int partId);

  @async
  ComposeResult share(int messageId, int partId);

  void shareText(String text);

  void addContact(String number);

  /// Attachments of a message copied, to forward them.
  @async
  List<ComposeFile> copyForForward(int messageId);

  /// [id] 0 makes a new one, else edits it.
  @async
  ComposeResult schedule(int id, int chatId, String text, int atMs, int subId);

  /// [chatId] 0 is every chat.
  @async
  List<ComposeScheduled> scheduled(int chatId);

  /// Kept for Undo until [restoreScheduled] or the next start.
  @async
  ComposeResult deleteScheduled(int id);

  @async
  ComposeResult restoreScheduled(int id);

  @async
  ComposeResult sendScheduledNow(int id);
}
