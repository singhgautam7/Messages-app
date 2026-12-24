package com.grs.sms.sorting

import com.grs.sms.Category
import com.grs.sms.Category.DELIVERY
import com.grs.sms.Category.BILLS
import com.grs.sms.Category.OTHERS
import com.grs.sms.Category.OTP
import com.grs.sms.Category.PERSONAL
import com.grs.sms.Category.PROMOTIONAL
import com.grs.sms.Category.TRANSACTIONS
import org.junit.Assert.assertEquals
import org.junit.Test

/** Wordings in neither corpus file, one or more per family, to show the rules generalise. */
class SorterFamiliesTest {
    private class Case(val category: Category, val address: String, val body: String, val scam: Boolean = false)

    private val bank = "VM-HDFCBK-S"
    private val other = "VM-SAHAKR-S"
    private val shop = "VM-SHOPPE-S"
    private val number = "+919000000777"

    private fun t(body: String, address: String = other) = Case(TRANSACTIONS, address, body)
    private fun d(body: String, address: String = shop) = Case(DELIVERY, address, body)
    private fun o(body: String, address: String = shop) = Case(OTP, address, body)
    private fun p(body: String, address: String = shop) = Case(PROMOTIONAL, address, body)
    private fun x(body: String, address: String = shop) = Case(OTHERS, address, body)
    private fun b(body: String, address: String = shop) = Case(BILLS, address, body)
    private fun scam(body: String) = Case(OTHERS, number, body, true)
    private fun chat(body: String) = Case(PERSONAL, number, body)

    private val cases = listOf(
        // money: account written many ways, several currencies and languages
        t("Ac no 5521 debited with Rs:310 on 3/3"),
        t("acct XXXX0912 Cr INR 4,000.00 by NEFT"),
        t("Your account ending in 7788 was charged EUR 12,50"),
        t("A/C *3310 Dr. Rs.75.00 UPI ref 99881"),
        t("SAR 90.00 spent on card ending 1029 at JARIR"),
        t("CHF 14.20 paid with card *4410"),
        t("350 rupees deducted from your wallet"),
        t("Aapke a/c XX1290 se Rs 500 kat gaye"),
        t("khate XX1290 me Rs 900 jama hue"),
        t("आपके खाते XX1290 से ₹200 डेबिट हुए"),
        t("Rs.800 auto-debited from your savings account for RD"),
        t("Cheque 2231 of Rs.9,000 bounced. A/c XX5521"),
        t("Rs.60 debited towards UPI/merchant/8812", bank),
        t("INR 2,000 credited. Ref 55120099", bank),
        t("Txn of Rs.450 on your Zeta card was successful"),
        t("Statement for card XX2210: total amount due Rs 4,310"),
        t("Avl bal in Ac X7781 is Rs 902.10"),
        b("Bill of Rs.640 for consumer no XX4412 is generated"),
        b("We received your payment of Rs.640 for consumer no XX4412. Thank you"),
        b("Your data pack of Rs.99 is now active"),
        p("Get a personal loan of Rs 3,00,000 credited to your account in 5 minutes. Apply now", bank),
        p("Spend Rs 5,000 on your credit card and get Rs 500 cashback", bank),
        p("Rs 2 lakh pre-approved loan on your account. T&C apply", bank),
        Case(PERSONAL, number, "I debited Rs 500 from your account XX1290 lol"),
        // delivery: status verb and parcel noun
        d("Your pkg has been despatched today"),
        d("Courier picked up your consignment from the seller"),
        d("Ur order is out 4 delivery"),
        d("Your shipment has reached the Pune facility"),
        d("Item dlvrd to neighbour"),
        d("Your parcel is on hold at customs"),
        d("Order #A771 will arrive on Friday"),
        d("Your new cheque book has been posted to your address"),
        d("Delivery attempt unsuccessful for your package"),
        d("We have received your returned item at our hub"),
        d("Your rider is 5 mins away with your order"),
        d("Aapka saaman kal pahunchega"),
        d("Aapka order raste mein hai"),
        d("आपका ऑर्डर आज पहुँच जाएगा"),
        d("आपका पार्सल डिलीवर नहीं हो सका"),
        d("Your order has been shipped. Big sale this week, 40% off"),
        x("Your flight has been delayed by 2 hours"),
        x("The society meeting will be held on Monday"),
        x("Your refund for the returned item reaches your bank in 5 days"),
        d("Your order has been cancelled"),
        x("Our technician will reach by 5 PM for your complaint"),
        p("Free delivery on your first order. Order now", "VM-SHOPPE"),
        d("Speed Post article despatched from Pune", "BZ-INPOST"),
        Case(Category.GOVERNMENT, "AD-INPOST-G", "Speed Post article despatched from Pune"),
        o("Text STOP to 5676791 to opt out. Your code is 882201"),
        x("Reply HELP to 56161 for your code of conduct"),
        // one-time codes
        o("OTP482019 for your request"),
        o("Ihr Sicherheitscode: 771209"),
        o("आपका कोड 551208 है"),
        o("Use 90871 as your passcode"),
        o("662201 is your security code. Do not forward."),
        x("Delivery to pincode 560001 is now available"),
        x("Never share your OTP or PIN with anyone", bank),
        p("Use code FEST2000 to get 1500 off"),
        // offers
        p("Weekend deal: 25% discount on all shoes"),
        p("सभी कपड़ों पर 50% तक की छूट"),
        p("Buy 2 get 1 free at our stores"),
        p("Save up to AED 40 on groceries"),
        b("Your plan ends tomorrow. Recharge now", "VM-TELCOM-S"),
        // scams from numbers, and ordinary chat
        scam("Your account will be suspended. Verify at http://bk.example/v"),
        scam("Police case registered against your number. Speak to officer 90000 00999 immediately"),
        scam("आपका खाता बंद हो जाएगा, तुरंत 9000000999 पर कॉल करें"),
        scam("You have won a gift! Claim http://g.example/c"),
        scam("Instant loan approved without documents http://ln.example/a"),
        chat("Can you call me on 90000 00888 today?"),
        chat("Here is the recipe http://food.example/dal"),
        chat("Please pay the rent by tonight"),
    )

    @Test fun families() {
        val failures = cases.mapNotNull {
            val got = Sorter.sort(SortInput(it.address, it.body, true, 1_790_000_000_000, "IN"))
            if (got.category == it.category && got.scam == it.scam) null
            else "want ${it.category}${if (it.scam) " scam" else ""} got ${got.category}${if (got.scam) " scam" else ""}: ${it.body}"
        }
        println("families: ${cases.size - failures.size}/${cases.size}\n${failures.joinToString("\n")}")
        assertEquals(emptyList<String>(), failures)
    }
}
