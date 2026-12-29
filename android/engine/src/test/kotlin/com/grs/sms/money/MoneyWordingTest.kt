package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.sorting.SortInput
import com.grs.sms.sorting.Sorter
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

    @Test fun `a not elsewhere in the sentence doesn't undo a payment`() {
        for (body in listOf(
            "Rs 590 debited from A/c XX1234 for not maintaining minimum balance", "Rs 499 debited from A/c XX1234 for Netflix, wasn't you? Call 1800123",
        )) assertEquals(body, Status.POSTED to Direction.OUT, read(body)!!.let { it.status to it.direction })
        for (body in listOf("Rs 590 was not debited from A/c XX1234", "Rs 590 could not be paid from A/c XX1234")) assertEquals(body, Status.FAILED, read(body)?.status)
    }

    @Test fun `where the balance is says nothing about where the money went`() =
        assertEquals(Direction.OUT, read("Rs.200 paid to Ramesh. Avl bal in a/c XX1234 Rs 5000")?.direction)

    private fun due(day: String) = LocalDate.parse(day).toEpochDay()

    @Test fun `money that moved keeps its own amount beside the stated dues`() {
        val card = "ICICI Bank Credit Card XX4321"
        val refund = read(
            "NIMBUS GAMES refund of Rs 1,250.00 credited to $card on 28-DEC-26. Revised total due Rs 20,410.75, minimum due Rs 4,120.00",
            sender = "VM-ICICIT-S",
        )!!
        assertEquals(listOf(Status.REFUND, Direction.IN, Instrument.CREDIT_CARD), listOf(refund.status, refund.direction, refund.instrument))
        assertEquals(listOf(125000L, 2041075L, 412000L), listOf(refund.amount, refund.totalDue, refund.minDue))
        assertEquals("NIMBUS GAMES" to "4321", refund.merchant to refund.ending)
        val paid = read("Payment of Rs 5,000 received on your $card. Revised total due Rs 15,410.75, minimum due Rs 3,100", sender = "VM-ICICIT-S")!!
        assertEquals(listOf(Status.CARD_BILL_RECEIVED, 500000L, 1541075L), listOf(paid.status, paid.amount, paid.totalDue))
        for (body in listOf(
            "Rs 750.00 spent on $card at CORNER STORE on 07-12-26. Total due Rs 21,160.75",
            "Rs 750.00 spent on $card at CORNER STORE, total due now Rs 21,160.75",
        )) assertEquals(body, listOf(Status.POSTED, 75000L, 2116075L), read(body)!!.let { listOf(it.status, it.amount, it.totalDue) })
        for (body in listOf(
            "Statement for $card: total due Rs 20,410.75, minimum due Rs 4,120.00, pay by 05-01-27",
            "Total due Rs 20,410.75, minimum due Rs 4,120.00 on $card, pay by 05-01-27. Payment of Rs 3,000 received on 02-12-26.",
            "Your $card statement: Rs 500 cashback credited. Total due Rs 20,410.75, minimum due Rs 4,120.00, pay by 05-01-27",
        )) assertEquals(body, listOf(Status.STATEMENT, 2041075L, 2041075L), read(body)!!.let { listOf(it.status, it.amount, it.totalDue) })
    }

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

    @Test fun `a shop, a biller or a fund that is not a bank`() {
        val receipt = read("Green Leaf Chemist: bill GL40917 of Rs 212.00 paid by UPI. Thank you!", Category.OTHERS, "VM-GRLEAF-S")!!
        assertEquals(listOf(Status.RECEIPT, Direction.OUT), listOf(receipt.status, receipt.direction))
        val taken = read("We received your payment of Rs 910 for Consumer No 55102938 on 07-12-26. -Jalboard", sender = "VM-JALBRD-S")!!
        assertEquals(listOf(Status.RECEIPT, Direction.OUT), listOf(taken.status, taken.direction))
        val holds = read("Your toll tag balance is Rs 40. Recharge soon.", Category.OTHERS, "VM-TOLLTG-S")!!
        assertEquals(listOf(Status.BALANCE, null, 4000L), listOf(holds.status, holds.amount, holds.balance))
    }

    @Test fun `money between the reader's own accounts and deposits`() {
        for (body in listOf(
            "Your $90.00 transfer from savings (...1204) to checking (...7781) went through on 12/08/2026.",
            "A fixed deposit of Rs 25,000 has been opened by debiting a/c XX4402.",
        )) assertEquals(body, Status.OWN_TRANSFER to Direction.OUT, read(body)!!.let { it.status to it.direction })
    }

    @Test fun `an offer to pay in instalments behind a spend, and a collection still to come`() {
        val spend = "Txn of Rs 48,000 at Kiran Electronics done on card ending 5521. Available limit Rs 12,000. Convert to EMI, T&C apply."
        assertEquals(Category.TRANSACTIONS, Sorter.sort(SortInput("VM-QZXBNK-S", spend, true, 1_796_700_000_000, "IN")).category)
        assertEquals(Status.POSTED to 4_800_000L, read(spend)!!.let { it.status to it.amount })
        val due = read("Brightwater: we'll collect Rs 640 by direct debit on or after 20/12/2026. Nothing to do.", Category.OTHERS, "VM-BRTWTR-S")!!
        assertEquals(listOf(Status.UPCOMING, "Brightwater"), listOf(due.status, due.merchant))
        assertEquals("Meadow Growth Fund", read("Your SIP of Rs 1,000 in Meadow Growth Fund will be auto-debited on 15 Dec from a/c XX4402.")!!.merchant)
    }

    @Test fun `currency, day, names and accounts that are only implied`() {
        assertEquals("INR", read("A/c X4402 debited by 85.0 trf to Meena Stores by UPI")!!.currency)
        assertEquals(due("2026-12-08"), read("The debit of Rs 300 from a/c XX4402 on 02-12-26 has been reversed.")!!.day)
        val shop = read("You made a Rs 400 purchase at HILL BAZAAR #218. Card ending in 5521.")!!
        assertEquals("5521", shop.ending)
        assertEquals("OTTERBOX", read("Paywell: OTTERBOX refunded Rs 90 to your card XX5521.")!!.merchant)
        assertEquals("7310", read("Rs 2,000 withdrawn at ATM QX9KT000731 from a/c XX4402. Transaction Number 7310.")!!.reference)
        val failed = read("Tunebox: your payment of Rs 99 did not go through.", Category.OTHERS, "VM-TUNBOX-S")!!
        assertEquals(Status.FAILED, failed.status)
    }

    @Test fun `money out of a deposit or into a wallet of one's own`() {
        for (body in listOf(
            "Auto sweep: Rs 3,000 moved from your Fixed Deposit to a/c XX4402.",
            "Aapke QuickPe wallet mein Rs 500 add ho gaye hain, aapke bank account se.",
        )) assertEquals(body, Status.OWN_TRANSFER to Direction.IN, read(body)!!.let { it.status to it.direction })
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

    /** COUNTRY | text | STATUS WAY CURRENCY MINOR | ending | merchant | one more field. Sorted by the real sorter first. */
    @Test fun `sentences written before the reader saw them`() {
        val misses = ArrayList<String>()
        for (row in SENTENCES.trimIndent().lines()) {
            val part = row.split("|").map { it.trim() }
            fun want(i: Int) = part.getOrNull(i)?.takeIf { it.isNotEmpty() }
            val at = OffsetDateTime.parse("2026-12-08T10:00:00+05:30").toInstant().toEpochMilli()
            val sender = if (part[0] == "IN") "VM-QZXBNK-S" else "NorthBank"
            val sorted = Sorter.sort(SortInput(sender, part[1], true, at, part[0]))
            val f = MoneyReader.read(MoneyText(sender, part[1], at, part[0], sorted.category, sorted.isOtp, sorted.scam, "Asia/Kolkata"))
            var got = "${f?.status} ${f?.direction ?: "-"} ${f?.currency} ${f?.amount} | ${f?.ending} | ${f?.merchant}"
            val more = want(5)?.split(' ')
            val extra = when (more?.get(0)) {
                "ref" -> f?.reference == more[1]
                "bal" -> f?.balance == more[1].toLong()
                "limit" -> f?.limit == more[1].toLong()
                "day" -> f?.day == due(more[1])
                "due" -> f?.dueDay == due(more[1])
                else -> true
            }
            if (!extra) got += " | not ${want(5)}"
            // A name or an ending the row leaves out is not checked.
            val wanted = "${part[2]} | ${want(3) ?: f?.ending} | ${want(4) ?: f?.merchant}"
            if (wanted != got) misses += "$got <- $row"
        }
        misses.forEach { println("MISS $it") }
        println("FIRST ${SENTENCES.trimIndent().lines().size - misses.size}/${SENTENCES.trimIndent().lines().size}")
        assertTrue("${misses.size} missed", misses.size <= 15)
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

private const val SENTENCES = """
    IN | Money sent! Rs 640.00 left A/c XX2291 for Kaveri Dairy over UPI on 08-12-26. RRN 634290117755 | POSTED OUT INR 64000 | 2291 | Kaveri Dairy | ref 634290117755
    IN | IMPS outward: INR 12,500 from A/C *8830 to beneficiary Farhan Qureshi is successful. Ref 634211908877 | POSTED OUT INR 1250000 | 8830 | Farhan Qureshi | ref 634211908877
    IN | NEFT inward of Rs 48,000.00 from ORBIT TEXTILES is now in your A/c XX7712. | POSTED IN INR 4800000 | 7712 | ORBIT TEXTILES
    IN | You took out Rs 3,000 at our MG Road ATM with debit card XX6651. A/c balance is now Rs 7,215.40. | POSTED OUT INR 300000 | 6651 | | bal 721540
    IN | POS alert: card XX9043 swiped for INR 1,180.00 at SHARMA OPTICALS, 07-12-2026 19:22. | POSTED OUT INR 118000 | 9043 | SHARMA OPTICALS | day 2026-12-07
    IN | ₹250 added to your Zupay wallet from bank a/c XX1120. Wallet balance ₹610. | OWN_TRANSFER IN INR 25000 | 1120 | | bal 61000
    IN | Your Zupay wallet paid ₹75 to Metro Canteen. ₹535 remains in wallet. | POSTED OUT INR 7500 | | Metro Canteen | bal 53500
    IN | Credit card XX3377 was charged Rs 2,349.00 by Lumen Books on 06-12-26. You can still spend Rs 61,200. | POSTED OUT INR 234900 | 3377 | Lumen Books | limit 6120000
    IN | EMI of Rs 5,410 for loan a/c XX0098 has been collected from your savings a/c XX4402. | POSTED OUT INR 541000 | 4402
    IN | EMI 7 of 24: Rs 5,410 will be collected from a/c XX4402 on 12 Dec. | UPCOMING OUT INR 541000 | 4402 | | due 2026-12-12
    IN | Standing order done: Rs 9,000 went to Meera Pillai from a/c XX5106 today. | POSTED OUT INR 900000 | 5106 | Meera Pillai
    IN | Order cancelled, so Rs 899 from Tulip Fashion has come back to your card XX3377 as a refund. | REFUND IN INR 89900 | 3377 | Tulip Fashion
    IN | UPI payment of Rs 1,020 to Gopal Sweets did not succeed, the money is back in A/c XX2291. | REVERSED IN INR 102000 | 2291
    IN | Rs 760 at Nisha Salon was turned down on card XX9043 because the PIN was wrong. | FAILED OUT INR 76000 | 9043 | Nisha Salon
    IN | Salary for November, Rs 71,350, is in your a/c XX7712 now. | POSTED IN INR 7135000 | 7712
    IN | Quarterly interest INR 318.00 paid into SB A/c XX7712 on 05-12-26. Bal INR 90,114.00 | POSTED IN INR 31800 | 7712 | | bal 9011400
    IN | We have taken Rs 118 as debit card annual fee from a/c XX4402. | POSTED OUT INR 11800 | 4402
    IN | Cheque 004512 for Rs 22,000 given by you to Ajanta Traders has been paid from a/c XX5106. | POSTED OUT INR 2200000 | 5106 | Ajanta Traders
    IN | Cheque 004513 for Rs 6,400 was returned for want of funds, a/c XX5106. | FAILED OUT INR 640000 | 5106
    IN | Cheque of Rs 15,000 deposited by you is cleared into a/c XX5106. | POSTED IN INR 1500000 | 5106
    IN | A/c XX4402 se Rs 320 nikal gaye, Pooja Kirana ko UPI se diye. | POSTED OUT INR 32000 | 4402 | Pooja Kirana
    IN | Aapke khate XX7712 me Irfan Sheikh ne Rs 1,500 daale. | POSTED IN INR 150000 | 7712 | Irfan Sheikh
    IN | Rs 2,100 ka bijli bill a/c XX4402 se bhar diya gaya. | POSTED OUT INR 210000 | 4402
    IN | Card XX9043 par Rs 999 ka payment nahi ho saka, limit kam hai. | FAILED OUT INR 99900 | 9043
    IN | 15 Dec ko a/c XX4402 se Rs 1,850 ki kist katne wali hai. | UPCOMING OUT INR 185000 | 4402 | | due 2026-12-15
    IN | Rs 430 aapke a/c XX2291 me laut aaye, UPI txn adhura raha. | REVERSED IN INR 43000 | 2291
    IN | आपके खाते XX4402 से ₹700 रमेश टी स्टॉल को ट्रांसफर किए गए। | POSTED OUT INR 70000 | 4402 | रमेश टी स्टॉल
    IN | खाता XX7712 में ₹12,000 सुनीता देवी से आए। शेष ₹18,450। | POSTED IN INR 1200000 | 7712 | सुनीता देवी | bal 1845000
    IN | कार्ड XX9043 से मोहन मेडिकल पर ₹365 का भुगतान सफल रहा। | POSTED OUT INR 36500 | 9043 | मोहन मेडिकल
    IN | खाते XX4402 से ₹2,000 की किस्त 14 दिसंबर को कटेगी। | UPCOMING OUT INR 200000 | 4402 | | due 2026-12-14
    IN | ₹540 का लेनदेन पूरा नहीं हुआ, खाता XX2291। | FAILED OUT INR 54000 | 2291
    US | You made a ${'$'}42.18 purchase at Blue Fern Cafe with your debit card ending in 7731. | POSTED OUT USD 4218 | 7731 | Blue Fern Cafe
    US | A direct deposit of ${'$'}1,930.55 from HOLLIS FREIGHT LLC posted to checking ...5520. | POSTED IN USD 193055 | 5520 | HOLLIS FREIGHT LLC
    US | Zelle: you sent ${'$'}120.00 to Dana Whitlow from account ending 5520. | POSTED OUT USD 12000 | 5520 | Dana Whitlow
    US | Your card ending 7731 was declined for ${'$'}310.00 at Corner Hardware. | FAILED OUT USD 31000 | 7731 | Corner Hardware
    GB | £23.40 spent at Fenwick Deli on your card ending 4418. Balance £512.06. | POSTED OUT GBP 2340 | 4418 | Fenwick Deli | bal 51206
    GB | Priya Nair has sent you £60.00. It's in your account ending 2087. | POSTED IN GBP 6000 | 2087 | Priya Nair
    GB | Your direct debit of £38.00 to Northmoor Water will leave account ending 2087 on 14 Dec. | UPCOMING OUT GBP 3800 | 2087 | Northmoor Water | due 2026-12-14
    AE | Purchase of AED 148.50 at Palm Grocers LLC with card ending 6620. Available balance AED 3,901.25 | POSTED OUT AED 14850 | 6620 | Palm Grocers LLC | bal 390125
    AE | AED 9,500.00 salary has been transferred to your account ending 3312 on 05/12/2026. | POSTED IN AED 950000 | 3312 | | day 2026-12-05
    AE | تم خصم 75.00 درهم من بطاقتك المنتهية 6620 لدى Oasis Pharmacy | POSTED OUT AED 7500 | 6620 | Oasis Pharmacy
    SG | You have received SGD 35.00 from Lim Wei Jie via PayNow to your account ending 8145. | POSTED IN SGD 3500 | 8145 | Lim Wei Jie
    SG | SGD 18.90 was charged to your card ending 2210 at Kopi Corner. | POSTED OUT SGD 1890 | 2210 | Kopi Corner
    AU | ${'$'}64.00 was taken out of account ending 9034 by Coastal Gym. | POSTED OUT AUD 6400 | 9034 | Coastal Gym
    AU | You've been paid ${'$'}2,310.00 by Redgum Nurseries into account ending 9034. | POSTED IN AUD 231000 | 9034 | Redgum Nurseries
    DE | Kartenzahlung 27,95 EUR bei Blumen Adler mit Karte endend auf 3309. | POSTED OUT EUR 2795 | 3309 | Blumen Adler
    DE | Gutschrift 1.450,00 EUR von Werkhaus GmbH auf Konto 118204. | POSTED IN EUR 145000 | | Werkhaus GmbH
    IE | €12.60 refunded by Harbour Cinema to your card ending 5043. | REFUND IN EUR 1260 | 5043 | Harbour Cinema
    IE | Payment of €75.00 to Liffey Energy has gone through from account ending 6116. | POSTED OUT EUR 7500 | 6116 | Liffey Energy
    IN | Your card XX3377 bill payment of Rs 8,200 is received. Thank you. | CARD_BILL_RECEIVED IN INR 820000 | 3377
    IN | Rs 8,200 from a/c XX4402 went towards your credit card XX3377 dues. | CARD_BILL_DEBIT OUT INR 820000 | 4402
    IN | Autopay for Cinevault of Rs 299 is switched on for card XX3377. | NOTICE - INR 29900 | 3377 | Cinevault
    IN | Rs 4,000 is held on card XX3377 by Hotel Vasant till checkout. | NOTICE - INR 400000 | 3377 | Hotel Vasant
    IN | Moved Rs 10,000 from your a/c XX7712 to your a/c XX4402. | OWN_TRANSFER OUT INR 1000000 | 7712
"""
