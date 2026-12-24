package com.grs.sms.safety

import com.grs.sms.channel.safety.SafetyExportInfo
import com.grs.sms.data.Db
import com.grs.sms.data.Kind
import com.grs.sms.data.SenderType
import com.grs.sms.report.mask
import com.grs.sms.store.SmsStore
import com.grs.sms.store.Stored
import java.io.IOException

/** What an export would write: the store's own count, as [Backup.export] goes through the store. */
fun exportInfo(db: Db, store: SmsStore): SafetyExportInfo {
    val all = listOf(Kind.SMS, Kind.MMS).sumOf { (store.stats(it) as? Stored.Ok)?.value?.count ?: throw IOException() }
    val s = db.messages().exportStats()
    return SafetyExportInfo((all - s.otp).coerceAtLeast(0).toLong(), s.oldestMs, s.newestMs, s.otp.toLong(), s.mediaBytes)
}

/** For a report by mail. Never for a contact or a group: those are people talking. */
fun maskedMessage(db: Db, chatId: Long): String? {
    val chat = db.chats().byId(chatId) ?: return null
    if (chat.type == SenderType.GROUP || chat.contactName != null) return null
    val id = db.messages().newestReceived(chatId, 0)?.id ?: return null
    val body = db.messages().body(id)?.takeIf { it.isNotBlank() } ?: return null
    return "Sender: ${if (chat.type == SenderType.LETTERS) chat.address else "a phone number"}\n${mask(body)}"
}
