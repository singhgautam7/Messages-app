package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.TestJson
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.OffsetDateTime

@Suppress("UNCHECKED_CAST")
class DesignCorpusTest {
    private class Msg(val key: String, val parcel: String?, val status: String?, val expected: String?, val text: ParcelText)

    private fun ms(iso: String) = OffsetDateTime.parse(iso).toInstant().toEpochMilli()

    private fun messages(s: Map<String, Any?>, from: Long) = (s["messages"] as List<Map<String, Any?>>).mapIndexed { i, m ->
        val at = OffsetDateTime.parse(m["sent"] as String)
        val category = when (val c = m["category"] as String) {
            "transaction" -> Category.TRANSACTIONS
            "promotional" -> Category.PROMOTIONAL
            else -> Category.valueOf(c.uppercase())
        }
        Msg(
            m["id"] as String, m["parcel"] as String?, m["status_after"] as String?, m["expected_date"] as String?,
            ParcelText(
                from + i, m["sender"] as String, m["body"] as String, at.toInstant().toEpochMilli(), category,
                m["contact"] as Boolean, m["country"] as String, at.offset.totalSeconds / 60,
            ),
        )
    }

    private class Score(val name: String) {
        var right = 0
        var all = 0
        val misses = ArrayList<String>()
        fun check(ok: Boolean, miss: () -> String) { all++; if (ok) right++ else misses += miss() }
        val percent get() = if (all == 0) 100.0 else right * 100.0 / all
    }

    @Test fun designCorpus() {
        val merges = Score("no wrong merge (pairs in cards)")
        val junk = Score("no card from mobile or offer")
        val linking = Score("linking recall")
        val status = Score("status after each text")
        val final = Score("final status")
        val state = Score("state at now")
        val date = Score("expected date")
        val maybe = Score("maybe_same")
        for (s in TestJson.corpus("delivery_design.json")) {
            val msgs = messages(s, 1)
            val now = ms(s["now"] as String)
            val got = ParcelMatcher.match(msgs.map { it.text }, emptyList(), now)
            val card = got.withIndex().flatMap { (i, p) -> p.texts.map { it to i } }.toMap()
            val byId = msgs.associateBy { it.text.id }
            for (p in got) for ((i, a) in p.texts.withIndex()) for (b in p.texts.drop(i + 1)) {
                val x = byId.getValue(a)
                val y = byId.getValue(b)
                merges.check(x.parcel == y.parcel) { "${x.key}+${y.key}" }
            }
            for (m in msgs) if (m.parcel == null) junk.check(m.text.id !in card) { m.key }
            for ((i, a) in msgs.withIndex()) for (b in msgs.drop(i + 1)) if (a.parcel != null && a.parcel == b.parcel) {
                linking.check(card[a.text.id] != null && card[a.text.id] == card[b.text.id]) { "${a.key}+${b.key.substringAfter('-')}" }
            }
            for (m in msgs.filter { it.parcel != null }) {
                val upTo = msgs.filter { it.text.sentMs <= m.text.sentMs }.map { it.text }
                val p = ParcelMatcher.match(upTo, emptyList(), m.text.sentMs).firstOrNull { m.text.id in it.texts }
                if (m.status != null) status.check(p?.status?.name?.lowercase() == m.status) { "${m.key} want ${m.status} got ${p?.status}" }
                if (m.expected != null) {
                    val day = p?.expectedDay?.let { LocalDate.ofEpochDay(it).toString() }
                    date.check(day == m.expected) { "${m.key} want ${m.expected} got $day" }
                }
            }
            val keyCard = HashMap<String, Int>()
            for (e in s["parcels"] as List<Map<String, Any?>>) {
                val key = e["key"] as String
                val mine = msgs.filter { it.parcel == key }.mapNotNull { card[it.text.id] }
                val i = mine.groupingBy { it }.eachCount().maxByOrNull { it.value }?.key
                if (i != null) keyCard[key] = i
                val p = i?.let(got::get)
                val id = "${s["id"]}/$key"
                final.check(p?.status?.name?.lowercase() == e["final_status"]) { "$id want ${e["final_status"]} got ${p?.status}" }
                state.check(p?.state?.name?.lowercase() == e["state_at_now"]) { "$id want ${e["state_at_now"]} got ${p?.state}" }
            }
            val want = (s["maybe_same"] as List<List<String>>).map { setOf(keyCard[it[0]], keyCard[it[1]]) }.toSet()
            val have = got.withIndex().flatMap { (i, p) -> p.maybeSame.map { setOf<Int?>(i, it) } }.toSet()
            for (pair in want + have) maybe.check(pair in want && pair in have) { "${s["id"]} want $want got $have" }
        }
        val all = listOf(merges, junk, linking, status, final, state, date, maybe)
        for (x in all) println("%-32s %4d/%-4d %5.1f%%".format(x.name, x.right, x.all, x.percent))
        for (x in all) if (x.misses.isNotEmpty()) println("MISS ${x.name}: ${x.misses.joinToString("; ")}")
        assertTrue("wrong merges", merges.misses.isEmpty())
        assertTrue("cards from mobiles or offers", junk.misses.isEmpty())
        assertTrue("status", status.percent >= 95)
        assertTrue("linking", linking.percent >= 95)
    }
}
