package com.grs.sms.sorting

/**
 * Header to institution (05 sections 4.1 and 4.2). Exact match only. For sorting it is one hint of a
 * bank among others (Senders.kind), never needed; the scam check skips the banks listed here.
 * ponytail: no header here has been checked against TRAI's register yet; do that and date the rows before release.
 */
object Banks {
    private val INDIA: Map<String, String> = table(
        "HDFC Bank" to "HDFCBK HDFCBN HDFCCC",
        "State Bank of India" to "SBIINB SBIPSG SBIUPI ATMSBI CBSSBI",
        "SBI Card" to "SBICRD",
        "ICICI Bank" to "ICICIB ICICIT ICICCC",
        "Axis Bank" to "AXISBK",
        "Kotak Mahindra Bank" to "KOTAKB",
        "IndusInd Bank" to "INDUSB",
        "Yes Bank" to "YESBNK YESBK",
        "IDFC First Bank" to "IDFCFB",
        "Bank of Baroda" to "BOBTXN BOBSMS",
        "Punjab National Bank" to "PNBSMS",
        "Canara Bank" to "CANBNK CNRBSMS",
        "Union Bank of India" to "UNIONB UBINAT",
        "Bank of India" to "BOIIND",
        "IDBI Bank" to "IDBIBK",
        "Federal Bank" to "FEDBNK",
        "RBL Bank" to "RBLBNK",
        "AU Small Finance Bank" to "AUBANK AUSFBL",
        "Indian Bank" to "INDBNK",
        "Citibank" to "CITIBK",
        "HSBC" to "HSBCIN",
        "Standard Chartered" to "SCBANK",
        "American Express" to "AMEXIN",
        "Paytm" to "PAYTMB PYTMBNK",
        "PhonePe" to "PHONPE PHPE",
        "Google Pay" to "GPAYSC",
    )

    /** Outside India the key is (SIM country, exact sender). */
    private val ELSEWHERE = mapOf(
        "AU|CommBank" to "CommBank",
        "SG|DBS" to "DBS",
        "AE|EmiratesNBD" to "EmiratesNBD",
        "DE|Sparkasse" to "Sparkasse",
    )

    /** Tests add the corpus's invented senders here, as "COUNTRY|header". Empty in the app. */
    internal val extra = HashMap<String, String>()

    fun name(header: String, country: String): String? {
        val key = "$country|$header"
        return (if (country == "IN") INDIA[header] else ELSEWHERE[key]) ?: extra[key]
    }

    /**
     * For naming a bank, by the sender's shape: only Indian senders have a route ("VM-HDFCBK-S"), also when the phone
     * has a foreign SIM or none. The scam check stays with the SIM's country, as a header is easy to forge elsewhere.
     */
    fun nameOf(address: String, country: String): String? {
        val header = Senders.header(address, country)
        return name(header.name, if (header.route != null) "IN" else country)
    }

    private fun table(vararg rows: Pair<String, String>) =
        rows.flatMap { (name, headers) -> headers.split(' ').map { it to name } }.toMap()
}
