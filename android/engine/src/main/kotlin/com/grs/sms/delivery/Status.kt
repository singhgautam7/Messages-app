package com.grs.sms.delivery

import com.grs.sms.delivery.ParcelStatus.*
import com.grs.sms.delivery.Say.*

/** How a text states an event: it happened, it is under way, it is planned, it did not come off, or it is not stated at all. */
internal enum class Tense { DONE, GOING, PLAN, MISSED, NEVER, NONE }

/** [stated] holds the sentences that report something: dates in the others say nothing about the parcel. */
internal class Reading(val status: ParcelStatus?, val returning: Boolean, val stated: String, val givenToName: Boolean)

private class Fact(val status: ParcelStatus, val at: Int, val now: Boolean)

/** The status a text states as a fact now, from what happens to the parcel, to whom or where, and in which tense. */
internal class Reader(private val plain: String, private val sentences: List<Sentence>, private val fromCarrier: Boolean, private val quick: Boolean) {
    private val facts = ArrayList<Fact>()
    private val live = StringBuilder()
    private var dueToday = false
    private var dueInMinutes = false
    private var released = false
    private var givenToName = false
    private val all = sentences.filterNot { it.question }.flatMap { it.words }

    /** The reader sends something back, as opposed to a parcel going back undelivered. */
    private val sendsBack = sentences.none(::comesHome) && sentences.any { s ->
        !s.question && s.words.withIndex().any { (i, w) -> w.has(CONTEXT) && !isPolicy(s.words, i) && s.words.getOrNull(i - 1)?.has(NOT) != true }
    }
    /** "The return parcel will be brought to your address": back to whoever sent it. */
    private fun comesHome(s: Sentence) = s.words.any { it.has(CONTEXT) } && s.words.any { it.has(DOOR) } &&
        s.words.any { it.event == BRING && !it.has(NOUN) }

    private fun says(say: Say) = all.any { it.has(say) }

    /** It stands somewhere the reader can go. */
    private val collectable = (says(READY) || says(AVAILABLE) || says(WAIT) || says(KEPT)) && (says(POINT) || says(OFFICE)) && !says(CUSTOMS)

    fun read(): Reading {
        for (s in sentences) {
            if (s.words[0].has(POLICY) && s.words.none { it.isId }) break
            if (!s.question) sentence(s)
        }
        if (collectable && !(says(WILL) && facts.any { it.status == FAILED }) && facts.none { it.status == SHIPPED || it.status.step >= 5 || it.status == HELD }) facts += Fact(READY_FOR_PICKUP, 0, true)
        val status = decide()
        return Reading(status, status == PICKUP_SCHEDULED || status == PICKED_UP || status == REFUNDED, live.toString(), givenToName)
    }

    /** "Return within 10 days", "returns accepted": a right, not an event. */
    private fun isPolicy(words: List<Word>, i: Int) =
        words[i].low == "returns" || words.none { it.event == PICK } && words.any { it.has(BY) } && words.any { it.low in SPANS } || words.subList(i + 1, minOf(words.size, i + 4)).any { it.has(POLICY) || it.has(BY) && !it.has(TODAY) }

    private fun sentence(s: Sentence) {
        val w = s.words
        val limit = w.indexOfFirst { it.has(IF) }.let { if (it < 0) w.size else it }
        if (limit == 0) return
        val mute = w.indices.groupBy { w[it].part }.filterValues { part ->
            part.any { w[it].has(ADVERT) || w[it].has(POLICY) } ||
                w[part.first()].has(ASK) && part.none { w[it].has(PICK) || w[it].has(MONEY) }
        }.keys
        if (w.any { it.part !in mute }) live.append(plain, w.first { it.part !in mute }.from, s.to).append(' ')
        val events = (0 until limit).filter { w[it].event != null && w[it].part !in mute }
        val tenses = HashMap<Int, Tense>()
        for (i in events) {
            tenses[i] = tense(w, i, tenses)
            state(w, i, tenses.getValue(i), around(w, i))
        }
        val stated = (0 until limit).filter { w[it].part !in mute }.map { w[it] }
        fun has(say: Say) = stated.any { it.has(say) }
        val planned = has(WILL) || has(NOT)
        if (has(ABSENT) || has(YOU) && has(NOT) && has(AVAILABLE)) fact(FAILED, w, 0)
        if (has(CUSTOMS) && (has(PENDING) || has(WAIT))) fact(HELD, w, 0)
        val approved = has(CONTEXT) && stated.any { it.event == CONFIRM }
        if (sendsBack && (approved || has(REQUEST) && (has(PAST) || stated.any { it.event == CONFIRM || it.event == GET }))) fact(PICKUP_SCHEDULED, w, 0)
        if (has(KEPT) && has(DOOR) && !has(POINT)) fact(if (has(RIDER)) OUT_FOR_DELIVERY else DELIVERED, w, 0)
        if (!planned) holder(stated, w, events.isEmpty())
        // A place and nothing else is a scan.
        for ((_, part) in stated.groupBy { it.part }) {
            val still = part.none { it.event != null || it.has(WILL) || it.has(NOT) }
            if (still && part.any { it.has(HOMEWARD) } && part.any { it.has(SELLER) } && !has(MONEY)) fact(RETURNING, w, 0)
            else if (still && part.any { it.has(HUB) } && (events.isEmpty() || part.any { it.isId || it.has(THING) || it.has(NOW) })) fact(IN_TRANSIT, w, 0)
        }
        if (events.isEmpty() && has(MINUTES) && !has(NOT)) {
            if (has(RIDER) || has(DOOR)) fact(OUT_FOR_DELIVERY, w, 0) else if (has(WILL)) dueInMinutes = true
        }
        val ready = stated.indexOfFirst { it.has(READY) }
        if (ready >= 0 && !planned && !has(MONEY) && !has(ASK) && events.none { w[it].event == PACK || w[it].event == SEND }) {
            val brought = all.any { it.event == BRING || it.event == REACH || it.event == GO } || says(COURIER) || says(RIDER)
            facts += Fact(if (brought) PACKED else READY_FOR_PICKUP, stated[ready].from, !brought)
        }
        val asksCash = w.any { it.has(MONEY) } && w.any { it.has(READY) }
        if (asksCash || events.isEmpty() && has(TODAY) && !has(NOT) && (w.size <= 3 || has(DOOR))) dueToday = true
    }

    /** Nothing is said to happen, only who has it: "is on our bike", "are with SkyBridge now", "ZipHaul has your parcel". */
    private fun holder(stated: List<Word>, w: List<Word>, still: Boolean) {
        for ((k, x) in stated.withIndex()) {
            val before = stated.subList(maxOf(0, k - 3), k).takeLastWhile { it.has(STOP) }.map { it.low }
            val after = stated.drop(k + 1).take(2).joinToString(" ") { it.low }
            val has = "with" in before || after == "ke paas" || after == "के पास"
            if (x.has(RIDER) && (has || "on" in before)) fact(OUT_FOR_DELIVERY, w, 0)
            else if (still && has && (x.isName || x.has(COURIER))) fact(if (fromCarrier) IN_TRANSIT else SHIPPED, w, 0)
            else if (still && x.has(THING) && k > 1 && stated.subList(maxOf(0, k - 2), k).any { it.low == "has" }) fact(IN_TRANSIT, w, 0)
        }
    }

    private fun fact(status: ParcelStatus, w: List<Word>, i: Int) {
        val now = w.any { it.part == w[i].part && it.has(NOW) } && status !in ASIDE
        facts += Fact(status, w[i].from, now)
    }

    /** The words an event governs: up to the next event in English, back to the last one in Hindi. */
    private fun around(w: List<Word>, i: Int): List<Word> {
        val next = (i + 1 until w.size).firstOrNull { w[it].event != null && !joined(w, i, it) } ?: w.size
        val last = (i - 1 downTo 0).firstOrNull { w[it].event != null && !joined(w, it, i) } ?: -1
        return if (isHindi(w, i)) w.subList(last + 1, i) + w.subList(i + 1, next).filter { it.part == w[i].part }
        // "NAGPUR HUB pahucha": nothing follows, so the place was said first.
        else w.subList(i + 1, next).ifEmpty { if (w[i].event == REACH) w.subList(last + 1, i) else emptyList() }
    }

    /** "ship kar", "delivery ke liye nikla": two events of one statement. */
    private fun joined(w: List<Word>, a: Int, b: Int) = w[a].has(NOUN) && b - a <= 4

    private fun after(w: List<Word>, i: Int): List<Word> =
        w.subList(i + 1, minOf(w.size, i + 6)).takeWhile { it.part == w[i].part && it.event == null && it.low !in BECAUSE }

    private fun isHindi(w: List<Word>, i: Int): Boolean {
        val self = w[i].low
        return self.any { it in 'ऀ'..'ॿ' } || w[i].has(WILL) || after(w, i).any { it.has(PAST) || it.has(GOING) || it.has(WILL) && it.low.last() in "aei" && it.low != "to be" }
    }

    private fun tense(w: List<Word>, i: Int, earlier: Map<Int, Tense>): Tense {
        val self = w[i]
        val raw = self.low
        val post = after(w, i)
        val before = w.subList(maxOf(0, i - 3), i)
        if (before.any { it.has(AFTER) } && before.none { it.event != null }) return Tense.NONE
        if (isHindi(w, i) && post.take(3).any { it.has(AFTER) || it.has(INFINITIVE) }) return Tense.NONE

        // English says it before the verb.
        var not = false
        var will = false
        var ask = false
        var being = false
        var k = i - 1
        while (k >= 0 && k >= i - 6 && w[k].part == self.part) {
            val x = w[k]
            if (x.event != null) {
                // "will be packed and shipped"
                if (k == i - 2 && w[i - 1].low in AND && earlier[k] == Tense.PLAN && !self.has(PAST)) will = true
                break
            }
            if (x.has(WE)) break
            if (x.has(NOT)) not = true
            if (x.has(WILL)) will = true
            if (x.low == "being") being = true
            if (x.has(ASK) && x.has(NOT)) ask = true
            k--
        }
        if (ask) return Tense.NONE

        // Hindi says it after the verb, and its last word decides.
        var hindi: Tense? = null
        for (x in post) {
            val word = x.low
            if (x.has(NOT)) not = true
            // "mil gayi hogi" is a polite past.
            else if (x.has(WILL) && hindi == Tense.DONE && (word.startsWith("ho") || word.startsWith("हो"))) continue
            else if (x.has(PAST)) { if (x.says.size == 1) hindi = Tense.DONE }
            else if (x.has(GOING)) hindi = Tense.GOING
            else if (x.has(WILL) && word.last() !in "lytdnhs") hindi = Tense.PLAN
        }
        val form = hindi ?: when {
            self.has(WILL) -> Tense.PLAN
            self.has(PAST) && raw != "delay" -> if (will) Tense.PLAN else Tense.DONE
            self.has(NOUN) -> outcome(w, i)
            self.has(GOING) || being -> if (will) Tense.PLAN else Tense.GOING
            isPast(raw) -> if (will || isDeadline(w, i)) Tense.PLAN else Tense.DONE
            else -> if (before.lastOrNull()?.low.orEmpty() == "had to" || !will && w.any { it.part == self.part && it.has(Say.DONE) }) Tense.DONE else Tense.PLAN
        }
        return when {
            !not -> form
            w.any { it.has(YET) } -> Tense.NONE
            form == Tense.MISSED || form == Tense.DONE || form == Tense.GOING && hindi != null -> Tense.MISSED
            form == Tense.PLAN && hindi == null && !will && !self.has(WILL) -> Tense.MISSED
            else -> Tense.NEVER
        }
    }

    private fun isPast(phrase: String): Boolean = phrase.split(' ').any { v ->
        v.endsWith("ed") || v.endsWith("vd") || v.endsWith("rd") || v in IRREGULAR
    }

    /** "Delivered by 8 PM", "delivered tomorrow". */
    private fun isDeadline(w: List<Word>, i: Int): Boolean {
        val next = w.getOrNull(i + 1) ?: return false
        val then = w.getOrNull(i + 2)
        return (w[i].event in ARRIVING || w[i].event == PICK) && (next.has(LATER) || next.has(BY) && then != null && (then.has(LATER) || then.has(TODAY) || then.raw[0].isDigit()))
    }

    /** A noun says nothing by itself: "delivery failed", "attempt was not successful", "delivery on 24 Dec". */
    private fun outcome(w: List<Word>, i: Int): Tense {
        val near = w.subList(maxOf(0, i - 4), minOf(w.size, i + 8)).filter { it.part == w[i].part }
        return when {
            near.any { it.has(Say.FAIL) } -> Tense.MISSED
            near.any { it.has(Say.DONE) || it.has(STARTED) && w[i].event == CANCEL } ->
                if (near.any { it.has(NOT) }) Tense.MISSED else if (near.any { it.has(WILL) }) Tense.PLAN else Tense.DONE
            else -> Tense.PLAN
        }
    }

    private fun state(w: List<Word>, i: Int, tense: Tense, around: List<Word>) {
        val self = w[i]
        val stated = tense == Tense.DONE || tense == Tense.GOING
        fun near(say: Say) = around.any { it.has(say) }
        fun tell(status: ParcelStatus) = fact(status, w, i)
        val sentence = w.filter { it.part == self.part }
        val today = w.any { it.has(TODAY) || it.has(MINUTES) } && w.none { it.has(LATER) && !it.has(TODAY) }
        if (tense == Tense.NONE) return
        if (sentence.any { it.has(HOMEWARD) } && self.event in CARRIED && (stated || tense == Tense.PLAN)) {
            if (w.any { it.has(MONEY) }) { if (stated) tell(REFUNDED); return }
            return tell(if (tense == Tense.DONE && self.event != SEND && self.event != GO && self.event != MOVE) RETURNED else RETURNING)
        }
        when (self.event) {
            BRING, REACH, GIVE, DROP, GET -> {
                if (self.event == BRING && comesHome(Sentence(sentence, false, 0, 0, false, false))) return tell(RETURNING)
                if (tense == Tense.MISSED) {
                    if (!near(MONEY)) tell(FAILED)
                    return
                }
                if (tense == Tense.NEVER) {
                    if (self.event == BRING || self.event == REACH) tell(DELAYED)
                    return
                }
                if (tense == Tense.PLAN || tense == Tense.GOING) {
                    val carried = self.event == BRING || w.take(i).any { it.has(RIDER) }
                    if (carried && tense == Tense.GOING && w.none { it.has(LATER) }) return tell(OUT_FOR_DELIVERY)
                    if (sendsBack && tense == Tense.PLAN) return tell(PICKUP_SCHEDULED)
                    if (today) { dueToday = true; if (w.any { it.has(MINUTES) }) dueInMinutes = true }
                    return
                }
                arrived(w, i, around)?.let(::tell)
            }
            // Sent again today: it is back on the round.
            SEND -> if (stated) tell(if (near(RIDER) && !near(SELLER) || today && w.any { it.has(AGAIN) }) OUT_FOR_DELIVERY else SHIPPED)
            GO -> if (stated) tell(
                when {
                    self.low == "left" && w.subList(i + 1, minOf(w.size, i + 3)).any { it.has(THING) } -> DELIVERED
                    quick && !fromCarrier || w.any { it.has(MINUTES) } || w.any { it.has(AGAIN) } && fromCarrier && !w.any { it.has(HUB) } -> OUT_FOR_DELIVERY
                    sentence.any { it.has(BRING) && it.has(NOUN) } || sentence.any { it.has(RIDER) } -> OUT_FOR_DELIVERY
                    near(SELLER) || near(POINT) -> SHIPPED
                    // "Picked up and is on its way": the pick-up is the news.
                    sentence.any { it.event == PICK } && !near(HUB) -> SHIPPED
                    near(HUB) || fromCarrier || self.raw.equals("left", true) && near(around.firstOrNull()) -> IN_TRANSIT
                    else -> SHIPPED
                },
            )
            MOVE -> when {
                stated && (quick && !fromCarrier || sentence.any { it.has(RIDER) }) && w.none { it.has(HUB) } -> tell(OUT_FOR_DELIVERY)
                stated -> { tell(IN_TRANSIT); if (self.has(RELEASE)) released = true }
                tense == Tense.MISSED -> tell(HELD)
            }
            OUT -> if (stated) tell(OUT_FOR_DELIVERY)
            // "Confirmed and being packed": not packed yet.
            PACK -> if (tense == Tense.DONE || stated && facts.none { it.status == ORDERED }) tell(PACKED)
            CONFIRM -> if (stated && !paid(w, i) && !sendsBack) tell(if (says(COURIER) || fromCarrier && (says(THING) || self.low.startsWith("book"))) SHIPPED else ORDERED)
            PICK -> pick(w, i, tense, around)
            TRY -> when {
                self.has(NOUN) && tense == Tense.PLAN || tense == Tense.PLAN -> if (today) dueToday = true
                else -> tell(FAILED)
            }
            HOLD -> if (tense == Tense.DONE || tense == Tense.GOING) tell(if (collectable || sentence.any { it.has(POINT) } && !says(CUSTOMS)) READY_FOR_PICKUP else HELD)
            DELAY -> if (tense != Tense.MISSED && tense != Tense.NEVER && w.subList(maxOf(0, i - 3), i).none { it.low == "for" }) tell(DELAYED)
            CANCEL -> if (stated) tell(CANCELLED)
            BACK -> when {
                near(MONEY) || sentence.any { it.has(MONEY) } -> if (tense == Tense.DONE) tell(REFUNDED)
                w.getOrNull(i - 1)?.let { it.low in setOf("for", "your", "the") } == true -> Unit
                self.raw.length <= 5 && self.raw.filter { it.isLetter() }.equals("rto", true) ->
                    tell(if (w.any { it.event == BRING && it.raw.endsWith("ed", true) || it.has(Say.DONE) }) RETURNED else RETURNING)
                tense == Tense.DONE -> tell(RETURNED)
                tense != Tense.MISSED && tense != Tense.NEVER -> tell(RETURNING)
            }
            REFUND -> if (stated || tense == Tense.PLAN && !w.any { it.has(WILL) } && w.any { it.has(STARTED) || it.has(Say.DONE) || it.has(PAST) }) tell(REFUNDED)
            else -> Unit
        }
    }

    private fun near(word: Word?) = word?.isName == true

    /** The first thing this part speaks of is money: "Payment received", "Rs 950 collected". */
    private fun paid(w: List<Word>, i: Int) =
        w.take(i).firstOrNull { it.part == w[i].part && (it.has(MONEY) || it.has(ORDER) || it.has(THING) || it.isId) }?.has(MONEY) == true

    /** It got somewhere: to the reader, to a counter, to somebody who carries it, or to another town. */
    private fun arrived(w: List<Word>, i: Int, around: List<Word>): ParcelStatus? {
        fun near(say: Say) = around.any { it.has(say) }
        val event = w[i].event
        val home = near(DOOR) || near(YOU) && !(event == REACH && near(HUB))
        // "X se aaya" says where it came from.
        if (event == REACH && w.getOrNull(i - 1)?.low.orEmpty() in FROM) return null
        // The person who carries it got there, not yet the thing.
        if (event == REACH && w.take(i).any { it.has(RIDER) || it.low in OURSELVES }) return OUT_FOR_DELIVERY
        val next = around.firstOrNull { !it.has(STOP) && !it.has(NOW) }
        return when {
            near(POINT) && !near(DOOR) -> READY_FOR_PICKUP
            event == GET -> when {
                sendsBack && near(REQUEST) -> PICKUP_SCHEDULED
                home || w.getOrNull(i + 1)?.low.orEmpty() == "by" || w.take(i).any { it.has(YOU) } -> DELIVERED
                near(HUB) -> IN_TRANSIT
                paid(w, i) -> null
                w.any { it.has(ORDER) || it.isId } -> if (fromCarrier) IN_TRANSIT else ORDERED
                w.any { it.has(THING) } -> if (isHindi(w, i)) DELIVERED else SHIPPED
                else -> null
            }
            home -> DELIVERED
            near(HUB) -> IN_TRANSIT
            event == GIVE || event == DROP -> when {
                near(RIDER) -> OUT_FOR_DELIVERY
                near(COURIER) || near(SELLER) -> SHIPPED
                around.any { it.isName || it.isUnknown && isHindi(it.raw) } && around.any { it.low in TOWARDS } -> { givenToName = !fromCarrier; if (fromCarrier) DELIVERED else SHIPPED }
                else -> DELIVERED
            }
            event == REACH && isTown(w, i, next) -> IN_TRANSIT
            else -> DELIVERED
        }
    }

    /** "reached Nagpur", "AB123 मुंबई पहुंचा", but not "your kettle has arrived". */
    private fun isTown(w: List<Word>, i: Int, next: Word?): Boolean {
        if (!isHindi(w, i)) return next?.isName == true && next.part == w[i].part
        val name = w.getOrNull(i - 1) ?: return false
        val subject = w.getOrNull(i - 2) ?: return false
        return name.says.isEmpty() && !name.isId && (subject.isId || subject.has(THING))
    }

    private fun pick(w: List<Word>, i: Int, tense: Tense, around: List<Word>) {
        val self = w[i]
        fun near(say: Say) = around.any { it.has(say) }
        val collected = self.low.startsWith("collect")
        val status = when {
            tense == Tense.MISSED || tense == Tense.NEVER -> null
            sendsBack -> if (tense == Tense.DONE) PICKED_UP else PICKUP_SCHEDULED
            self.has(WAIT) -> if (says(COURIER) || says(PACK)) null else READY_FOR_PICKUP
            tense == Tense.DONE && paid(w, i) -> null
            tense == Tense.DONE && quick && !fromCarrier && w.take(i).any { it.has(RIDER) || it.isName } -> OUT_FOR_DELIVERY
            tense == Tense.DONE -> when {
                around.any { it.low == "by" } && near(SELLER) -> SHIPPED
                near(SELLER) && !near(POINT) || self.low.startsWith("pick") -> SHIPPED
                near(POINT) || collected -> DELIVERED
                w.any { it.has(ORDER) } -> ORDERED
                else -> SHIPPED
            }
            says(READY) || says(POINT) && !says(COURIER) && !says(CUSTOMS) || w.any { it.has(ASK) } -> READY_FOR_PICKUP
            collected && !w.any { it.has(WILL) || it.has(SELLER) || it.has(COURIER) } -> READY_FOR_PICKUP
            self.has(NOUN) && w.any { it.has(LATER) || it.has(TODAY) || it.has(WILL) } && !says(PACK) && !says(SELLER) -> PICKUP_SCHEDULED
            else -> null
        }
        if (status != null) facts += Fact(status, w[i].from, self.has(WAIT))
    }

    private fun Reader.says(event: Say, unused: Unit = Unit) = all.any { it.event == event }

    /** Ends first, then what went wrong unless something newer is said, then the furthest step. */
    private fun decide(): ParcelStatus? {
        fun has(s: ParcelStatus) = facts.any { it.status == s }
        for (s in listOf(CANCELLED, RETURNED, RETURNING)) if (has(s)) return s
        if (has(DELIVERED) && !sendsBack) return DELIVERED
        for (s in listOf(REFUNDED, PICKED_UP, PICKUP_SCHEDULED)) if (has(s)) return s
        val main = facts.filter { it.status.step > 0 }.maxByOrNull { it.status.step }
        if (sendsBack && facts.none { it.status == SHIPPED || it.status == OUT_FOR_DELIVERY } && has(IN_TRANSIT)) return PICKED_UP
        val aside = ASIDE.firstOrNull(::has)
        if (aside != null) {
            val at = facts.last { it.status == aside }.at
            val newer = facts.any { it.status.step >= 3 && (it.now || aside == DELAYED && it.status.step >= 4 && it.at > at) }
            if (!newer && !(aside == HELD && released)) return aside
        }
        // "Order confirm, coming by 7": due today and no more than ordered.
        if (main == null) return if (!dueToday) null else if (says(CONFIRM) && all.any { it.has(ORDER) }) ORDERED else OUT_FOR_DELIVERY
        return if (dueInMinutes && main.status.step in 3..4) OUT_FOR_DELIVERY else main.status
    }

    private companion object {
        val ASIDE = listOf(HELD, FAILED, DELAYED)
        val SPANS = setOf("day", "days", "din", "hours", "hrs", "ghante", "दिन", "घंटे", "घंटों")
        val OURSELVES = setOf("we", "hum", "हम")
        // What follows gives the reason, and its "not" is about something else.
        val BECAUSE = setOf("as", "because", "since", "kyunki", "क्योंकि")
        val AND = setOf("and", "aur", "और")
        val ARRIVING = setOf(BRING, REACH, GET)
        val CARRIED = setOf(BRING, REACH, GIVE, GET, SEND, GO, MOVE)
        val IRREGULAR = setOf("sent", "left", "brought", "came", "gave", "given", "got", "tried", "shpd")
        val TOWARDS = setOf("to", "ko", "को", "with")
    }
}
