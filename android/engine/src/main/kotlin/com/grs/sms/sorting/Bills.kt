package com.grs.sms.sorting

import com.grs.sms.sorting.Idea.*

/**
 * A company writing about a service the reader pays for: a bill, a due, its payment, a recharge, a plan running out.
 * A bank's own alert about paying one is a transaction, and an offer to recharge is promotional.
 */
internal object Bills {
    private const val MONEY = "(?:(?:rs|inr|aed|sgd|usd|gbp|eur)\\.? ?:?|[₹£€$])\\d"

    /** Things with a term or a charge. Water, gas and power alone are also outages, so they need a charge beside them. */
    private const val PLAN = "plan|pack|validity|recharge|subscription|membership|pass|policy|insurance|prepaid|postpaid|broadband|wi-?fi|dth|talktime|tariff"
    private const val CHARGE = "bills?|invoice|recharge|premium|postpaid|broadband|dth|maintenance|(?:term |school |tuition |hostel |club )?fees?|subscription|membership|rent|dues|arrears|instal?lment|बिल|रिचार्ज|प्रीमियम|फीस|rechnung|فاتورة"

    private val CHARGES = words("(?<!\\p{L})(?:$CHARGE)(?!\\p{L})")
    private val BILL = words("(?<!\\p{L})(?:bills?|invoice|बिल|rechnung|فاتورة)(?!\\p{L})")
    private val MADE = words("\\b(?:generated|raised|issued|ready|available|attached|online|ban gaya|ban gya|aa gaya|aa gya|aaya)\\b|तैयार|\\b(?:is|of|for|:) ?$MONEY|bereit|جاهزة")
    /** "Closed due to rain" owes nothing. */
    private val DUES = words("\\b(?:due(?! to\\b)|dues|overdue|payable|unpaid|pending|arrears|outstanding|pay (?:by|before|within|now|immediately|online)|last date|ignore if (?:already )?paid|(?:not|haven'?t|yet to) (?:yet )?(?:been )?receive[d]? (?:your |the )?payment|avoid (?:disconnection|late|suspension|penalty|interruption)|bharein|bhare|bharna|bhar dein|jama kar\\w{0,5})\\b|देय|अंतिम तिथि|जमा करें|fällig|مستحق")
    private val PAID = words("\\b(?:payment|paid|amount|bhugtan)\\b.{0,60}?\\b(?:received|recd|successful|success|credited|posted|confirmed|mila|prapt|safal)\\b|\\b(?:received|recd)\\b.{0,40}?(?:\\bpayment\\b|$MONEY)|\\bthank(?:s| you) for (?:your |the )?pay(?:ment|ing)\\b|\\breceipt\\b|\\b(?:collected|charged) $MONEY|भुगतान.{0,30}?(?:प्राप्त|सफल)")
    /** The number a biller knows the reader by. */
    private val CONSUMER = words("\\b(?:consumer|customer|subscriber|connection|service|policy|flat|ca|bp|rr|kno|k\\.? ?no|crn|ivrs|landline|meter)(?: (?:no|id|number|ac|a/c))?\\b\\.? ?:?#? ?[a-z0-9]{0,6}[-x*]{0,12}\\d[\\dx*]")
    private val RECHARGED = words("\\b(?:recharge[d]?|premium|top-?up|topped up|plan|pack|subscription|membership|policy)\\b.{0,60}?\\b(?:successful(?:ly)?|success|done|activated|active|completed|complete|credited|processed|renewed|safal|ho gaya|ho gya|kar diya)\\b|\\bsuccessfully recharged\\b|रिचार्ज.{0,30}?(?:सफल|हो गया)")
    private val ENDING_SOON = words("\\b(?:$PLAN)\\b.{0,60}?\\b(?:expir\\w{1,4}|ends?|ending|lapse[sd]?|khatam|samapt|over|renew\\w{0,4}|due for renewal)\\b|\\b(?:expir\\w{1,4}|renew\\w{0,4})\\b.{0,40}?\\b(?:$PLAN)\\b|(?:प्लान|रिचार्ज|वैधता|पैक).{0,40}?(?:समाप्त|खत्म)")
    /** The reader's own, with the day: no offer knows that. */
    private val YOURS_ENDS = words("\\b(?:your|ur|aapka|aapki)\\b.{0,40}?\\b(?:$PLAN)\\b.{0,50}?\\b(?:expir\\w{1,4}|ends|ending|khatam)\\b.{0,20}?(?:\\d|today|tomorrow|tonight|aaj|kal)")
    /** Switched on for the reader's own number: whatever else it praises, it is not an offer. */
    private val SWITCHED_ON = words("\\b(?:$PLAN)\\b.{0,40}?\\b(?:is|are|has been|have been)(?: now| successfully)? (?:activated|active|renewed|credited|successful)\\b.{0,40}?[\\dx*]{5} ?[\\dx*]{5}(?!\\d)")

    /**
     * Phone companies write in the language of the region: Kannada, Tamil, Telugu, Malayalam, Bengali, Gujarati, Marathi, Punjabi.
     * ponytail: from companies on no list, recharges and plans only; their bills and dues came in English so far.
     */
    private const val R_PLAN = "ರೀಚಾರ್ಜ್|ಯೋಜನೆ|ಪ್ಲಾನ್|ಪ್ಯಾಕ್|ரீசார்ஜ்|திட்ட|பிளான்|ப்ளான்|பேக்|రీఛార్జ్|రీచార్జ్|ప్లాన్|ప్యాక్|റീചാർജ്|പ്ലാൻ|പായ്ക്ക്|রিচার্জ|প্ল্যান|প্যাক|રિચાર્જ|પ્લાન|પેક|रिचार्ज|प्लॅन|प्लान|पॅक|ਰੀਚਾਰਜ|ਪਲਾਨ|ਪੈਕ"
    /** Devanagari to Malayalam. Most texts have none, and the two patterns are slow. */
    private val INDIAN_SCRIPTS = '\u0900'..'\u0D7F'
    private val R_SERVICE = words("$R_PLAN|ಡೇಟಾ|ಬ್ಯಾಲೆನ್ಸ್|ಬಿಲ್|டேட்டா|பேலன்ஸ்|பில்|డేటా|బ్యాలెన్స్|బిల్|ഡാറ്റ|ബാലൻസ്|ബിൽ|ডেটা|ব্যালেন্স|বিল|ડેટા|બેલેન્સ|બિલ|डेटा|बॅलन्स|ਡਾਟਾ|ਡੇਟਾ|ਬੈਲੇਂਸ|ਬਿੱਲ")
    private val R_RECHARGED = words("(?:$R_PLAN).{0,30}?(?:ಯಶಸ್ವಿ|ಸಕ್ರಿಯಗೊ|வெற்றி|విజయవంత|വിജയ|സജീവമാ|সফল|সক্রিয় হয়েছে|સફળ|यशस्वी|ਸਫਲ)")
    private val R_ENDING = words("(?:$R_PLAN).{0,90}?(?:ಮುಕ್ತಾಯ|ಮುಗಿದ|ಮುಗಿಯ|ಅವಧಿ ಮೀರ|முடிவ|முடிந்த|முடிய|காலாவதி|ముగుస్త|ముగిసి|ముగియ|അവസാനി|കാലഹരണ|শেষ|સમાપ્ત|પૂર્ણ થ|संपत|संपल|समाप्त|ਖਤਮ|ਸਮਾਪਤ)")
    private val DID_NOT_PAY = words("\\b(?:payment|renewal|recharge)\\b.{0,30}?\\b(?:declined|failed|unsuccessful|didn'?t go through|could not be (?:processed|taken)|couldn'?t be (?:processed|taken))\\b")
    private val ORDERS = words("\\b(?:order|booking|ticket|seat|cart)\\b")
    private val SERVICE_WORD = words("\\b(?:recharge|bill|payment|dues|balance)\\b|बिल|रिचार्ज")
    private val DAY = words("\\b\\d{1,2}(?:[-/.]\\d{1,2}\\b|[-/. ]?(?:st|nd|rd|th)? ?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec))")
    private val COVER = words("\\b(?:policy|premium|insurance)\\b")
    private val USED_UP = words("\\b(?:used|consumed|exhausted)\\b.{0,20}?\\b(?:\\d{1,3} ?% .{0,12}?)?(?:fup|data)\\b|\\b(?:data|sms|talktime|fup|minutes)\\b.{0,40}?\\b(?:used|exhausted|consumed|over|khatam|finished)\\b|\\bused\\b.{0,20}?\\b\\d{1,3} ?% .{0,20}?\\bdata\\b|डेटा.{0,30}?(?:खत्म|समाप्त)")
    private val RUNNING_LOW = words("\\b(?:balance|bal)\\b.{0,20}?\\b(?:low|kam|khatam|insufficient)\\b|\\b(?:low|out of|run out of) balance\\b|बैलेंस.{0,20}?(?:कम|समाप्त|खत्म)|\\bchannels?\\b.{0,30}?\\b(?:stop|band|deactivat\\w{1,3}|discontinu\\w{1,3})\\b")
    private val CUT_OFF = words("\\b(?:electricity|power|supply|water|gas|connection|service|services|number|broadband|internet|line)\\b.{0,60}?\\b(?:disconnect\\w{0,5}|suspended|barred|discontinued|cut|kat jayeg\\w)\\b")
    private val TOP_UP = words("\\b(?:recharge|balance|bills?)\\b")
    private val SUPPLIER = words("(?:$PLAN)|dth|d2h|channel|recharge|data|mobile|number|sim\\b")

    /** Money of an account or a card, and journeys and jobs, whose invoices are only by the way. */
    private val NOT_A_BILL = words("\\b(?:credit card|debit card|loan|emi|pay ?later|upi (?:ref|txn|id)|a/?c \\w{0,8} ?(?:debited|credited)|estimated|estimate|trip|fare|ride|pnr|boarding|job card|test drive)\\b|\\b(?:debited|withdrawn)\\b")
    private val AMOUNT = words(MONEY)

    fun matches(facts: Facts, address: String, country: String): Boolean {
        val text = facts.text
        val supplier = Senders.isSupplier(address, country)
        // A bank's insurance arm bills under the bank's name.
        if (facts.isPerson || !supplier && facts.sender == Senders.Kind.BANK && !COVER.containsMatchIn(text)) return false
        if (NOT_A_BILL.containsMatchIn(text)) return false
        val amount = facts.amount || AMOUNT.containsMatchIn(text)
        val charge = CHARGES.containsMatchIn(text)
        val consumer = CONSUMER.containsMatchIn(text)
        // With the reader's own number or day in it, a word like "discount" doesn't make it an offer.
        if (charge && consumer && (DUES.containsMatchIn(text) || PAID.containsMatchIn(text)) || YOURS_ENDS.containsMatchIn(text) || SWITCHED_ON.containsMatchIn(text)) return true
        val regional = text.any { it in INDIAN_SCRIPTS }
        val stated = (amount && (charge || consumer) && (DUES.containsMatchIn(text) || PAID.containsMatchIn(text))) ||
            (BILL.containsMatchIn(text) && (DUES.containsMatchIn(text) || amount && MADE.containsMatchIn(text))) ||
            RECHARGED.containsMatchIn(text) || regional && (R_RECHARGED.containsMatchIn(text) || R_ENDING.containsMatchIn(text)) ||
            (DID_NOT_PAY.containsMatchIn(text) && !ORDERS.containsMatchIn(text)) ||
            (supplier && amount && (PAID.containsMatchIn(text) || DUES.containsMatchIn(text)))
        if (stated) return !facts.sells
        return !facts.offer && (
            (supplier && (SERVICE_WORD.containsMatchIn(text) || regional && R_SERVICE.containsMatchIn(text)) && (amount || consumer || DAY.containsMatchIn(text))) || ENDING_SOON.containsMatchIn(text) || USED_UP.containsMatchIn(text) ||
                (RUNNING_LOW.containsMatchIn(text) && SUPPLIER.containsMatchIn(text)) ||
                (CUT_OFF.containsMatchIn(text) && (DUES.containsMatchIn(text) || TOP_UP.containsMatchIn(text)))
            )
    }
}
