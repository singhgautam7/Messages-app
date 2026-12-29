package com.grs.sms.money

import com.grs.sms.Category
import java.time.LocalDate
import java.time.OffsetDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LedgerTest {
    private var next = 0L

    private fun input(body: String, at: String, sender: String = "VM-HDFCBK-S", category: Category = Category.TRANSACTIONS) =
        MoneyText(sender, body, OffsetDateTime.parse("$at+05:30").toInstant().toEpochMilli(), "IN", category, zone = "Asia/Kolkata")

    private fun txn(body: String, at: String, sender: String = "VM-HDFCBK-S", category: Category = Category.TRANSACTIONS): StoredTxn {
        val input = input(body, at, sender, category)
        return StoredTxn(++next, sender, sender.split('-')[1], input.timeMs, MoneyReader.read(input)!!)
    }

    private fun day(date: String) = LocalDate.parse(date).toEpochDay()

    private fun rows(vararg txns: StoredTxn): List<Row> {
        val rows = Ledger.rows(txns.toList())
        val reversed = Ledger.rows(txns.reversed())
        assertEquals(rows.map { Triple(it.id, it.reason, it.links.size) }, reversed.map { Triple(it.id, it.reason, it.links.size) })
        return rows
    }

    @Test fun `two alerts for one payment count once and lend the balance`() {
        val rows = rows(
            txn("Paid Rs.212.00 from HDFC Bank A/c XX4821 to Metro on 04-May-26. UPI Ref 606733019284.", "2026-05-04T12:43:00"),
            txn("UPI: Rs.212.00 debited from HDFC Bank A/c **4821 for METRO. Ref 606733019284. Bal Rs.36,328.00", "2026-05-04T12:44:00", "AD-HDFCBK-S"),
        )
        assertEquals(listOf(Reason.COUNTED, Reason.SECOND_ALERT), rows.map { it.reason })
        assertEquals(3632800L, rows[0].balance)
        assertEquals(21200L, Ledger.totals(rows).single().out)
    }

    @Test fun `own transfer and card bill are out of the totals on both sides`() {
        val rows = rows(
            txn("Rs.25,000.00 debited from HDFC Bank A/c XX4821 to your own A/c XX1176 via IMPS. Ref 605712340091", "2026-07-18T16:48:00"),
            txn("ICICI Bank Acct XX176 is credited with Rs 25,000.00 from your linked account XX4821. IMPS Ref 605712340091.", "2026-07-18T16:49:00", "JD-ICICIT-S"),
            txn("Rs 9,204.00 debited from HDFC Bank A/c XX4821 for BillDesk. Ref 1122334455", "2026-08-04T11:26:00"),
            txn("Payment of Rs.9,204.00 has been received on your SBI Credit Card XX2291 on 04/08/26.", "2026-08-05T11:27:00", "AD-SBICRD-S"),
        )
        assertTrue(rows.none { it.counted })
        assertEquals(LinkKind.CARD_BILL, rows[2].links.single().kind)
    }

    @Test fun `a reversal nets out a debit, and moves nothing after a failed payment`() {
        val rows = rows(
            txn("Rs.500.00 debited from HDFC Bank A/c XX4821. UPI Ref 111122223333", "2026-05-01T10:00:00"),
            txn("Rs.500.00 reversed to your HDFC Bank A/c XX4821. UPI Ref 111122223333", "2026-05-02T10:00:00"),
            txn("UPI payment of Rs.90.00 from A/c XX4821 failed. Ref 444455556666", "2026-05-03T10:00:00"),
            txn("Rs.90.00 credited back to A/c XX4821 for failed UPI Ref 444455556666", "2026-05-03T10:05:00"),
        )
        assertEquals(listOf(Reason.COUNTED, Reason.COUNTED, Reason.FAILED, Reason.FAILED_REVERSAL), rows.map { it.reason })
        val totals = Ledger.totals(rows, 202605).single()
        assertEquals(totals.out, totals.inn)
    }

    @Test fun `a company that bills or recharges is not a bank`() {
        val bill = "BESCOM: Bill for RR No. XX0000 is Rs.1,847. Due date 24-Oct-26. Pay online to avoid disconnection fee."
        val rows = rows(txn(bill, "2026-10-14T10:00:00", "VM-BESCOM-S", Category.BILLS))
        val today = day("2026-10-15")
        assertTrue(Ledger.banks(rows, today).isEmpty())
        assertEquals(184700L, Ledger.upcoming(rows, today).single().amount)
        for (body in listOf(
            "DTH recharge of Rs.350 done for Subscriber ID 0000000123. Balance Rs.362.40.",
            "Recharge of Rs.719 successful on 90000 00001. Validity 84 days. Txn AF000998877.",
            "BESCOM: Payment of Rs.1,847 received for RR No. XX0000. Thank you.",
        )) {
            val facts = MoneyReader.read(input(body, "2026-10-14T10:00:00", "AD-AIRFON-S", Category.BILLS)) ?: continue
            val row = Ledger.rows(listOf(StoredTxn(1, "a", "AIRFON", 1_791_000_000_000, facts)))
            assertTrue(body, Ledger.banks(row, today).isEmpty())
        }
    }

    @Test fun `edits apply over what was read`() {
        val t = txn("Rs.500.00 debited from HDFC Bank A/c XX4821.", "2026-05-01T10:00:00")
        val edited = StoredTxn(t.id, t.senderKey, t.header, t.timeMs, t.facts, Edit(amount = 100, excluded = true))
        val row = Ledger.rows(listOf(edited)).single()
        assertEquals(100L, row.amount)
        assertEquals(Reason.EXCLUDED, row.reason)
        assertTrue(row.edited)
    }

    @Test fun `balance gap, newest balance and grouping`() {
        val rows = rows(
            txn("Rs.100.00 debited from HDFC Bank A/c XX4821. Avl Bal Rs.1,000.00", "2026-05-01T10:00:00"),
            txn("Rs.200.00 debited from HDFC Bank A/c XX4821.", "2026-05-02T10:00:00"),
            txn("Rs.50.00 debited from HDFC Bank A/c XX4821. Avl Bal Rs.450.00", "2026-05-03T10:00:00"),
        )
        assertEquals(30000L, Ledger.gaps(rows).single().amount)
        val account = Ledger.banks(rows, day("2026-05-20")).single().accounts.single()
        assertEquals(45000L, account.balance!!.amount)
        assertNull(Ledger.balance(rows, day("2026-07-01"), Instrument.ACCOUNT))
        val unread = txn("Money debited from your HDFC Bank A/c XX4821. Call us.", "2026-05-02T12:00:00")
        assertTrue(Ledger.gaps(Ledger.rows(listOf(unread)) + rows).isEmpty())
    }

    @Test fun `an upcoming debit is closed by the debit that follows`() {
        val notice = txn("Rs.649.00 for StreamBox will be debited from HDFC Bank A/c XX4821 on 12-Jul-26.", "2026-07-10T18:00:00")
        assertEquals(DueState.OPEN, Ledger.upcoming(rows(notice), day("2026-07-11")).single().state)
        assertEquals(DueState.UNSEEN, Ledger.upcoming(rows(notice), day("2026-07-30")).single().state)
        val paid = txn("Rs.649.00 debited from HDFC Bank A/c XX4821 to StreamBox.", "2026-07-12T08:00:00")
        val due = Ledger.upcoming(rows(notice, paid), day("2026-07-13")).single()
        assertEquals(DueState.PAID, due.state)
        assertEquals(paid.id, due.paidById)
        assertEquals(day("2026-07-12"), due.dueDay)
    }

    @Test fun `a part payment leaves a card statement open, and a bill is closed by its receipt`() {
        val statement = txn("Statement for your ICICI Bank Credit Card XX9004: total due Rs 1,000.00, min due Rs 100.00, due by 27-Oct-26.", "2026-10-07T09:00:00", "AD-ICICIT-S")
        val part = txn("Payment of Rs 400.00 has been received on your ICICI Bank Credit Card XX9004.", "2026-10-20T09:00:00", "AD-ICICIT-S")
        val card = Ledger.upcoming(rows(statement, part), day("2026-10-21")).single()
        assertEquals(DueState.OPEN, card.state)
        assertEquals(40000L, card.paid)
        assertEquals(10000L, card.minDue)
        val bill = txn("Your water bill of Rs.412 is due on 12-Dec-26.", "2026-12-04T09:00:00", "VM-BWSSBX-S", Category.OTHERS)
        val receipt = txn("We have received your payment of Rs.412. Thank you.", "2026-12-10T09:00:00", "VM-BWSSBX-S", Category.OTHERS)
        val rows = rows(bill, receipt)
        assertTrue(rows.none { it.counted })
        assertEquals(DueState.PAID, Ledger.upcoming(rows, day("2026-12-11")).single().state)
    }

    private fun icici(body: String, at: String) = txn(body, at, "VM-ICICIT-S")
    private fun statement() = icici(
        "Statement for ICICI Bank Credit Card XX4321: total due Rs 21,660.75, minimum due Rs 4,400.00, pay by 05-01-27", "2026-12-18T09:00:00",
    )
    private fun payment(amount: String, at: String, total: String = "") = icici("Payment of Rs $amount received on your ICICI Bank Credit Card XX4321.$total", at)
    private fun refunded(total: String) = icici(
        "NIMBUS GAMES refund of Rs 1,250.00 credited to ICICI Bank Credit Card XX4321. Revised total due Rs $total, minimum due Rs 4,120.00",
        "2026-12-28T09:00:00",
    )

    private fun cardDue(vararg txns: StoredTxn, fixed: Boolean = false) =
        Ledger.upcoming(rows(*txns), day("2026-12-29"), fixed = if (fixed) setOf(txns[0].id) else emptySet()).single()

    @Test fun `a later total revises the statement, and only later payments count against it`() {
        val revised = cardDue(statement(), payment("5,000.00", "2026-12-20T09:00:00"), refunded("15,410.75"))
        assertEquals(listOf(1541075L, 412000L, 0L), listOf(revised.amount, revised.minDue, revised.paid))
        assertEquals(DueState.OPEN, revised.state)
        // The payment that states the revised total is in it too.
        val own = cardDue(statement(), payment("5,000.00", "2026-12-20T09:00:00", " Revised total due Rs 16,660.75"))
        assertEquals(1666075L to 0L, own.amount to own.paid)
        val part = cardDue(statement(), refunded("15,410.75"), payment("10,000.00", "2026-12-28T10:00:00"))
        assertEquals(listOf(1541075L, 1000000L), listOf(part.amount, part.paid))
        assertEquals(DueState.OPEN, part.state)
        assertEquals(DueState.PAID, cardDue(statement(), refunded("15,410.75"), payment("15,410.75", "2026-12-28T10:00:00")).state)
        assertEquals(DueState.PAID, cardDue(statement(), refunded("0.00")).state)
        val typed = cardDue(statement(), payment("5,000.00", "2026-12-20T09:00:00"), refunded("15,410.75"), fixed = true)
        assertEquals(listOf(2166075L, 440000L, 500000L), listOf(typed.amount, typed.minDue, typed.paid))
        assertTrue(Ledger.upcoming(rows(refunded("15,410.75")), day("2026-12-29")).isEmpty())
    }

    @Test fun `a statement paid in full stays paid, whatever is outstanding after it`() {
        val whole = payment("21,660.75", "2026-12-20T09:00:00", " Total outstanding Rs 500.00")
        assertEquals(DueState.PAID, cardDue(statement(), whole).state)
        val nothing = icici("Statement for ICICI Bank Credit Card XX4321: total due Rs 0.00, minimum due Rs 0.00, pay by 05-01-27", "2026-12-18T09:00:00")
        assertTrue(Ledger.upcoming(rows(nothing), day("2026-12-29")).all { it.paid == 0L })
        val spend = icici("Rs 900.00 spent on ICICI Bank Credit Card XX4321 at CORNER STORE. Total outstanding Rs 22,560.75", "2026-12-19T09:00:00")
        // New spending is for the next statement.
        assertEquals(2166075L, cardDue(statement(), spend).amount)
        assertEquals(DueState.PAID, cardDue(statement(), spend, payment("21,660.75", "2026-12-20T09:00:00")).state)
    }

    @Test fun `a row with no ending is not folded into a card`() {
        val accounts = Ledger.banks(
            rows(
                icici("Rs 750.00 spent on ICICI Bank Credit Card XX4321 at CORNER STORE", "2026-12-20T09:00:00"),
                icici("Rs 300.00 spent on ICICI Bank Debit Card XX9988 at CORNER STORE", "2026-12-21T09:00:00"),
                icici("Rs 200.00 debited from your ICICI Bank account to Sunil", "2026-12-22T09:00:00"),
            ),
            day("2026-12-29"),
        ).single().accounts
        assertEquals(setOf("4321" to Instrument.CREDIT_CARD, "9988" to Instrument.DEBIT_CARD), accounts.filter { it.key.ending != null }.map { it.key.ending!! to it.instrument }.toSet())
        assertEquals(20000L, accounts.single { it.key.ending == null }.totals.single().out)
    }

    @Test fun `bookings with a date become trips`() {
        fun trip(body: String) = TripReader.read(input(body, "2026-04-25T19:00:00", "VM-SKYWNG-S", Category.OTHERS))
        val flight = trip("SkyWing booking confirmed! PNR QXZ7AB, BLR-DEL on 20-May-26, 06:15. Web check-in opens 48 hrs before.")!!
        assertEquals(TripKind.FLIGHT, flight.kind)
        assertEquals(day("2026-05-20"), flight.day)
        assertEquals(375, flight.minute)
        assertEquals("Flight BLR-DEL", flight.title)
        assertEquals(TripKind.TRAIN, trip("PNR 0000222333, Trn 00000, DOJ 17-May-26, MYS-SBC, CC, C1 14.")!!.kind)
        assertEquals(TripKind.BUS, trip("Your intercity bus seat L12 to Mangaluru is booked for 18-May-26, 10:45 PM.")!!.kind)
        assertNull(trip("Your flight ticket is booked. PNR QXZ7AB."))
        assertNull(trip("Flight booking PNR QXZ7AB on 20-May-26 is cancelled."))
    }

    @Test fun `codes, scams and chats are not money`() {
        assertNull(MoneyReader.read(input("123456 is your OTP for Rs.10", "2026-05-01T10:00:00", category = Category.OTP)))
        assertNull(MoneyReader.read(input("I paid Rs 500", "2026-05-01T10:00:00", "+919876543210", Category.PERSONAL)))
        assertNotNull(MoneyReader.read(input("Rs.500 debited from your linked account XX1234.", "2026-05-01T10:00:00")))
        assertEquals(Status.POSTED, MoneyReader.read(input("Rs.500 debited from A/c XX1234. Check your statement.", "2026-05-01T10:00:00"))!!.status)
    }

    @Test fun `hostile text is read quickly`() {
        val texts = listOf("Rs.1,".repeat(2000), "a/c xxxxxxxxxxxx ".repeat(600), "to to to ".repeat(1100), "payment received ".repeat(600), "1".repeat(10_000), "due 1/1 (".repeat(1100))
        texts.forEach { MoneyReader.read(input(it, "2026-05-01T10:00:00")) }
        texts.forEach {
            val started = System.nanoTime()
            MoneyReader.read(input(it, "2026-05-01T10:00:00"))
            TripReader.read(input("booking ticket $it", "2026-05-01T10:00:00", category = Category.OTHERS))
            val ms = (System.nanoTime() - started) / 1_000_000
            assertTrue("$ms ms for ${it.take(20)}", ms < 50)
        }
    }
}
