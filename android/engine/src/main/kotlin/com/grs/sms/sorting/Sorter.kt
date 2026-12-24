package com.grs.sms.sorting

import com.grs.sms.Category

/** specs/engine.md, "Sorting order": first match wins. */
object Sorter {
    const val VERSION = 4

    private val SIX_DIGITS = Regex("\\d{6}")

    /** India Post is on the government list and also carries parcels: without -G, a parcel status is a delivery. */
    private fun isPostalParcel(facts: Facts, address: String, country: String): Boolean {
        val header = Senders.header(address, country)
        // endsWith: without hyphens a suffix-less "BZINPOST" is not split.
        return header.name.endsWith("INPOST") && header.suffix != 'G' && Delivery.matches(facts, address, country)
    }

    fun sort(input: SortInput): Sorted {
        val country = input.country
        val facts = Facts(normalise(input.body), input.address, country)
        val isOtp = Otp.codeIn(facts) != null
        val scam = input.incoming && !input.isContact && !input.notScam &&
            Scam.hit(facts, input.address, country, input.dateMs)

        fun by(rule: Int, category: Category) = Sorted(category, rule, isOtp, scam)

        // Rule 1: a blocked sender is sorted like any other; where the chat goes is the caller's business.
        input.correction?.let { return by(2, it) }
        input.senderRule?.let { return by(3, it) }
        if (input.isContact) return by(4, Category.PERSONAL)

        val type = Senders.type(input.address)
        if (!input.incoming) {
            return when {
                input.isGroup || type == Senders.Type.NUMBER -> by(7, Category.PERSONAL)
                else -> by(12, input.chatCategory ?: Category.OTHERS)
            }
        }

        if (isOtp) return by(5, Category.OTP)
        if (Government.isSender(input.address, country, input.dateMs) && !isPostalParcel(facts, input.address, country)) {
            return by(6, Category.GOVERNMENT)
        }
        if (type == Senders.Type.NUMBER) return by(7, if (scam) Category.OTHERS else Category.PERSONAL)

        val header = Senders.header(input.address, country)
        return when {
            header.suffix == 'P' || (country == "IN" && SIX_DIGITS.matches(header.name)) -> by(8, Category.PROMOTIONAL)
            // Before money: a biller may name an amount and a balance of its own. Rule 13 is newer than the rest.
            Bills.matches(facts, input.address, country) && !Delivery.matches(facts, input.address, country) -> by(13, Category.BILLS)
            facts.transaction -> by(9, Category.TRANSACTIONS)
            Delivery.matches(facts, input.address, country) -> by(10, Category.DELIVERY)
            facts.offer -> by(11, Category.PROMOTIONAL)
            else -> by(12, Category.OTHERS)
        }
    }
}
