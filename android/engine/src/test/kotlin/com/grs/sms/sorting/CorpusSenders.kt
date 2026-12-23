package com.grs.sms.sorting

/** The corpus's invented senders. They never ship. */
object CorpusSenders {
    fun add() {
        Banks.extra += mapOf(
            "IN|QWKPAY" to "QuickPay", "IN|QUIKPY" to "QuickPay", "IN|SBIOTP" to "State Bank of India",
            "GB|Monzen" to "Monzen", "GB|NorthBank" to "NorthBank",
            "US|24273" to "BigOak Bank", "US|72975" to "BigOak Bank",
        )
        Government.extra += "US|43210"
    }
}
