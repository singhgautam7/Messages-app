package com.grs.sms.sorting

import com.grs.sms.Category
import com.grs.sms.TestJson
import java.time.OffsetDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Texts by writers who had not seen the rules. The first score of each set, before anyone read it, is the one that counts;
 * afterwards 100% shows only that nothing broke. Bills, 24 Dec 2026, recall and precision:
 * set 1: 54 of 80, 54 of 56. Set 2, after learning from set 1: 58 of 65, 58 of 59.
 */
class BillsTest {
    init { CorpusSenders.add() }

    @Test fun firstSet() = score("bills_unseen.json")
    @Test fun secondSet() = score("bills_unseen2.json")

    private fun sort(sender: String, body: String) = Sorter.sort(SortInput(sender, body, true, 0L, "IN")).category

    /** Invented, in the words phone companies use in each language. The rest of such a text is often in English. */
    @Test fun rechargesInRegionalLanguages() {
        val rest = "90000 00101 Benefits: Unlimited data, 40GB (2GB/Day), Unlimited Voice, 100 SMS/Day & more"
        val done = listOf(
            "ರೀಚಾರ್ಜ್ ಯಶಸ್ವಿಯಾಗಿದೆ! ಯೋಜನೆಯ ಹೆಸರು: 299", "ரீசார்ஜ் வெற்றிகரமாக முடிந்தது! திட்டம்: 299", "రీఛార్జ్ విజయవంతమైంది! ప్లాన్: 299", "റീചാർജ് വിജയകരമായി! പ്ലാൻ: 299",
            "রিচার্জ সফল হয়েছে! প্ল্যান: 299", "રિચાર્જ સફળ થયું! પ્લાન: 299", "रिचार्ज यशस्वी झाला! प्लॅन: 299", "ਰੀਚਾਰਜ ਸਫਲ ਹੋਇਆ! ਪਲਾਨ: 299",
        )
        val ending = listOf(
            "ಸಂಖ್ಯೆ 90000 00101 ಗಾಗಿ ನಿಮ್ಮ ಪ್ರಸ್ತುತ ಯೋಜನೆ Rs 299_28D_2GB/D UNLIMITED 04-Aug-26 00:10 Hrs ರಂದು ಮುಕ್ತಾಯಗೊಳ್ಳುತ್ತದೆ",
            "ಸಂಖ್ಯೆ 90000 00101 ಗಾಗಿ ನಿಮ್ಮ Rs 299_28D ಯೋಜನೆಯು 03-Aug-26 00:10 Hrs ರಂದು ಅವಧಿ ಮೀರಿದೆ",
            "ನಿಮ್ಮ ಸಂಖ್ಯೆ 90000 00101 ಯೋಜನೆ ಶೀಘ್ರದಲ್ಲೇ ಮುಕ್ತಾಯಗೊಳ್ಳುತ್ತದೆ. ಈಗ ರೀಚಾರ್ಜ್ ಮಾಡಿ", "உங்கள் 90000 00101 திட்டம் விரைவில் முடிவடைகிறது. இப்போது ரீசார்ஜ் செய்யுங்கள்",
            "మీ 90000 00101 ప్లాన్ త్వరలో ముగుస్తుంది. ఇప్పుడే రీఛార్జ్ చేయండి", "നിങ്ങളുടെ 90000 00101 പ്ലാൻ ഉടൻ അവസാനിക്കും. ഇപ്പോൾ റീചാർജ് ചെയ്യൂ",
            "আপনার 90000 00101 প্ল্যানের মেয়াদ শেষ হচ্ছে। এখনই রিচার্জ করুন", "તમારો 90000 00101 પ્લાન ટૂંક સમયમાં સમાપ્ત થાય છે. હમણાં રિચાર્જ કરો",
            "तुमचा 90000 00101 प्लॅन लवकरच संपत आहे. आता रिचार्ज करा", "ਤੁਹਾਡਾ 90000 00101 ਪਲਾਨ ਜਲਦੀ ਖਤਮ ਹੋ ਰਿਹਾ ਹੈ। ਹੁਣੇ ਰੀਚਾਰਜ ਕਰੋ",
        )
        for (t in done.map { "$it $rest" } + ending) assertEquals(t, Category.BILLS, sort("VM-TELIOX-S", t))
        // From a phone company, a plan with its price or day is enough, as in English. An advert for paying by itself has neither.
        assertEquals(Category.BILLS, sort("VM-JIOPAY-S", "ಸಂಖ್ಯೆ 90000 00101 ಗಾಗಿ Rs 299_28D ಯೋಜನೆ ಸರದಿಯಲ್ಲಿದೆ"))
        for (data in listOf("ಡೇಟಾ", "டேட்டா", "డేటా", "ഡാറ്റ", "ডেটা", "ડેટા", "डेटा", "ਡਾਟਾ")) {
            assertEquals(data, Category.BILLS, sort("VM-JIOPAY-S", "$data 50%! 08-Mar-26 14:18, 90000 00101"))
        }
        assertEquals(Category.OTHERS, sort("VM-JIOINF-S", "AutoPay ಆಯ್ಕೆ ಮಾಡಿ, ರೀಚಾರ್ಜ್ ದಿನಾಂಕವನ್ನು ಮರೆಯಬೇಡಿ"))
        // An advertiser's stays an offer, and a question about the service is neither.
        for (t in ending) assertEquals(t, Category.PROMOTIONAL, sort("VM-TELIOX-P", t))
        assertEquals(Category.OTHERS, sort("VM-TELIOX-S", "ನಿಮ್ಮ ಅಭಿಪ್ರಾಯ ನಮಗೆ ಮುಖ್ಯ. ದಯವಿಟ್ಟು ನಿಮ್ಮ ಪ್ರತಿಕ್ರಿಯೆ ಹಂಚಿಕೊಳ್ಳಿ telio.example/f"))
    }

    /** What is switched on for the reader's own number is no offer, however it is praised. */
    @Test fun switchedOnForYourNumber() {
        val praise = "Congratulations! Your 1-month StreamBox subscription is now activated on Telio number 9000000101. Please note, this subscription can be availed for up to 2 more months. Enjoy exclusive shows, download the app"
        assertEquals(Category.BILLS, sort("VM-TELIOX-S", praise))
        assertEquals(Category.BILLS, sort("VM-TELIOX-S", "Your data pack has been activated for 90000 00101. Get free cricket, exclusive offers and more"))
        assertEquals(Category.PROMOTIONAL, sort("VM-TELIOX-S", "Get a free StreamBox subscription activated today! Exclusive offer, recharge now with Rs 899. Call 9000000101"))
        assertEquals(Category.PROMOTIONAL, sort("VM-TELIOX-S", "Recharge now Telio no. 9000000101 with Rs. 899 plan & get exclusive offer! StreamBox free"))
    }

    private fun score(file: String) {
        val rows = TestJson.corpus(file)
        val want = rows.map { if (it["category"] == "transaction") Category.TRANSACTIONS else Category.valueOf((it["category"] as String).uppercase()) }
        val got = rows.map {
            Sorter.sort(SortInput(it["sender"] as String, it["body"] as String, true, OffsetDateTime.parse(it["time"] as String).toInstant().toEpochMilli(), it["country"] as String)).category
        }
        for (c in Category.entries) println("SCORE $file $c recall ${want.indices.count { want[it] == c && got[it] == c }}/${want.count { it == c }} precision ${want.indices.count { want[it] == c && got[it] == c }}/${got.count { it == c }}")
        rows.indices.filter { want[it] != got[it] }.forEach { println("MISS ${rows[it]["id"]} want ${want[it]} got ${got[it]} | ${rows[it]["sender"]} | ${rows[it]["body"]}") }
        val hit = want.indices.count { want[it] == Category.BILLS && got[it] == Category.BILLS }
        assertTrue("found $hit", hit >= want.count { it == Category.BILLS } * 95 / 100)
        assertTrue("wrong", got.count { it == Category.BILLS } - hit <= 1)
    }
}
