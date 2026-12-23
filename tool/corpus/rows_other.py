"""OTP, promo, government, service, scam and foreign messages (rows are read by build_corpus.py)."""
from rows_common import G

# ---------------- OTPs from services ----------------
G("AD-BLUKRT-T", """
otp|Your BlueKart login OTP is 4471. Do not share it.|o=4471
otp|Share OTP 882015 with the delivery agent only after receiving your BlueKart parcel.|o=882015
otp|<#> 661234 is your BlueKart verification code. Aq3xZ9kLm2P|o=661234
""", sim=1)
G("VM-ZIPCAB-T", """
otp|OTP 5920 for your ZipCab ride. Driver: Suresh, KA 00 XX 1234. Share only at pickup.|o=5920
otp|Your ZipCab ride OTP is 1185. Fare estimate Rs.236.|o=1185 a=236
""")
G("57575", """
otp|G-DEMO: 493027 is your verification code for MailNest.|o=493027 n=short_code_sender
otp|Your CineSeat code is 7750. Valid for 3 minutes.|o=7750
otp|ChatOwl code: 318-642. Don't share it.|o=318-642
""")
G("JD-TIFNBX-T", """
otp|TiffinBox: use 2046 to log in. Hungry? We'll wait 5 minutes for the code.|o=2046
""", sim=2)
G("VK-CRTRUS-T", """
otp|आपका OTP 661908 है। इसे किसी के साथ साझा न करें। - CareTrust Clinic|o=661908
""")

# ---------------- Promotions ----------------
G("VM-BLUKRT-P", """
promo|BlueKart Big Year-End Sale is LIVE! Up to 70% off on home & kitchen. Shop: https://bluekart.example.com/sale|
fake_transaction_promo|Rs.500 credited to your BlueKart SuperCoins! Redeem before midnight on orders above Rs.1,999.|a=500
fake_transaction_promo|Your order is confirmed... to be AWESOME! Flat 40% off sneakers today. https://bluekart.example.com/k|
""")
G("AD-TIFNBX-P", """
promo|50% OFF up to Rs.100 on your next TiffinBox order. Code YUMMY50. Valid today only.|
promo|Rainy day? 🌧️ Hot pakoras from Rs.79 delivered in 20 min.|
fake_transaction_promo|Payment of Rs.0 received! Just kidding, your dinner is FREE delivery tonight on TiffinBox 🍛|
""", sim=2)
G("VK-AIRFON-P", """
promo|Recharge with Rs.719 and get 84 days unlimited calls + 1.5GB/day. https://airfone.example.com/r|
promo|सिर्फ आज! ₹299 के रिचार्ज पर पाएं दोगुना डेटा। अभी करें।|
promo|Set any song as your caller tune for Rs.0 first month. Reply TUNE to 57575.|
""")
G("JK-GLDLON-P", """
fake_transaction_promo|Dear Customer, INR 2,00,000 has been approved & will be disbursed to your bank A/c today. Confirm at https://goldloan.example.net|a=200000
promo|Gold loan at 0.79% per month. Cash in 30 minutes. Visit any ShineGold branch.|
""")
G("VM-STRIDE-P", """
promo|Stride Footwear: Buy 1 Get 1 at all Bengaluru stores till Sunday.|
fake_transaction_promo|Rs.750.00 debited? Not yet! Save it with coupon WALK750 at Stride Footwear.|a=750
""")
G("BZ-RUMMYX-P", """
fake_transaction_promo|Bonus Rs.10,000 CREDITED to your A/c! Withdraw after first game. Play: https://rummy.test/win|a=10000
""", sim=2)
G("AX-LUMEDU-P", """
promo|LumenEdu scholarship test this Sunday. Register free for Classes 6-10.|
promo|ಹೊಸ ವರ್ಷದ ಆಫರ್: ಎಲ್ಲಾ ಕೋರ್ಸ್‌ಗಳ ಮೇಲೆ 30% ರಿಯಾಯಿತಿ. ಇಂದೇ ನೋಂದಾಯಿಸಿ.|
promo|புத்தாண்டு சலுகை! அனைத்து பட்டுப் புடவைகளுக்கும் 25% தள்ளுபடி. மீனா சில்க்ஸ்.|
""")

# ---------------- Government (official -G headers only) ----------------
G("AD-ITDEPT-G", """
gov_notice|ITR for AY 2026-27 of PAN XXXXX0000X has been processed. Intimation u/s 143(1) sent to registered email. -Income Tax Dept|
gov_notice|Reminder: Last date to file belated return is 31 December. Visit https://www.incometax.gov.in -Income Tax Dept|
gov_notice|Refund of Rs.3,480 for AY 2026-27 has been issued to your bank account ending 4821. -CPC, Income Tax Dept|a=3480 e=4821
""", None)
G("VA-UIDAIG-G", """
gov_notice|Your Aadhaar authentication was successful on {d}. If not you, call 1947. -UIDAI|
otp|OTP for Aadhaar (XX0000) is 650192. Valid for 10 mins. Do not share. -UIDAI|o=650192
gov_notice|Keep your Aadhaar documents updated. Free online update at https://myaadhaar.uidai.gov.in -UIDAI|
""")
G("VK-EPFOHO-G", """
gov_notice|Dear XXXXXXXX0000, your passbook balance against XXXX is Rs.2,14,560. Contribution of Rs.3,600 for last month received. -EPFO|b=214560 a=3600
gov_notice|Your EPF claim has been settled and Rs.45,000 sent to your bank. -EPFO|a=45000
""")
G("TM-TRAIND-G", """
gov_notice|TRAI never calls or messages you about disconnecting your number. Report fraud on the Sanchar Saathi portal. -TRAI|
gov_notice|To block promotional messages, send START 0 to 1909. -TRAI|
""")
G("BP-NDMAEW-G", """
gov_notice|Heavy rainfall very likely over Bengaluru Urban in next 3 hours. Avoid low-lying areas. -NDMA|
gov_notice|ಭಾರೀ ಮಳೆಯ ಮುನ್ನೆಚ್ಚರಿಕೆ: ತಗ್ಗು ಪ್ರದೇಶಗಳಿಂದ ದೂರವಿರಿ. -NDMA|
gov_notice|Cyclone alert for north Tamil Nadu coast. Fishermen are advised not to venture into the sea. -NDMA|
""")
G("VM-VAAHAN-G", """
gov_notice|Your PUC certificate for vehicle KA00XX1234 expires on {due}. -Transport Dept https://parivahan.gov.in|due=15
gov_notice|E-challan of Rs.500 issued for vehicle KA00XX1234 for signal violation. Pay at https://echallan.parivahan.gov.in|a=500
otp|384420 is the OTP for your driving licence renewal application. -Transport Dept|o=384420
""")
G("AD-ECISVE-G", """
gov_notice|Check your name in the electoral roll before the revision closes on {due}. -Election Commission of India|due=20
gov_notice|मतदान आपका अधिकार है। मतदाता सूची में अपना नाम जांचें। -भारत निर्वाचन आयोग|
""", sim=2)
G("VM-MOHFWG-G", """
gov_notice|Pulse Polio drive this Sunday. Take children under 5 to the nearest booth. -Health Ministry|
gov_notice|डेंगू से बचें: घर के आसपास पानी जमा न होने दें। -स्वास्थ्य मंत्रालय|
""")

# ---------------- Deliveries, bookings, travel ----------------
G("JD-BLUKRT-S", """
delivery|Shipped: your BlueKart order OD00012345 (Pressure Cooker) will arrive by {due}.|due=3
delivery|Out for delivery: BlueKart parcel with 2 items. Agent Imran will reach you before 8 PM.|
delivery|Delivered! Your Yoga Mat was handed to Security at Gate 2. Not received? https://bluekart.example.com/help|
delivery|We missed you. Delivery of order OD00012398 will be re-attempted tomorrow.|
delivery|Return pickup scheduled for {due} for order OD00012345. Keep the box and tags ready.|due=1
service|Refund of Rs.1,299 for your returned item has been initiated. It reaches your bank in 3-5 days.|a=1299 m=BlueKart n=merchant_notice_not_a_bank_alert
""")
G("VM-SWFTEX-S", """
delivery|SwiftEx: AWB SW00098811 has reached Bengaluru hub. Expected delivery {due}.|due=2
delivery|SwiftEx: Your shipment SW00098811 is out for delivery. Pay Rs.349 COD.|a=349
delivery|📦 SwiftEx: parcel delivered at 3:42 PM. Rate us: https://swiftex.example.com/r|
""")
G("AD-TIFNBX-S", """
delivery|Your TiffinBox order from Curry Leaf is on the way! Ramesh is 6 mins away 🛵|
delivery|Order delivered. Enjoy your meal! Bill amount Rs.412 paid online.|a=412 m=Curry_Leaf
""", sim=2)
G("VK-IRCRAI-S", """
booking|PNR 0000123456, Trn 00000, DOJ {due}, SBC-MYS, 2S, D4 32, Fare Rs.105. -RailBook|a=105 due=6
travel|Chart prepared. PNR 0000123456: Coach D4 Seat 32. Platform 5. Happy journey.|
travel|Train 00000 is running 45 minutes late. Revised arrival at MYS 11:20.|
booking|Ticket cancelled for PNR 0000998877. Refund of Rs.1,020 will be processed to the source account.|a=1020
""")
G("VM-SKYWNG-S", """
booking|SkyWing booking confirmed! PNR QXZ7AB, BLR-DEL on {due}, 06:15. Web check-in opens 48 hrs before.|due=25 r=QXZ7AB
travel|Web check-in is open for flight SW 000 to Delhi. Check in: https://skywing.example.com/ci|
travel|Gate change: flight SW 000 now boards from Gate 14. Boarding closes 05:50.|
travel|We're sorry, flight SW 000 is delayed to 07:05 due to fog.|
""")
G("AD-STAYNS-S", """
booking|StayNest: Booking SN000771 confirmed at Coffee Hills Homestay, check-in {due}. Paid Rs.4,800.|a=4800 r=SN000771 due=12 m=Coffee_Hills_Homestay
booking|Your table for 4 at Marigold Cafe is reserved tonight at 8:00 PM.|
booking|CineSeat: 2 tickets for 'The Last Monsoon', Screen 3, seats F7 F8, {due} 9:30 PM. ID CS000456.|r=CS000456 due=1
booking|Appointment confirmed with Dr. Asha Menon at CareTrust Clinic on {due}, 5:30 PM. Token 14.|due=2
""")
G("JM-ZIPCAB-S", """
travel|Your ZipCab is arriving. Silver hatchback KA 00 XX 4321, driver Prakash.|
travel|Trip completed. Total fare Rs.318 paid via UPI. Invoice sent to your email.|a=318
""")

# ---------------- Bills, recharges, service ----------------
G("VM-BESCOM-S", """
bill_due|BESCOM: Bill for RR No. XX0000 is Rs.1,847. Due date {due}. Pay online to avoid disconnection fee.|a=1847 due=12
service|BESCOM: Payment of Rs.1,847 received for RR No. XX0000. Thank you.|a=1847 n=biller_receipt_not_a_bank_alert
service|Planned power shutdown in your area on {due}, 10 AM to 4 PM for maintenance.|due=2
bill_due|Your water bill of Rs.412 for RR W-0000 is due on {due}. -BWSSB|a=412 due=8
""")
G("AD-AIRFON-S", """
recharge|Recharge of Rs.719 successful on 90000 00001. Validity 84 days. Txn AF000998877.|a=719 r=AF000998877
recharge|Your AirFone plan expires on {due}. Recharge now to continue services.|due=2
recharge|You have used 50% of your daily high-speed data.|
recharge|100% daily data used. Speed reduced till midnight. Add a data pack from Rs.19.|a=19
bill_due|AirFone postpaid bill of Rs.588.82 for number 90000 00002 is due on {due}.|a=588.82 due=10
service|Request SR0000456 to port your number is registered. You will get the porting code shortly.|r=SR0000456
recharge|DTH recharge of Rs.350 done for Subscriber ID 0000000123. Balance Rs.362.40.|a=350 b=362.4
""")
G("JX-FIBRNT-S", """
bill_due|FiberNet invoice Rs.999 generated. Auto-pay on {due}.|a=999 due=5
service|FiberNet: We detected an outage in your area. Engineers are working, ETA 2 hours.|
service|Technician visit for ticket FN000231 scheduled {due} between 11 and 1.|r=FN000231 due=1
""", sim=2)
G("VK-CRTRUS-S", """
service|CareTrust: Your lab reports are ready. Collect from reception or view https://caretrust.example.org/reports|
service|Reminder: your dental cleaning is tomorrow at 10 AM. Reply C to cancel.|
""")
G("VM-BOOKNS-S", """
service|Your library book 'A River in June' is due for return on {due}.|due=3
service|BookNest membership renewed. Enjoy unlimited borrowing for a year.|
""")
G("BZ-SOCITY-S", """
service|Water supply to Block C will be off from 2 PM to 5 PM today for tank cleaning.|
service|Annual general meeting of Palm Grove Residents on Sunday 10:30 AM in the clubhouse.|
bill_due|Palm Grove maintenance of Rs.3,200 for flat C-000 is due by {due}.|a=3200 due=10
""")
G("VM-LICPOL-S", """
bill_due|Premium of Rs.2,830 for policy 000000123 falls due on {due}. Ignore if paid.|a=2830 due=14
service|Policy 000000123: premium receipt is available on the customer portal.|
""")
G("TX-NOVSCH", """
service|Dear parent, school will remain closed tomorrow due to heavy rain. - Lotus Public School|n=old_header_without_suffix
service|PTM for Class 4 on Saturday 9-12. Please carry the diary.|
""")

# ---------------- Scams (mobile numbers and unknown headers) ----------------
G("+919000000101", """
scam_bank|Dear customer your SBI account will be BLOCKED today. Update PAN immediately http://sbi-kyc.example.net/verify|bank=SBI
""")
G("+919000000102", """
scam_bank|HDFC NetBanking suspended!! Click http://hdfcbank-secure.example.com.login.test to reactivate|bank=HDFC_Bank
""")
G("+919000000103", """
scam_bank|Rs.49,999 debited from your account. If not you, call 90000 00103 now to reverse.|a=49999
""", sim=2)
G("+919000000104", """
scam_tax|Income Tax Dept: your refund of Rs.15,490 is approved. Submit account details at https://incometax-refund.example.org|a=15490
""")
G("+919000000105", """
scam_delivery|India Post: your parcel is held due to incomplete address. Pay Rs.25 at http://indiapost-redeliver.test/p|a=25
""")
G("+919000000106", """
scam_delivery|SwiftEx delivery failed. Re-schedule within 12 hrs or package returns: http://swiftex-track.example.net|
""", sim=2)
G("+919000000107", """
scam_link|Your electricity will be disconnected tonight at 9.30pm. Contact officer 90000 00107 immediately.|
""")
G("+919000000108", """
scam_link|Hi, we saw your profile. Part time job, earn Rs.3000-8000 daily liking videos. Join http://jobs-easy.test/join|
""")
G("+919000000109", """
scam_link|Congratulations! Your number won 25 LAKH in the KBC lucky draw 🎉 WhatsApp 90000 00109 to claim.|
""", sim=2)
G("+919000000110", """
scam_link|आपका बिजली कनेक्शन आज रात काट दिया जाएगा। तुरंत इस लिंक पर भुगतान करें http://bijli-pay.example.com|
""")
G("+919000000111", """
scam_bank|Dear user your Axis reward points worth Rs.9,850 expire today. Redeem: http://axis-rewardz.test|a=9850 bank=Axis_Bank
""")
G("+919000000112", """
scam_link|Sir I sent Rs.5000 to your number by mistake. Please return to 90000 00112 on UPI. Very urgent 🙏|a=5000
""")
G("VM-KYCUPD", """
scam_bank|ICICI: Your YONO/iMobile access expires. Verify debit card at http://icici-verify.example.net now.|bank=ICICI_Bank n=unknown_header
""")
G("TX-REFNDS", """
scam_tax|Tax refund Rs.41,200 pending. Last chance! http://itr-claims.test/refund|a=41200
""")
G("+919000000113", """
scam_delivery|BlueKart: You have a FREE gift parcel. Pay only Rs.10 shipping http://bluekart-gift.example.org|a=10
""")
G("+447700900666", """
scam_delivery|Royal Mail: A £1.99 fee is owed on your parcel. Pay at http://royalmail-fee.example.com or it will be returned.|a=1.99
""", cc="GB")
G("+15555550166", """
scam_tax|IRS notice: you are eligible for a $512.40 refund. Submit your info: http://irs-refunds.test/claim|a=512.4
scam_link|Final toll notice: unpaid balance of $6.99. Pay today to avoid a $50 penalty http://ezpass-toll.example.net|a=6.99
""", cc="US")

# ---------------- United States ----------------
G("24273", """
card_spend|BigOak Bank: You made a $64.18 purchase with card ending 4410 at MAPLE GROCERS on {d}.|a=64.18 e=4410 i=c m=Maple_Grocers
card_spend|BigOak Bank: $5.75 purchase at RIVER ROAST COFFEE, card ending 4410.|a=5.75 e=4410 i=c m=River_Roast_Coffee
credit|BigOak Bank: A direct deposit of $3,210.00 posted to checking ending 0923.|a=3210 e=0923
balance|BigOak Bank: Checking ending 0923 balance is $4,882.36 as of {d}. Reply STOP to end.|b=4882.36 e=0923
debit|BigOak Bank: You sent $120.00 to Jordan P with QuickSend from checking ending 0923.|a=120 e=0923 m=Jordan_P
atm|BigOak Bank: ATM withdrawal of $200.00 from checking ending 0923 on {d}.|a=200 e=0923
upcoming_debit|BigOak Bank: Scheduled payment of $89.99 to PineNet will leave account 0923 on {due}.|a=89.99 e=0923 m=PineNet due=2
""", "BigOak Bank", cc="US")
G("72975", """
otp|Your BigOak Bank code is 551872. We will never call to ask for it.|o=551872
""", "BigOak Bank", cc="US")
G("88202", """
delivery|ParcelHop: Your package 1Z00X was delivered to the front porch.|
promo|FreshFork: $15 off your next 2 orders. Code EATWELL. Msg&data rates may apply. Reply STOP to opt out.|
booking|Lakeside Dental: Appt for {due} at 2:00 PM. Reply Y to confirm.|due=5
""", cc="US")
G("43210", """
gov_notice|Ready.gov alert: Winter storm warning in your county until 6 AM. Stay off the roads. https://www.ready.gov|
""", cc="US")
G("+15555550123", """
chat|hey! are you still in town this week?|
chat|Yep, till Friday. Dinner Thursday?|box=sent
chat|Thursday works. That ramen place on 5th, 7pm 🍜|
""", cc="US", name="Jordan Price", thread=True)

# ---------------- United Kingdom ----------------
G("Monzen", """
card_spend|You spent £23.40 at HARBOUR LANE BAKERY with your Monzen card ending 6620.|a=23.4 e=6620 i=c m=Harbour_Lane_Bakery
credit|£1,850.00 from ELMWOOD DESIGN LTD has arrived in your Monzen account.|a=1850 m=Elmwood_Design i=a
upcoming_debit|Heads up: your £42.00 Direct Debit to Thames Gym goes out on {due}.|a=42 m=Thames_Gym due=1 i=a
failed|Your card ending 6620 was declined for £310.00 at RAILSAVER. Check your balance in the app.|a=310 e=6620 i=c m=RailSaver
""", "Monzen", cc="GB")
G("NorthBank", """
balance|NorthBank: Balance on a/c ending 0457 is £612.08 at 06:00 today.|b=612.08 e=0457
debit|NorthBank: £75.00 sent from a/c ending 0457 to A HUGHES. Not you? Call 0300 000 0000.|a=75 e=0457 m=A_Hughes
otp|NorthBank: Use code 204817 to approve £540.00 to SKYWING. Never share it.|o=204817 a=540 m=SkyWing
""", "NorthBank", cc="GB")
G("GOV.UK", """
gov_notice|DVLA: Your vehicle tax is due on {due}. Tax it at https://www.gov.uk/vehicle-tax|due=20
gov_notice|Your passport application has been received. We will text you when it is sent.|
""", cc="GB")
G("Evri-Post", """
delivery|Your parcel from Willow Crafts is 4 stops away. Safe place: porch.|
""", cc="GB")
G("+447700900123", """
chat|Landed safely! The weather is exactly as grim as you promised ☔|
chat|Told you 😄 Keys are with the neighbour at no. 12|box=sent
chat|Got them. Thank you so much, you're a lifesaver x|
""", cc="GB", name="Priya (London)", thread=True)

# ---------------- United Arab Emirates ----------------
G("EmiratesNBD", """
card_spend|Purchase of AED 145.75 with Credit Card ending 3019 at OASIS HYPERMARKET, DUBAI. Avl Limit AED 18,254.25|a=145.75 e=3019 i=c m=Oasis_Hypermarket b=18254.25
atm|AED 500.00 withdrawn from account 101XXX2207 at ATM DEIRA on {d}. Available balance AED 7,310.00|a=500 e=2207 b=7310 m=ATM_Deira
credit|Salary of AED 14,500.00 credited to your account 101XXX2207.|a=14500 e=2207
""", "Emirates NBD", cc="AE", sim=2)
G("AD-DEWA", """
bill_due|DEWA: Your bill of AED 412.60 for account 0000000000 is due on {due}.|a=412.6 due=9
""", cc="AE", sim=2)
G("+971500000001", """
chat|مرحبا، وصلت الطرد؟|
chat|Yes it arrived today, shukran! 🙌|box=sent
""", cc="AE", name="Faisal", sim=2, thread=True)

# ---------------- Singapore ----------------
G("DBS", """
card_spend|DBS: Card ending 7781 was used for SGD 18.90 at KOPI CORNER on {d}.|a=18.9 e=7781 i=c m=Kopi_Corner
debit|DBS PayNow: You transferred SGD 250.00 to TAN WEI LING from a/c ending 5530.|a=250 e=5530 m=Tan_Wei_Ling
otp|DBS: 620915 is your OTP to pay SGD 88.00 to LION CITY BOOKS. Expires in 3 mins.|o=620915 a=88 m=Lion_City_Books
""", "DBS", cc="SG")
G("SingPost", """
delivery|Your item RR000000000SG is ready for collection at POPStation Bugis. PIN in the app.|
""", cc="SG")
G("gov.sg", """
gov_notice|gov.sg: Flu season advisory. Vaccinations are subsidised at polyclinics. https://www.gov.sg|
""", cc="SG")

# ---------------- Germany ----------------
G("Sparkasse", """
card_spend|Sparkasse: Kartenzahlung 27,45 EUR bei BAECKEREI SONNE mit Karte *8802 am {d}.|a=27.45 e=8802 i=c m=Baeckerei_Sonne
credit|Sparkasse: Gutschrift 2.480,00 EUR auf Konto *1934. Verwendungszweck: Gehalt.|a=2480 e=1934
otp|Sparkasse: Ihre TAN lautet 447120 für die Überweisung von 89,90 EUR. Niemals weitergeben.|o=447120 a=89.9
""", "Sparkasse", cc="DE")
G("DHL-Info", """
delivery|Ihr Paket wird heute zwischen 11 und 13 Uhr zugestellt.|
""", cc="DE")
G("+4915100000001", """
chat|Servus! Kommst du am Samstag zum Weihnachtsmarkt? 🎄|
chat|Na klar, um 5 am Brunnen?|box=sent
""", cc="DE", name="Lukas", thread=True)

# ---------------- Australia ----------------
G("CommBank", """
card_spend|CommBank: $38.20 spent on card ending 5094 at SEAGULL FISH & CHIPS.|a=38.2 e=5094 i=c m=Seagull_Fish_&_Chips
upi|CommBank: You've received $65.00 via PayID from MIA CHEN into a/c ending 7120.|a=65 e=7120 m=Mia_Chen dir=c
otp|NetCode 118340 to add payee CLARKE J. Don't share this code with anyone. CommBank|o=118340
""", "CommBank", cc="AU")
G("AusPost", """
delivery|AusPost: Your parcel is awaiting collection at Fitzroy Post Office until {due}.|due=10
""", cc="AU")

# ---------------- later traffic: services ----------------
G("AD-BLUKRT-T", """
otp|Delivery code for your BlueKart order OD00012411 is 3906. Tell it to the agent at the door.|o=3906
otp|552019 is the OTP to change the password on your BlueKart account.|o=552019
""")
G("VM-TIFNBX-S", """
delivery|Your TiffinBox rider has picked up your order from Meghana Tiffin Room 🍽️|
delivery|Sorry! Your order is running 15 minutes late due to traffic.|
service|Your TiffinBox order was cancelled. Rs.186 will be refunded to your original payment method.|a=186 m=TiffinBox n=merchant_notice_not_a_bank_alert
""", sim=2)
G("JD-BLUKRT-S", """
delivery|Arriving today: your BlueKart order of Desk Lamp. Track: https://bluekart.example.com/t/000123|
delivery|Your replacement for Bluetooth Speaker has been shipped. Arrives {due}.|due=4
""")
G("VK-IRCRAI-S", """
booking|PNR 0000222333, Trn 00000, DOJ {due}, MYS-SBC, CC, C1 14, Fare Rs.305. -RailBook|a=305 due=9
travel|Your waitlisted ticket PNR 0000222333 is now CONFIRMED. -RailBook|
""")
G("VM-METROB-S", """
travel|Metro: Purple line services between two central stations are suspended till 7 PM for maintenance.|
booking|Your intercity bus seat L12 to Mangaluru is booked for {due}, 10:45 PM. Ticket BS000771.|r=BS000771 due=7
travel|Your bus BS000771 boarding point is now Majestic Platform 3. Driver: 90000 00222.|r=BS000771
""")
G("AD-CRTRUS-S", """
booking|Slot booked: full body check-up on {due}, 7:00 AM. Fasting of 10 hours required.|due=3
bill_due|CareTrust Clinic: invoice of Rs.1,150 is pending. Please clear it by {due}.|a=1150 due=5
""")
G("VM-GASCON-S", """
booking|Your LPG refill booking 000045612 is confirmed. Delivery in 2-3 days.|r=000045612
delivery|LPG cylinder delivered against booking 000045612. Cash memo Rs.905.50.|a=905.5 r=000045612
bill_due|Piped gas bill of Rs.638 for BP 0000004567 is due on {due}.|a=638 due=11
""")
G("BZ-SOCITY-S", """
service|Visitor at gate: courier for C-000. Approve in the app or call security.|
service|Lift in Block C will be under maintenance tomorrow 11 AM - 1 PM.|
service|🪔 Diwali celebration on Saturday 6 PM at the lawn. All residents welcome!|
""")
G("AD-AIRFON-S", """
service|Your SIM upgrade to 5G is complete. Restart your phone once.|
recharge|Plan of Rs.299 activated. 2GB/day for 28 days.|a=299
""")

# ---------------- later traffic: offers, government, foreign ----------------
G("VM-BLUKRT-P", """
promo|Your wishlist is missing you 🥺 Price dropped on 3 items. https://bluekart.example.com/wl|
fake_transaction_promo|Refund? No, REWARD! Rs.300 added to your BlueKart wallet, valid 24 hrs only.|a=300
""")
G("AD-VOLTMT-P", """
promo|Voltmart Republic Day preview: TVs from Rs.8,999, no-cost EMI on all cards.|
fake_transaction_promo|Txn alert: you just SAVED Rs.5,000! Exchange your old fridge at Voltmart today.|a=5000
""")
G("VK-SKYWNG-P", """
promo|Fly from Rs.1,199! SkyWing New Year fares on sale till midnight. https://skywing.example.com/ny|
""")
G("AD-ITDEPT-G", """
gov_notice|Advance tax instalment for the third quarter is due on 15 December. Pay on time to avoid interest. -Income Tax Dept|
""")
G("VM-BBMPGV-G", """
gov_notice|Property tax for the current year is pending for PID 000-00-000. Pay before {due} to avoid penalty. -BBMP|due=30
gov_notice|ನಿಮ್ಮ ಮನೆಯ ಕಸವನ್ನು ವಿಂಗಡಿಸಿ ನೀಡಿ. -ಬಿಬಿಎಂಪಿ|
""")
G("24273", """
card_spend|BigOak Bank: $1,204.00 purchase at SUMMIT AIR, card ending 4410.|a=1204 e=4410 i=c m=Summit_Air
""", "BigOak Bank", cc="US")
G("Monzen", """
refund|You've been refunded £18.99 by PAPER FOX BOOKS to your card ending 6620.|a=18.99 e=6620 i=c m=Paper_Fox_Books
""", "Monzen", cc="GB")
G("EmiratesNBD", """
otp|Your OTP for AED 89.00 at SOUQ CART is 330871. Do not share it.|o=330871 a=89 m=Souq_Cart
""", "Emirates NBD", cc="AE", sim=2)
