package com.grs.sms.money

import com.grs.sms.Category
import java.time.LocalDate
import java.time.OffsetDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** One invented sentence per idea, worded unlike the corpus. Sent on Tuesday 8 December 2026. */
class MoneyWordingTest {
    private fun read(body: String, category: Category = Category.TRANSACTIONS, sender: String = "VM-QZXBNK-S") = MoneyReader.read(
        MoneyText(sender, body, OffsetDateTime.parse("2026-12-08T10:00:00+05:30").toInstant().toEpochMilli(), "IN", category, zone = "Asia/Kolkata"),
    )

    @Test fun `an Indian bank keeps its name on a phone with a foreign SIM`() {
        fun bank(sender: String, country: String) =
            MoneyReader.read(MoneyText(sender, "Rs.500 debited from A/c XX1234 on 08-12-26", 1_796_700_000_000, country, Category.TRANSACTIONS))?.bank
        for (country in listOf("IN", "US", "")) assertEquals("HDFC Bank", bank("VM-HDFCBK-S", country))
        assertNull(bank("HDFCBK", "US"))
    }

    private fun due(day: String) = LocalDate.parse(day).toEpochDay()

    @Test fun `the event is read from who did what, and when`() {
        val cases = mapOf(
            "You transferred Rs 7,000 from a/c X6614 to your savings a/c X9902 on 08-12-26." to Status.OWN_TRANSFER,
            "INR 9,300.00 debited from A/c XX1290 on 07-12-26. Info: CC BILL PAYMENT XX5508" to Status.CARD_BILL_DEBIT,
            "Thank you for paying Rs 5,000 towards your SBI Card XX2207." to Status.CARD_BILL_RECEIVED,
            "Txn of Rs 1,200 at SWIGGY on card x1178 could not go through as the limit is reached." to Status.FAILED,
            "Rs 590 debited from A/c XX4821 towards cheque bounce charges on 08-12-26" to Status.POSTED,
            "Standing instruction: INR 799.00 to Netflix gets debited on Friday from card x6614." to Status.UPCOMING,
            "UPI AutoPay: Rs 199 to Spotify on 15/12/26 from A/c X7730. Cancel anytime in app." to Status.UPCOMING,
            "e-Mandate registered for Netflix up to INR 799 on card X3148. No amount has been debited." to Status.NOTICE,
            "Rs.1,200 refunded by SWIGGY to your card x1178 on 08-12-26." to Status.REFUND,
            "Paisa wapas aa gaya: Rs 450 a/c XX4821 me. UPI txn fail hua tha." to Status.REVERSED,
            "Your a/c ending 4490 has Rs.8,300.75 as on 07/12/2026." to Status.BALANCE,
            "You owe ₹8,420 on card xx7719, total due by 20 Dec, minimum ₹420." to Status.STATEMENT,
        )
        for ((body, status) in cases) assertEquals(body, status, read(body)?.status)
    }

    @Test fun `each figure keeps its own role`() {
        val f = read("Rs 320 received from Anita Rao in a/c X6614. Balance after credit Rs 5,320. Avl limit Rs 90,000. Charges Rs 5")!!
        assertEquals(listOf(32000L, 532000L, 9000000L), listOf(f.amount, f.balance, f.limit))
        assertEquals("Anita Rao", f.merchant)
        assertEquals(12000000L, read("Rs 1.2 lakh credited to a/c XX318")!!.amount)
        // The words that talk to the reader hold numbers and names too.
        val g = read("Rs 500 debited from a/c XX4821 to Ravi Stores. Not you? Call 18001234 or SMS BLOCK 9999 to QUICK HELP")!!
        assertEquals(listOf("4821", "Ravi Stores", null), listOf(g.ending, g.merchant, g.reference))
    }

    @Test fun `every written form of a day`() {
        val forms = mapOf(
            "on or before 20th December" to "2026-12-20", "by 05-01-27" to "2027-01-05", "by 05JAN27" to "2027-01-05", "on 5th Jan" to "2027-01-05",
            "on 05/01" to "2027-01-05", "by Jan 5, 2027" to "2027-01-05", "by 12/25/2026" to "2026-12-25", "this Friday" to "2026-12-11",
            "by 18th" to "2026-12-18", "tomorrow" to "2026-12-09", "in 3 days" to "2026-12-11",
        )
        for ((text, day) in forms) assertEquals(text, due(day), read("Your water bill of Rs 412 is due $text.", Category.OTHERS)?.dueDay)
        assertEquals(due("2026-12-09"), read("Kal EMI Rs 3,210 a/c XX4417 se kategi.")!!.dueDay)
        assertEquals(due("2027-01-02"), read("पानी का बिल ₹436, अंतिम तिथि 2 जनवरी 2027।", Category.GOVERNMENT)!!.dueDay)
        assertEquals(due("2026-12-07"), read("Kal Rs 90 a/c XX4417 se kat gaye.")!!.day)
    }

    @Test fun `nothing is counted that did not move`() {
        assertNull(read("Your parcel of Rs 500 arrives on 12 Dec.", Category.OTHERS)?.takeIf { it.reason == Reason.COUNTED })
        assertEquals(Reason.UNKNOWN_CURRENCY, read("A/C 4417 DR 2000.00 07/12")!!.reason)
        assertNull(read("Your contribution of Rs 3,600 has been received.", Category.GOVERNMENT))
    }

    @Test fun `hostile text is read quickly`() {
        val pieces = listOf(
            "1", "1 ", " ", "Rs.1 ", "(", "a.", "1-", "1/", "x", "x1 ", "A ", "AB ", "from ", "to your ", "from bank ", "upi/", "upi-a", "info: ", "ref 1a", "card for ", "for credit card ",
            "will ", "if ", "5 jan ", "on fri ", "khate se ", "खाते में ", "₹1 bal ", "a ko ", "-A", "a@b ", "\n", "due by ", "debited A ", "avoid, ", "\uFDFA",
        )
        for (piece in pieces) {
            val body = piece.repeat(10_000 / piece.length + 1).take(10_000)
            repeat(3) { read(body) }
            val started = System.nanoTime()
            read(body)
            val ms = (System.nanoTime() - started) / 1_000_000
            assertTrue("$ms ms for '$piece'", ms < 50)
        }
    }
}
