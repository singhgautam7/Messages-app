package com.grs.sms

import com.grs.sms.money.MoneyReader
import com.grs.sms.money.MoneyText
import com.grs.sms.sorting.SortInput
import com.grs.sms.sorting.Sorter
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.time.LocalDate

/** Bank messages by somebody who had not seen the parser, sorted by the real sorter first. */
class HeldoutMoneyTest {
    /** Prints totals, never a miss. Skipped until there is a new sealed file: each one is scored once, then spent. */
    @Test
    fun score() {
        assumeTrue("no sealed set", runCatching { TestJson.corpus("money_sealed.json") }.isSuccess)
        score("money_sealed.json") { _, _ -> }
    }

    /** The spent set: misses may be read. */
    @Test
    fun design() {
        val scores = score("money_design.json") { id, field -> println("MISS $id $field") }
        for ((field, v) in scores) assertTrue(field, 100 * v[0] >= (if (field == "merchant" || field == "reference") 85 else 96) * v[1])
    }

    /** money_design2.json, in two halves by id so that one could be scored before it was read. */
    @Test
    fun design2() = halves("money_design2.json")

    /** money_design3.json, the same way; half B prints totals only. */
    @Test
    fun design3() = halves("money_design3.json", listB = false)

    private fun halves(file: String, listB: Boolean = true) {
        val odd = { id: String -> id.last().digitToInt() % 2 == 1 }
        println("SCORE half A"); score(file, odd) { id, field -> println("MISS $id $field") }
        println("SCORE half B"); score(file, { !odd(it) }) { id, field -> if (listB) println("MISS $id $field") }
    }

    private fun score(file: String, take: (String) -> Boolean = { true }, miss: (String, String) -> Unit): Map<String, IntArray> {
        val hit = LinkedHashMap<String, IntArray>()
        var id = ""
        fun mark(field: String, ok: Boolean, got: Any? = null) {
            hit.getOrPut(field) { IntArray(2) }.let { it[1]++; if (ok) it[0]++ }
            if (!ok) miss(id, "$field $got")
        }
        val counts = setOf("posted", "reversed", "refund")
        for (m in TestJson.corpus(file)) {
            id = m["id"] as String
            if (!take(id)) continue
            val address = m["address"] as String; val body = m["body"] as String
            val at = (m["sent_ms"] as Number).toLong(); val country = m["country"] as String
            val sorted = Sorter.sort(SortInput(address, body, true, at, country))
            val got = MoneyReader.read(MoneyText(address, body, at, country, sorted.category, sorted.isOtp, sorted.scam, "Asia/Kolkata"))
            val status = m["status"] as String
            val counted = got != null && got.reason.id == 0
            mark("counted or not", counted == (status in counts) || (m["currency"] == null && status in counts), sorted.category)
            if (status == "none") { mark("no false entry", got == null || !counted); continue }
            mark("read at all", got != null)
            mark("status", got?.status?.name.equals(status, true) || (status == "own_transfer" && got?.status?.name == "POSTED"), got?.status)
            fun num(k: String) = (m[k] as? Number)?.toLong()
            fun day(k: String) = (m[k] as? String)?.let { LocalDate.parse(it).toEpochDay() }
            num("amount_minor")?.let { mark("amount", got?.amount == it, got?.amount) }
            m["currency"]?.let { mark("currency", got?.currency == it, got?.currency) }
            if (status in counts || status == "own_transfer") m["direction"]?.let { mark("direction", got?.direction?.name.equals(it as String, true), got?.direction) }
            // A wrong value in the totals is worse than one left for the user to fill in.
            if (counted) {
                num("amount_minor")?.let { mark("counted: amount", got?.amount == it, got?.amount) }
                m["direction"]?.let { mark("counted: way", got?.direction?.name.equals(it as String, true), got?.direction) }
            }
            m["ending"]?.let { mark("ending", got?.ending == it, got?.ending) }
            (m["merchant"] as? String)?.let { w -> val g = got?.merchant; mark("merchant", g != null && (w.equals(g, true) || w.contains(g, true) || g.contains(w, true)), g) }
            day("day")?.let { mark("day", got?.day == it, got?.day) }
            day("due_day")?.let { mark("due day", got?.dueDay == it, got?.dueDay) }
            m["reference"]?.let { mark("reference", got?.reference.equals(it as String, true), got?.reference) }
            num("balance_minor")?.let { mark("balance", got?.balance == it, got?.balance) }
            num("limit_minor")?.let { mark("limit", got?.limit == it, got?.limit) }
        }
        for ((k, v) in hit) println("SCORE %-16s %3d/%-3d %5.1f%%".format(k, v[0], v[1], 100.0 * v[0] / v[1]))
        return hit
    }
}
