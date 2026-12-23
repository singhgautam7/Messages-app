package com.grs.sms.sorting

/** Rule 10, category only: no parcel is matched or read. */
object Delivery {
    fun looksLikeDelivery(body: String, address: String, country: String): Boolean =
        matches(Facts(normalise(body), address, country), address, country)

    internal fun matches(facts: Facts, address: String, country: String): Boolean =
        Senders.type(address) != Senders.Type.NUMBER && Senders.header(address, country).suffix != 'P' && facts.delivery
}
