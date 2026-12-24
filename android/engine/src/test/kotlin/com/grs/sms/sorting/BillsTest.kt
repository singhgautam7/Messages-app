package com.grs.sms.sorting

import com.grs.sms.Category
import com.grs.sms.TestJson
import java.time.OffsetDateTime
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Texts by writers who had not seen the rules. The first score of each set, before anyone read it, is the one that counts;
 * afterwards 100% shows only that nothing broke. Bills, 24 Dec 2026, recall and precision:
 * set 1: 54 of 80, 54 of 56. Set 2, after learning from set 1: 58 of 65, 58 of 59.
 */
class BillsTest {
    init { CorpusSenders.add() }

    @Test fun firstSet() = score("bills_unseen.json")
    @Test fun secondSet() = score("bills_unseen2.json")

    private fun score(file: String) {
        val rows = TestJson.corpus(file)
        val want = rows.map { if (it["category"] == "transaction") Category.TRANSACTIONS else Category.valueOf((it["category"] as String).uppercase()) }
        val got = rows.map {
            Sorter.sort(SortInput(it["sender"] as String, it["body"] as String, true, OffsetDateTime.parse(it["time"] as String).toInstant().toEpochMilli(), it["country"] as String)).category
        }
        for (c in Category.entries) println("SCORE $file $c recall ${want.indices.count { want[it] == c && got[it] == c }}/${want.count { it == c }} precision ${want.indices.count { want[it] == c && got[it] == c }}/${got.count { it == c }}")
        rows.indices.filter { want[it] != got[it] }.forEach { println("MISS ${rows[it]["id"]} want ${want[it]} got ${got[it]} | ${rows[it]["sender"]} | ${rows[it]["body"]}") }
        val hit = want.indices.count { want[it] == Category.BILLS && got[it] == Category.BILLS }
        assertTrue("found $hit", hit >= want.count { it == Category.BILLS } * 95 / 100)
        assertTrue("wrong", got.count { it == Category.BILLS } - hit <= 1)
    }
}
