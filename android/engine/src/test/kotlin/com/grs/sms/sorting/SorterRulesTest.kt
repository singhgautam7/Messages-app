package com.grs.sms.sorting

import com.grs.sms.Category
import com.grs.sms.Category.DELIVERY
import com.grs.sms.Category.GOVERNMENT
import com.grs.sms.Category.OTHERS
import com.grs.sms.Category.OTP
import com.grs.sms.Category.PERSONAL
import com.grs.sms.Category.PROMOTIONAL
import com.grs.sms.Category.TRANSACTIONS
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SorterRulesTest {
    private val number = "+919000000101"
    private val bank = "VM-HDFCBK-S"
    private val shop = "VM-SHOPPE-S"
    private val june2025 = 1_748_716_200_000L

    private fun sort(
        address: String, body: String, country: String = "IN", incoming: Boolean = true, dateMs: Long = june2025,
    ) = Sorter.sort(SortInput(address, body, incoming, dateMs, country))

    private fun check(rule: Int, category: Category, got: Sorted) {
        assertEquals(category, got.category)
        assertEquals(rule, got.rule)
    }

    @Test fun userAndContactComeFirst() {
        val otp = "123456 is your OTP"
        check(2, TRANSACTIONS, Sorter.sort(SortInput(shop, otp, true, 0, "IN", isContact = true, correction = TRANSACTIONS, senderRule = OTHERS)))
        check(3, OTHERS, Sorter.sort(SortInput(shop, otp, true, 0, "IN", isContact = true, senderRule = OTHERS)))
        val contact = Sorter.sort(SortInput(number, "$otp http://x.test/kyc today", true, 0, "IN", isContact = true))
        check(4, PERSONAL, contact)
        assertTrue(contact.isOtp)
        assertFalse(contact.scam)
    }

    @Test fun blockedKeepsItsCategory() =
        check(5, OTP, Sorter.sort(SortInput(shop, "123456 is your OTP", true, 0, "IN", blocked = true)))

    @Test fun flagsAreReadBeforeCorrections() {
        val got = Sorter.sort(SortInput(number, "OTP 123456. Verify now http://x.test", true, 0, "IN", correction = PERSONAL))
        assertTrue(got.isOtp)
        assertTrue(got.scam)
    }

    @Test fun sentMessages() {
        check(7, PERSONAL, sort(number, "OTP is 123456", incoming = false))
        check(7, PERSONAL, Sorter.sort(SortInput(shop, "hi", false, 0, "IN", isGroup = true)))
        check(12, OTP, Sorter.sort(SortInput("57575", "STOP", false, 0, "IN", chatCategory = OTP)))
        check(12, OTHERS, sort("57575", "STOP", incoming = false))
        assertFalse(sort(number, "pay now http://x.test/refund", incoming = false).scam)
    }

    @Test fun otp() {
        assertEquals("318642", Otp.code("ChatOwl code: 318-642. Don't share it."))
        assertEquals("2046", Otp.code("use 2046 to log in"))
        assertEquals("4471", Otp.code("आपका ओटीपी 4471 है"))
        assertEquals("664201", Otp.code("OTP for Rs.2,499.00 on card XX9034 is 664201. Valid 10 min."))
        for (body in listOf(
            "Never share your OTP with anyone", "Never share your OTP. Call 1800 0000 0000", "Use code SAVENOW",
            "OTP sent on 12-12-2026", "code for Rs.2000", "code, card ending 9034", "code A/c XX3307", "code SR0000456",
            "code 123456789", "code 3.1415", "1234 is the pin", "codes 1234",
            "1234 " + "x".repeat(90) + " otp",
        )) assertFalse(body, Otp.isOtp(body))
        assertTrue(Otp.isOtp("1234 " + "x".repeat(88) + " otp"))
    }

    @Test fun government() {
        for (a in listOf("AX-INPOST-G", "ax-inpost-g", "AX-INPOST-S", "AXINPOSTG", "AXINPOSTT", "VM-ANYONE-G")) {
            check(6, GOVERNMENT, sort(a, "hello"))
        }
        check(6, GOVERNMENT, sort("AX-INPOST", "hello", dateMs = june2025 - 1))
        check(6, GOVERNMENT, sort("AXINPOST", "hello", dateMs = june2025 - 1))
        for (a in listOf("AX-INPOST-P", "AX-GOVTIN-S", "INPOST-G", "AX-INP0ST-S", "АX-INPOST-G", "57575", "AX-INPOST", "AXINPOST")) {
            assertTrue(a, sort(a, "Government of India").category != GOVERNMENT)
        }
        check(6, GOVERNMENT, sort("gov.sg", "hi", "SG"))
        check(6, GOVERNMENT, sort("91040", "hi", "US"))
        for ((a, c) in listOf("gov-sg" to "SG", "G0V.SG" to "SG", "gov.sg" to "US", "HMRC" to "", "AX-INPOST-G" to "GB")) {
            assertTrue(a, sort(a, "hi", c).category != GOVERNMENT)
        }
    }

    @Test fun ordinaryNumbers() {
        check(7, PERSONAL, sort(number, "Rs.500 debited from your account XX1234"))
        check(7, PERSONAL, sort("friend@example.com", "lunch?"))
        check(7, OTHERS, sort(number, "Your KYC expires, see bit.example/x"))
        check(7, OTHERS, sort(number, "Refund stuck. Call 90000 00101 today"))
        check(7, PERSONAL, sort(number, "Call me on 90000 00101"))
        check(7, PERSONAL, sort(number, "see http://x.test/photos"))
        check(7, PERSONAL, Sorter.sort(SortInput(number, "KYC http://x.test", true, 0, "IN", notScam = true)))
    }

    @Test fun businessScamCheck() {
        assertTrue(sort("VM-KYCUPD", "Verify at http://x.test").scam)
        assertFalse(sort(bank, "Verify at http://x.test").scam)
        assertFalse(sort("VM-ANYONE-G", "Verify at http://x.test").scam)
        assertFalse(sort("VM-KYCUPD", "Act today http://x.test").scam)
    }

    @Test fun promotionalHeaders() {
        check(8, PROMOTIONAL, sort("VM-SHOPPE-P", "Your order has shipped"))
        check(8, PROMOTIONAL, sort("VMSHOPPEP", "hello"))
        check(8, PROMOTIONAL, sort("651234", "hello"))
        check(12, OTHERS, sort("651234", "hello", "US"))
        check(12, OTHERS, sort("57575", "hello"))
    }

    @Test fun transactions() {
        check(9, TRANSACTIONS, sort("VM-NEWBNK-S", "Rs.10 debited from A/c XX1234"))
        check(9, TRANSACTIONS, sort(bank, "A/cX6650 debited by 18.0 trf to BMTC"))
        check(9, TRANSACTIONS, sort(bank, "Rs 50 credited to your wallet. Offer inside"))
        for (body in listOf(
            "Invoice Rs.999 generated", "Plan of Rs.299 activated", "Rs.5,000 is ready to be credited to your A/c XX4821",
            "Rs 1,000 credited* to your card *On spends of Rs 5,000", "Rs 1,000 credited limit unlocked on your card", "Money debited from A/c XX1234",
        )) assertTrue(body, sort(bank, body).category != TRANSACTIONS)
        check(12, OTHERS, sort(bank, "Cashback is on us. T&C apply"))
        check(11, PROMOTIONAL, sort(shop, "Use code EATWELL"))
    }

    @Test fun deliveries() {
        for (body in listOf(
            "Your order is out for delivery", "Your parcel is held at the depot", "Delivery failed, we will retry",
            "Your HDFC Bank Debit Card has been dispatched by courier. Tracking no 1234567890",
            "आपका पार्सल रास्ते में है", "Aapka order deliver ho gaya", "Return pickup scheduled for tomorrow",
            "Order OD00012345 shipped. Sale ends tonight",
        )) check(10, DELIVERY, sort(shop, body))
        for (body in listOf(
            "Flight SW 000 is delayed", "Your cab is arriving", "The meeting will be held on Sunday",
            "Get free delivery, order now", "Big sale, everything shipped fast", "Delivery in 2-3 days",
        )) assertTrue(body, sort(shop, body).category != DELIVERY)
        assertFalse(Delivery.looksLikeDelivery("Parcel delivered", number, "IN"))
        assertFalse(Delivery.looksLikeDelivery("Parcel delivered", "VM-SHOPPE-P", "IN"))
        check(5, OTP, sort(shop, "OTP 4471 for your parcel out for delivery"))
        check(9, TRANSACTIONS, sort(bank, "Rs.99 debited from A/c XX1234 for order delivered"))
    }

    @Test fun headers() {
        fun parts(a: String, c: String = "IN") = Senders.header(a, c).let { Triple(it.route, it.name, it.suffix) }
        assertEquals(Triple("VM", "HDFCBK", 'S'), parts("VM-HDFCBK-S"))
        assertEquals(Triple("VM", "HDFCBK", 'S'), parts("VMHDFCBKS"))
        assertEquals(Triple("VM", "KYCUPD", null), parts("VM-KYCUPD"))
        assertEquals(Triple(null, "SBIPSG", null), parts("SBIPSG"))
        assertEquals(Triple(null, "VMHDFCBKS", null), parts("VMHDFCBKS", "GB"))
        assertEquals(Triple(null, "Evri-Post", null), parts("Evri-Post", "GB"))
    }

    @Test fun typesAndKeys() {
        assertEquals(Senders.Type.NUMBER, Senders.type("+4477009"))
        assertEquals(Senders.Type.NUMBER, Senders.type("900000000"))
        assertEquals(Senders.Type.NUMBER, Senders.type("a@b.test"))
        assertEquals(Senders.Type.SHORT_CODE, Senders.type("57575"))
        assertEquals(Senders.Type.LETTERS, Senders.type("POLICE 999"))
        assertEquals("VMHDFCBKS", Senders.key("vm-HDFCBK-s", null))
        assertEquals("+919000000101", Senders.key("090000 00101", "+919000000101"))
        assertEquals("+919000000101", Senders.key("+91 90000-00101", null))
        assertEquals("57575", Senders.key("57575", null))
        assertEquals("a@b.test", Senders.key("A@B.test", null))
    }

    @Test fun banks() {
        assertEquals("HDFC Bank", Banks.name("HDFCBK", "IN"))
        assertEquals("DBS", Banks.name("DBS", "SG"))
        assertNull(Banks.name("HDFCBKX", "IN"))
        assertNull(Banks.name("DBS", "IN"))
    }
}
