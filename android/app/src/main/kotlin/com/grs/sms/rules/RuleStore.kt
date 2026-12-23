package com.grs.sms.rules

import android.content.Context
import com.grs.sms.Category
import com.grs.sms.data.Arrival
import com.grs.sms.data.Db
import com.grs.sms.notify.MoneyLine
import com.grs.sms.notify.RuleChannels
import com.grs.sms.notify.moneyLine
import com.grs.sms.sorting.Senders
import com.grs.sms.store.IncomingSms
import java.util.Calendar
import org.json.JSONObject

/** A rule with the names the screens show for its sender and sound. */
data class SavedRule(val rule: Rule, val senderName: String? = null, val soundName: String? = null) {
    /** What its channel is called in Android's settings. */
    val name: String? get() = senderName ?: rule.text ?: rule.chip?.name?.lowercase()?.replaceFirstChar(Char::uppercase)

    override fun toString() = "SavedRule"

    fun json(): JSONObject = JSONObject().apply {
        put("on", rule.on)
        putOpt("sender", rule.sender)
        putOpt("senderName", senderName)
        putOpt("chip", rule.chip?.id)
        putOpt("text", rule.text)
        putOpt("amountAbove", rule.amountAbove)
        put("currency", rule.currency)
        putOpt("sim", rule.sim)
        putOpt("from", rule.from)
        putOpt("to", rule.to)
        put("exceptContacts", rule.exceptContacts)
        put("keepCodes", rule.keepCodes)
        put("style", rule.style.name)
        putOpt("sound", rule.sound)
        putOpt("soundName", soundName)
        put("vibrate", rule.vibrate)
        putOpt("note", rule.note)
    }

    companion object {
        fun of(id: Long, o: JSONObject): SavedRule {
            fun string(key: String) = if (o.has(key)) o.getString(key) else null
            fun int(key: String) = if (o.has(key)) o.getInt(key) else null
            return SavedRule(
                Rule(
                    id = id,
                    on = o.optBoolean("on", true),
                    sender = string("sender"),
                    chip = int("chip")?.let(Category::of),
                    text = string("text"),
                    amountAbove = if (o.has("amountAbove")) o.getLong("amountAbove") else null,
                    currency = o.optString("currency", "INR"),
                    sim = int("sim"),
                    from = int("from"),
                    to = int("to"),
                    exceptContacts = o.optBoolean("exceptContacts"),
                    keepCodes = o.optBoolean("keepCodes"),
                    style = Style.valueOf(o.getString("style")),
                    sound = string("sound"),
                    vibrate = o.optBoolean("vibrate", true),
                    note = string("note"),
                ),
                string("senderName"),
                string("soundName"),
            )
        }
    }
}

/** The user's rules, in order. Blocking: never call it on the main thread. */
class RuleStore(
    private val context: Context,
    private val db: Db,
    private val keyOf: (String) -> String,
    private val country: (Int) -> String,
    private val money: (String, String, Long) -> MoneyLine? = ::moneyLine,
) {
    private val dao = db.rules()

    fun list(): List<SavedRule> = dao.all().mapNotNull { row -> runCatching { SavedRule.of(row.id, JSONObject(row.json)) }.getOrNull() }

    /** Id 0 makes a new one at the end. The channel is made now, so it has its name, and the old one is deleted. */
    fun save(saved: SavedRule, position: Int? = null): SavedRule {
        val old = saved.rule.id.takeIf { it > 0 }?.let(dao::byId)
        val at = position ?: old?.position ?: ((dao.all().maxOfOrNull { it.position } ?: -1) + 1)
        val id = dao.put(NotificationRuleEntity(saved.rule.id, at, saved.json().toString()))
        val stored = saved.copy(rule = saved.rule.copy(id = id))
        val channel = stored.rule.let { RuleChannels.ensure(context, Outcome(id, it.style, it.sound, it.vibrate, null), stored.name ?: id.toString()) }
        RuleChannels.remove(context, id, keep = channel)
        return stored
    }

    fun reorder(ids: List<Long>) = db.runInTransaction { ids.forEachIndexed { i, id -> dao.move(id, i) } }

    fun delete(id: Long) {
        dao.delete(id)
        RuleChannels.remove(context, id)
    }

    /** What the first matching rule says about a message that has just arrived, or null. */
    fun outcome(message: IncomingSms, arrival: Arrival): Outcome? {
        val rules = list().map { it.rule }.filter { it.on }
        if (rules.isEmpty()) return null
        val senders = buildSet {
            add(db.chats().byId(arrival.chatId)?.senderKey ?: keyOf(message.address))
            if (Senders.type(message.address) == Senders.Type.LETTERS) add(Senders.header(message.address, country(message.subId)).name.uppercase())
        }
        // Read only when a rule asks for it.
        val line = if (rules.any { it.amountAbove != null }) money(message.address, message.body, message.receivedAt) else null
        val time = Calendar.getInstance().apply { timeInMillis = message.receivedAt }
        return RuleMatcher.first(
            rules,
            RuleFacts(
                senders, arrival.category, message.body, line?.minor, line?.currency, message.subId,
                time.get(Calendar.HOUR_OF_DAY) * 60 + time.get(Calendar.MINUTE), arrival.contactName != null, arrival.isOtp,
            ),
        )
    }
}
