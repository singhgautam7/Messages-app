package com.grs.sms.sorting

/** Sender classes, chat keys and Indian header parts (05 sections 1.1 to 1.3). */
object Senders {
    enum class Type { NUMBER, SHORT_CODE, LETTERS }

    /** A guess from the letters of the sender. It adds evidence and never decides alone. */
    internal enum class Kind { BANK, COURIER, UNKNOWN }

    private val BANK = words(
        "bank|bnk|bk(?:[stpg]|$)|sbi|hdfc|icici|axis|kotak|citi|hsbc|amex|paytm|pytm|phon?pe|gpay|payzap|payl|pay$|pay[stpg]$|upi|wallet|fastag|c(?:a)?rd(?:[stpg]|$)|" +
            "barclay|monzo|revolut|starling|natwest|lloyds|halifax|santander|nationwide|n26|sparkasse|volksbank|commerz|paypal|venmo|chase|wellsfargo|bofa|" +
            "^(?:dbs|uob|ocbc|posb|fab|adcb|adib|cimb|anz|nab|ing|wise)|mashreq|maybank|rakbank|jupitr|slice|mobikw|lazyp|^cred(?:in|cl|club)|^si?mplp?|zestmn|kreditb",
    )
    /** Parcel companies, and shops whose whole business is bringing food or groceries. */
    private val COURIER = words(
        "dhl|dtdc|bludrt|bluedart|dlhvry|delhvr|delhiv|ekart|xpbees|xpress|shdwfx|shadow|ecomex|aramex|fedex|^ups$|usps|^dpd|evri|hermes|yodel|royalmail|auspost|singpost|" +
            "ninja|inpost|indpost|^gls|poslaju|j&?t ?exp|lalamove|shprkt|swiggy|zomato|blinki?t|blnkit|zepto|dunzo|domino|pizza|talabat|deliveroo|foodpanda|doordash|" +
            "ubereats|grubhub|instacart|bigb[sa]?k|courier|parcel|eatsur|porter|pharme",
    )

    /** Companies whose whole business is a service paid by the month: power, water, gas, phone, internet, TV. Evidence only. */
    private val SUPPLIER = words(
        "jio(?!p?b)|airtel|^vi(?:care|info|post|pre)|vodaf|^idea|bsnl|mtnl|actfi|actgrp|hathwa|tatapl|tplay|tatasky|dishtv|d2h|sundth|sundir|bescom|mescom|hescom|gescom|msedcl|mahadis|mahavit|mseb|kseb|tneb|tanged|" +
            "bses|tatapw|tpddl|torent|torrn|torrpw|adanie|uppcl|pspcl|dhbvn|uhbvn|jvvnl|avvnl|jdvvnl|cesc|wbsed|apspd|tsspd|tgspd|apepd|pgvcl|mgvcl|ugvcl|dgvcl|wssb|jalbo|^djb|mahgas|^igl|iglgas|gujgas|adanig|^adgas|" +
            "asiant|excite?l|airdth|netflx|netflix|spot[iy]?f|hotstr|ytprem|^dewa|^sewa|^addc|etisalat|^e&|^du$|thames|brit(?:ish)?gas|octopus|^edf|^eon|e\\.on|^o2|^ee$|^bt$|^three|telekom|singtel|starhub|^m1$|spgroup|verizon|t-?mobile|at&t|comcast|xfinity|spectrum",
    )

    internal fun isSupplier(address: String, country: String) =
        type(address) == Type.LETTERS && SUPPLIER.containsMatchIn(header(address, country).name)

    /** A bank's insurance, funds or broking arm sells and bills like anybody else. */
    private val NOT_BANK = words("(?:li|lif|life|ergo|ins|insu|mf|sec|direct)[stpg]?$")

    internal fun kind(address: String, country: String): Kind {
        if (address.isEmpty() || type(address) != Type.LETTERS) return Kind.UNKNOWN
        val name = header(address, country).name
        return when {
            Banks.name(name, country) != null || (BANK.containsMatchIn(name) && !NOT_BANK.containsMatchIn(name)) -> Kind.BANK
            COURIER.containsMatchIn(name) -> Kind.COURIER
            else -> Kind.UNKNOWN
        }
    }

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
