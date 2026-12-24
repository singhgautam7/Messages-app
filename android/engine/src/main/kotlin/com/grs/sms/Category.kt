package com.grs.sms

/** The chips a message can sit in. [id] is stored, so an id never changes meaning. */
enum class Category(val id: Int) {
    PERSONAL(1), TRANSACTIONS(2), DELIVERY(3), OTP(4), PROMOTIONAL(5), GOVERNMENT(6), OTHERS(7), BILLS(8);

    companion object {
        /** `chat_summary` keeps one more row per chat for the All chip. */
        const val ALL = 0

        fun of(id: Int): Category = entries.first { it.id == id }
    }
}
