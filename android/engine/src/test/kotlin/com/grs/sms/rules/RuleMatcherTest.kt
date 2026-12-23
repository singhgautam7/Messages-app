package com.grs.sms.rules

import com.grs.sms.Category
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RuleMatcherTest {
    private fun facts(
        senders: Set<String> = setOf("VMHDFCBK", "HDFCBK"), chip: Category = Category.TRANSACTIONS, body: String = "Rs.12,480 debited at Café Zoë",
        amount: Long? = 1_248_000, currency: String? = "INR", sim: Int = 1, minute: Int = 600, isContact: Boolean = false, isOtp: Boolean = false,
    ) = RuleFacts(senders, chip, body, amount, currency, sim, minute, isContact, isOtp)

    private fun yes(rule: Rule, facts: RuleFacts = facts()) = assertTrue(RuleMatcher.matches(rule, facts))
    private fun no(rule: Rule, facts: RuleFacts = facts()) = assertFalse(RuleMatcher.matches(rule, facts))

    @Test fun conditions() {
        yes(Rule(sender = "HDFCBK", chip = Category.TRANSACTIONS, amountAbove = 1_000_000, sim = 1))
        no(Rule(sender = "ICICIB"))
        no(Rule(chip = Category.OTP))
        no(Rule(sim = 2))
        no(Rule(on = false))
        yes(Rule(text = "cafe zoe"))
        yes(Rule(text = "CAFÉ"))
        no(Rule(text = "c.fe"))
        // Hindi vowel signs are not accents.
        no(Rule(text = "कल"), facts(body = "काला"))
    }

    @Test fun amountAndCurrency() {
        yes(Rule(amountAbove = 1_247_999))
        no(Rule(amountAbove = 1_248_000))
        no(Rule(amountAbove = 1), facts(amount = null))
        no(Rule(amountAbove = 1), facts(currency = "USD"))
    }

    @Test fun timeAcrossMidnight() {
        val night = Rule(from = 23 * 60, to = 7 * 60)
        for ((minute, want) in listOf(1379 to false, 1380 to true, 0 to true, 419 to true, 420 to false)) {
            assertEquals("$minute", want, RuleMatcher.matches(night, facts(minute = minute)))
        }
        yes(Rule(from = 600, to = 601))
        no(Rule(from = 599, to = 600))
    }

    @Test fun exceptions() {
        no(Rule(exceptContacts = true), facts(isContact = true))
        no(Rule(keepCodes = true))
        no(Rule(keepCodes = true), facts(chip = Category.PERSONAL, isOtp = true))
        yes(Rule(keepCodes = true), facts(chip = Category.PERSONAL))
    }

    @Test fun theFirstMatchWins() {
        val rules = listOf(Rule(1, chip = Category.OTP, style = Style.NONE), Rule(2, style = Style.LOUD, note = " "), Rule(3, style = Style.SILENT))
        assertEquals(Outcome(2, Style.LOUD, null, true, null), RuleMatcher.first(rules, facts()))
        assertNull(RuleMatcher.first(emptyList(), facts()))
    }

    @Test fun whichRulesCouldSilenceCodes() {
        assertTrue(RuleMatcher.silencesCodes(Rule(text = "sale", style = Style.NONE)))
        assertTrue(RuleMatcher.silencesCodes(Rule(chip = Category.TRANSACTIONS, style = Style.SILENT)))
        assertFalse(RuleMatcher.silencesCodes(Rule(style = Style.NONE, keepCodes = true)))
        assertFalse(RuleMatcher.silencesCodes(Rule(chip = Category.DELIVERY, style = Style.SILENT)))
        assertFalse(RuleMatcher.silencesCodes(Rule(sender = "+919800000001", style = Style.NONE)))
        assertFalse(RuleMatcher.silencesCodes(Rule(style = Style.LOUD)))
    }

    /** specs/notifications.md, Order: each pair of the four steps. */
    @Test fun theFourSteps() {
        class Case(val blocked: Boolean, val style: Style?, val muted: Boolean, val on: Boolean, val announce: Boolean)
        val table = listOf(
            Case(false, null, false, true, true),
            Case(true, null, false, true, false),
            Case(true, Style.LOUD, false, true, false),
            Case(true, Style.FULL_SCREEN, true, false, false),
            Case(false, Style.NONE, false, true, false),
            Case(false, Style.LOUD, true, true, true),
            Case(false, Style.LOUD, false, false, true),
            Case(false, Style.FULL_SCREEN, true, false, true),
            Case(false, Style.NORMAL, false, true, true),
            Case(false, Style.NORMAL, true, true, false),
            Case(false, Style.SILENT, false, false, false),
            Case(false, null, true, true, false),
            Case(false, null, false, false, false),
            Case(false, null, true, false, false),
        )
        for ((i, c) in table.withIndex()) {
            val rule = c.style?.let { Outcome(1, it, null, true, null) }
            assertEquals("row $i", c.announce, Decision.of(c.blocked, rule, c.muted, c.on).announce)
        }
    }
}
