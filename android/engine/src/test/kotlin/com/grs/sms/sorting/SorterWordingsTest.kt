package com.grs.sms.sorting

import com.grs.sms.Category
import org.junit.Assert.assertEquals
import org.junit.Test

/** Invented wordings from outside the corpus, one test per idea. A line is "country|sender|body". */
class SorterWordingsTest {
    private fun check(category: Category, scam: Boolean, lines: String) {
        CorpusSenders.add()
        val wrong = lines.trim().lines().map(String::trim).mapNotNull {
            val (country, sender, body) = it.split("|", limit = 3)
            val got = Sorter.sort(SortInput(sender, body, true, 1_790_000_000_000, country))
            if (got.category == category && got.scam == scam) null else "${got.category} ${got.scam}: $it"
        }
        assertEquals(emptyList<String>(), wrong)
    }

    /** An amount and whose account it is, whatever the verb. */
    @Test fun money() = check(Category.TRANSACTIONS, false, """
        IN|VM-HDFCBK-S|Amt Sent Rs.75.00 From HDFC Bank A/C *1188 To Raju Tea On 02/11 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808
        IN|AD-SBIINB-S|Dear Customer, your account XX3412 is short of minimum balance by Rs 1,200. Maintain it to avoid penalty.
        IN|JD-AXISBK-S|Autopay of Rs 199 for Google One was not successful. Card 7712. Add funds.
        IN|VM-KOTAKB-S|₹15,000 locked in ActivMoney from your Kotak a/c XX9921
        IN|VK-GPAYXX-S|You paid ₹230 to Anil Fruits. Bank: SBI XX2211
        IN|AX-CRDCLB-S|payment received: ₹18,220 for your HDFC credit card. it may take 2 days to reflect. - CRED
        IN|VM-SBICRD-S|EMI conversion done: Rs 24,000 on card ending 8811 split into 6 parts of Rs 4,190
        IN|AD-JKBANK-S|Acct ending 0091: INR 8,000 in by RTGS from M/S Kaul Traders
        IN|VM-INDBNK-S|Your cheque 000123 for Rs 45,000 presented in clearing on a/c XX8812 today
        IN|JM-MOBIKW-S|Rs 100 gone from your wallet to Airtel. Left: Rs 12
        IN|BZ-BOBSMS-S|आपके खाते XX8812 से UPI द्वारा रु 450 काट लिए गए हैं
        GB|Monzo|Your direct debit to Octopus Energy for £88.40 couldn't be paid. Top up by 3pm.
        GB|Santander|Your balance is £402.11 as of 7am, account ending 8821
        US|Chase|Your credit card payment of $120.00 is due on 08/12. Card ending 9921
        US|BofA|We noticed $900.00 at APPLE.COM on card 4421. Was this you? Reply YES or NO
        SG|UOB|A payment of SGD 88.10 was made with your UOB card ending 2210 at NTUC on 12 Aug
        DE|DKB|Umsatz über 45,10 EUR mit Karte *2210 bei ALDI
        AE|ADIB|تم رفض العملية بمبلغ 300 درهم على بطاقتك 7781 لعدم كفاية الرصيد
        AE|ENBD|AED 2,000 cash was taken out at ATM Al Barsha with your card 3310
        MY|CIMB|CIMB: Bayaran RM120 kepada Unifi berjaya dari akaun 7712
        IN|VM-KARBNK-S|Your a/c ending 4432 has been debited with INR 3,200 for POS txn at Reliance Smart. Clear bal 18,220.10
        IN|AD-IDFCFB-S|₹2,340 paid via IDFC FIRST Bank UPI to Ganesh Stores. UPI ref 540012345678
        IN|VM-HDFCBK-S|You've done a UPI txn. Check details! Rs.120.00 VPA q8899@ybl Txn: 402233445566
        IN|JD-KOTAKB-S|Rs 999 for Audible will be auto-paid from Kotak Card 7712 tomorrow.
        IN|VK-AIRBNK-S|Wallet se ₹60 bheje gaye 98xxxxxx10 ko. Bacha: ₹212
        GB|Starling|You've spent £12.99 at Pret. Your balance is £320.11
        GB|HSBC UK|HSBC: A payment of £430.00 to J PATEL left your account ending 221 today.
        GB|Lloyds|Your account 5512 is overdrawn by £22.10. Pay in before 3.30pm to avoid a charge.
        US|Venmo|Maria G paid you $24.00. Your Venmo balance is $88.12
        US|24273|Low balance alert: checking ...0923 is at $41.20
        SG|DBS|You've transferred S$150 to JOHN LEE via PayNow. If unauthorised call us.
        SG|OCBC|您的OCBC账户尾号3391于12/08收到转账SGD 500.00
        DE|Sparkasse|Zahlungseingang 1.250,00 EUR auf Ihr Konto *7781 von MUELLER GMBH
        DE|N26|Du hast 23,90 € bei REWE bezahlt.
        AE|ENBD|تمت عملية شراء بقيمة 75.50 درهم ببطاقتك المنتهية بـ 1102 في لولو
        MY|Maybank|RM45.00 telah didebit dari akaun anda berakhir 3321 di TESCO pada 12/08
        IN|VM-CANBNK-S|आपके खाते में ₹1200 की राशि जमा कर दी गई है। खाता XX9012
        IN|JK-INDUSB-S|Your credit card bill for card XX3300 generated. Total Rs 12,400, minimum Rs 620. Pay by 12 Aug.
        IN|AD-BAJAJF-S|EMI of Rs 2,199 for your loan account ending 5567 is due on 5 Aug. Keep funds ready.
        IN|VM-PAYTMB-S|Money received: Rs 300 from Sunil in Paytm wallet
        IN|AX-SBICRD-S|Your payment of Rs 5,000 for card ending 4410 could not be processed. Please retry.
        IN|BP-UCOBNK-S|A/C XX0922 mein 2500/- aaye. Bal 7000/-
        IN|JM-IDBIBK-S|Cash withdrawal Rs.3000 from ATM using card 7781. Avl bal: Rs.812
        IN|AD-ICICIB-S|FD of Rs 50,000 linked to a/c XX2211 matures on 12-Sep-26
        IN|VM-HDFCBK-S|Interest of Rs 412.00 credited to SB A/c **8811
        IN|VM-AXISBK-S|Fastag XX4431 charged Rs 85 at Hoskote toll
        IN|QP-SODEXO-S|Rs 180 spent on your Sodexo card at Cafe Udupi. Bal Rs 1,020
        IN|VM-HDFCBK-S|Hi! Rs 500 cashback has come in your HDFC card 8812 for Amazon spends
        IN|AX-KOTAKB-S|Your A/c XX4410 is now at Rs 902.11 after ATM use
        IN|VM-SBIINB-S|TDS of Rs 210 has been cut on FD interest in a/c XX9012
        IN|JD-AXISBK-S|Your UPI Lite was topped up with Rs 1,000
        IN|VM-BANDHN-S|₹800 aapke khate me aa gaye hain. Bandhan Bank XX8894
        GB|Nationwide|Standing order £250.00 to R SMITH goes out tomorrow from acc ending 0091
        US|WellsFargo|Mobile deposit of $300.00 is available in account ...4421
        IN|VM-AXISBK-S|Rs 1,250 cashback earned in July has been credited to your Axis card XX8812
        IN|AD-SBICRD-S|You've used Rs 45,000 of your Rs 1,00,000 limit on card ending 8811
        IN|VM-ICICIB-S|Loan of Rs 3,00,000 has been disbursed to your a/c XX2211. EMI starts 5 Sept
        IN|VM-HDFCBK-S|Rs 250 surcharge applied on card 8812 for late payment
        IN|BZ-SBIUPI-S|UPI Mandate for Rs 499 to Disney created on a/c X6650. Starts 12 Aug
    """)

    /** A short number standing alone, with a word for a code or an instruction to use it. */
    @Test fun codes() = check(Category.OTP, false, """
        IN|VM-RAPIDO-S|7712 - share this with your captain to begin the trip
        IN|AD-MAKEMY-S|Dear guest, 661829 is what you need to sign in to MakeMyTrip
        IN|VM-UPSTOX-S|Verify your email with 772910
        IN|VK-ICICIB-S|Dear Customer, OTP for adding nominee: 662190. Bank staff will never ask you for it
        IN|VM-HDFCBK-S|Aapka one time password 881920 hai, 3 minute ke liye valid
        GB|Tesco|Your Tesco verification number: 662 819
        US|22000|Your Instagram code: 819 220. #ig
        US|Bank|Your one-time PIN is 6612. We'll never call you for this.
        DE|Telegram|Telegram-Code: 55219. Gib ihn an niemanden weiter
        SG|Singpass|Singpass: 612901 is your SMS OTP. Do not share this with anyone.
        AE|UAEPASS|UAE PASS: use 5510 to approve the request
        IN|VM-PORTER-S|Loading PIN: 7710. Give it to the driver once goods are loaded
        GB|Uber|Your Uber code is 7741. Reply STOP to unsubscribe
        US|72645|<#> 482 113 is your Lyft code
        US|+15555550123|Your Venmo code is 551209. Don't share it with anyone.
        IN|JD-SWIGGY-S|Batayein 4412 apne delivery partner ko order lene ke liye
        SG|WeChat|【微信】验证码：884213，请勿告诉他人。
        DE|PayPal|PayPal: Ihr Einmalcode ist 552190. Geben Sie ihn nicht weiter.
        AE|Careem|رمز التحقق الخاص بك هو 7712
        MY|TNG|RM0.00 TNG: Kod pengesahan anda ialah 662190. Jangan kongsi.
        IN|AX-HDFCBK-S|Use OTP 118822 to add beneficiary. Never share OTP. Call 18002586161 if not you
        IN|VM-OLACAB-S|Start your ride with PIN 4410
        IN|VK-ZERODH-S|To log in to Kite enter 552901
        IN|AD-AIRTEL-S|Password for recharge on Airtel Thanks: 7712. Valid 5 mins
        IN|VM-IRCTCS-S|Enter 882190 on the page to finish your booking.
        GB|NHSLogin|Your NHS login security code is 551 209
        IN|JX-SBIINB-S|₹4,500 का भुगतान पूरा करने के लिए 661290 दर्ज करें। किसी से साझा न करें।
        IN|VK-DUNZOX-S|Kripya rider ko 6612 batayein
        IN|VM-BHIMXX-S|BHIM: 6-digit code 551 902 bharein. Kisi ko na dein
        IN|VM-FIRSTC-S|Your order will be handed over only on OTP 7712
        IN|VM-NYKAAX-S|FYI your login password for today is 8829101
        GB|Barclaycard|Code to approve £88.00 at ARGOS: 551902. Barclaycard will never ask for it
    """)

    /** Something of the reader's that is moving. */
    @Test fun deliveries() = check(Category.DELIVERY, false, """
        IN|AD-FLPKRT-S|We couldn't deliver Boat earphones as the address was not found. Please update address.
        IN|VM-BLUDRT-S|Waybill 80012211: shipment out with Suresh. Keep ID handy
        IN|JD-TATANU-S|Your Croma order has been handed over to our logistics partner.
        IN|VM-INSTMT-S|Groceries arriving in 9 min
        IN|AX-DECATH-S|Click & collect: your items are waiting at Decathlon Whitefield till Friday
        IN|JM-FIRSTC-S|Order ID 88120991 could not be shipped today because of high demand. New date 14 Aug
        IN|VK-PASPRT-S|Your PAN card has been dispatched by Speed Post, article EM112233445IN
        IN|AD-MILKBS-S|Kal subah 2 packet doodh aapke ghar pahunch jayega
        IN|VM-LENSKT-S|Your specs are ready and packed! Reaching your home on 12 Aug
        IN|TX-AJIOXX-S|Aapka return agent aaj 2-5 baje aayega. Product tags ke saath rakhein
        IN|JK-JIOMRT-S|जियोमार्ट: आपका सामान पैक हो गया है
        IN|VM-DELHVR-S|Kindly be available to receive your shipment 1220011 today, pay 799 by cash or UPI
        IN|QP-PIZHUT-S|Your pizza is in the oven. Baked fresh and with you in 25 mins
        GB|Amazon|Your parcel was delivered to your safe place
        GB|Argos|Your order is ready to collect from Leeds. Bring your ID.
        GB|Yodel|We're with you today between 1pm and 3pm. Track: yodel.example/9
        US|UPS|UPS update: package 1Z9988 will be delivered by end of day
        US|Walmart|Your pickup order is ready. Park in the orange spots.
        DE|GLS|Ihr Paket ist unterwegs und kommt morgen an.
        SG|Lazada|Your package from Lazada is delayed. Sorry for the wait
        SG|SF Express|您的快件已签收，感谢使用顺丰
        AE|Aramex|شحنتك جاهزة للاستلام من الفرع
        GB|RoyalMail|Your item KP123456789GB is due for delivery today
        GB|Hermes|We've left your parcel with your neighbour at no 14
        GB|DPD|Your driver Gary will be with you between 10:12 and 11:12
        US|28777|USPS: Your package was left near the front door at 2:14pm
        US|FedEx|FedEx: Signature required. Your shipment arrives Tuesday by 5pm
        US|DoorDash|Your Dasher is approaching with your order from Chipotle
        DE|Hermes|Ihre Sendung liegt im Paketshop zur Abholung bereit
        DE|DHL|Leider konnten wir Ihr Paket nicht zustellen. Es liegt in der Filiale.
        SG|ShopeeSG|您的包裹已到达驿站，请凭身份证取件
        SG|Ninja Van|您的快递正在派送中
        AE|Noon|تم توصيل طلبك. شكرا لتسوقك
        AE|Noon|Your noon order is with our delivery partner and should reach you by 9pm
        MY|PosLaju|Bungkusan anda EE123456789MY telah sampai di hab Shah Alam
        IN|VM-FLPKRT-S|Good news! Your Prestige cooker has left the seller and is headed your way.
        IN|JD-DELHVR-S|Your parcel could not be handed over as phone was switched off. We'll come again tomorrow.
        IN|AX-NYKAAF-S|Order NYK88121 is confirmed. We'll text you when it ships.
        IN|BZ-SWIGGY-S|Aapka khana ban raha hai, rider restaurant pe pahunch gaya
        IN|VM-AMAZON-S|आपका ऑर्डर कल शाम तक मिल जाएगा
        IN|AD-MYNTRA-S|Exchange pickup for your Roadster shirt is planned for tomorrow
        IN|VM-LICIOU-S|Your fresh cut chicken is on its way! 25 mins to go
        IN|VK-INDANE-S|Indane refill delivered on 12/08. Cash memo 88121. Amount Rs 803
        IN|JM-FKRTWM-S|Install karne wala kal aayega; aapka washing machine order deliver ho chuka hai
        IN|VM-TRACKO-S|Docket 77120981 reached Nagpur branch
        IN|AX-FLPKRT-S|Your Samsung TV will be delivered and installed on Friday
        IN|VM-SHPRKT-S|Bhai log aapka parcel lekar nikle hain, OTP taiyar rakhein
        IN|VM-MYNTRA-S|Delivery attempt was not successful since no one answered the door
        IN|JD-DTDCIN-S|Your consignment N33421100 booked on 12/08 from Delhi to Pune
        IN|VM-ZEPTOO-S|Sorry, 1 item from your order is out of stock. Rest is being packed
        IN|VM-SBICRD-S|Your new SBI Card is on the way. It should reach you by 12 Aug
        IN|AX-TATAIM-S|Medicine order 7712 pack ho chuka hai, shaam tak mil jayega
        IN|VM-BLNKIT-S|हमारा डिलीवरी पार्टनर आपके गेट पर है
        IN|VM-XPBEES-S|आपकी शिपमेंट कल सुबह पहुंचेगी
        IN|JM-SAFEXP-S|LR 88122100: cargo unloaded at Nagpur, will move to Raipur tonight
        IN|VM-CHAIPT-S|Your chai is brewing! Our rider picks it up in 5 mins
        IN|AD-FLIPKR-S|Your replacement will arrive with a new box. Hand over the old item to our agent
        GB|InPost|Your parcel is waiting in locker 14, Station Rd. You have 48h
        GB|Ocado|Your Ocado shop will be with you between 6 and 7pm in the Lemon van
        US|Target|Your Drive Up order is ready at Oak St
        DE|Hermes|Ihre Sendung wurde an Ihren Nachbarn übergeben
        DE|Amazon|Ihre Bestellung wurde versandt und kommt am Dienstag
        SG|Foodpanda|Your order has been accepted by Ya Kun and is being prepared
        AE|Talabat|السائق في الطريق مع طلبك
        MY|J&T|Parcel anda sedang dihantar hari ini oleh Ali
        IN|VM-HDFCBK-S|Your Regalia card is with Blue Dart, waybill 88122100. Delivery by Friday
    """)

    /** Selling, also when a bank does it with amounts and card endings. */
    @Test fun selling() = check(Category.PROMOTIONAL, false, """
        GB|Nike|New drop: Air Max. Members get early access. Tap to shop
        GB|JustEat|Fancy a takeaway? £5 off when you spend £20
        US|77222|Your exclusive invite: 40% off sitewide. Txt STOP to quit
        US|LensCo|Buy one pair, get one free this weekend!
        SG|FoodPanda|Hungry? $8 off with code PANDA8
        AE|Carrefour|Save up to 60% this White Friday. Shop online
        DE|Rewe|Diese Woche im Angebot: Kaffee für 3,99 EUR
        IN|VM-SBICRD-S|Dear cardholder, now avail 0% EMI on purchase of Rs 10,000 and above at Croma till 31 Aug
        IN|JD-HDFCBK-S|Fuel up & save! 5% cashback on petrol with your Millennia card this month. T&C
        IN|VK-AXISMX-S|Rs 7 lakh personal loan waiting for you at 10.5%. Zero paperwork. Click axl.example/pl
        IN|AD-ZOMATO-S|Monsoon cravings? Pakode at flat Rs 60 off
        IN|VM-UDEMYX-S|Learn Python for just Rs 399. Offer closes at midnight
        IN|JK-CARS24-S|Sell your car in 1 hour. Best price guaranteed. Book free inspection
        IN|VM-POLBZR-S|Term insurance of 1 crore at Rs 490/month*. Compare plans now
        IN|VK-VIINFO-S|Pao unlimited calling aur 2GB roz, Rs 299 mein. Recharge karo
        IN|AX-MYGLAM-S|Lipstick ka dhamaka! 3 kharido 1 free pao
        GB|Dominos|Two for Tuesday! Order online or in store. Unsub: STOP to 61222
        GB|ASOS|New season, new you. 20% off with STYLE20. Ends midnight
        US|50505|Sephora: Your birthday gift is waiting! Shop in store. Reply STOP to cancel
        US|Gap|Last few hours! Everything half price. gap.example/s
        DE|Zalando|Nur heute: 20% Rabatt auf alles! Code SOMMER20
        SG|Watsons|会员专享：全场8折，仅限本周末！
        AE|Lulu|عروض نهاية الأسبوع! خصم 30% على الأجهزة
        MY|Shopee|Jualan 9.9! Diskaun sehingga 50% hari ini sahaja
        IN|VM-HDFCBK-S|Your credit card is eligible for a limit of Rs 3 lakh. Say yes in one tap: hdfc.example/li
        IN|VK-BAJAJF-S|Need cash? Get instant loan up to Rs 5 lakh at 11% p.a. Apply: bjf.example/l
        IN|AD-MYNTRA-S|New arrivals from Zara. Shop the look now
        IN|VK-JIOINF-S|Get 2GB/day extra with Rs 749 plan. Recharge today!
        IN|VM-BYJUSX-S|Free demo class for your child this Sunday. Book your slot now
        IN|VM-ICICIB-S|Open a Rs 500 RD in 2 mins and earn 7.1% interest. Start now
        IN|56789|Aaj ka rashifal jaanein, sirf Rs 3 per day. Dial *123#
        IN|JD-MAMAER-S|Aapke favourite products par sabse badi chhoot
        IN|VM-TANISH-S|Akshaya Tritiya par sone ke sikke, making charge zero. Aaj hi store aayein
        IN|JD-MAKEMY-S|Goa in December? Hotels starting Rs 1,999 a night. Book with MMTGOA
        IN|AD-KOTAKB-S|Refer a friend to Kotak and both of you earn Rs 250
        IN|VM-HDFCBK-S|Your dream car awaits! Car loan at 8.7% with on-road funding. Give a missed call to 18001234
        IN|VK-LENSKT-S|Eye test at home, first one free. Book now
        IN|JM-ALLENX-S|JEE crash course starts Monday. Limited seats, enrol today
        GB|Deliveroo|Treat yourself: free delivery all week with Plus
        US|88012|Chipotle: BOGO burritos today 3-6pm w/ code GOAL. Reply HELP for help, STOP to end
        SG|Lazada|双11大促！全场满100减20，立即抢购
        DE|Lidl|Jetzt sparen: 3 für 2 auf Grillfleisch
        AE|Namshi|اشتر قطعة واحصل على الثانية مجانا
        IN|VM-HDFCBK-S|Transfer your balance from other credit cards and save on interest. Rs 50,000 minimum. Call 18002026161
        IN|VM-ICICIB-S|You are eligible for a top-up loan of Rs 4,00,000 on your home loan a/c XX2211. Know more icici.example/t
        IN|VM-AXISBK-S|Dear customer, turn your Rs 18,000 spend on card XX8812 to easy EMIs. SMS EMI to 5676782
        IN|AD-SBICRD-S|Add a family member card at zero fee and get vouchers worth Rs 500
        IN|VM-KOTAKB-S|Increase your credit limit to Rs 2,50,000 on card XX7712 instantly. Click kotak.example/cl
        IN|JD-INDUSB-S|Funds for your dream: Rs 6 lakh can be in your account by today evening. Just say yes at ind.example/f
        IN|VM-YESBNK-S|Personal loan up to Rs 20L credited in 30 seconds to your YES BANK account
        IN|VK-MONEYT-S|Rs 80,000 is approved for you! Get it in your bank account in 5 min mt.example/a
        IN|AX-PAYTMB-S|Pay your electricity bill on Paytm and win up to Rs 500 cashback
        IN|VM-HDFCBK-S|Your FASTag recharge just got rewarding. Get Rs 50 back on Rs 500
        IN|JM-AMEXIN-S|Spend Rs 1 lakh by 31 Dec on your Card ending 1002 and earn 5,000 points
        IN|VM-RBLBNK-S|Rs 1,200 cashback awaits! Use your RBL card XX3321 twice this week
        IN|AD-IDFCFB-S|Fixed deposit rates now 7.9%. Invest Rs 10,000 onwards
    """)

    /** From whoever sends the bill. A bank that says one was paid is above, an offer to recharge is an offer. */
    @Test fun bills() = check(Category.BILLS, false, """
        IN|VM-SCHOOL-S|Fee of Rs 12,000 for term 2 is received. Receipt no 8812
        IN|VM-AIRTEL-S|Bill payment of Rs 588 received for 98xxxxxx12. Thanks
        IN|VM-AIRTEL-S|You have consumed 80% of your data. 0.5GB left till midnight
        IN|AD-TATAPW-S|Your electricity bill of Rs 2,110 for CA 60001234567 is generated. Due 14 Aug
        GB|O2|Your bill is ready to view. £24.00 will be taken on 3 Sept
        DE|Telekom|Ihre Rechnung über 39,95 EUR ist online verfügbar
        SG|SP Group|Your utilities bill of $88.20 is due on 12 Aug
        IN|JD-HDFCLI-S|Premium receipt for policy 88122100 is attached to your mail
        IN|VM-VIINFO-S|Aapka pack kal khatam ho raha hai. Recharge karein taaki service chalti rahe
        IN|JX-SUNDIR-S|Sun Direct: Rs 299 ka recharge ho gaya. Next due 12 Sep
        IN|VM-RENTOK-S|Rent of Rs 14,000 for room 12 is due on 5 Aug. Pay your PG owner
        US|AT&T|Your bill of $84.10 is ready. AutoPay runs on 08/20
    """)

    /** Services and visits: "ready", "late" and "arriving" mean something else here. */
    @Test fun services() = check(Category.OTHERS, false, """
        IN|VM-KSRTCX-S|KSRTC: Bus KA01F1234 crew 9000000001 will reach Majestic at 21:45. Seat 22
        IN|JD-IRCTCS-S|Your RAC ticket got confirmed: coach B2 berth 14
        IN|VM-CULTFT-S|Your class HRX at Cult Indiranagar starts in 1 hour
        IN|AD-VODAFN-S|Your complaint 8812 has been resolved. Thank you
        IN|VK-TATAMF-S|Your SIP folio 88112 KYC is verified
        IN|AX-ICICIB-S|Dear Customer, update your nominee details at the nearest branch
        IN|VM-BSCMRJ-S|Aaj 10 se 4 baje tak bijli nahi rahegi, marammat ka kaam hai
        IN|JD-HOSPTL-S|Token 22: Dr Rao will see you at 5 pm. Consultation fee Rs 700
        IN|VK-PVRCIN-S|Your tickets for Pushpa: Screen 2, F7-F8, 9:15 PM. M-ticket pvr.example/t
        IN|VM-ACKOIN-S|Claim no 88120 has been approved. We'll share next steps soon
        IN|VM-TRUECL-S|Missed call from 9000000999 at 10:21
        IN|AD-JIOINF-S|International roaming is now active on your number
        IN|VM-LINKDN-S|Priya viewed your profile and 5 others did this week
        GB|EE|You've used 80% of your allowance
        GB|Trainline|Your 08:12 to Leeds is cancelled. Next one 08:42 platform 3
        US|PG&E|Outage in your area. Power back by 6 PM
        US|CVS|Your prescription is ready for pickup at 100 Main St
        US|School|Early dismissal today at 1:15 due to snow
        DE|DB|Ihr Zug ICE 552 hat ca. 25 Minuten Verspätung
        SG|HealthHub|Your vaccination appointment is on 12 Aug, 10am at Bedok Polyclinic
        SG|SingTel|您的账单已出，金额S$45.20，请于8月12日前付款
        AE|DU|باقتك ستنتهي غدا. جدد الآن
        MY|KTMB|Tren anda EG9221 berlepas 8:30 pagi dari KL Sentral
        IN|VM-INDIGO-S|Your baggage for flight 6E 221 will arrive on belt 4
        IN|JD-OLACAB-S|Your Ola is here. White Swift KA05 1234, driver Ramesh
        IN|VM-LALPTH-S|Your blood test report is ready. Download from lal.example/r
        IN|JD-TATASK-S|Rs 350 received for your Tata Play ID 1200334455. New balance Rs 402
        IN|AX-SBIINB-S|SBI branches will be closed on 15 Aug on account of Independence Day
        IN|AX-HDFCBK-S|Your request for a new cheque book has been registered. SR 88121
        GB|GP Surgery|Your flu jab appointment is on 12 Oct at 9:20. Reply CANCEL to cancel
        US|32665|Your table at Nopa is confirmed for 7:30 PM
        US|Delta|Flight DL221 now departs from gate B12
        DE|Praxis|Erinnerung: Ihr Termin am 12.08. um 9:30 Uhr
        AE|Emirates|رحلتك EK203 ستقلع الساعة 8:30
        MY|TNB|Bil elektrik anda RM88.20 perlu dibayar sebelum 12/08
        IN|VM-DPSNOI-S|Bus route 7 will be 20 minutes late today due to rain
        IN|VM-MYGATE-S|Ramesh (maid) has checked in at 7:02 AM
        IN|VM-URBNCP-S|Your AC service is booked for tomorrow 11 AM. Rs 599 payable after service
        IN|JK-NETFLX-S|Your membership has been paused. Update payment details to continue
        IN|AD-GROWWW-S|Your order to buy 10 shares of INFY has been executed at Rs 1,520
        IN|VM-ICICIP-S|Your policy document has been sent to your email
        IN|VM-SWIGGY-S|Refund of Rs 120 for missing item in your order is processed. It will reflect in 3 days
        IN|VM-AMAZON-S|Your Amazon account password was changed today
        IN|VM-BLUKRT-S|We've got your complaint about the broken lamp. Our team will write to you by tomorrow
        IN|AD-OLACAB-S|Your ride with Manoj is complete. You paid Rs 212 in cash
        IN|AD-APOLLO-S|Dr Shah aaj 2 ghante late hain. Token 14 ka number 5 baje aayega
        IN|VM-KVBANK-S|Our Gandhipuram branch has moved to a new address on Cross Cut Road
        IN|AX-SBIBNK-S|Please link your PAN with your account before 30 June at any branch
        IN|VM-NSDLEC-S|Your demat holdings statement for July is sent to your email
        IN|VM-IRCTCS-S|आपकी ट्रेन 12627 दो घंटे देर से चल रही है
        IN|VM-NAUKRI-S|Infosys viewed your resume. See more recruiters nkr.example/x
        IN|VM-SOCIET-S|Water tanker will arrive at 6 pm. Please store water
        GB|Thames Water|We're fixing a burst pipe near SW4. Supply may be low until 6pm
        GB|Vue|Your booking 88120: 2 seats, Screen 4, 19:30
        DE|Vodafone|Ihr Datenvolumen ist zu 80% verbraucht
        SG|SMRT|Train service on the North South Line is delayed by 15 minutes
        AE|RTA|Your parking ticket for plate A 12345 ends at 6 pm
        IN|AD-IDFCFB-S|Your address change request is complete. Not you? Call us
        IN|VM-AXISBK-S|Your debit card PIN was changed at an ATM on 12 Aug. If this wasn't you call 18001035577
        IN|VM-HDFCBK-S|Beware of fake calls about card upgrades. Never reveal CVV or OTP
    """)

    /** From a number: bait or a threat, and a way to act on it. */
    @Test fun scams() = check(Category.OTHERS, true, """
        IN|+919000000507|Dear SBI user, your YONO will stop working today. Update Aadhaar: yono-kyc.example
        IN|+919000000508|Congratulations!! You are lucky winner of Tata Safari. Call 9000000509
        GB|+447700900502|HMRC: You have an outstanding tax bill. Avoid legal action, call 0800 555 0199
        US|+15555550503|Netflix: we couldn't process your payment. Update at netflx-pay.example/u
        IN|+919000000510|RTO e-Challan: vehicle KA01 1234 fine Rs 500. Download app http://rto.example/challan.apk
        SG|+6590000002|Hi, I'm from Shopee HR. Easy online job, $200/day. WhatsApp +65 9000 0003
        DE|+4915100000004|DHL: Ihr Paket konnte nicht zugestellt werden. Zollgebühr 2,99 EUR zahlen: dhl-zoll.example
        IN|+919000000511|मुबारक हो! आपका नंबर 25 लाख की लॉटरी में चुना गया। कॉल करें 9000000512
        DE|+4915100000002|Hallo Mama, mein Handy ist kaputt. Das ist meine neue Nummer, schreib mir auf WhatsApp +4915100000003
        GB|+447700900400|Evri: we tried to deliver your parcel but no one was in. Rebook: evri-redeliver.example/x
        GB|+447700900401|HSBC: a new payee was added. If this was NOT you visit hsbc-cancel.example
        US|+15555550400|USPS: package cannot be delivered due to missing ZIP. Update http://usps-zip.example
        IN|+919000000400|Dear consumer apka bijli bill update nahi hai, raat 9 baje light kat jayegi. Call 9000000401
        IN|+919000000402|Share trading group: 300% profit guaranteed. Join t.example/abc
        SG|+6590000001|DBS: 您的账户异常，请立即点击 dbs-verify.example 验证
        AE|+971500000001|مبروك! ربحت جائزة 100,000 درهم. اتصل على 0500000002
        IN|+919000000403|Your parking fine is pending. Pay Rs 500 within 24 hours http://echallan-pay.example
        IN|+919000000404|Amazon hiring! Work from home and earn 2000 daily. WhatsApp 9000000405
        IN|+919000000406|Maine galti se aapke number pe 2000 bhej diye. Please wapas kar do 9000000406 pe
        IN|+919000000407|This is CBI. A case is filed in your name for money laundering. Call 9000000408
        IN|+919000000601|SBI Card: Rs 24,000 ka transaction hua hai. Aapne nahi kiya to turant call karein 9000000602
        IN|+919000000603|Aapka loan approve ho gaya hai 5 lakh. Processing fee 999 bhejein 9000000604
        GB|+447700900601|Mum it's me, dropped my phone in water. This is my new number, can you text me on WhatsApp +447700900602 urgent
        US|+15555550601|E-ZPass: outstanding toll. Settle today at ezpas-pay.example/a
        IN|+919000000605|Parcel me drugs mile hain, aapke naam se. Police station se bol raha hu, call back 9000000606
    """)

    /** Strangers who write like people, with links, numbers and money. */
    @Test fun strangers() = check(Category.PERSONAL, false, """
        IN|+919000000501|Aapka courier aaya tha, watchman ko de diya
        IN|+919000000502|Sir I sent the quotation by email please check and confirm
        IN|+919000000503|gate band hai call karo 9000000503
        IN|+919000000504|Beta tumhari mausi ka number 9000000505 hai, unko call kar lena
        GB|+447700900501|Free tonight? got tickets, details here https://ents.example/abc
        US|+15555550501|This is Dr Lee's office, please call us back at +1 555 555 0502
        IN|+919000000506|2000 rs bhej do is number pe, mistri wala
        IN|+919000000301|Bhaiya gate pe aapka parcel leke khada hu, neeche aa jao
        IN|+919000000302|Hi mam, blouse stitching ho gaya, 650 rs. Pickup karlo
        IN|+919000000303|Hey this is my new number, save it. Rohan
        IN|+919000000304|Location: https://maps.example/xyz 2nd floor
        IN|+919000000305|Sir internet connection ka kaam kal hoga, router ready rakhna. Call 9000000305
        GB|+447700900303|Hi, cleaning is £40 for 3 hours. Free on Thursday? Call me on 07700 900303
        US|+15555550188|Hey its Jen from the gym, class got cancelled today
        IN|+919000000306|Aapki gaadi ne mera gate block kiya hai please hatao
        IN|+919000000307|Order ready hai sir, le jao. Sharma sweets
        DE|+4915100000001|Hallo, hier ist Jana vom Yoga. Kommst du morgen?
        IN|+919000000607|Mera naya number hai ye, purana band ho gaya. Save kar lena - Deepak
        IN|+919000000608|Sir aapka order leke aaya hu, phone nahi utha rahe. Amazon delivery
        IN|+919000000609|Hello, flat dekhna tha. Rent 14000 hai na? Call me 9000000609
        IN|+919000000610|Hi, sending the invoice for the fan repair https://drive.example/inv. Total 850
        GB|+447700900603|Your boiler service is due, shall I book you in Tuesday? Dave
        IN|+919000000611|Namaste, tuition fees 1500 is pending for July. Please send today
    """)
}
