package com.grs.sms.money

import com.grs.sms.Category
import com.grs.sms.notify.MoneyLine
import com.grs.sms.sorting.Banks
import com.grs.sms.sorting.Senders

/** Money as text, and what one message says about money without the database. */
object MoneyLines {
    private val SYMBOLS = mapOf("INR" to "₹", "USD" to "$", "EUR" to "€", "GBP" to "£")
    private val MEANS = Regex("\\b(UPI|IMPS|NEFT|RTGS|ATM|autopay|auto-?debit|NACH|ECS|POS)\\b", RegexOption.IGNORE_CASE)

    fun means(body: String): String? = MEANS.find(body)?.value?.let {
        if (it.startsWith("auto", true)) "Autopay" else it.uppercase()
    }

    /** "₹1,85,799", "₹2,450.50", "AED 18". Lakh grouping for rupees. */
    fun amount(minor: Long, currency: String?): String {
        // As the engine counts them (MoneyReader.decimals).
        val places = currency?.let { runCatching { java.util.Currency.getInstance(it).defaultFractionDigits }.getOrNull() } ?: 2
        var unit = 1L
        repeat(places) { unit *= 10 }
        val whole = (Math.abs(minor) / unit).toString()
        val head = whole.dropLast(3)
        val grouped = if (head.isEmpty()) whole else {
            val size = if (currency == "INR") 2 else 3
            head.reversed().chunked(size).joinToString(",").reversed() + "," + whole.takeLast(3)
        }
        val part = Math.abs(minor) % unit
        val number = if (part == 0L) grouped else "$grouped.${part.toString().padStart(places, '0')}"
        val mark = SYMBOLS[currency] ?: currency?.let { "$it " }.orEmpty()
        return mark + number
    }

    private val MOVED = setOf(Status.POSTED, Status.REFUND, Status.REVERSED, Status.OWN_TRANSFER, Status.CARD_BILL_RECEIVED, Status.CARD_BILL_DEBIT)

    /** Null when nothing moved or it can't be read. */
    fun line(address: String, body: String, timeMs: Long, country: String): MoneyLine? {
        val f = MoneyReader.read(MoneyText(address, body, timeMs, country, Category.TRANSACTIONS)) ?: return null
        if (Senders.type(address) == Senders.Type.NUMBER || f.status !in MOVED) return null
        val minor = f.amount ?: return null
        val direction = f.direction ?: return null
        val currency = f.currency ?: return null
        val bank = f.bank ?: Banks.name(Senders.header(address, country).name, country)
        return MoneyLine(
            amount(minor, currency), direction == Direction.IN, bank, f.ending?.let { "XX$it" }, f.merchant, minor, currency, means(body),
        )
    }
}
