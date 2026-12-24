// Transactions, accounts, upcoming bills. Regenerate with tool/pigeon.sh.
// Amounts are minor units, days are epoch days, months are yyyymm.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/channel/money.g.dart',
    dartPackageName: 'messages',
    kotlinOut: 'android/app/src/main/kotlin/com/grs/sms/channel/money/MoneyChannel.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.grs.sms.channel.money', errorClassName: 'MoneyChannelError'),
  ),
)
enum MoneyKind { unknown, account, creditCard, debitCard, card, wallet }

enum MoneyStatus { paid, failed, reversed, refund, upcoming, statement, billDue, cardBillReceived, cardBillDebit, ownTransfer, balance, notUnderstood, notice, receipt }

/// Why a row is not in the totals. `counted` when it is.
enum MoneyReason { counted, failed, upcoming, statement, balanceOnly, secondAlert, ownTransfer, cardBill, notUnderstood, unknownCurrency, excluded, notTransaction, hidden, failedReversal, notice }

enum MoneyFilter { all, out, inn }

class MoneyTotals {
  MoneyTotals({required this.currency, required this.out, required this.inn});
  String currency;
  int out;
  int inn;
}

class MoneyStated {
  MoneyStated({required this.amount, this.currency, required this.atMs, required this.chatId, required this.messageId});
  int amount;
  String? currency;
  int atMs;
  int chatId;
  int messageId;
}

class MoneyAccount {
  MoneyAccount({required this.bank, this.ending, required this.kind, this.name, required this.totals, this.balance, this.limit, required this.merged});
  String bank;

  /// Null: "Account not stated".
  String? ending;
  MoneyKind kind;

  /// The user's own name for it.
  String? name;
  List<MoneyTotals> totals;
  MoneyStated? balance;
  MoneyStated? limit;

  /// Endings merged into this one.
  List<String> merged;
}

/// One bank row, or one bank page.
class MoneyBank {
  MoneyBank({required this.name, required this.kind, required this.accounts, required this.totals, this.header, this.hint});
  String name;

  /// 1 bank, 2 wallet or payment sender, 3 unknown sender.
  int kind;
  List<MoneyAccount> accounts;
  List<MoneyTotals> totals;

  /// The sender header of an unknown bank, and a bank its texts mention.
  String? header;
  String? hint;
}

class MoneyDue {
  MoneyDue({required this.id, required this.payee, required this.autopay, required this.card, this.ending, required this.amount, this.currency, this.minDue, required this.dueDay, required this.state, this.paidOnDay, required this.paid, required this.chatId, required this.messageId, required this.sender});
  int id;
  String payee;
  bool autopay;

  /// A card statement.
  bool card;
  String? ending;
  int amount;
  String? currency;
  int? minDue;
  int dueDay;

  /// 1 open, 2 paid, 3 no payment message seen, 4 dismissed.
  int state;
  int? paidOnDay;
  int paid;
  int chatId;
  int messageId;
  String sender;
}

class MoneyHome {
  MoneyHome({required this.groupByBank, required this.month, required this.months, required this.totals, required this.upcoming, required this.banks, required this.notUnderstood, required this.hidden, required this.empty, this.readingDone, this.readingTotal});
  bool groupByBank;
  int month;
  List<int> months;
  List<MoneyTotals> totals;
  List<MoneyDue> upcoming;
  List<MoneyBank> banks;
  int notUnderstood;
  int hidden;

  /// No bank message at all.
  bool empty;

  /// Set while history is being read.
  int? readingDone;
  int? readingTotal;
}

class MoneyRow {
  MoneyRow({required this.id, this.merchant, this.means, required this.amount, this.currency, required this.incoming, required this.timeMs, required this.day, this.ending, required this.status, required this.reason, required this.edited, required this.duplicate, required this.inBin, required this.month, required this.monthTotals, this.gap});
  int id;
  String? merchant;
  String? means;
  int? amount;
  String? currency;
  bool incoming;
  int timeMs;
  int day;
  String? ending;
  MoneyStatus status;
  MoneyReason reason;
  bool edited;
  bool duplicate;
  bool inBin;
  int month;
  List<MoneyTotals> monthTotals;

  /// Money that moved without an SMS between this row and the older one. Positive: it left.
  int? gap;
}

class MoneyPage {
  MoneyPage({required this.rows, this.next});
  List<MoneyRow> rows;
  String? next;
}

class MoneyLink {
  MoneyLink({required this.id, required this.kind, required this.unlinked, required this.text, required this.chatId, required this.messageId});
  int id;

  /// 1 second alert, 2 own transfer, 3 card bill, 4 reversal, 5 refund.
  int kind;
  bool unlinked;
  String text;
  int chatId;
  int messageId;
}

class MoneyDetail {
  MoneyDetail({required this.row, required this.bank, required this.kind, this.reference, required this.sender, this.simSlot, required this.chatId, this.body, this.binId, required this.links});
  MoneyRow row;
  String bank;
  MoneyKind kind;
  String? reference;
  String sender;
  int? simSlot;
  int chatId;

  /// The text, only when the message is in the Recycle bin.
  String? body;
  int? binId;
  List<MoneyLink> links;
}

/// Null fields stay as they are.
class MoneyEdit {
  MoneyEdit({this.amount, this.currency, this.incoming, this.merchant, required this.renameAll, this.ending, this.day, this.status});
  int? amount;
  String? currency;
  bool? incoming;
  String? merchant;
  bool renameAll;
  String? ending;
  int? day;
  MoneyStatus? status;
}

class MoneyUnread {
  MoneyUnread({required this.id, required this.sender, required this.text, required this.timeMs, required this.chatId, this.amount, this.currency, this.incoming});
  int id;
  String sender;
  String text;
  int timeMs;
  int chatId;
  int? amount;
  String? currency;
  bool? incoming;
}

class MoneyRename {
  MoneyRename({required this.from, required this.to});
  String from;
  String to;
}

class MoneyHidden {
  MoneyHidden({required this.excluded, required this.notTransactions, required this.edited, required this.accounts, required this.renames});
  List<MoneyRow> excluded;
  List<MoneyRow> notTransactions;
  List<MoneyRow> edited;
  List<MoneyAccount> accounts;
  List<MoneyRename> renames;
}

/// The line on a bank text in a chat.
class MoneyLabel {
  MoneyLabel({required this.id, required this.amount, this.currency, required this.incoming, this.merchant, this.ending, required this.status});
  int id;
  int amount;
  String? currency;
  bool incoming;
  String? merchant;
  String? ending;
  MoneyStatus status;
}

@HostApi()
abstract class MoneyApi {
  /// [month] 0: the newest.
  @async
  MoneyHome home(int month);
  @async
  void setGroupByBank(bool on);

  @async
  MoneyBank? bank(String name, int month);

  /// Newest first. [ending] counts only when [oneAccount] is true.
  @async
  MoneyPage rows(String bank, String? ending, bool oneAccount, MoneyFilter filter, String? cursor);

  @async
  MoneyDetail? details(int id);

  /// Null when this message is no transaction.
  @async
  MoneyLabel? label(int messageId);

  @async
  bool setExcluded(int id, bool on);
  @async
  bool setNotTransaction(int id, bool on);
  @async
  bool setUnlinked(int id, int other, bool on);
  @async
  bool edit(int id, MoneyEdit edit);
  @async
  bool undoEdits(int id);

  /// "Fix wrong items": these rows belong to the account with this ending, new or not.
  @async
  void moveRows(List<int> ids, String ending);

  /// Takes back the last change made through this API.
  @async
  void undo();

  @async
  void mergeAccounts(String bank, String? ending, String? intoEnding);
  @async
  void unmergeAccounts(String bank, String? ending);
  @async
  void hideAccount(String bank, String? ending, bool on);
  @async
  void renameAccount(String bank, String? ending, String name);
  @async
  void setAccountKind(String bank, String? ending, MoneyKind kind);
  @async
  void removeRename(String from);
  @async
  void setBank(String header, String bank);
  @async
  List<String> bankNames();

  @async
  MoneyHidden hidden();

  @async
  List<MoneyDue> upcoming();

  /// [state] 2 paid, 4 dismissed, null to open it again.
  @async
  void markDue(int id, int? state);
  @async
  bool editDue(int id, int amount, int dueDay);

  @async
  List<MoneyUnread> notUnderstood();

  bool kuberInstalled();

  /// False when Kuber is not there.
  bool addToKuber(bool income, String amount, String name);
}
