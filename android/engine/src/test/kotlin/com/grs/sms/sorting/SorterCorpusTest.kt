package com.grs.sms.sorting

import com.grs.sms.Category
import com.grs.sms.TestJson
import java.time.OffsetDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Every file here has been read, so 100% shows only that nothing broke. How the rules do on messages nobody had read, on
 * 23 Dec 2026, recall / precision in per cent, labels as they came:
 *
 * | first score | Personal | Transactions | Delivery | OTP | Promotional | Government | Others | scams | false |
 * |---|---|---|---|---|---|---|---|---|---|
 * | batch A, 330 | 100 / 94 | 100 / 99 | 86 / 98 | 96 / 92 | 100 / 97 | 75 / 100 | 88 / 81 | 11 of 14 | 0 |
 * | batch B, 325 | 100 / 92 | 93 / 100 | 80 / 100 | 94 / 100 | 94 / 94 | 100 / 100 | 98 / 73 | 16 of 16 | 0 |
 * Ten labels were corrected after those scores: rule 5 comes before 6 and 7, a mobile number is Personal or a scam,
 * and a cancelled order is Delivery.
 */
class SorterCorpusTest {
    init { CorpusSenders.add() }

    private fun inbox(file: String) = TestJson.corpus(file).filter { it["box"] == "inbox" }

    private fun input(m: Map<String, Any?>, hyphens: Boolean): SortInput {
        val sender = m["sender"] as String
        val letters = Senders.type(sender) == Senders.Type.LETTERS
        return SortInput(
            // Real Indian headers are upper case; the files pad some with "x".
            address = if (!hyphens && letters && m["country"] == "IN") sender.replace("-", "").uppercase() else if (!hyphens && letters) sender.replace("-", "") else sender,
            body = m["body"] as String,
            incoming = true,
            dateMs = OffsetDateTime.parse(m["time"] as String).toInstant().toEpochMilli(),
            country = m["country"] as String,
            isContact = m["contact_name"] != null,
        )
    }

    private fun expected(m: Map<String, Any?>) = when (val c = m["category"] as String) {
        "transaction" -> Category.TRANSACTIONS
        else -> Category.valueOf(c.uppercase())
    }

    @Test fun sendersAsWritten() = score("messages.json", true)

    @Test fun sendersWithoutHyphens() = score("messages.json", false)

    @Test fun secondSetAsWritten() = score("sorting_design2.json", true)

    @Test fun secondSetWithoutHyphens() = score("sorting_design2.json", false)

    @Test fun thirdSetAsWritten() = score("sorting_design3.json", true)

    @Test fun thirdSetWithoutHyphens() = score("sorting_design3.json", false)

    @Test fun batchAAsWritten() = score("sorting_batch_a.json", true)

    @Test fun batchAWithoutHyphens() = score("sorting_batch_a.json", false)

    @Test fun batchBAsWritten() = score("sorting_batch_b.json", true)

    @Test fun batchBWithoutHyphens() = score("sorting_batch_b.json", false)

    private fun score(file: String, hyphens: Boolean) {
        val rows = inbox(file)
        val got = rows.map { Sorter.sort(input(it, hyphens)) }
        // recall to precision, per cent (05 section 10.1, plus Delivery)
        val targets = mapOf(
            Category.PERSONAL to (100 to 99), Category.OTP to (100 to 100), Category.TRANSACTIONS to (99 to 99),
            Category.GOVERNMENT to (100 to 100), Category.PROMOTIONAL to (97 to 95), Category.OTHERS to (95 to 95),
            Category.DELIVERY to (95 to 95), Category.BILLS to (100 to 100),
        )
        val report = StringBuilder("$file, senders ${if (hyphens) "as written" else "without hyphens"}, ${rows.size} inbox\n")
        val failed = mutableListOf<String>()
        for ((category, target) in targets) {
            val want = rows.indices.count { expected(rows[it]) == category }
            val said = got.count { it.category == category }
            val hit = rows.indices.count { expected(rows[it]) == category && got[it].category == category }
            val recall = 100.0 * hit / want
            val precision = 100.0 * hit / maxOf(said, 1)
            report.append("%-13s recall %5.1f (%d/%d) precision %5.1f (%d/%d)\n".format(category, recall, hit, want, precision, hit, said))
            if (recall < target.first || precision < target.second) failed += category.name
        }
        rows.indices.filter { got[it].category != expected(rows[it]) }.forEach {
            report.append("miss ${rows[it]["id"]} want ${expected(rows[it])} got ${got[it].category} rule ${got[it].rule} | ${rows[it]["sender"]} | ${rows[it]["body"]}\n")
        }
        val scamMissed = rows.indices.filter { rows[it]["scam"] == true && !got[it].scam }.map { rows[it]["id"] }
        val scamFalse = rows.indices.filter { rows[it]["scam"] == false && got[it].scam }.map { rows[it]["id"] }
        report.append("scam missed $scamMissed false $scamFalse")
        println(report)

        rows.indices.forEach {
            val address = rows[it]["sender"] as String
            val id = rows[it]["id"]
            if (Senders.type(address) == Senders.Type.NUMBER) {
                assertTrue("$id number", got[it].category !in setOf(Category.GOVERNMENT, Category.TRANSACTIONS, Category.DELIVERY))
            }
            if (rows[it]["contact_name"] != null) {
                assertEquals("$id contact", Category.PERSONAL, got[it].category)
                assertTrue("$id contact warned", !got[it].scam)
            }
            // The flag is read before the contact rule, so a friend who passes on a code has it too.
            if (rows[it]["contact_name"] == null) assertEquals("$id is-OTP flag", expected(rows[it]) == Category.OTP, got[it].isOtp)
        }
        assertEquals("below target", emptyList<String>(), failed)
        assertEquals("scam missed", emptyList<Any>(), scamMissed)
        assertEquals("false warnings", emptyList<Any>(), scamFalse)
    }

    @Test fun twentyThousandMessagesAreQuick() {
        val inputs = listOf("messages.json", "sorting_design2.json", "sorting_batch_a.json", "sorting_batch_b.json").flatMap(::inbox).map { input(it, true) }
        inputs.forEach { Sorter.sort(it) } // loads the classes
        val start = System.nanoTime()
        repeat(20_000) { Sorter.sort(inputs[it % inputs.size]) }
        val ms = (System.nanoTime() - start) / 1_000_000
        println("20,000 messages sorted in $ms ms")
        assertTrue("$ms ms", ms < 1_500)
    }

    @Test fun hostileInputStaysFast() {
        val pieces = listOf(
            "1", "1 ", " ", "Rs.", "(", "()[]{} ", "a.", "1-", "code 1234 ", "call 1", "card x", "order A",
            "http", "%", "your ", "running ", "Rs.1 debited ", "loan apply ", "spend ", "code: AAA ", "sms a ", "your order received ",
            "Rs.1 me ", "convert ", "increase ", "get ", "never share ", "never share otp ", "xx", "x1", "•", "ending ", "your a ", "free.", "out for ",
            "enter 1234 ", "1234 ", "+1 ", "कोड ", "验证码", "رمز", "start ", "buy 1 ", "free!", "डिलीवर", "a b ", "code ",
        )
        for (piece in pieces) {
            val body = piece.repeat(10_000 / piece.length + 1).take(10_000)
            for (address in listOf("VM-HDFCBK-S", "+919000000101", "VM-UNKNWN-S")) {
                val input = SortInput(address, body, true, 0, "IN")
                Sorter.sort(input) // warm up: the limit is about backtracking, not class loading
                val start = System.nanoTime()
                Sorter.sort(input)
                val ms = (System.nanoTime() - start) / 1_000_000
                assertTrue("'$piece' from $address took $ms ms", ms < 50)
            }
        }
    }
}
