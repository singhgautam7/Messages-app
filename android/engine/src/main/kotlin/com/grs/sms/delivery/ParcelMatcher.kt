package com.grs.sms.delivery

import com.grs.sms.Category

/** Cards are a function of the texts and the overrides, never of the order they came in. */
object ParcelMatcher {
    private val READ = setOf(Category.DELIVERY, Category.OTP, Category.TRANSACTIONS)

    fun match(
        texts: List<ParcelText>,
        overrides: List<Override>,
        nowMs: Long,
        closeAtOnce: Boolean = false,
        foodHours: Int = 4,
    ): List<Parcel> {
        val used = texts.filter { it.category in READ && qualifies(it) }
        val headers = used.mapTo(HashSet(), ::senderKey)
        val facts = used.map { extract(it, headers) }.sortedWith(BY_TIME)
        val sorted = overrides.sortedWith(compareBy({ it.javaClass.name }, { memberOf(it) }))
        val cards = Matcher(sorted).group(facts).sortedWith { a, b -> BY_TIME.compare(a.facts.first(), b.facts.first()) }
        val index = cards.withIndex().associate { (i, c) -> c to i }
        val settings = Settings(nowMs, closeAtOnce, foodHours, sorted)
        return cards.map { parcel(it, settings, index) }
    }

    private fun memberOf(o: Override) = when (o) {
        is Override.Separate -> o.text
        is Override.Same -> o.text
        is Override.Closed -> o.text
        is Override.NotYet -> o.text
    }
}
