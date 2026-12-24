package com.grs.sms.sorting

import com.grs.sms.sorting.Idea.*

/** What a word can be evidence of. No single idea decides a category; [Facts] combines them. */
internal enum class Idea {
    // money
    DONE, MOVE, FAILED, BALANCE, DUE, ACCOUNT, RAIL, BILL, REFUND, LOAN,
    // one-time codes
    OTP, CODE, PIN, USE, LOGIN,
    // things on their way
    PARCEL, GOODS, DELIVER, SHIP, MOTION, DEPOT, RIDER, ORDERED, CANCELLED,
    // journeys, visits, services: "arriving" and "ready" mean something else beside these
    VISIT, STATE,
    // selling
    OFFER, CALL_TO_ACTION, PRICE, PERK, HURRY, SMALL_PRINT,
    // scams
    LURE, THREAT, INSTITUTION, ASK,
    // reading an amount, once a message is known to be about money (money/MoneyWords.kt)
    OUT, IN, SEND, BACK, WILL, STATEMENT, SETUP, OWN, CARD, CREDIT_CARD, DEBIT_CARD, WALLET, LIMIT, MINIMUM, TOTAL, CHARGE, EDGE, ASIDE, NOT,
}

/**
 * General vocabulary per idea, in English, Hinglish and Hindi, with a short set for Arabic, Chinese, German and Malay.
 * `*` ends a stem. A longer entry wins over the shorter ones inside it, so "debit card" is not a debit; an entry under
 * null only hides the words it holds.
 */
internal object Lexicon {
    class Node {
        val next = HashMap<Char, Node>()
        var word: List<Idea>? = null
        var stem: List<Idea>? = null
    }

    val root = Node()

    /** Scam words overlap the others ("could not deliver"), so they have their own tree and hide nothing. */
    val scamRoot = Node()
    private val SCAM = setOf(LURE, THREAT, INSTITUTION, ASK)

    /** Scripts written without spaces, or with prefixes joined on: a word may start anywhere. */
    fun isJoined(c: Char) = c in '\u0600'..'\u06FF' || c in '\u3400'..'\u9FFF'

    /** Marks count, or Hindi vowels would split words. */
    fun isLetter(c: Char) = Character.isLetter(c) || when (Character.getType(c).toByte()) {
        Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK -> true
        else -> false
    }

    private fun add(vararg ideas: Idea, words: String) {
        val (scam, other) = ideas.partition { it in SCAM }
        if (scam.isNotEmpty()) grow(scamRoot, scam, words)
        if (other.isNotEmpty() || ideas.isEmpty()) grow(root, other, words)
    }

    internal fun grow(root: Node, ideas: List<Idea>, words: String) {
        for (raw in words.split(',', '\n')) {
            val entry = normalise(raw).trim().lowercase()
            if (entry.isEmpty()) continue
            val stem = entry.endsWith("*") || isJoined(entry.last())
            var node = root
            for (c in entry.removeSuffix("*")) node = node.next.getOrPut(c) { Node() }
            if (stem) node.stem = node.stem.orEmpty() + ideas else node.word = node.word.orEmpty() + ideas
        }
    }

    init {
        add(words = """delivered to your email, delivered to your inbox, delivered by email, reaches your bank, reach your bank, reach your account, tried to reach you, trying to reach you, unable to reach you, free delivery in, delivery in, delivery within, on delivery, on delivry, in order to, credit score, credit limit,
            available limit, cash back guarantee, call centre, call center, customer care, home delivery available, card holder,
            paid leave, well received, make sure, order by, thank you for your order in""")

        add(DONE, words = """debited, credited, spent, withdrawn, paid, sent, received, recd, rcvd, deducted, deposited, transferred, transfered,
            charged, added, posted, collected from, swiped, settled, reversed, disbursed, cleared, dr, cr, loaded, auto debited, cut from, withdrew, remitted,
            topped up, purchased, you made, is done, done on, done at, done using, used for, used at, was used, has arrived in, gone from,
            kat gaya, kat gaye, kat gayi, kata, kate, kati, kaat*, nikale, nikala, nikali, jama, bhej diye, bheje, bheja gaya, mil gaye, mile, prapt, add ho*, credit ho*,
            credit hu*, debit ho gay*, debit hu*, pay ho*, pay kiya, pay kiye, kharch*, bhugtan hua, aa gaye, aa gayi,
            जमा, निकाले, निकाला, निकासी, डेबिट, क्रेडिट, काटे, काटा, कट गए, कट गये, कटे, भेजे, प्राप्त, खर्च, भुगतान किया,
            تم خصم, تم إيداع, تم ايداع, تم سحب, تم تحويل, تم الدفع, تم دفع, تم شراء, تم استلام, تم إضافة, خصمنا, 消费, 支出, 支付, 转账, 转入, 转出, 存入, 入账, 扣款, 收到, 取款, 已付,
            abgebucht, gebucht, eingegangen, überwiesen, bezahlt, gutgeschrieben, belastet, kartenzahlung, gutschrift, abbuchung, lastschrift, zahlungseingang, abgehoben,
            telah dibayar, telah diterima, didebit*, dikredit*, dipindahkan, dikeluarkan, afschrijving, bijschrijving""")
        add(MOVE, words = """debit, credit, debits, credits, payment, payments, purchase, purchases, withdraw*, wdl, wdrl, pos, transfer, transfers, transaction*, txn*, trxn*, tap pay, tap to pay, contactless, trf, tfr, deposit, deposits,
            spend, charge, charges, salary, dividend, interest, be debit*, be credit*, be deduct*, be charg*, be transferr*, be paid, get credited,
            be auto*, auto debit*, autodebit*, will leave, goes out, going out, taken from, contribution, kharcha, bhugtan, len den, katega, katenge, kat jayeg*,
            भुगतान, लेनदेन, लेन देन, ट्रांजैक्शन, ट्रांसफर, कटेंगे, कटेगा, वेतन, पेंशन, ब्याज, खरीद, خصم مبلغ, إيداع, ايداع, سحب, تحويل, عملية, شراء, دفعة, راتب, 交易, 工资, 付款, 汇款,
            zahlung, überweisung, umsatz, gehalt, abhebung, bayaran, pindahan, transaksi, pengeluaran, belian, pembelian, gaji""")
        add(FAILED, words = """declined, decline, failed, failure, fail, fails, unsuccessful, not successful, rejected, bounced, dishonoured, unpaid, returned unpaid, blocked a, blocked this,
            could not be processed, couldn t be processed, couldn t, could not, unable to, didn t go through, did not go through, not processed, not completed, could not be completed, reversal, rev, frozen, cancelled by bank, insufficient,
            fail ho*, nahi ho paya, nahi ho paaya, nahi hua, asafal, vifal, विफल, असफल, फेल, अस्वीकृत, नहीं हो सका, नहीं हो पाया, رفض, مرفوض, فشل, فشلت, لم تتم, 失败, 拒绝, 被拒,
            abgelehnt, fehlgeschlagen, nicht durchgeführt, gagal, ditolak, tidak berjaya""")
        add(BALANCE, words = """balance, bal, avl, avlbl, avbl, avlbal, balances, minimum balance, outstanding, statement, stmt, overdrawn, overdraft, baki, bacha, bache, shesh, bakaya, बैलेंस, शेष, बैलेन्स, स्टेटमेंट, बकाया,
            رصيد, الرصيد, كشف حساب, 余额, 账单, kontostand, saldo, kontoauszug, abrechnung, baki akaun, penyata""")
        add(DUE, words = """due, dues, overdue, payable, total due, amount due, min due, minimum due, falls due, pay by, matures, maturity, deya, bharna, bharein, देय, अंतिम तिथि, ड्यू, مستحق, 到期, 应还, 还款, fällig, tertunggak, perlu dibayar""")
        add(ACCOUNT, words = """wallet, account, accounts, a c, acct, acc, ac no, debit card, credit card, card, cards, atm card, prepaid card, cr card, savings, checking, current account, bank account, pay balance, passbook, locker rent,
            bachat khat*, bachat khaat*, khata, khaate, khate, khaata, khaatey, खाता, खाते, खातें, कार्ड, वॉलेट, वालेट, क्रेडिट कार्ड, डेबिट कार्ड, حساب, بطاق, محفظ, 账户, 信用卡, 借记卡, 储蓄卡, 银行卡, 帐户, 户口, konto, karte, kreditkarte, girokonto, girocard, akaun, kad, kad kredit, kad debit, rekening""")
        add(RAIL, words = """upi, imps, neft, rtgs, nach, ach, ecs, atm, cdm, mandate, e mandate, emandate, autopay, auto pay, standing instruction, standing order, direct debit, direct deposit, bank transfer, wire, paynow, payid, zelle, venmo,
            faster payment, sepa, emi, emis, kist, kisht, installment, instalment, pay later, paylater, chq, cheque, check no, fastag, cash deposit, vpa, यूपीआई, चेक, ईएमआई, एटीएम, دفع آلي, صراف, dauerauftrag, duitnow, fpx, giro, fixed deposit, fd, rd, recurring deposit, sip""")
        add(BILL, words = """bill, bills, invoice, policy, premium, recharge, recharged, plan, pack, data pack, postpaid, prepaid, subscriber, consumer, connection, meter, electricity, water, gas, broadband, dth, maintenance, school fee, tuition, term fee, rent receipt, membership, subscription,
            talktime, validity, bijli, बिल, रिचार्ज, प्रीमियम, बिजली, पॉलिसी, الفاتورة, فاتورة, 账单号, 话费, rechnung, tarif, bil, insurance, challan""")
        add(REFUND, words = """refund*, reversed to source, wapas, वापस, रिफंड, रिफ़ंड, استرداد, 退款, erstattung, erstattet, rückerstattung, bayaran balik""")
        add(LOAN, LURE, words = """loan, loans, personal loan, gold loan, instant cash, credit line, लोन, ऋण, قرض, 贷款, kredit, darlehen, pinjaman""")

        add(OTP, words = """otp, otps, o t p, one time password, one time passcode, one time pin, one time code, one time verification, verification code, verification number, verification pin, security code, login code, log in code, sign in code, signin code, passcode, authentication code, authorisation code, authorization code, access code, confirmation code,
            netcode, mtan, tan, magic code, secret code, secret number, temporary password, temporary code, 2fa code, delivery code, ओटीपी, ओ टी पी, सत्यापन कोड, رمز التحقق, رمز التأكيد, رمز الدخول, رمز التفعيل, رمز لمرة, كلمة المرور, 验证码, 驗證碼, 校验码, 动态码, 动态密码, 一次性密码,
            bestätigungscode, sicherheitscode, anmeldecode, verifizierungscode, einmalcode, abholcode, liefercode, paketcode, prüfcode, aktivierungscode, einmalpasswort, einmalkennwort, freischaltcode, zugangscode, kod pengesahan, kod keselamatan, kata laluan, nombor tac, tac""")
        add(CODE, words = "code, कोड, رمز, kod, कोड़, 代码")
        add(PIN, words = "pin, password, pwd, पासवर्ड, पिन, 密码, passwort, kennwort, kode")
        add(USE, words = """use, enter, type, key in, input, submit, share, give, tell, show, provide, quote, do not share, don t share, dont share, never share, not share, daal*, dalein, dalen, dale, daale, batay*, batao, bata*, dein, dijiye, share kar*, istemal*, istemaal*, darj kar*,
            डालें, दर्ज कर*, बताएं, बताएँ, बताइए, साझा, उपयोग, इस्तेमाल, أدخل, ادخل, استخدم, لا تشارك, 输入, 使用, 勿告, 请勿, eingeben, geben, verwenden, nutzen, masukkan, gunakan, jangan kongsi""")
        add(LOGIN, words = """log in, login, logging in, log into, sign in, signin, sign up, signup, verify, verifies, verifying, confirm, authorise, authorize, authenticate, approve, complete, register, activate, reset, validate, e sign, esign, link your, unlock,
            लॉगिन, सत्यापित, पुष्टि, सत्यापन, تسجيل, تأكيد, تفعيل, 登录, 注册, 确认, anmelden, anmeldung, bestätigen, freigeben, log masuk, sahkan""")

        add(PARCEL, words = """parcel*, cargo, package, packages, pkg, pkgs, packet, shipment*, consignment*, courier*, awb, docket, waybill, airway bill, tracking no, tracking id, tracking number, speed post, registered post, article,
            पार्सल, पैकेट, पैकेज, कूरियर, कुरियर, शिपमेंट, स्पीड पोस्ट, شحن, طرد, الطرد, 包裹, 快递, 快件, paket, päckchen, sendung, bungkusan, kiriman, penghantaran""")
        add(PARCEL, MOTION, words = "return pickup, return pick up, reverse pickup, reverse pick up, exchange pickup")
        add(GOODS, words = """order, orders, ordr, item, items, product, products, cylinder, refill, medicine, medicines, meds, meal, food, lunch, dinner, groceries, grocery, basket, pizza, biryani, burger, khana, saman, saaman, samaan, saamaan, purchase order, replacement, exchange, return, returns, furniture, sofa, mattress, kit, welcome kit, cheque book, chequebook, checkbook, चेक बुक, चेकबुक, पासबुक, cans, milk, cake, bouquet, flowers, gift hamper, prescription order,
            ऑर्डर, आर्डर, सामान, सिलेंडर, सिलिंडर, दवा, दवाइयां, खाना, طلبك, الطلب, طلبيت, طلب, 订单, 外卖, 餐, 商品, bestellung, artikel, ware, pesanan, barang""")
        add(DELIVER, words = """deliver, delivers, delivered, delivering, delivery, deliveries, delivr*, delvr*, delvd, delvery, dlvr*, dlvd, dlvry, deliverd, delived, डिलीवर*, डिलिवर*, डिलीवरी, वितरण, वितरित, تسليم, توصيل, التسليم, 派送, 配送, 送达, 派件, 投递, 签收, 送货,
            zugestellt, zustellung, zustellen, zusteller, geliefert, lieferung, liefern, dihantar, hantar, serahan""")
        add(DELIVER, MOTION, words = """will be delivered, be delivered, was delivered, is delivered, has been delivered, been delivered, delivered on, delivered to, delivered at, delivered by, delivered with""")
        add(SHIP, words = """ship, shipped, shipping, ships, ship ho*, ship kar*, dispatch*, despatch*, dispached, posted to your address, sent to your address, to your registered address, your door, aapke darwaz*, leaving our, left our, raste me*, raaste me*, raste mein, nikal chuk*, nikal gay*, nikal pad*, निकल चुक*, निकल गय*, निकल पड़*, रास्ते में, by post, by speed post, by courier, via courier, on its way, on the way, on their way, on his way, on way, en route, enroute, reach you, reaching you, will be with you, be with you, with you between, headed your way, out for, out 4, out with, in transit, transit, manifested, शिप, रवाना, डिस्पैच, تم شحن, خرجت, 已发货, 发货, 已寄出, 运输, versandt, versendet, verschickt, versand""")
        add(MOTION, words = """arrive, arrives, arrived, arriving, reach, reaches, reached, reaching,  picked up, pickup, pick up, pack ho*, packed, packing, being packed, handed, left at, left with, left the, has left, leaving, running late, late, delay*, held, on hold, stuck,
            re attempt*, reattempt*, attempt, attempts, attempted, missed you, tried, unavailable, not available, premises locked, door locked, returned to, being returned, collect, collection, ready, away, near you, nearby, approaching, front door, at your gate, ur gate, at gate, porch, neighbour, neighbor, reception, received by, receive, eta, expected, reschedul*, track, tracking, live location, customs, moved to, waiting for you, with you by, stops, out of delivery, address incomplete,
            mil jaye*, mil jaaye*, nikal*, raasta, pahunch*, pahuch*, pohoch*, pohonch*, aa raha, aa rahi, aa rahe, aayega, aayegi, ayega, aa gaya, aane wal*, bhej di*, der se, late hoga, taiyar, tayyar, taiyaar, darwaz*, le jaiye, le jayein, pickup kar*,
            मिल जाए*, निकल*, पहुंच*, पहुँच*, पहुच*, आएगा, आएगी, आ रहा, आ रही, भेज दि*, भेज दी, भेजा गया, भेजी गई, तैयार, पैक, देरी, दरवाजे, في الطريق, الطريق, وصل, جاهز, تأخر, 送到, 到达, 已到, 取件, 途中, 预计, 自提,
            unterwegs, eingetroffen, abholbereit, abhol*, heute zwischen, verspätet, ankunft, dalam perjalanan, telah sampai, sampai, tiba, sedia diambil""")
        add(DEPOT, words = """your home, your doorstep, your place, aapke ghar, the counter, counter par, store se, hub, hub locker, pickup point, warehouse, depot, facility, sorting centre, sorting center, distribution center, distribution centre, fulfilment, fulfillment, sort facility, seller, the store, packstation, filiale, parcel shop, popstation, locker, gudang, 仓库, 分拣, مستودع""")
        add(RIDER, words = """rider, riders, postwoman, delivery staff, field executive, delivery associate, delivery partner, delivery agent, delivery boy, delivery executive, delivery man, delivery person, delivery guy, delivery hero, agency boy, our agent, our executive, our courier, dasher, shopper, postman, valet, डिलीवरी बॉय, डिलीवरी पार्टनर, डाकिया, राइडर, मندوب, السائق, المندوب, 骑手, 快递员, 配送员, fahrer, bote, penghantar""")
        add(RIDER, VISIT, words = "captain, driver partner")
        add(ORDERED, words = """confirmed, placed, accepted, prepared, preparing, being prepared, out of stock, substituted, swapped, wrapped, boxed, sealed, crafted, being made, stitched, baked, oven, kitchen, cooking, processing, booked at, bag, unavailable, mil gaya, ban raha, ban rahi, confirm ho*, कन्फर्म, स्वीकार, تأكيد طلبك, قيد التحضير, 已接单, 已下单, bestätigt, eingegangen, disahkan, sedang disediakan""")

        add(CANCELLED, words = """cancelled, canceled, cancel ho*, cancel kar di*, radd, रद्द, कैंसल*, कैंसिल*, إلغاء, 已取消, storniert, dibatalkan""")

        add(VISIT, words = """flight, flights, train, trn, trains, bus, metro, pnr, hotel, homestay, check in, checkin, boarding, gate change, trip, ride, rides, cab, cabs, taxi, auto driver, seat, seats, appointment, appt, doctor, clinic, hospital, lab, report, reports, technician, engineer, professional, plumber, electrician, visitor, guest, guests, library, passport, visa, ticket, tickets, booking, reservation, table for, class, classes, school, meeting,
            complaint, service request, email, e mail, application, certificate, power, outage, test, interview, vehicle, luggage, baggage, sample, parent, parents, movie, show, resume, membership card details, उड़ान, ट्रेन, बस, टिकट, अपॉइंटमेंट, स्कूल, बुकिंग, رحلة, موعد, حجز, 航班, 列车, 预约, 医院, 诊所, flug, zug, termin, arzt, buchung, penerbangan, janji temu, temujanji, tempahan""")
        add(STATE, words = """expire, expires, expired, expiring, expiry, ends tomorrow, booked, successful, successfully, activated, active, deactivated, completed, scheduled, cancelled, canceled, renewed, registered, generated, reminder, maintenance, used, regret, updated, suspended, khatam, samapt, समाप्त, दर्ज, सफल, انتهاء, تنتهي, 提醒, 到期, 取消, erinnerung, storniert, tamat, berjaya, peringatan""")

        add(OFFER, words = """free delivery, free home delivery, free shipping, free pickup, offer, offers, sale, sales, discount*, coupon*, voucher*, promo, promos, promo code, deal, deals, bogo, clearance, pre approved, preapproved, pre qualified, limit unlocked, lifetime free, life time free, no cost emi, zero cost emi, price drop, price dropped, prices, special price, lowest price, best price, supercoins, exclusive*, limited period, limited time, half price, buy one get one, making charges, brokerage, ready to be credited, ready to be disbursed, redeem, exchange your, scholarship,
            shop now, order now, buy now, book now and, apply now, abhi khel*, new arrivals, new collection, just launched, save big, save up to, save upto, super saver, mega, flash sale, black friday, great indian,
            chhoot, chhut, chhoot*, sasta, saste, sasti, dhamaka, bachat, muft, ऑफर, ऑफ़र, ऑफर्स, छूट, सेल, बचत, मुफ्त, मुफ़्त, सस्ता, धमाका, आवेदन करें, عرض, عروض, تخفيض, تخفيضات, خصم, خصومات, تنزيلات, مجان, 优惠, 折扣, 特价, 促销, 立减, 满减, 限时, 免费, 抢购, 大促,
            angebot*, rabatt*, gutschein*, sparen, reduziert, aktion, schlussverkauf, gratis, tawaran, diskaun, jualan, percuma, promosi, baucar, jimat""")
        add(CALL_TO_ACTION, ASK, words = """apply, avail, grab, hurry up, click, tap, download, install, upgrade, subscribe, missed call, give a missed call, know more, learn more, explore, join, visit us, visit your nearest, visit store, visit our, book now, book by, book today, book your, register today, register now, register free, enrol*, enroll*, invest, start a, start an, start your, order today, order online, compare, dial, shop, buy, play, try, switch to, renew now, call now, sms yes, pre order, sign up now, refer, invite,
            abhi book*, abhi dekh*, abhi order*, khelo, khelein, dekhiye, dekho, book kar*, download kar*, अभी करें, अभी बुक, बुक करें, खरीदें, आज ही, पधारें, आएँ, आएं, اشتر, اطلب الآن, احجز, سارع, تسوق, 点击, 立即, 抢, 下载, 购买, jetzt, bestellen, entdecken, beli, dapatkan, sertai, mohon""")
        add(CALL_TO_ACTION, BILL, words = "recharge now, recharge with, recharge today, recharge kar*, रिचार्ज करें, रिचार्ज कराएं")
        add(PRICE, words = """only, just, sirf, from rs, starting, starts at, starts from, starts, se shuru, upto, up to, worth, as low as, at just, at only, flat, extra, per month, a month, p m, p a, less than, सिर्फ, केवल, मात्र, तक, से शुरू, فقط, 仅, 仅需, 低至, nur, ab nur, hanya, serendah""")
        add(PERK, words = """free, win, wins, earn, earns, enjoy, enjoying, reward, rewards, bonus, cashback, cash back, points, prize, prizes, gift, gifts, gifting, perks, benefits, get, unlimited, welcome bonus, on us, double, triple, treat, craving, hungry, paayein, payein, paye, paaye, jeeto, jeetein, jeetne, maza, pao, paao, zero, dont miss, don t miss, loyalty, premium membership, members, vip,
            पाएं, पाएँ, जीतें, इनाम, उपहार, दोगुना, फ्री, اربح, هدية, مكافأة, 赢, 礼品, 积分, 返现, 赠, gewinnen, geschenk*, menang, hadiah, ganjaran""")
        add(HURRY, words = """hurry, today only, ends today, ends tonight, ends soon, ends sunday, till sunday, til sunday, this weekend, weekend, this week, last chance, last day, last few, today, tonight, now, immediately, urgent, urgently, final, asap, within, midnight, don t wait, few hours, 2day, valid till, valid today, valid only, festive, festival, diwali, new year, christmas, eid, season,
            aaj hi, abhi, jaldi, turant, आज, तुरंत, अभी, जल्दी, اليوم, الآن, فوراً, فورا, 今天, 今日, 马上, 本周, 尽快, heute, sofort, dringend, hari ini, segera""")
        add(SMALL_PRINT, words = """t c, t cs, tnc, tncs, tc apply, terms apply, conditions apply, opt out, optout, to stop, stop to, reply stop, text stop, txt stop, send stop, unsubscribe, unsub, msg data rates, msg data, rera, subject to market, शर्तें लागू, الشروط, 退订, 条款, abmelden, agb, tertakluk, terma""")

        add(LURE, words = """you won, you have won, you ve won, u won, u have won, number won, has won, winner, lottery, lucky draw, lucky winner, jackpot, prize, free gift, gift parcel, gift card, reward, rewards, reward points, refund, refunds, cashback, part time, work from home, wfh job, online job, job offer, earn, investment, invest, guaranteed, high returns, stock tips, crypto, bitcoin, forex, by mistake, mistakenly, wrongly sent, galti se, claim, claims, inheritance, selected for, shortlisted, kama*, ghar baithe, ghar se kaam, jeet, jeete, jeeta, jeeti, inaam, bonus, withdraw, hi mum, hi mom, hello mum, hi dad, compensation, eligible for, unclaimed,
            इनाम, लॉटरी, जीते, जीता, नौकरी, कमाएं, कमाएँ, कमाई, कमाओ, घर बैठे, गलती से, रिफंड, جائزة, ربحت, فزت, وظيفة, 中奖, 兼职, 赚钱, 高收益, gewonnen, gewinn, hallo mama, hallo papa, nebenjob, erstattung, anda menang, kerja sambilan""")
        add(THREAT, words = """verify now, verify your, verify immediately, block, blocked, blocks, suspend*, expire, expires, expired, expiring, deactivat*, disconnect*, locked, restricted, limited access, terminated, arrest*, warrant, legal action, legal notice, court, case, penalty, late fee, fine, unpaid, overdue, owed, outstanding, detained, held, on hold, returned, undelivered, undeliverable, delivery failed, failed delivery, could not deliver, couldn t deliver, unusual, suspicious, unauthorised, unauthorized, not updated, not update, illegal, if not you, not you, was not you, wasn t you, new payee, new device, login attempt, sign in attempt, debited from, incomplete address, incorrect address, wrong address, address galat, returns, last warning, cancelled, reactivate, redeliver*, re schedule, reschedule,
            naya number, new number, phone kho gaya, phone chori, phone is broken, broke my phone, lost my phone, handy ist kaputt, neue nummer, accident, giraftar*, jurmana, drugs, narcotics, money laundering, smuggl*, band, kat jayeg*, kaat di*, ruka, ruk gaya, galat, काट, बंद, ब्लॉक, निलंबित, जुर्माना, गिरफ्तार*, अवैध, पकड़ा, रुका, वारंट, मुकदमा, दुर्घटना, नया नंबर, إيقاف, حظر, تعليق, مخالفة, 冻结, 停用, 逮捕, 逾期, 异常, gesperrt, sperrung, abgelaufen, zurückgeschickt, mahnung, disekat, digantung, tertunggak, saman""")
        add(INSTITUTION, words = """bank, your account, netbanking, net banking, kyc, e kyc, ekyc, pan, pan card, aadhaar, aadhar, electricity, power supply, bijli, income tax, tax, hmrc, irs, dvla, gov, medicare, customs, police, cbi, officer, department, dept, ministry, court, royal mail, india post, indiapost, usps, ups, fedex, dhl, evri, hermes, dpd, aramex, post office, singpost, auspost, toll, e zpass, ezpass, challan, netflix, amazon, paypal, apple id, whatsapp team, telegram, dear customer, dear user, dear sir madam, sim card, sim, trai, sbi, hdfc, icici, axis, pnb, kotak, yono, debit card, credit card, your card, insurance, courier company, lic,
            बिजली, केवाईसी, बैंक, खाता, पुलिस, आयकर, आधार, पैन, कस्टम, सीबीआई, डाक, सीमा शुल्क, अधिकारी, البريد, البنك, بنك, الشرطة, حسابك, 银行, 警方, 海关, 快递, 税务, sparkasse, zoll, finanzamt, polizei, ihr konto, ihr paket, akaun anda, polis, lhdn""")
        add(ASK, words = """call, contact, verify, update, submit, reply, whatsapp, pay, return, reactivate, reschedule, re schedule, confirm, visit, speak, dial, redeem, claim, join, link, open, transfer, send, kholein, karein, kijiye, kijiyega, bhejein, करें, कॉल, खोलें, اتصل, اضغط, ادفع, 联系, 致电, 回复, anrufen, klicken, zahlen, bezahlen, bestätigen sie, hubungi, klik, bayar""")
    }
}
