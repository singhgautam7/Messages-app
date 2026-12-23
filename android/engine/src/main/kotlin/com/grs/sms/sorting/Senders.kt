package com.grs.sms.sorting

/** Sender classes, chat keys and Indian header parts (05 sections 1.1 to 1.3). */
object Senders {
    enum class Type { NUMBER, SHORT_CODE, LETTERS }

    class Header(val route: String?, val name: String, val suffix: Char?) {
        override fun toString() = "Header"
    }

    private val SEPARATORS = Regex("[\\s()./-]")
    private val SHORT = Regex("\\d{1,8}")
    private val HYPHENATED = Regex("([A-Z]{2})-([A-Z0-9]{2,11}?)(?:-([STPG]))?")
    private val HYPHENLESS = Regex("([ABCDEJMQRTV][ABDEGHIJKLMNOPRSTVWXYZ])([A-Z0-9]{6})([STPG])")

    fun type(address: String): Type = when {
        '@' in address -> Type.NUMBER
        address.any { it.isLetter() } -> Type.LETTERS
        SHORT.matches(address.replace(SEPARATORS, "")) -> Type.SHORT_CODE
        else -> Type.NUMBER
    }

    fun key(address: String, e164: String?): String = when {
        '@' in address -> address.trim().lowercase()
        type(address) == Type.LETTERS -> address.replace("-", "").uppercase()
        e164 != null -> e164
        else -> address.filterIndexed { i, c -> c.isDigit() || (i == 0 && c == '+') }
    }

    fun header(address: String, country: String): Header {
        val m = HYPHENATED.matchEntire(address)
            ?: (if (country == "IN") HYPHENLESS.matchEntire(address) else null)
            ?: return Header(null, address, null)
        val (route, name, suffix) = m.destructured
        return Header(route, name, suffix.firstOrNull())
    }
}
