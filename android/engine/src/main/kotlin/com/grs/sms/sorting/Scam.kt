package com.grs.sms.sorting

import com.grs.sms.sorting.Idea.*

/** 05 section 8. A hit only warns. The caller leaves out saved contacts, sent messages and "not a scam" senders. */
internal object Scam {
    // Businesses mention fees, rewards and prizes all day, so only account threats and wins count for them.
    private val BUSINESS_LURE = words(
        "\\b(?:kyc|pan|verify|reactivate|blocked|suspended|disconnect(?:ed|ion)?|lottery|prize|won(?!['’]))\\b",
    )
    private val SECRET = words("\\b(?:share|send|reply|tell|forward)\\b.{0,30}?\\b(?:otp|cvv|pin|pan|aadhaar|password|code)\\b")

    fun hit(facts: Facts, address: String, country: String, dateMs: Long): Boolean {
        if (Senders.type(address) == Senders.Type.NUMBER) {
            val bait = facts.any(LURE, THREAT)
            // A stranger's number is how people talk, so beside one a threat has to come from "somebody official".
            return when {
                facts.link -> bait || (facts.has(INSTITUTION) && facts.any(ASK, HURRY))
                facts.phone -> facts.has(LURE) || (facts.has(THREAT) && facts.any(INSTITUTION, HURRY)) ||
                    (facts.has(INSTITUTION) && facts.any(MOVE, DONE) && facts.has(ASK) && facts.has(HURRY))
                else -> bait && facts.has(INSTITUTION) && SECRET.containsMatchIn(facts.text)
            }
        }
        if (Banks.name(Senders.header(address, country).name, country) != null) return false
        if (Government.isSender(address, country, dateMs) || !facts.link) return false
        // "Refund" is routine from a business; a refund that must be claimed in a hurry is not.
        return BUSINESS_LURE.containsMatchIn(facts.text) || (facts.has(REFUND) && facts.has(HURRY))
    }
}
