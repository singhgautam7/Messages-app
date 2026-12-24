package com.grs.sms

import com.grs.sms.delivery.CardState
import com.grs.sms.delivery.ParcelMatcher
import com.grs.sms.delivery.ParcelStatus
import com.grs.sms.delivery.ParcelText
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.time.OffsetDateTime

/** The sealed parcels print totals and never a miss. The spent set is scored the same way, in halves, with its misses. */
class HeldoutDeliveryTest {
    private class Rate { var ok = 0; var all = 0; fun add(right: Boolean) { all++; if (right) ok++ }
        override fun toString() = "%d/%d %.1f%%".format(ok, all, 100.0 * ok / maxOf(1, all)) }

    @Test
    fun meetsTheGates() {
        assumeTrue("no sealed set", runCatching { TestJson.corpus("delivery_sealed.json") }.isSuccess)
        score("Sealed parcels", TestJson.corpus("delivery_sealed.json"), System.getProperty("gate") == "true") {}
    }

    @Test fun spentHalfA() = spent("delivery_design3.json", 0, true)

    @Test fun spentHalfB() = spent("delivery_design3.json", 1, true)

    @Test fun design4HalfA() = spent("delivery_design4.json", 0, false)

    @Test fun design4HalfB() = spent("delivery_design4.json", 1, false)

    private fun spent(file: String, half: Int, gate: Boolean) = "${file.removeSuffix(".json")} ${"AB"[half]}".let { name ->
        score(name, TestJson.corpus(file).filterIndexed { i, _ -> i % 2 == half }, gate) { println("MISS $name $it") }
    }

    @Suppress("UNCHECKED_CAST")
    private fun score(title: String, scenarios: List<Map<String, Any?>>, gate: Boolean, miss: (String) -> Unit) {
        val wrong = Rate(); val linked = Rate(); val status = Rate(); val last = Rate(); val state = Rate(); val asks = Rate(); val none = Rate()
        fun Rate.check(right: Boolean, line: () -> String) { add(right); if (!right) miss(line()) }
        for (s in scenarios) {
            val msgs = (s["messages"] as List<Map<String, Any?>>)
            val texts = msgs.mapIndexed { i, m ->
                ParcelText(
                    i.toLong(), m["sender"] as String, m["body"] as String, ms(m["sent"]), Category.valueOf((m["category"] as String).uppercase()),
                    m["contact"] == true, m["country"] as String, 330,
                )
            }
            val now = ms(s["now"])
            val cards = ParcelMatcher.match(texts, emptyList(), now)
            val card = LongArray(texts.size) { -1 }.also { c -> cards.forEachIndexed { n, p -> p.texts.forEach { c[it.toInt()] = n.toLong() } } }
            fun id(i: Int) = "${s["id"]}/${msgs[i]["id"] ?: i}"
            for (i in msgs.indices) {
                if (msgs[i]["parcel"] == null) none.check(card[i] < 0) { "junk ${id(i)}" }
                for (j in 0 until i) {
                    val same = msgs[i]["parcel"] != null && msgs[i]["parcel"] == msgs[j]["parcel"]
                    val got = card[i] >= 0 && card[i] == card[j]
                    if (same) linked.check(got) { "link ${id(j)}+${id(i)}" } else wrong.check(!got) { "merge ${id(j)}+${id(i)}" }
                }
                val want = msgs[i]["status_after"] as? String ?: continue
                // Expected answers follow arrival order, so a late text is judged by what had arrived.
                val upTo = texts.take(i + 1)
                val p = ParcelMatcher.match(upTo, emptyList(), upTo.maxOf { it.sentMs }).firstOrNull { i.toLong() in it.texts }
                status.check(p?.status == status(want)) { "status ${id(i)} want $want got ${p?.status}" }
            }
            for (p in s["parcels"] as List<Map<String, Any?>>) {
                val first = msgs.indexOfFirst { it["parcel"] == p["key"] }
                val got = cards.firstOrNull { first.toLong() in it.texts }
                last.check(got?.status == status(p["final_status"] as String)) { "final ${s["id"]}/${p["key"]} want ${p["final_status"]} got ${got?.status}" }
                state.check(got?.state == CardState.valueOf((p["state_at_now"] as String).uppercase())) { "state ${s["id"]}/${p["key"]} want ${p["state_at_now"]} got ${got?.state}" }
            }
            for ((a, b) in s["maybe_same"] as List<List<String>>) {
                fun of(k: String) = card[msgs.indexOfFirst { it["parcel"] == k }].toInt()
                val (x, y) = of(a) to of(b)
                asks.check(x >= 0 && y >= 0 && x != y && (y in cards[x].maybeSame || x in cards[y].maybeSame)) { "asks ${s["id"]}/$a+$b" }
            }
        }
        println(title)
        println("Kept apart        $wrong (gate: all)")
        println("Made no card      $none (gate: all)")
        println("Linked            $linked (gate: 90%)")
        println("Status per text   $status (gate: 95%)")
        println("Final status      $last")
        println("Open, asking...   $state")
        println("Asks 'same?'      $asks")
        if (gate) {
            assertTrue(wrong.ok == wrong.all && none.ok == none.all && linked.ok >= .9 * linked.all && status.ok >= .95 * status.all)
        }
    }

    private fun ms(v: Any?) = OffsetDateTime.parse(v as String).toInstant().toEpochMilli()
    private fun status(s: String) = ParcelStatus.valueOf(s.uppercase())
}
