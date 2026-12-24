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

    /** Written without looking at any corpus: who has the thing, in which tense. */
    @Test fun factsAndTenses() = statuses(listOf(
        "Good morning! We'll be knocking on your door today with your order." to OUT_FOR_DELIVERY,
        "Aapka parcel aaj pahunchne wala hai, ghar par rahein." to OUT_FOR_DELIVERY,
        "Your shipment has left the Mumbai facility." to IN_TRANSIT,
        "We've handed your order over to Delhivery. Track with 77123456789." to SHIPPED,
        "Aapka order courier company ko de diya gaya hai." to SHIPPED,
        "Order MK-1234 is packed and will be shipped tomorrow." to PACKED,
        "Your order MK-1234 is confirmed. You will get a message once it is shipped." to ORDERED,
        "Your parcel was left with your neighbour at no. 12." to DELIVERED,
        "Your order has been delivered. If you did not receive it, tell us within 2 days." to DELIVERED,
        "Our agent visited but nobody was home. We will come again tomorrow." to FAILED,
        "Hum aapke ghar aaye the lekin koi nahi mila." to FAILED,
        "Aapka parcel aaj nahi aa payega, kal tak pahunchega." to DELAYED,
        "Your parcel is being held by customs until duty is paid." to HELD,
        "We had to cancel your order MK-1234 as the item is out of stock. Refund in 5 days." to CANCELLED,
        "As we could not deliver it, your parcel is on its way back to the sender." to RETURNING,
        "आपका पार्सल प्रेषक को लौटा दिया गया है।" to RETURNED,
        "Our executive will come tomorrow to collect your return item." to PICKUP_SCHEDULED,
        "You can now reschedule or change the address on our app." to null,
        "Your parcel will arrive on 28 Dec between 9 AM and 1 PM." to null,
        "Your cancellation request for MK-1234 has been processed." to CANCELLED,
        "आपके अनुरोध पर ऑर्डर MK-1234 निरस्त कर दिया गया है।" to CANCELLED,
        "Seller ne aapka order cancel kar diya. Paisa 5 din me wapas." to CANCELLED,
        "Order MK-1234 couldn't be fulfilled and has been called off." to CANCELLED,
        "Order MK-1234 mil gaya hai, taiyari shuru." to ORDERED,
        "शुक्रिया, आपका ऑर्डर हमें मिल गया है। 26 दिसंबर तक भेजेंगे।" to ORDERED,
        "Payment of Rs 899 received. Your order MK-1234 is confirmed." to ORDERED,
        "Aapka order book ho gaya, number MK-1234." to ORDERED,
        "Your order MK-1234 is ready and waiting for the courier." to PACKED,
        "Items in order MK-1234 have been packed and will be handed to the courier soon." to PACKED,
        "MK-1234 pack ho chuka, courier ka intezar hai." to PACKED,
        "ऑर्डर MK-1234 की पैकिंग पूरी हो गई है।" to PACKED,
        "Your parcel has been collected by DTDC from our store." to SHIPPED,
        "MK-1234 has been given to the courier. Expect it in 3 days." to SHIPPED,
        "Your order MK-1234 ko aaj dispatch kar diya gaya." to SHIPPED,
        "आपका सामान डाक से भेज दिया है।" to SHIPPED,
        "We posted your order this morning by first class mail." to SHIPPED,
        "Dispatch update: MK-1234 is now with Delhivery." to SHIPPED,
        "AWB 77123456789 scanned at Bhiwandi. Next stop: Pune." to IN_TRANSIT,
        "Shipment 77123456789: arrived at facility, NAGPUR." to IN_TRANSIT,
        "77123456789 abhi Kanpur hub par hai, kal aage jayega." to IN_TRANSIT,
        "शिपमेंट 77123456789 भोपाल हब से आगे बढ़ गया है।" to IN_TRANSIT,
        "Your shipment is now in your city, delivery expected tomorrow." to IN_TRANSIT,
        "Customs have cleared your parcel 77123456789 and it is moving again." to IN_TRANSIT,
        "Your driver Mike is 5 stops away." to OUT_FOR_DELIVERY,
        "77123456789 aaj delivery par hai, OTP taiyar rakhein." to OUT_FOR_DELIVERY,
        "Delivery today! Your parcel 77123456789 should arrive before 6 PM." to OUT_FOR_DELIVERY,
        "हमारा राइडर आपका पार्सल लेकर आ रहा है।" to OUT_FOR_DELIVERY,
        "आज आपका पार्सल मिलेगा, 77123456789." to OUT_FOR_DELIVERY,
        "Yesterday we missed you. Your parcel is out for delivery again." to OUT_FOR_DELIVERY,
        "Knock knock! Rider is at your gate." to OUT_FOR_DELIVERY,
        "Parcel 77123456789 aapko mil gaya hai. Feedback dein." to DELIVERED,
        "77123456789: delivery ho chuki hai." to DELIVERED,
        "Your order has reached you safely. Thank you." to DELIVERED,
        "Consignment 77123456789 received by consignee on 20/12." to DELIVERED,
        "पार्सल 77123456789 की डिलीवरी पूरी हुई।" to DELIVERED,
        "आपका सामान दरवाजे पर रख दिया गया है।" to DELIVERED,
        "Handed to reception: parcel 77123456789." to DELIVERED,
        "It's here! Your order MK-1234 was dropped at your door." to DELIVERED,
        "Your parcel was delivered after two attempts." to DELIVERED,
        "No one answered the door, so parcel 77123456789 is going back to our depot for today." to FAILED,
        "77123456789 deliver nahi kiya ja saka, ghar par koi nahi tha." to FAILED,
        "Delivery boy ko aapka address nahi mila." to FAILED,
        "आप घर पर नहीं थे, इसलिए 77123456789 नहीं दे सके।" to FAILED,
        "Delivery attempt for 77123456789 was unsuccessful, will retry on 21 Dec." to FAILED,
        "We came by with your parcel but could not hand it over." to FAILED,
        "Heavy fog: 77123456789 will be late by a day." to DELAYED,
        "We need more time with MK-1234. It will now ship on 28 Dec." to DELAYED,
        "77123456789 ki delivery ab 28 Dec ko hogi, deri ke liye maafi." to DELAYED,
        "Your parcel will not reach today as planned." to DELAYED,
        "आपके पार्सल में थोड़ी देरी होगी।" to DELAYED,
        "77123456789 cannot move until you upload your PAN." to HELD,
        "Your parcel is waiting for customs clearance." to HELD,
        "आपका पार्सल 77123456789 हब पर रोक दिया गया है क्योंकि पता अधूरा है।" to HELD,
        "Aapka order store par ready hai, aake le jaye." to READY_FOR_PICKUP,
        "Parcel 77123456789 is waiting for you at Shell Garage, High Street." to READY_FOR_PICKUP,
        "Locker 7 holds your parcel. Open it with your code by Sunday." to READY_FOR_PICKUP,
        "आपका पार्सल डाकघर में रखा है, पहचान पत्र लेकर आएं।" to READY_FOR_PICKUP,
        "77123456789 will be sent back to the seller after 3 failed attempts." to RETURNING,
        "3 bar koshish ki, ab parcel seller ke paas wapas ja raha hai." to RETURNING,
        "आपका पार्सल वापस भेजा जा रहा है।" to RETURNING,
        "77123456789 wapas seller tak pahunch gaya." to RETURNED,
        "Return of your shoes is booked, rider will pick up on 22 Dec." to PICKUP_SCHEDULED,
        "आपकी वापसी स्वीकार हो गई, 22 दिसंबर को सामान लेने आएंगे।" to PICKUP_SCHEDULED,
        "आपका रिटर्न पिकअप हो गया है।" to PICKED_UP,
        "Return collected. Thanks!" to PICKED_UP,
        "We've refunded Rs 899 for your returned shoes." to REFUNDED,
        "आपके रिटर्न का ₹899 रिफंड कर दिया गया है।" to REFUNDED,
        "Save our number to get updates about your parcel." to null,
        "Your slot for tomorrow is 9 to 11 AM." to null,
        "If your parcel is delayed, call us." to null,
        "Before we ship your order, please check your address." to null,
        "We hope to deliver your order by Friday." to null,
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
        assertEquals(listOf("1550220133"), ids("Your parcel 1550 2201 33 is here"))
        assertEquals(emptyList<String>(), ids("Your order 10 min late hoga, order 23 Dec tak"))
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

    @Test fun itemInBrackets() =
        assertEquals("Desk lamp", facts("Your BlueKart parcel SW123456 (Desk lamp) is out for delivery").item)

    @Test fun cashToKeepReady() {
        for (body in listOf("Pay Rs.349", "Pay Rs.349 to the rider", "Out for delivery, keep Rs 349 ready", "COD amount Rs 349")) {
            assertEquals(body, 34900L, facts(body).cash?.minor)
        }
        for (body in listOf("Pay Rs.349 online to recharge", "Get 10% off, pay Rs 349 and order now")) {
            assertEquals(body, null, facts(body).cash)
        }
    }
}
