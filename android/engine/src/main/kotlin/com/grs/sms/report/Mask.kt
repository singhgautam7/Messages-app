package com.grs.sms.report

/**
 * A text with everything private taken out, for a report the user mails. It works from what is allowed, not from what
 * looks private: a word that isn't one of the plain [WORDS] becomes `[name]`, every digit `#`, links and addresses go.
 */
fun mask(text: String): String {
    val hidden = PIECE.replace(text) { m ->
        when {
            m.groups[1] != null -> ID
            m.groups[2] != null -> LINK
            else -> word(m.value)
        }
    }
    return NAMES.replace(hidden, NAME)
}

private const val NAME = "[name]"
private const val ID = "[id]"
private const val LINK = "[link]"

/** An address with @, a link, or a run of letters and digits. */
private val PIECE = Regex(
    "([^\\s@]+@[^\\s@]+)" +
        "|((?i:https?://|www\\.)\\S+|(?:[\\p{L}\\p{N}-]+\\.)+\\p{L}{2,}(?:[/?#]\\S*)?)" +
        "|[\\p{L}\\p{M}\\p{N}]+",
)

/** "Blue Lotus Cafe" is one name. */
private val NAMES = Regex("\\[name](?:[ .'&-]{1,3}\\[name])+")

private fun word(s: String): String {
    val letters = s.filterNot(Char::isDigit)
    val known = letters.isEmpty() || letters.lowercase() in WORDS
    if (letters.length == s.length) return if (known) s else NAME
    return s.map { if (it.isDigit() || !known) '#' else it }.joinToString("")
}

private val WORDS = (
    "a about above ac access account accounts acct activated active add added address after again against " +
    "agent ago alert all allowed already also alternate always am amount amt an and any app apply " +
    "approved approx apr april are arrive arrived arriving as asked at atm attempt attempted aug august " +
    "autopay available avbl avl away back bal balance bank be because been before being below beneficiary " +
    "benefits between bill billed billing block blocked book booked booking branch but buy by c call " +
    "calls cancel cancelled cannot card care cash cashback change changed charge charged charges check " +
    "cheque clear cleared click close closed code collect collected com complaint complete completed " +
    "confirm confirmation confirmed congratulations contact convert coupon courier cr credit credited " +
    "current customer cvv d daily data date day days dear debit debited dec december decline declined " +
    "deducted delay delayed deliver delivered delivery department deposit deposited details did direct " +
    "discount dispatched do does done dont doorstep download dr due during each earlier electricity email " +
    "emi end ended ending ends enjoy enter exclusive executive expected expire expired expires expiry " +
    "extra failed failure fake feb february fee few final find first flat follow for fraud free fri " +
    "friday from full fund funds gas gb get gift given go good govt has have he hello help helpline her " +
    "here hi him his home hour hours how hrs hurry id if immediately important in incorrect info " +
    "initiated inr installment instalment insurance interest into invalid invoice is issue issued ist it " +
    "item items its jan january jul july jun june just k kg know kyc last late later left less like limit " +
    "link linked loan locked log login lost made make mandate mar march max may mb me message min minimum " +
    "mins minutes missed mobile mon monday month monthly more msg my nach neft net netbanking never new " +
    "next no non not note nov november now number numbers oct october of off offer offers on once one " +
    "online only open or order orders otp our out outstanding over own package packed paid parcel part " +
    "partner password past pay payable payment payments pending per personal phone pick picked pickup pin " +
    "plan please pls plus pm points policy pos post postpaid prepaid processed processing product " +
    "purchase quick rate re reach reached ready recd received recharge recharged ref reference refno " +
    "refund refunded regards register registered regular reject rejected remaining remind reminder renew " +
    "renewal reply report request requested required reschedule rescheduled return returned reward " +
    "rewards rs rtgs sale sat saturday save savings schedule scheduled secure security see send sender " +
    "sent sep sept september service services set share shared she shipment shipped shop should sim sms " +
    "so soon special spent start started statement status still stop store submit success successful " +
    "successfully sun sunday support switch t tap tax team tell terms text than thank thanks that the " +
    "their them then there these they this thu thursday ticket till time to today toll tomorrow total " +
    "track tracking transaction transactions transfer transferred trf trip tue tuesday txn txns unable " +
    "under until up update updated upgrade upi upto urgent urgently us use used user using valid validity " +
    "verification verify via visit voucher waiting wallet want was water way we wed wednesday week weeks " +
    "were what when where which while who why will win winner with withdrawal withdrawn within without " +
    "won work working wrong x xx xxx xxxx yes yesterday yet you your"
).split(' ').toHashSet()
