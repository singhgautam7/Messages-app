package com.grs.sms.delivery

import com.grs.sms.delivery.Say.*

/** What a word can say about a parcel. [Status] works out the stage from these, never from a sentence. */
internal enum class Say {
    // what happens to the thing
    BRING, REACH, GET, GIVE, DROP, SEND, GO, MOVE, OUT, PACK, CONFIRM, PICK, TRY, HOLD, DELAY, CANCEL, BACK, REFUND,
    // how it stands
    READY, AVAILABLE, WAIT, KEPT, ABSENT, RELEASE, PENDING, HOMEWARD, CONTEXT, REQUEST, STARTED,
    // who and where
    ORDER, THING, YOU, DOOR, HUB, OFFICE, POINT, SELLER, RIDER, COURIER, CUSTOMS, MONEY,
    // when, and whether at all
    WILL, NOT, IF, AFTER, YET, NOW, AGAIN, TODAY, LATER, MINUTES, PAST, GOING, NOUN, DONE, FAIL, INFINITIVE, BY, STOP, WE,
    // sentences that report nothing
    ADVERT, POLICY, ASK, LABEL,
}

internal val EVENTS = setOf(BRING, REACH, GET, GIVE, DROP, SEND, GO, MOVE, OUT, PACK, CONFIRM, PICK, TRY, HOLD, DELAY, CANCEL, BACK, REFUND)

/** One word or fixed phrase. [part] counts the commas, colons and brackets before it. */
internal class Word(val raw: String, val says: Set<Say>, val part: Int, val from: Int, val to: Int, val enclosed: Boolean = false) {
    val event = says.firstOrNull { it in EVENTS }
    fun has(say: Say) = say in says
    val low = fold(raw)
    val isId = raw.length >= 4 && raw.count { it.isDigit() } >= 3
    val isTracking get() = isId && TRACKING_SHAPE.matches(raw.uppercase())
    val isUnknown = says.isEmpty() && raw.length >= 2 && raw.none { it.isDigit() }
    /** A common word written as part of a name: "Ghar Sansar". */
    val isPlace get() = raw[0].isUpperCase() && event == null && (has(DOOR) || has(POINT) || has(OFFICE))
    val isName get() = isUnknown && raw[0].isUpperCase()
}

/** [signs]: its first part ends in a colon. [dashed]: its last part follows a dash. */
internal class Sentence(val words: List<Word>, val question: Boolean, val from: Int, val to: Int, val signs: Boolean, val dashed: Boolean)

internal fun isMark(c: Char) = Character.getType(c).let { it == Character.NON_SPACING_MARK.toInt() || it == Character.COMBINING_SPACING_MARK.toInt() }

private class Token(val from: Int, val to: Int, val part: Int, val enclosed: Boolean)

/** General vocabulary per idea, English, Hinglish and Hindi. `*` ends a stem, the longest entry wins. */
internal object Words {
    private val whole = HashMap<String, Set<Say>>()
    private val stems = HashMap<String, Set<Say>>()
    private val phraseStarts = HashSet<String>()

    private fun add(vararg says: Say, words: String) {
        for (entry in words.split(',', '\n').map { fold(display(it)).trim() }.filter { it.isNotEmpty() }) {
            val map = if (entry.endsWith("*")) stems else whole
            if (' ' in entry) phraseStarts += entry.substringBefore(' ')
            map.merge(entry.removeSuffix("*"), says.toSet()) { a, b -> a + b }
        }
    }

    init {
        add(BRING, words = "deliver*, delivr*, delver*, delivar*, diliver*, dilivar*, dlvr*, dlvd, delvd, bring, brings, bringing, brought, डिलीवर*, डिलिवर*, वितर*, पहुंचाया, pahunchaya, pahuchaya")
        add(BRING, NOUN, words = "delivery, deliveries, delivry, dlvry, dlvy, delvery, delivary, dilivery, डिलीवरी, डिलिवरी, वितरण")
        add(REACH, words = "be with you, be there, be at your, reach*, arriv*, coming, come, comes, came, land, landed, landing, pahunch*, pahuch*, pohonch*, pohoch*, pohch*, pahonch*, aa, aana, aayeg*, aaeg*, ayeg*, aayeng*, aaeng*, aane, पहुंच*, पहुच*, आ, आएग*, आयेग*, आएंग*, आने")
        add(REACH, PAST, words = "aaya, aayi, aaye, pahuncha, pahunchi, pahunche, pahucha, आया, आई, आए, पहुंचा, पहुंची, पहुंचे")
        add(REACH, NOUN, words = "arrival")
        add(GET, words = "receiv*, recvd, rcvd, recd, got, mil, mileg*, mileng*, milne, मिल, मिलेग*, मिलेंग*, मिलने, प्राप्त")
        add(GET, PAST, words = "mila, mili, mile, मिला, मिली, मिले")
        add(GIVE, words = "assigned, allotted, allocated, handed, handing, hand over, hand it, handover, handed over, given, gave, saunp*, sonp*, saump*, de, denge, सौंप*, दे, देंगे")
        add(DROP, words = "popped, dropped, dropping, drop off, dropped off, left at, left with, left in, left it, left by, left outside, left near, left on, deposited")
        add(SEND, words = "courier ho, courier kar, courier kiya, कूरियर हो, कूरियर कर, ship, ships, shipped, shipd, shipping, shpd, dispatch*, despatch*, dispached, sent, send, sending, posted, mailed, couriered, manifested, bhej*, शिप, डिस्पैच, भेज*, प्रेषित")
        add(SEND, PAST, words = "booked at, bheja, bheji, bheje, भेजा, भेजी, भेजे")
        add(GO, words = "left, leaves, leaving, depart*, headed, heading, going, travelling, traveling, set off, set out, nikal*, निकल*")
        add(GO, PAST, words = "on the way, on its way, on it s way, on their way, on way, on the move, underway, under way, en route, enroute, started its journey, begun its journey, nikla, nikli, nikle, rawana, ravana, rawaana, chal pada, chal diya, chal padi, निकला, निकली, निकले, रवाना, चल पड़ा")
        add(MOVE, PAST, words = "raste me, raste mein, raaste me, raaste mein, raste may, रास्ते में, loaded, लोड, cross, crossed, crossing, in transit, intransit, transit, moving, moved, moves, scan, scanned, sorted, connected, forwarded, rerouted, processed at, passed through, passed, aage badh*, aage, ट्रांजिट, आगे, स्कैन")
        add(MOVE, words = "move, proceed")
        add(MOVE, RELEASE, words = "cleared, released, clearance, chhoot, chhut, छूट गया, मंजूरी, क्लियर, clear")
        add(OUT, PAST, words = "onboard for delivery, on board for delivery, out for, out 4, out with, out today, out again, out now, out on, is out, are out, also out, ofd, on the road, stops away, stop away, min away, mins away, minutes away, nearby, near you, around the corner, approaching")
        add(OUT, PAST, words = "with our rider, with the rider, with rider, with our agent, with our delivery agent, with delivery agent")
        add(PACK, words = "pack, packed, packing, pckd, boxed, wrapped, पैक")
        add(PACK, NOUN, words = "पैकिंग")
        add(PACK, PAST, words = "ready to ship, ready to dispatch, ready for dispatch, ready to be shipped, ready for shipping, ready to be dispatched")
        add(CONFIRM, words = "confirm*, placed, accept, accepted, booked, book, registered, approved, created, logged, ordered, lag, darj, preparing, prepared, being prepared, cooking, stitched, दर्ज, स्वीकार, स्वीकृत, कन्फर्म, पक्का, पुष्टि, बुक")
        add(CONFIRM, PAST, words = "thank you for your order, thanks for your order, thank you for ordering, thanks for ordering, thank you for shopping, thanks for shopping, thank you for your purchase, thanks for your purchase, thank you for the order, thanks for the order, processing, being processed, being made, in the kitchen")
        add(PICK, words = "pick, picked, picking, picks, collect, collected, collecting, collects, utha, uthaya, uthayeng*, uthane, le liya, le li, le liye, le ja*, le len, le lein, lene, lenge, उठा*, ले लिया, ले ली, ले जा*, ले लें, लेने, लेंगे")
        add(PICK, NOUN, words = "pickup, pick up, pickups, collection, पिकअप, पिक अप")
        add(PICK, WAIT, words = "ready for pickup, ready for pick up, ready for collection, ready to collect, ready to be collected, ready to pick up, awaiting collection, awaiting pickup, awaiting your collection, waiting for you, waiting for you to collect, ready for you, available for pickup, available for collection")
        add(TRY, words = "locate, find, attempted, tried, trying, try, tries, retry, retrying, reattempt*, visited, koshish, prayas, कोशिश, प्रयास")
        add(TRY, NOUN, words = "attempt, attempts")
        add(HOLD, PAST, words = "holds, held, hold, on hold, stuck, stopped, detained, paused, halted, ruka, ruki, ruke, ruk, atka, atki, atak, roka, roki, rok, phansa, fansa, phasa, रुका, रुकी, रुक, अटका, अटकी, अटक, रोका, रोकी, रोक, फंसा, फंसी")
        add(DELAY, PAST, words = "delay, delayed, delays, late, running behind, behind schedule, longer than, taking longer, more time, rescheduled, reschedule ho, reschedule kar, later than, postponed, der ho, der se, deri, vilamb, revised, देरी, देर, विलंब, new delivery date, new date, nayi tarikh, नई तारीख, लेट")
        add(CANCEL, words = "called off, निरस्त, cancel*, cancl*, radd, रद्द, कैंसल*, कैंसिल*")
        add(CANCEL, NOUN, words = "cancellation")
        add(BACK, words = "return ho, return kar, रिटर्न हो, रिटर्न कर, returned, returning, rto, r t o, lauta*, laut*, लौट*")
        add(BACK, NOUN, words = "return to sender, return to seller, return to shipper, return to warehouse, return to origin")
        add(HOMEWARD, words = "wapas, vapas, vapis, wapis, वापस, back to, way back, going back, coming back")
        add(SEND, HOMEWARD, words = "sent back, send back")
        add(CONTEXT, words = "return, returns, reverse, exchange, rma, wapasi, vapasi, vaapsi, रिटर्न, वापसी, एक्सचेंज")
        add(REFUND, words = "refund*, रिफंड*, धनवापसी")

        add(READY, words = "ready, taiyar, tayyar, taiyaar, tayar, तैयार")
        add(AVAILABLE, words = "available, uplabdh, उपलब्ध")
        add(WAIT, words = "waiting, awaiting, awaits, waits, intezar, intezaar, इंतजार")
        add(KEPT, words = "rakh diya, rakh di, rakh diye, रख दिया, रख दी, रख दिए, rakha, rakhi, rakhe, kept, placed at, placed in, stored, is in, is at, are at, now at, now in, रखा, रखी, रखे")
        add(ABSENT, PAST, words = "undelivered, undeliverable, were out, were away, was locked, missed you, not available, not at home, not home, no one, nobody, no response, no answer, not reachable, unreachable, not answered, not answering, locked, door locked, premises closed, refused, incomplete address, address incomplete, address not found, wrong address, incorrect address, ghar band, taala, koi nahi, घर बंद, ताला, कोई नहीं, पता अधूरा, पता गलत")
        add(PENDING, words = "pending, awaiting, awaited, required, needed, unpaid, incomplete, unclear, due")
        add(REQUEST, words = "request, req, rma, anurodh, अनुरोध, रिक्वेस्ट")
        add(STARTED, words = "initiated, processed, credited, issued, started, begun, jama, shuru, जमा, शुरू, जारी")

        add(ORDER, words = "order, orders, ordr, purchase, ऑर्डर, आर्डर")
        add(THING, words = "parcel*, package, packages, packet, pkt, pkg, pkgs, shipment*, consignment*, item, items, article, product, products, box, saman, samaan, saaman, mail, cargo, पार्सल, पैकेट, पैकेज, शिपमेंट, सामान, कन्साइनमेंट")
        add(YOU, words = "you, u, aapko, apko, aap tak, aap, customer, recipient, consignee, addressee, receiver, grahak, आपको, आप, आप तक, ग्राहक, प्राप्तकर्ता")
        add(DOOR, words = "door, doorstep, home, house, residence, address, gate, porch, reception, security, guard, neighbour*, neighbor*, watchman, mailbox, letterbox, desk, lobby, family, front, darwaz*, ghar, pate, pata, padosi, chowkidar, your office, घर, पते, पता, दरवाज*, पड़ोसी, गार्ड, चौकीदार")
        add(HUB, words = "hub, hubs, centre, center, centres, facility, gateway, city, town, shehar, sheher, shahar, sorting, depot, station, airport, terminal, शहर, केंद्र, सेंटर, हब, स्टेशन, गोदाम")
        add(HUB, OFFICE, words = "post office, branch, our office, local office, delivery office, डाकघर, शाखा")
        add(HUB, SELLER, words = "warehouse, godown, fulfilment, fulfillment")
        add(POINT, words = "counter, locker, lockers, kiosk, pickup point, pick up point, collection point, service point, parcel shop, drop point, pickup counter, pickup store, pickup centre, pickup center, काउंटर, लॉकर")
        add(POINT, SELLER, words = "store, shop, outlet, showroom, स्टोर, दुकान, dukaan, dukan")
        add(SELLER, words = "seller, sender, shipper, merchant, vendor, nursery, factory, workshop, kitchen, restaurant, bank, विक्रेता, प्रेषक, बैंक")
        add(RIDER, words = "lekar, leke, लेकर, saathi, sathi, साथी, vehicle, rider, riders, agent, executive, associate, valet, postman, postwoman, डाकिया, डाकिए, dakiya, bike, van, truck, scooter, delivery boy, delivery man, delivery person, delivery guy, delivery hero, delivery staff, delivery team, karmchari, कर्मचारी, राइडर, एजेंट, डाकिया, डिलीवरी बॉय, डिलीवरी एजेंट")
        add(COURIER, words = "courier, couriers, courier partner, delivery partner, logistics partner, shipping partner, logistics, carrier, speed post, कूरियर, कुरियर")
        add(CUSTOMS, words = "customs, custom, कस्टम, कस्टम्स, सीमा शुल्क")
        add(MONEY, words = "₹, £, $, €, inr, usd, aed, gbp, rs, inr, cash, amount, money, payment, paise, paisa, rupay*, rupees, cod, duty, tax, fee, fees, पैसे, पैसा, राशि, रुपये, रुपए, रकम, भुगतान, नकद, शुल्क")

        add(WILL, words = "going to, about to, set to, waiting to, yet to be, on track to, will, shall, ll, would, to be, can, may, might, should, must, expected, expect, scheduled, due, eta, est, estimated, soon, shortly, sakta, sakti, sakte, सकता, सकती, सकते")
        add(NOT, words = "not, no, never, cannot, unable, couldn t, couldnt, can t, cant, wasn t, wasnt, isn t, isnt, hasn t, hasnt, haven t, havent, didn t, didnt, failed to, without, nahi, nahin, nhi, nahee, नहीं, नही, न")
        add(NOT, WILL, words = "won t, wont, will not, shall not")
        add(NOT, ASK, words = "do not, don t, dont, never share, na karein, न करें, न दें")
        add(IF, words = "if, once, when, whenever, until, unless, in case, as soon as, or else, otherwise, agar, yadi, jab, jaise hi, warna, varna, अगर, यदि, जब, जैसे ही, वरना")
        add(AFTER, words = "after, before, baad, pehle, upon, on delivery, बाद, पहले")
        add(YET, words = "yet, abhi tak, अभी तक")
        add(NOW, words = "now, finally, ab, अब")
        add(NOW, AGAIN, words = "again, once more, dobara, phir, fir, phir se, back on, फिर, फिर से, दोबारा")
        add(TODAY, words = "am, pm, baje, बजे, today, today s, tonight, 2day, aaj, this morning, this afternoon, this evening, shaam, sham, आज, शाम, any moment")
        add(LATER, words = "tomorrow, tmrw, tmw, tomo, kal, कल, next working day, next business day, monday, tuesday, wednesday, thursday, friday, saturday, sunday, mon, tue, wed, thu, fri, sat, sun, jan, feb, mar, apr, may, jun, jul, aug, sep, sept, oct, nov, dec, january, february, march, april, june, july, august, september, october, november, december, जनवरी, फरवरी, मार्च, अप्रैल, मई, जून, जुलाई, अगस्त, सितंबर, सितम्बर, अक्टूबर, नवंबर, नवम्बर, दिसंबर, दिसम्बर, din, days, day, दिन, तारीख, tarikh")
        add(MINUTES, words = "min, mins, minute, minutes, मिनट")
        add(BY, words = "bhitar, andar, भीतर, अंदर, by, before, within, between, latest, tak, तक, till")
        add(PAST, words = "gaya, gayi, gaye, gya, gyi, gai, diya, diye, di, dia, liya, li, chuka, chuki, chuke, hua, hui, hue, kiya, kiye, paya, paaya, paye, paaye, payi, saka, saki, sake, pada, padi, गया, गई, गयी, गए, गये, दिया, दी, दिए, दिये, लिया, ली, चुका, चुकी, चुके, हुआ, हुई, हुए, किया, किए, की गई, पाया, पाई, सका, सकी, सके, पड़ा")
        add(GOING, words = "raha, rahi, rahe, rha, rhi, rhe, रहा, रही, रहे, being")
        add(INFINITIVE, words = "hone, karne, jaane, hone par, hote hi, होने, करने, जाने, होते ही")
        add(DONE, words = "complete, completed, done, successful, successfully, success, safal, poora, poori, सफल, सफलतापूर्वक, पूरा, पूरी, संपन्न")
        add(FAIL, words = "failed, fail, failure, unsuccessful, vifal, asafal, विफल, असफल, फेल, unsuccessfully")
        add(WE, words = "we, it, they, he, she, i, hum, humne, hamne, हमने, हम, has, have, had, was, were, and, but, lekin, par, aur, और, लेकिन, पर, &")

        add(ADVERT, words = "off, offer, offers, sale, discount*, coupon*, cashback, free, next order, agle order, agla order, your next, shop now, order now, buy now, shop again, promo, voucher*, get, win, earn, ऑफर*, छूट, सेल, मुफ्त, अगले ऑर्डर, अगला")
        add(POLICY, words = "shartein, sharte, niyam, terms and conditions, t and c, disclaimer, liable, liability, responsible, responsibility, policy, terms, t c, conditions, jurisdiction, warranty, claim, claims, eligible, zimmedar, jimmedar, sharten, शर्तें, जिम्मेदार, नियम, window, days of, never ask, anyone else, always")
        add(ASK, words = "rakhein, rakhiye, rakhna, rakhen, रखें, रखिए, please, kindly, pls, plz, call, track, rate, keep, carry, show, share, visit, check, click, tell, enter, reply, contact, ensure, accept only, report, write, pay, review, view, see, kripya, कृपया, use, provide, manage, need, want, know")
        add(LABEL, words = "code, otp, pin, charge, charges, address, date, time, slot, status, update, updates, alert, instruction, instructions, details, id, no, number, note, feedback, experience, proof, attempt, attempts, option, options, preference, preferences, service, kiosk, कोड, ओटीपी, नंबर, सेवा")
        add(STOP, words = "original, last mile, ke liye, ke lie, k liye, liye, out of stock, is out of stock, are out of stock, was out of stock, went out of stock, had to, when you were, when we, when our, jab hum, जब हम, जब हमारा, to, due to, please note, the, a, an, your, ur, our, my, is, are, be, been, am, of, for, from, with, at, in, on, or, so, as, this, that, these, its, their, his, her, new, dear, hi, hello, hey, good, great, news, thanks, thank, sorry, regret, unfortunately, oops, yay, hurray, ps, just, also, still, already, only, here, there, where, via, through, all, any, some, one, two, part, ref, awb, tracking, tracker, waybill, docket, trk, live, love, enjoy, happy, congratulations, note, special, second, first, next, remaining, rest, other, another, more, than, near, up, over, then, who, what, how, do, does, did, " +
            "ka, ki, ke, ko, se, me, mein, may, hai, hain, ho, kar, karke, bhi, ne, pe, wala, wali, wale, aapka, aapki, aapke, apka, apki, apke, hamara, hamare, hamari, humara, humare, jaldi, koi, ek, is, us, yeh, ye, woh, shukriya, dhanyavaad, dhanyawad, namaste, namaskar, saath, sath, yahan, wahan, alag, baaki, baki, " +
            "का, की, के, को, से, में, है, हैं, हो, कर, भी, ने, आपका, आपकी, आपके, हमारा, हमारे, हमारी, एक, यह, वह, इस, उस, धन्यवाद, शुक्रिया, नमस्ते, जल्द, जल्दी, नया, नई, अपना, अपने, दूसरा, दूसरी, कोई, लिए, साथ, द्वारा, खेद, माफ, कीजिए, ट्रैकिंग, प्रिय, संख्या")
    }

    private val FUTURE = Regex("(?:eg[aie]|[eio]ng[ei]|ung[ai]|\\bhog[ai]|ेगा|ेगी|ेगे|ेंगे|ेंगी|एगा|एगी|एंगे|एंगी|येगा|येगी|होगा|होगी|होंगे|ूंगा|ूंगी)$")
    private val NOT_FUTURE = setOf("mega", "omega", "vega", "bodega")
    /** Chat spelling, read as the word it stands for. */
    private val SHORT = mapOf("d" to "the", "r" to "are", "n" to "and", "ur" to "your", "u" to "you", "b" to "be", "wid" to "with", "ll" to "will")
    private val MINUTES_GLUED = Regex("\\d{1,2}mins?")
    private val CLOCK = Regex("\\d{1,2}(?:am|pm)")
    private val SHORT_FORMS = setOf("rs", "no", "nos", "est", "exp", "mr", "mrs", "ms", "dr", "ref", "approx", "amt", "ord", "qty", "st")

    fun saysOf(word: String): Set<Say> {
        val found = whole[word] ?: (word.length downTo 2).firstNotNullOfOrNull { stems[word.substring(0, it)] } ?: emptySet()
        if (word.length > 3 && word !in NOT_FUTURE && FUTURE.containsMatchIn(word)) return found + WILL
        if (word.endsWith("ing") && word != "bring" && found.any { it in EVENTS }) return found - PAST + GOING
        return if (CLOCK.matches(word)) found + TODAY else if (MINUTES_GLUED.matches(word)) found + MINUTES else found
    }

    private fun isWordChar(c: Char) = c.isLetterOrDigit() || isMark(c)

    fun sentences(text: String): List<Sentence> {
        val out = ArrayList<Sentence>()
        var words = ArrayList<Token>()
        var part = 0
        var start = 0
        var i = 0
        var closing: Char? = null
        var signs = false
        var dashed = false
        fun close(at: Int, question: Boolean) {
            if (words.isNotEmpty()) out += Sentence(phrases(text, words), question, start, at, signs, dashed)
            words = ArrayList()
            part = 0
            start = at
            closing = null
            signs = false
            dashed = false
        }
        while (i < text.length) {
            val c = text[i]
            if (isWordChar(c)) {
                val from = i
                var digits = false
                while (i < text.length && (isWordChar(text[i]) || text[i] in "-." && i + 1 < text.length &&
                        (text[i + 1].isDigit() && (digits || text[i] == '-') || digits && text[i] == '-' && isWordChar(text[i + 1])))
                ) {
                    if (text[i].isDigit()) digits = true
                    i++
                }
                words.add(Token(from, i, part, closing != null))
                continue
            }
            val next = text.getOrNull(i + 1)
            when (c) {
                closing -> if (c != '\'' || next == null || !next.isLetter()) { closing = null; part++ }
                '₹', '£', '$', '€' -> words.add(Token(i, i + 1, part, closing != null))
                '(', '[', '"', '“' -> { part++; closing = mapOf('(' to ')', '[' to ']', '“' to '”')[c] ?: c }
                '\'' -> if (next?.isLetter() == true && text.getOrNull(i - 1)?.isLetterOrDigit() != true) { part++; closing = c }
                '?' -> close(i + 1, true)
                '!', '।', '|', ';', '\n' -> close(i + 1, false)
                '.' -> {
                    val last = words.lastOrNull()?.let { text.substring(it.from, it.to).lowercase() }
                    if ((next == null || next == ' ' || next.isUpperCase()) && last !in SHORT_FORMS) close(i + 1, false)
                }
                ',', '+' -> part++
                ':' -> { if (part == 0) signs = true; part++ }
                '-', '–', '—', '~' -> if (next == ' ' || text.getOrNull(i - 1).let { it == null || it == ' ' || it == '.' }) { part++; dashed = true }
                else -> if (c.isSurrogate() || Character.getType(c) == Character.OTHER_SYMBOL.toInt()) close(i + 1, false)
            }
            i++
        }
        close(text.length, false)
        return out
    }

    /** Joins the words of a known phrase, up to six, the longest first. */
    private fun phrases(text: String, at: List<Token>): List<Word> {
        val low = at.map { t -> fold(text.substring(t.from, t.to)).let { SHORT[it] ?: it } }
        val out = ArrayList<Word>()
        var i = 0
        while (i < at.size) {
            var n = if (low[i] in phraseStarts) minOf(6, at.size - i) else 1
            while (n > 1 && (at[i + n - 1].part != at[i].part || !phrase(low, i, n))) n--
            val key = if (n > 1) low.subList(i, i + n).joinToString(" ") else low[i]
            out += Word(text.substring(at[i].from, at[i + n - 1].to), saysOf(key), at[i].part, at[i].from, at[i + n - 1].to, at[i].enclosed)
            i += n
        }
        return out.mapIndexed { k, w ->
            // "delivery centre", "delivery code": the noun only describes the next one.
            val next = out.getOrNull(k + 1)
            val describes = w.has(NOUN) && !w.has(TRY) && next != null && next.part == w.part &&
                (next.says.any { it == LABEL || it == HUB || it == RIDER || it == POINT || it == COURIER || it == MONEY }) && !next.has(TRY)
            val numbers = w.low == "no" && next?.raw?.get(0)?.isDigit() == true
            if (describes || numbers || w.event != null && next?.has(LABEL) == true && next.low in setOf("status", "update", "updates", "alert", "details")) {
                Word(w.raw, setOf(STOP), w.part, w.from, w.to, w.enclosed)
            } else {
                w
            }
        }
    }

    private fun phrase(low: List<String>, i: Int, n: Int): Boolean {
        val key = low.subList(i, i + n).joinToString(" ")
        return key in whole || n == 2 && (key.length downTo low[i].length + 2).any { key.substring(0, it) in stems }
    }
}
