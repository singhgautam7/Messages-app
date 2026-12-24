package com.grs.sms.delivery

import com.grs.sms.Category
import com.grs.sms.delivery.ParcelStatus.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RulesTest {
    private val shop = "VM-LUMORA-S"
    private val courier = "JD-SWFTEX-S"

    // What qualifies

    @Test fun mobileContactAndPromotionalSendersNeverMakeACard() {
        val body = "Your parcel AB123456789 is out for delivery"
        assertEquals(0, match(sms(body, "+91 90000 00001"), sms(body, shop, contact = true), sms(body, "VM-LUMORA-P")).size)
    }

    @Test fun otherCategoriesAreIgnored() {
        for (c in listOf(Category.OTHERS, Category.PERSONAL, Category.PROMOTIONAL, Category.GOVERNMENT, Category.OTP, Category.TRANSACTIONS)) {
            assertEquals(c.name, 0, match(sms("Order AB-12345 shipped", category = c)).size)
        }
    }

    // Which parcel

    @Test fun rule1SameTrackingIdAnySender() {
        val p = match(sms("Shipped, AWB AB123456789", shop), sms("AB123456789 delivered", courier, at(21))).single()
        assertEquals(LinkedBy.TRACKING, p.linkedBy)
        assertEquals(DELIVERED, p.status)
    }

    @Test fun rule2SameOrderIdAndShop() {
        val p = match(sms("Order AB-12345 confirmed"), sms("Order AB-12345 shipped", sent = at(21))).single()
        assertEquals(LinkedBy.ORDER, p.linkedBy)
    }

    @Test fun rule2DifferentTrackingMakesTwoParcelsOfOneOrder() {
        val got = match(sms("Order AB-12345 shipped, AWB AA111111111"), sms("Order AB-12345 shipped, AWB BB222222222", sent = at(21)))
        assertEquals(2, got.size)
        assertEquals(listOf(1), got[0].sameOrderAs)
        assertTrue(got.all { it.maybeSame.isEmpty() })
    }

    @Test fun rule3OneMessageWithBothIdsJoinsTwoCards() {
        val p = match(
            sms("Order AB-12345 confirmed", shop, at(18)),
            sms("Parcel AWB ZZ123456789 in transit", courier, at(19)),
            sms("Order AB-12345 is with us, AWB ZZ123456789", shop, at(20)),
        ).single()
        assertEquals(3, p.texts.size)
        assertEquals(LinkedBy.BOTH, p.linkedBy)
    }

    @Test fun rule4CourierNamesTheShop() {
        val p = match(sms("Your lamp has shipped", shop, at(18)), sms("Parcel ZZ123456789 from Lumora in transit", courier, at(19))).single()
        assertEquals(LinkedBy.NAMED, p.linkedBy)
    }

    @Test fun rule4NotAfterTenDays() {
        val got = match(sms("Your lamp has shipped", shop, at(8)), sms("Parcel ZZ123456789 from Lumora in transit", courier, at(19)))
        assertEquals(2, got.size)
    }

    @Test fun rule4AsksWhenOnlyTheShopNamesTheCourier() {
        val got = match(sms("Your lamp has shipped via SwiftEx", shop, at(18)), sms("Parcel ZZ123456789 in transit", courier, at(19)))
        assertEquals(listOf(listOf(1), listOf(0)), got.map { it.maybeSame })
    }

    @Test fun rule4NotFromAnotherCourier() {
        val got = match(
            sms("Your lamp has shipped via BlueKart", shop, at(18)), sms("Parcel ZZ123456789 from Lumora in transit", courier, at(19)),
        )
        assertEquals(2, got.size)
    }

    @Test fun rule5SeveralOpenNeedTheItem() {
        val a = sms("Order AB-11111 shipped", sent = at(18))
        val b = sms("Your lamp (AB-22222) has shipped", sent = at(19))
        assertEquals(listOf(1, 2), match(a, b, sms("Your lamp is out for delivery")).map { it.texts.size })
        val asks = match(a, b, sms("Your kettle is out for delivery"))
        assertEquals(listOf(0, 1), asks[2].maybeSame.sorted())
    }

    @Test fun rule5SameSenderOneOpenParcel() {
        val p = match(sms("Your hamper is shipped", sent = at(18)), sms("Your hamper is out for delivery", sent = at(19))).single()
        assertEquals(LinkedBy.SENDER, p.linkedBy)
    }

    @Test fun aHandoverToANameNeverClosesTheCard() {
        val p = match(
            sms("AWB AB123456789 is out for delivery", sent = at(18)), sms("AWB AB123456789 has been handed over to Suresh and will reach you today", sent = at(19)),
        ).single()
        assertEquals(OUT_FOR_DELIVERY, p.status)
    }

    @Test fun rule5ItemMustAgree() {
        assertEquals(2, match(sms("Your kettle has shipped", sent = at(18)), sms("Your blanket is out for delivery", sent = at(19))).size)
    }

    @Test fun rule5StatusMustBeAbleToFollow() {
        val got = match(sms("Your order is out for delivery", sent = at(18)), sms("Your order is packed", sent = at(19)))
        assertEquals(2, got.size)
    }

    @Test fun rule6MoreThanOneFitsAsks() {
        val got = match(
            sms("Order AB-11111 shipped", sent = at(18)), sms("Order AB-22222 shipped", sent = at(19)),
            sms("Your order is out for delivery", sent = at(20)),
        )
        assertEquals(3, got.size)
        assertEquals(listOf(0, 1), got[2].maybeSame.sorted())
        assertEquals(listOf(2), got[0].maybeSame)
    }

    @Test fun rule7OtherwiseNewCard() {
        val got = match(sms("Order AB-11111 shipped"), sms("Order AB-22222 shipped", sent = at(21)))
        assertEquals(2, got.size)
        assertTrue(got.all { it.linkedBy == LinkedBy.NONE && it.maybeSame.isEmpty() })
    }

    // Safety

    @Test fun safetyDifferentTrackingIdsNeverMergeOrAsk() {
        val got = match(sms("Your lamp AWB AA111111111 shipped"), sms("Your lamp AWB BB222222222 delivered", sent = at(21)))
        assertEquals(2, got.size)
        assertTrue(got.all { it.maybeSame.isEmpty() })
    }

    @Test fun safetyShortDigitsOnlyWithinOneShopOrCourier() {
        assertEquals(2, match(sms("AWB 123456 shipped", shop), sms("AWB 123456 delivered", courier, at(21))).size)
        assertEquals(1, match(sms("AWB 123456 shipped", shop), sms("AWB 123456 delivered", shop, at(21))).size)
    }

    @Test fun safetyShortNumberThatStartsAgainIsNew() {
        val got = match(sms("Order #42 delivered", sent = at(18)), sms("Order #42 confirmed", sent = at(20)))
        assertEquals(listOf(DELIVERED, ORDERED), got.map { it.status })
    }

    @Test fun safetyIdAfter45QuietDaysIsNew() {
        val got = match(sms("AWB AB123456789 shipped", sent = at(1, month = 10)), sms("AWB AB123456789 shipped", sent = at(20)))
        assertEquals(2, got.size)
    }

    @Test fun safetyReturnPointsToAnOrderFromTheLast120Days() {
        val ret = sms("Return pickup scheduled for order AB-12345", sent = at(20))
        val near = match(sms("Order AB-12345 delivered", sent = at(1, month = 9)), ret)
        assertEquals(0, near[1].returnOf)
        val far = match(sms("Order AB-12345 delivered", sent = at(1, month = 7)), ret)
        assertNull(far[1].returnOf)
    }

    @Test fun safetySameMessageTwiceIsOneStep() {
        val body = "AWB AB123456789 is out for delivery"
        val p = match(sms(body, courier), sms(body, courier)).single()
        assertEquals(1, p.steps.size)
        assertEquals(2, p.steps[0].texts.size)
    }

    @Test fun safetySameStatusFromTwoSendersIsOneStep() {
        val p = match(sms("AWB AB123456789 delivered", courier), sms("Delivered. AWB AB123456789", shop, at(20, 11))).single()
        assertEquals(1, p.steps.size)
        assertEquals(2, p.steps[0].texts.size)
    }

    // Status

    private fun status(first: String, second: String, gapMinutes: Int = 120) =
        match(sms("AB123456789 $first"), sms("AB123456789 $second", sent = at(20) + gapMinutes * 60_000L)).single().status

    @Test fun statusNewestDecidesAndWithin30MinutesTheFurtherStep() {
        assertEquals(IN_TRANSIT, status("out for delivery", "in transit"))
        assertEquals(OUT_FOR_DELIVERY, status("out for delivery", "in transit", 20))
    }

    @Test fun statusFailedCanGoOutAgainAndOnlyAReturnChangesDelivered() {
        assertEquals(OUT_FOR_DELIVERY, status("delivery failed", "out for delivery"))
        assertEquals(DELIVERED, status("delivered", "out for delivery"))
        assertEquals(RETURNING, status("delivered", "is being returned"))
    }

    @Test fun statusTimeIsThatOfItsMessage() {
        val p = match(sms("AB123456789 delivered", sent = at(20, 9)), sms("AB123456789: rate us", sent = at(21))).single()
        assertEquals(at(20, 9), p.statusMs)
    }

    // Codes and refunds

    @Test fun codeShowsUntilTheCardCloses() {
        val ofd = sms("AWB AB123456789 out for delivery", courier, at(23, 8))
        val code = sms("4821 is your delivery code for AB123456789", courier, at(23, 9), Category.OTP)
        assertEquals("4821", match(ofd, code).single().code)
        assertNull(match(ofd, code, sms("AB123456789 delivered", courier, at(23, 10)), now = at(25)).single().code)
    }

    @Test fun codeWithTwoCandidatesJoinsNeither() {
        val got = match(
            sms("Order AB-11111 out for delivery"), sms("Order AB-22222 out for delivery"),
            sms("Use 4821 for your Lumora delivery", category = Category.OTP),
        )
        assertEquals(listOf(1, 1), got.map { it.texts.size })
    }

    @Test fun codeArrivingBeforeTheParcelTextStillJoins() {
        val code = sms("4821 is your delivery code for AB123456789", courier, at(23, 8), Category.OTP)
        assertEquals("4821", match(code, sms("AB123456789 out for delivery", courier, at(23, 9))).single().code)
    }

    @Test fun refundTextMarksTheReturnCardByOrderId() {
        val got = match(
            sms("Order AB-12345 delivered", sent = at(10)),
            sms("Return pickup scheduled for AB-12345", sent = at(12)),
            sms("Rs 500 refunded for order AB-12345", "VM-KOSHBK-S", at(20), Category.TRANSACTIONS),
        )
        assertEquals(listOf(DELIVERED, REFUNDED), got.map { it.status })
    }

    @Test fun refundWithNoReturnCardChangesNothing() {
        val p = match(sms("Order AB-12345 delivered"), sms("Rs 5 refunded for AB-12345", "VM-KOSHBK-S", category = Category.TRANSACTIONS)).single()
        assertEquals(1, p.texts.size)
    }

    // Closing

    private fun state(body: String, sent: Long, now: Long) = match(sms(body, sent = sent), now = now).single().state

    @Test fun closingAtEndOfDayOrAtOnce() {
        val text = sms("AB123456789 delivered", sent = at(20, 9))
        assertEquals(CardState.OPEN, match(text, now = at(20, 23)).single().state)
        assertEquals(CardState.CLOSED, match(text, now = at(21, 0, 1)).single().state)
        assertEquals(CardState.CLOSED, ParcelMatcher.match(listOf(text), emptyList(), at(20, 10), closeAtOnce = true).single().state)
    }

    @Test fun closingAskingTwoDaysAfterTheDateOrSevenQuietDaysThenHistory() {
        assertEquals(CardState.OPEN, state("AB123456789 shipped, due 20 Dec", at(18), at(21)))
        assertEquals(CardState.ASKING, state("AB123456789 shipped, due 20 Dec", at(18), at(22)))
        assertEquals(CardState.OPEN, state("AB123456789 shipped", at(16), at(22)))
        assertEquals(CardState.ASKING, state("AB123456789 shipped", at(16), at(23)))
        assertEquals(CardState.HISTORY, state("AB123456789 shipped", at(1), at(23)))
    }

    @Test fun closingFoodClosesAfterItsHoursAndNeverAsks() {
        val text = sms("Your pizza is out for delivery", sent = at(20, 12))
        assertEquals(CardState.OPEN, match(text, now = at(20, 15)).single().state)
        assertEquals(CardState.CLOSED, match(text, now = at(20, 16)).single().state)
        assertEquals(CardState.OPEN, ParcelMatcher.match(listOf(text), emptyList(), at(20, 16), foodHours = 6).single().state)
    }

    // Overrides

    @Test fun overrideSeparateWinsAndSurvivesMoreTexts() {
        val a = sms("AWB AB123456789 shipped", sent = at(18))
        val b = sms("AWB AB123456789 in transit", sent = at(19))
        val c = sms("AWB AB123456789 delivered", sent = at(20))
        val got = match(a, b, c, overrides = listOf(Override.Separate(b.id, a.id)))
        assertEquals(2, got.size)
        assertTrue(got.none { a.id in it.texts && b.id in it.texts })
    }

    @Test fun overrideSameWinsAndSurvivesMoreTexts() {
        val a = sms("AWB AA111111111 shipped", sent = at(18))
        val b = sms("AWB BB222222222 shipped", sent = at(19))
        val c = sms("AWB BB222222222 delivered", sent = at(20))
        val p = match(a, b, c, overrides = listOf(Override.Same(b.id, a.id))).single()
        assertEquals(3, p.texts.size)
        assertEquals(LinkedBy.USER, p.linkedBy)
    }

    @Test fun overrideClosedKeepsLaterTextsQuietUntilFailedOrHeld() {
        val a = sms("AB123456789 shipped", sent = at(18))
        val closed = listOf(Override.Closed(a.id, at(19)))
        val later = sms("AB123456789 out for delivery", sent = at(20))
        assertEquals(CardState.CLOSED, match(a, later, overrides = closed).single().state)
        for (words in listOf("delivery failed", "is on hold")) {
            assertEquals(CardState.OPEN, match(a, sms("AB123456789 $words", sent = at(21)), overrides = closed).single().state)
        }
    }

    @Test fun overrideNotYetAsksAgainAfterThreeDays() {
        val a = sms("AB123456789 shipped", sent = at(10))
        val no = listOf(Override.NotYet(a.id, at(18)))
        assertEquals(CardState.OPEN, match(a, now = at(20), overrides = no).single().state)
        assertEquals(CardState.ASKING, match(a, now = at(21, 11), overrides = no).single().state)
    }
}
