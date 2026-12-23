package com.grs.sms.rules

import com.grs.sms.Category
import java.text.Normalizer
import java.util.Locale

// Notification rules (specs/notifications.md). Pure, and its answers can only say how to notify: nothing here
// can express a category, a block, a move, a hide or a delete. RulesImportsTest holds it to that.

/** [NONE] is "Don't notify". The order is that of the channel and is stored. */
enum class Style { LOUD, NORMAL, SILENT, NONE, FULL_SCREEN }

/** "When ... then ...". A null condition is not asked. */
data class Rule(
    val id: Long = 0,
    val on: Boolean = true,
    /** A sender key, or a business's header name, as [RuleFacts.senders] holds them. */
    val sender: String? = null,
    val chip: Category? = null,
    val text: String? = null,
    /** In the smallest unit of [currency]: paise, cents. */
    val amountAbove: Long? = null,
    val currency: String = "INR",
    val sim: Int? = null,
    /** Minutes after midnight, both or neither. */
    val from: Int? = null,
    val to: Int? = null,
    val exceptContacts: Boolean = false,
    val keepCodes: Boolean = false,
    val style: Style = Style.NORMAL,
    /** A ringtone address. Null: the phone's default. */
    val sound: String? = null,
    val vibrate: Boolean = true,
    val note: String? = null,
) {
    override fun toString() = "Rule"
}

/** What a rule may ask about one arriving message. */
class RuleFacts(
    val senders: Set<String>,
    val chip: Category,
    val body: String,
    val amount: Long? = null,
    val currency: String? = null,
    val sim: Int,
    /** Local time at arrival. */
    val minuteOfDay: Int,
    val isContact: Boolean = false,
    val isOtp: Boolean = false,
) {
    override fun toString() = "RuleFacts"
}

/** What a matching rule says about the notification, and nothing else. */
data class Outcome(val ruleId: Long, val style: Style, val sound: String?, val vibrate: Boolean, val note: String?) {
    override fun toString() = "Outcome"
}

object RuleMatcher {
    /** The first rule, in the user's order, whose conditions all match. */
    fun first(rules: List<Rule>, facts: RuleFacts): Outcome? = rules.firstOrNull { matches(it, facts) }
        ?.let { Outcome(it.id, it.style, it.sound, it.vibrate, it.note?.takeIf(String::isNotBlank)) }

    fun matches(r: Rule, f: RuleFacts): Boolean {
        if (!r.on) return false
        if (r.exceptContacts && f.isContact) return false
        if (r.keepCodes && (f.isOtp || f.chip == Category.OTP || f.chip == Category.TRANSACTIONS)) return false
        if (r.sender != null && r.sender !in f.senders) return false
        if (r.chip != null && r.chip != f.chip) return false
        if (r.text != null && fold(r.text) !in fold(f.body)) return false
        // An amount that can't be read, or in another currency, doesn't match.
        if (r.amountAbove != null && (f.amount == null || f.currency != r.currency || f.amount <= r.amountAbove)) return false
        // A SIM that is gone receives nothing, so its rules match nothing.
        if (r.sim != null && r.sim != f.sim) return false
        if (r.from != null && r.to != null && !between(f.minuteOfDay, r.from, r.to)) return false
        return true
    }

    /** The first minute counts, the last doesn't. May cross midnight. */
    fun between(minute: Int, from: Int, to: Int) =
        if (from <= to) minute >= from && minute < to else minute >= from || minute < to

    /** Without case and accents. Only the Latin accent marks go: vowel signs of other scripts are letters. */
    private fun fold(text: String): String {
        val split = Normalizer.normalize(text, Normalizer.Form.NFD)
        return buildString(split.length) { for (c in split) if (c !in '\u0300'..'\u036F') append(c) }.lowercase(Locale.ROOT)
    }

    /** True when saving [r] could keep a one-time code or a bank text from being heard (board R6). */
    fun silencesCodes(r: Rule): Boolean = r.on && (r.style == Style.SILENT || r.style == Style.NONE) && !r.keepCodes &&
        (r.chip == null || r.chip == Category.OTP || r.chip == Category.TRANSACTIONS) &&
        // A person's number sends neither.
        r.sender?.startsWith("+") != true
}

/** The four steps in order: blocked, the first matching rule, a muted chat, the kind's switch. */
object Decision {
    /** [announce] false is one of the four reasons for silence. [rule] is set when a rule decided the style. */
    data class Result(val announce: Boolean, val rule: Outcome?)

    private val SILENCE = Result(false, null)

    fun of(blocked: Boolean, rule: Outcome?, muted: Boolean, kindOn: Boolean): Result = when {
        blocked -> SILENCE
        rule?.style == Style.NONE -> SILENCE
        // Loud and full screen pass through a muted chat and a switch that is off.
        rule?.style == Style.LOUD || rule?.style == Style.FULL_SCREEN -> Result(true, rule)
        muted || !kindOn -> SILENCE
        else -> Result(true, rule)
    }
}
