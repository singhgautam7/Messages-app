package com.grs.sms

import com.grs.sms.sorting.SortInput
import com.grs.sms.sorting.Sorter
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/**
 * The held-back messages, written by somebody who had not seen the rules. Prints totals and never a miss:
 * a message somebody has tuned on measures nothing. If one must be looked at, move it to messages.json first.
 */
class HeldoutSortingTest {
    private class Score { var hit = 0; var wanted = 0; var given = 0 }

    @Test
    fun meetsTheTargets() {
        val scores = (Category.entries - Category.BILLS).associateWith { Score() }
        var scams = 0; var caught = 0; var falseScams = 0; var plain = 0
        for (m in TestJson.corpus("heldout_sorting.json")) {
            val want = m["category"].toString().let { if (it == "transaction") "transactions" else it }.uppercase().let(Category::valueOf)
            // The labels are older than Bills, which was split off from Others.
            val got = Sorter.sort(
                SortInput(
                    address = m["sender"] as String, body = m["body"] as String, incoming = true,
                    dateMs = OffsetDateTime.parse(m["time"] as String).toInstant().toEpochMilli(),
                    country = m["country"] as? String ?: "", isContact = m["contact_name"] != null,
                ),
            )
            scores.getValue(want).wanted++
            val category = got.category.takeIf { it != Category.BILLS } ?: Category.OTHERS
            scores.getValue(category).given++
            if (want == category) scores.getValue(want).hit++
            if (m["scam"] == true) { scams++; if (got.scam) caught++ } else { plain++; if (got.scam) falseScams++ }
            // Hard gates, on any set.
            val number = (m["sender"] as String).startsWith("+")
            assertTrue("a mobile number in Government or Transactions", !(number && got.category in setOf(Category.GOVERNMENT, Category.TRANSACTIONS, Category.DELIVERY)))
            if (m["contact_name"] != null) assertTrue("a contact outside Personal", got.category == Category.PERSONAL && !got.scam)
        }
        val targets = mapOf(
            Category.PERSONAL to (98 to 97), Category.OTP to (97 to 99), Category.TRANSACTIONS to (95 to 98), Category.GOVERNMENT to (95 to 100),
            Category.PROMOTIONAL to (90 to 90), Category.OTHERS to (88 to 88), Category.DELIVERY to (90 to 95),
        )
        val below = mutableListOf<String>()
        println("Held-back sorting       recall      precision   target")
        for ((c, s) in scores) {
            val r = 100.0 * s.hit / s.wanted; val p = 100.0 * s.hit / maxOf(1, s.given); val (tr, tp) = targets.getValue(c)
            println("%-14s %3d/%-3d %5.1f%%   %5.1f%%   %d/%d".format(c.name, s.hit, s.wanted, r, p, tr, tp))
            if (r < tr || p < tp) below += c.name
        }
        println("Scam warnings $caught/$scams, false $falseScams/$plain")
        println(if (below.isEmpty()) "All targets met" else "Below target: $below")
        if (System.getProperty("gate") == "true") assertTrue("Below target: $below", below.isEmpty())
    }
}
