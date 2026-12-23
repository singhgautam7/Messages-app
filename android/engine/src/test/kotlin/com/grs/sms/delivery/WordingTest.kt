package com.grs.sms.delivery

import com.grs.sms.delivery.ParcelStatus.*
import org.junit.Assert.assertEquals
import org.junit.Test

/** Wording families the design set lacks, each with negatives. Every text is sent on 20 Dec 2026 at 10:00. */
class WordingTest {
    private fun facts(body: String) = extract(sms(body), emptySet())

    private fun statuses(cases: List<Pair<String, ParcelStatus?>>) {
        val misses = cases.mapNotNull { (body, want) ->
            val got = facts(body).status
            if (got == want) null else "want $want got $got: $body"
        }
        assertEquals("${misses.size} of ${cases.size}", "", misses.joinToString("\n"))
    }

    @Test fun delivered() = statuses(listOf(
        "Ur pkg AB123456789 has been DELIVERED." to DELIVERED,
        "Shipment successfully delivered to you." to DELIVERED,
        "Delivery done for order OD-55512." to DELIVERED,
        "Your parcel was handed over to the security guard." to DELIVERED,
        "Aapka parcel deliver kar diya gaya hai." to DELIVERED,
        "आपका पार्सल डिलीवर कर दिया गया है।" to DELIVERED,
        "आपका सामान सौंप दिया गया।" to DELIVERED,
        "Package delivered by our agent at 4 PM." to DELIVERED,
        "OrderID:ZR999 Delivered.Rate us" to DELIVERED,
        "Your order will be delivered tomorrow." to null,
        "To be delivered by Friday." to null,
        "Delivered by 8 PM today, or your money back." to OUT_FOR_DELIVERY,
        "Not delivered? Call us." to null,
        "If delivered to the wrong person, write to us." to null,
        "Once delivered, you cannot return it." to null,
        "Your parcel has not yet been delivered." to null,
        "Pahunch jayega 23/12 tak." to null,
    ))

    @Test fun failed() = statuses(listOf(
        "We were unable to deliver your parcel." to FAILED,
        "Delivery unsuccessful for AWB 12345678901." to FAILED,
        "Courier couldn't deliver: address incomplete." to FAILED,
        "Parcel deliver nahi hua, address galat hai." to FAILED,
        "आपका पार्सल डिलीवर नहीं हो सका।" to FAILED,
        "We missed you! Your package is back at our office." to FAILED,
        "If we are unable to deliver, we will call you." to null,
        "Delivery failed earlier, now out for delivery again." to OUT_FOR_DELIVERY,
    ))

    @Test fun moving() = statuses(listOf(
        "Pkg OFD." to OUT_FOR_DELIVERY,
        "Out 4 delivery: order ZR1234." to OUT_FOR_DELIVERY,
        "Your rider is 3 stops away." to OUT_FOR_DELIVERY,
        "डिलीवरी के लिए निकल गया है।" to OUT_FOR_DELIVERY,
        "YOUR PARCEL IS ARRIVING TODAY." to OUT_FOR_DELIVERY,
        "Shipment reached Delhi sorting facility." to IN_TRANSIT,
        "Your parcel is in-transit." to IN_TRANSIT,
        "Parcel Jaipur hub pahunch gaya." to IN_TRANSIT,
        "Your order has been dispatched." to SHIPPED,
        "Order despatched via Speed Post." to SHIPPED,
        "आपका ऑर्डर रवाना कर दिया गया है।" to SHIPPED,
        "Order shipped! It will be out for delivery soon." to SHIPPED,
        "Your order will be shipped shortly. Order placed." to ORDERED,
        "We have packed your order." to PACKED,
        "Order ready to ship." to PACKED,
        "Thank you for shopping! Order 5566 received." to ORDERED,
    ))

    @Test fun asideAndEnds() = statuses(listOf(
        "Shipment is on hold due to incomplete KYC." to HELD,
        "Parcel stuck at customs." to HELD,
        "आपका पार्सल रोका गया है।" to HELD,
        "Your order is running late." to DELAYED,
        "Delivery rescheduled to 26 Dec." to DELAYED,
        "डिलीवरी में विलंब है।" to DELAYED,
        "We are not liable for delays." to null,
        "Your order is cancelled as requested." to CANCELLED,
        "आपका ऑर्डर रद्द कर दिया गया है।" to CANCELLED,
        "You can cancel your order from the app." to null,
        "If cancelled, refunds take 7 days." to null,
        "Your parcel is being returned to the sender." to RETURNING,
        "RTO initiated for AWB 99887766554." to RETURNING,
        "Shipment returned to seller." to RETURNED,
        "Your package is ready for pickup at the counter." to READY_FOR_PICKUP,
        "Parcel awaiting collection, carry ID." to READY_FOR_PICKUP,
        "लॉकर में रखा है आपका पार्सल।" to READY_FOR_PICKUP,
        "Return pickup scheduled for 24 Dec." to PICKUP_SCHEDULED,
        "Your return has been picked up." to PICKED_UP,
        "Refund of Rs 500 processed for your returned item." to REFUNDED,
        "Return window closes in 7 days." to null,
    ))

    @Test fun theStatedFactWinsOverAdverts() = statuses(listOf(
        "Flat 50% off! Your order ZR1 has been shipped." to SHIPPED,
        "Delivered: your lamp. Next order ships free." to DELIVERED,
        "Sale live now. Order now and get it delivered tomorrow." to null,
    ))

    @Test fun moreWordings() = statuses(listOf(
        "आपका ऑर्डर आज डिलीवर होगा।" to OUT_FOR_DELIVERY,
        "आपका पार्सल आपके शहर पहुंच गया है।" to IN_TRANSIT,
        "आपका पार्सल पहुंच गया है।" to DELIVERED,
        "Courier partner has picked up your shipment." to SHIPPED,
        "Your consignment EK123456789IN is booked at Pune." to SHIPPED,
        "Your parcel has arrived at your nearest post office." to IN_TRANSIT,
        "Delivery attempted. Customer not available." to FAILED,
        "Order delivered? Rate your experience." to null,
    ))

    @Test fun dates() {
        val cases = listOf(
            "Expected by December 24" to date(24),
            "ETA 24-Dec-2026" to date(24),
            "Arriving on 24.12" to date(24),
            "Delivery by 2 Jan" to date(2, 1, 2027),
            "24 दिसम्बर तक पहुँचेगा" to date(24),
            "२४ दिसंबर तक" to date(24),
            "Reaching you by the 28th" to date(28),
            "Arriving tomorrow" to date(21),
            "Kal tak aa jayega" to date(21),
            "Shipped, arriving Thursday" to date(24),
            "आज मिलेगा" to date(20),
            "Shipped. Return within 10 days" to null,
            "Refund in 5-7 din" to null,
            "निकल गया, ट्रैकिंग 12" to null,
            "Delivered on 20 Dec" to null,
        )
        for ((body, want) in cases) assertEquals(body, want, facts(body).expectedDay)
    }

    @Test fun ids() {
        fun ids(body: String) = facts(body).ids.map { it.value }
        assertEquals(listOf("12345678901"), ids("AWB No. 12345678901 shipped"))
        assertEquals(listOf("40412345671234567"), ids("Order ID: 404-1234567-1234567"))
        assertEquals(listOf("SX123456789IN"), ids("AWBSX123456789IN is OFD"))
        assertEquals(listOf("AB1234567"), ids("tracking number: ab1234567"))
        assertEquals(listOf("SX999999999"), ids("Track https://x.example/t?awb=SX999999999"))
        assertEquals(emptyList<String>(), ids("Pay Rs 1500 to a/c XX4410 before 20:30, 750W, 30% off, call 18001234"))
        assertEquals(emptyList<String>(), ids("Your OTP 4821 for flight NV-204"))
    }

    @Test fun cash() {
        fun cash(body: String) = facts(body).cash?.let { it.minor to it.currency }
        assertEquals(124900L to "INR", cash("COD: Rs.1,249"))
        assertEquals(43000L to "INR", cash("कृपया ₹430 नकद तैयार रखें"))
        assertEquals(1250L to "GBP", cash("£12.50 payable on delivery"))
        assertEquals(null, cash("Prepaid order, COD Rs 0"))
        assertEquals(null, cash("Refund of Rs 200 to your cash wallet"))
        assertEquals(null, cash("Your order of Rs 999 is shipped"))
    }

    @Test fun codes() {
        fun code(body: String) = extract(sms(body, category = com.grs.sms.Category.OTP), emptySet()).code
        assertEquals("4821", code("OTP for your delivery is 4821"))
        assertEquals("4821", code("4821 is the PIN to collect your parcel"))
        assertEquals("66120", code("Collection code for AB1234567: 66120"))
    }

    @Test fun namesCompareWithoutCaseSpacesAndEndings() {
        assertEquals(nameKey("Blue Kart Express"), nameKey("BLUEKART"))
        assertEquals(nameKey("Zip-Haul Logistics"), nameKey("ziphaul courier"))
        assertEquals(true, abbreviates("swftex", "swiftex"))
        assertEquals(false, abbreviates("lumora", "zarika"))
        assertEquals(false, abbreviates("ab", "amberbooks"))
    }
}
