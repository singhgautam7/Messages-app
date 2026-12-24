package com.grs.sms.money

import com.grs.sms.sorting.Idea
import com.grs.sms.sorting.Idea.*
import com.grs.sms.sorting.Lexicon

/** What the words around an amount can mean. Same tree and rules as [Lexicon]: longest entry wins, `*` ends a stem. */
internal object MoneyWords {
    val root = Lexicon.Node()

    private fun add(vararg ideas: Idea, words: String) = Lexicon.grow(root, ideas.toList(), words)

    init {
        add(words = "direct debit, fixed deposit, recurring deposit, statement period, credit score, mini statement, check your statement, minimum required, balance kam, kam balance, बैलेंस कम, कम बैलेंस, शेष कम")

        add(OUT, words = """debited, debit, debits, debiting, dr, deducted, withdrawn, withdrawal, withdrew, wdl, wdrl, spent, spend, purchase, purchased, purchases, charged, swiped, swipe, recovered,
            used at, used for, thanks for paying by, thanks for paying with, thanks for paying using, thank you for paying by, thank you for paying with, thank you for paying using, you paid by, you paid with, was used, using, left your, left ur, left account, taken from, cut from, gone from, cleared from, credited to beneficiary, credited to the beneficiary, credited to payee, credited to the payee, remitted, billed, collected, taken out, took out, drawn, kat liy*, काट लि*,
            kat gay*, kat gai, kata, kate, kati, kaat*, nikal*, kharch*, chale ga*, chala gaya, pay kiya, pay kiye, bhugtan, डेबिट, काटे, काटा, काटी, कटे, कटा, कट ग*, निकाले, निकाला, निकाली, निकासी, खर्च, भुगतान, चुकाए, चुकाया,
            abgebucht, kartenzahlung, lastschrift, belastet, abgehoben, afschrijving, خصم, سحب, شراء, 消费, 消費, 支出, 扣款, 取款""")
        add(IN, words = """credited, credit, crediting, cr, received, recd, rcvd, receive, deposit, deposited, dep, added, arrived, posted, loaded, topped up, cashback, int pd, gutschrift, gutgeschrieben, eingegangen,
            jama, aaya, aaye, aayi, aa gay*, aa chuk*, mila, mile, mil gay*, daale, daal di*, prapt, डाले, आई, जुड़े, landed, came in, has come in, add ho*, जमा, क्रेडिट, प्राप्त, मिले, मिला, आए, आया, إيداع, إضافة, 存入, 收到, 到账, 入账""")
        add(IN, SEND, words = "thank you for paying, thanks for paying, thank you for your payment, thanks for your payment, thank you for the payment")
        add(SEND, words = "sent, paid, transferred, transfered, trf, tfr, moved, you made, chuka diya, chuka diye, chukaya, chukaye, bheja, bheje, bheji, bhej diy*, bhej di, bhar diy*, de diy*, भेजी, चुकाई, wired, भेजे, भेजा, भेज दिए")
        add(MOVE, words = """payment, payments, transfer, transaction, transactions, txn, trxn, contribution, autopay, auto pay, instalment, installment, tap pay, tap to pay, contactless, mandate, e mandate, emandate, pymt, pymnt, pmt, kist, मैंडेट, ई मैंडेट, ईएमआई, किस्त, standing instruction, direct debit, emi, लेनदेन, लेन देन, ट्रांजैक्शन, ट्रांसफर""")
        add(BACK, words = """reversed, reversal, rev, re credited, recredited, credited back, credit back, added back, returned to your, refunded back, is back, back in, back on, back to your, come back, came back, given back, put back, reverse kar*, reverse ho*, rolled back, laut aa*, लौट आ*, wapas, वापस, रिवर्स""")
        // Names a figure without saying what it did.
        add(PRICE, words = "amt, amount, sum of, rashi, raqam, राशि, रकम")
        add(REFUND, words = "refund*, lauta*, लौटा*, returned item, return, order return, sales return, रिफंड, रिफ़ंड, 退款, rückerstattung, erstattung")
        add(FAILED, words = """declined, unsuccessful, not successful, failed, fail, fails, failure, rejected, bounced, dishonoured, dishonored, returned unpaid, unpaid, ecs return, nach return, cheque return, chq return, cheque returned, not completed, not processed, not go through,
            refused, denied, turned down, returned for, returned due, returned because, want of funds, timed out, could not, couldn t, cannot be, didn t go, did not go, unable to, blocked a, insufficient, insufficient balance, insufficient bal, insufficient funds, insufficient limit, insuff, insuff funds, insuff bal, अपर्याप्त शेष, nahi ho paya, nahi ho paaya, nahi hua, nahi ho saka, asafal, vifal, विफल, असफल, फेल, अस्वीकृत, नहीं हो, पूरा नहीं, fehlgeschlagen, abgelehnt, رفض, فشل, 失败""")
        // Said of a payment that failed, and just as well of a mandate or a hold.
        add(FAILED, EDGE, words = "not debited, not been debited, not deducted, not been deducted, no money, no amount")
        // Turns the verb it stands beside around, whatever that verb is; elsewhere it says nothing.
        add(NOT, words = "not, didn t, wasn t, isn t, can t, nahi, nahin, नहीं")
        add(WILL, words = """will, we ll, it ll, ll be, may debit, may charge, may deduct, may be, can debit, can charge, would be, katne wal*, कटने वाल*, to be, shall, going to, goes out, is going out, gets, falls on, upcoming, pending, scheduled, keep sufficient, maintain sufficient, ensure sufficient, sufficient balance, hoga, hogi, honge, jayega, jayegi, jayenge, jaayega, jaayenge, kateg*, katenge*, lagega, lagenge, debit hog*, jayeng*, jaeg*, rakhein, rakhe,
            होगा, होगी, होंगे, जाएगा, जाएगी, जाएंगे, जाएँगे, जायेगा, जायेंगे, कटेगा, कटेंगे, रखें""")
        add(DUE, words = """due, dues, overdue, payable, pay by, pay before, falls due, last date, clear it by, please pay, pls pay, kindly pay, pay now, bharna, bharein, bhare, bhar dein, bhar de, jama karein, jama kare, jama karna, deya, antim tithi, देय, अंतिम तिथि, अंतिम तारीख, आखिरी तारीख, नियत तिथि, देय तिथि, भुगतान तिथि, aakhri tareekh, aakhri tarikh, akhri tarikh, antim tarikh, antim tareekh, bhugtan tithi, last date to pay, भुगतान करें, जमा करें, भरें, बकाया, fällig""")
        add(STATEMENT, words = "statement, stmt, e statement, स्टेटमेंट, kreditkartenabrechnung")
        add(BILL, words = "bill, bills, invoice, premium, rent, fee, fees, maintenance, tax, बिल, फीस, फ़ीस, प्रीमियम, शुल्क बिल, rechnung")
        add(SETUP, words = """set up, setup, registered, created, activated, lien, held, hold, revised, switched on, switched off, turned on, turned off, blocked in, is blocked, been blocked, blocked till, on hold, earmarked, disbursed, enabled, register ho*, register kar*, set ho*, cancel ho*, band ho*, पंजीकृत, रजिस्टर, रद्द, revoked, modified, paused, cancelled, emis, लियन""")
        // What was spent is spent already; this only says how it will be paid back.
        add(SETUP, LOAN, words = "convert, converted, conversion, split into, spread over, instalments, installments")
        add(OWN, words = "own, self, sweep, swept, खुद के, अपने दूसरे")
        add(ACCOUNT, words = """a c, ac, acct, acc, account, accounts, savings, checking, sb, khata, khaata, khate, khaate, khatey, खाता, खाते, खातें, konto, rekening, حساب, 账户""")
        add(CARD, words = "card, cards, onecard, karte, kad, कार्ड, بطاق, 银行卡")
        add(CREDIT_CARD, CARD, words = "credit card, cr card, creditcard, cc, amex card, क्रेडिट कार्ड, 信用卡, kreditkarte")
        add(DEBIT_CARD, CARD, words = "debit card, atm card, prepaid card, डेबिट कार्ड, girocard")
        add(WALLET, words = "wallet, fastag, pay balance, upi lite, वॉलेट")
        add(BALANCE, words = """balance, bal, avl bal, avl, avlbal, avlbl, avbl, aval bal, avail bal, as on, as of, available bal, available balance, available, clr bal, clear balance, total bal, shesh, shesh rashi, bacha, bache, bacha hua balance, bakaya balance, baki, remaining, remains, still in, left in,
            शेष, शेष राशि, कुल शेष, बैलेंस, बैलेन्स, उपलब्ध, बाकी, saldo, kontostand, الرصيد, رصيد, 余额, 餘額""")
        add(LIMIT, words = "limit, lmt, credit limit, avl limit, avl lmt, avl cr limit, avl credit limit, available limit, available credit limit, available credit, limit left, can spend, can still spend, left to spend, available to spend, लिमिट, सीमा")
        add(MINIMUM, words = "min due, min amt due, min amount due, min, minimum, minimum due, minimum amount due, minimum amt due, min payment, न्यूनतम, kam se kam")
        add(TOTAL, words = "total due, total amount due, total amt due, total outstanding, outstanding, total payable, amount due, amt due, tot due, कुल देय, कुल बकाया, kul bakaya")
        add(CHARGE, words = """charge, charges, penalty, late fee, gst, tax of, incl, including, inclusive, return charge*, bounce charge*, shulk, शुल्क""")
        // Not money that is there or moves: a line drawn somewhere.
        add(EDGE, words = "below, less than, minimum balance, minimum balance of, min bal, required, required amb, up to, upto, worth")

        // From here to the end of the sentence the text talks to the reader: what to do, whom to call, what if.
        add(ASIDE, words = """not you, not u, not by you, not done by, not done, if, incase, in case, call, dial, sms, fwd, report, dispute, never ask*, pay at, pay online, pay via, to block, convert purchases, convert your purchases, convert to emi, convert into emi, helpline, toll free, queries, query, visit, click, tap, never share, not share, don t share, dont share, beware, for details, know more, t c, download, manage, raise, reply, contact, fraud, ignore, to avoid, avoid, to stop, to cancel, win, offer,
            nahi kiya, aapne nahi, aap nahi, agar, toh, yadi, card lock, late fee se, kripya call, नहीं किया, अगर, यदि, कॉल करें, शिकायत""")
    }
}
