package com.grs.sms.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Fts4
import androidx.room.FtsOptions
import androidx.room.Index
import androidx.room.PrimaryKey

// The index and what the user decided. Android's store owns the messages. See specs/engine.md, Data.
// Classes that carry text or numbers say only their name in toString, so they can't reach a log.

/** SMS and MMS ids come from two tables in Android's store, so an id alone means nothing. */
object Kind { const val SMS = 0; const val MMS = 1 }

/** Where a chat is. Only [BLOCKED] keeps messages out of All. */
object Place { const val NORMAL = 0; const val ARCHIVED = 1; const val BLOCKED = 2 }

object SenderType { const val NUMBER = 0; const val SHORT_CODE = 1; const val LETTERS = 2; const val GROUP = 3 }

/**
 * QUEUED waits for the send delay. SENDING is claimed and is never sent again by itself.
 * The order is that of `MessageState` in pigeons/api.dart.
 */
object SendState {
    const val RECEIVED = 0; const val QUEUED = 1; const val SENDING = 2; const val SENT = 3
    const val DELIVERED = 4; const val NOT_DELIVERED = 5; const val FAILED = 6; const val NOT_CONFIRMED = 7
}

/** The order is that of `PictureState` in pigeons/api.dart. */
object MmsState { const val NONE = 0; const val WAITING = 1; const val DOWNLOADING = 2; const val FAILED = 3; const val EXPIRED = 4; const val READY = 5 }

/** One sender or group. [senderKey] is the identity: the rest can be rebuilt or belongs to the user. */
@Entity(tableName = "chat", indices = [Index("sender_key", unique = true), Index("place", "pinned")])
data class ChatEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "sender_key") val senderKey: String,
    /** The address to send to, as last seen. Members of a group, one per line. */
    val address: String,
    val type: Int,
    @ColumnInfo(name = "contact_name") val contactName: String? = null,
    @ColumnInfo(name = "photo_uri") val photoUri: String? = null,
    val place: Int = Place.NORMAL,
    val pinned: Boolean = false,
    /** 0 not muted, -1 always, else the time it ends. */
    @ColumnInfo(name = "muted_until") val mutedUntil: Long = 0,
    @ColumnInfo(name = "sim_lock") val simLock: Int? = null,
    val draft: String? = null,
    @ColumnInfo(name = "draft_at") val draftAt: Long = 0,
    /** SIM of the newest received message. */
    @ColumnInfo(name = "last_sub_id") val lastSubId: Int = -1,
) {
    override fun toString() = "ChatEntity"
}

@Entity(
    tableName = "message",
    indices = [
        Index("kind", "provider_id", unique = true),
        Index("chat_id", "date_ms", "id"),
        Index("chat_id", "category", "date_ms", "id"),
        Index("category", "date_ms"),
        Index("fingerprint"),
        Index("chat_id", "read", "category"),
        Index("client_id", unique = true),
        Index("derived", "date_ms"),
    ],
)
data class MessageEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val kind: Int,
    @ColumnInfo(name = "provider_id") val providerId: Long,
    @ColumnInfo(name = "chat_id") val chatId: Long,
    @ColumnInfo(name = "date_ms") val dateMs: Long,
    /** 0: not known. */
    @ColumnInfo(name = "sent_ms") val sentMs: Long,
    val incoming: Boolean,
    @ColumnInfo(name = "sub_id") val subId: Int,
    val read: Boolean,
    /** `Category.id`. */
    val category: Int,
    /** Number of the rule that chose [category], for Message info. */
    val rule: Int,
    @ColumnInfo(name = "sort_version") val sortVersion: Int,
    @ColumnInfo(name = "is_otp") val isOtp: Boolean,
    val scam: Boolean,
    val starred: Boolean = false,
    /** Time, sender, in or out, and text. Android reuses ids, this tells two messages apart. */
    val fingerprint: Long,
    /** [SendState]. */
    val state: Int,
    /** Row of the error catalogue, 23 for E-23. 0: none. */
    val error: Int = 0,
    /** Set on messages sent from the app. A second send with the same one is refused. */
    @ColumnInfo(name = "client_id") val clientId: String? = null,
    @ColumnInfo(name = "send_at") val sendAt: Long = 0,
    /** Address of the person who wrote it, in a group. */
    val author: String? = null,
    /** [MmsState]. */
    @ColumnInfo(name = "mms_state") val mmsState: Int = MmsState.NONE,
    @ColumnInfo(name = "mms_bytes") val mmsBytes: Long = 0,
    @ColumnInfo(name = "mms_expires") val mmsExpires: Long = 0,
    /** False until [Deriver] has shown it to every feature. */
    val derived: Boolean = false,
) {
    override fun toString() = "MessageEntity"
}

/**
 * Text for search and for drawing a chat. `rowid` is `message.id`. [extra] holds what the tokenizer would miss:
 * digits cut from `XX4821`, amounts without commas, the sender with and without hyphens.
 * The tokenchars are the Devanagari vowel signs, or Hindi words would be cut into pieces (early test 3).
 */
@Fts4(
    tokenizer = FtsOptions.TOKENIZER_UNICODE61,
    tokenizerArgs = [
        "tokenchars=\u0900\u0901\u0902\u0903\u093A\u093B\u093C\u093E\u093F\u0940\u0941\u0942\u0943\u0944\u0945\u0946" +
            "\u0947\u0948\u0949\u094A\u094B\u094C\u094D\u094E\u094F\u0951\u0952\u0953\u0954\u0955\u0956\u0957\u0962\u0963",
    ],
)
@Entity(tableName = "message_fts")
data class MessageText(
    @PrimaryKey @ColumnInfo(name = "rowid") val messageId: Long,
    val body: String,
    val extra: String,
) {
    override fun toString() = "MessageText"
}

/** The sums of money a message names ([amountsIn]), so that search by amount never reads the texts. */
@Entity(
    tableName = "message_amount", primaryKeys = ["message_id", "hundredths"], indices = [Index("hundredths")],
    foreignKeys = [androidx.room.ForeignKey(MessageEntity::class, ["id"], ["message_id"], onDelete = androidx.room.ForeignKey.CASCADE)],
)
data class MessageAmountEntity(@ColumnInfo(name = "message_id") val messageId: Long, val hundredths: Long) {
    override fun toString() = "MessageAmountEntity"
}

/** The newest message of a chat in one category, plus category 0 for All. Lists read only this and `chat`. */
@Entity(
    tableName = "chat_summary",
    primaryKeys = ["chat_id", "category"],
    indices = [Index("category", "last_date", "chat_id")],
)
data class ChatSummaryEntity(
    @ColumnInfo(name = "chat_id") val chatId: Long,
    val category: Int,
    @ColumnInfo(name = "last_message_id") val lastMessageId: Long,
    @ColumnInfo(name = "last_date") val lastDate: Long,
    /** First 160 characters on one line. */
    val preview: String,
    val unread: Int,
) {
    override fun toString() = "ChatSummaryEntity"
}

/** One radio part of a sent message. The message is sent when every part is. */
@Entity(tableName = "send_part", primaryKeys = ["message_id", "part"])
data class SendPartEntity(
    @ColumnInfo(name = "message_id") val messageId: Long,
    val part: Int,
    /** [SendState]. */
    val state: Int,
    @ColumnInfo(name = "result_code") val resultCode: Int = 0,
)

/** What the user decided about one message. Keyed by fingerprint, so it survives a restore and reused ids. */
@Entity(tableName = "user_state")
data class UserStateEntity(
    @PrimaryKey val fingerprint: Long,
    val starred: Boolean = false,
    /** "Only this message" moves. */
    val category: Int? = null,
    @ColumnInfo(name = "changed_at") val changedAt: Long,
)

/** "Always sort this sender as". */
@Entity(tableName = "sender_rule")
data class SenderRuleEntity(
    @PrimaryKey @ColumnInfo(name = "sender_key") val senderKey: String,
    val category: Int,
    @ColumnInfo(name = "created_at") val createdAt: Long,
) {
    override fun toString() = "SenderRuleEntity"
}

/** Blocked senders, and senders the user said are not a scam. */
@Entity(tableName = "sender_flag")
data class SenderFlagEntity(
    @PrimaryKey @ColumnInfo(name = "sender_key") val senderKey: String,
    val blocked: Boolean = false,
    @ColumnInfo(name = "not_scam") val notScam: Boolean = false,
    @ColumnInfo(name = "changed_at") val changedAt: Long,
) {
    override fun toString() = "SenderFlagEntity"
}

/** Import checkpoint and what Android's store looked like at the last sync. Names are in `Sync`. */
@Entity(tableName = "sync_state")
data class SyncStateEntity(@PrimaryKey val name: String, val value: Long)
