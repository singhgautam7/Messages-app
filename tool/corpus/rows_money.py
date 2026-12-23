"""Bank, card and wallet messages (rows are read by build_corpus.py)."""
from rows_common import G

# ---------------- HDFC Bank (account 4821, card 9034) ----------------
G("VM-HDFCBK-S", """
debit|Sent Rs.640.00 From HDFC Bank A/C *4821 To Meghana Tiffin Room On {D} Ref 601244810077. Not You? Call 1800 0000 0000|a=640 e=4821 m=Meghana_Tiffin_Room r=601244810077
upi|Sent Rs.85.00 From HDFC Bank A/C *4821 To Ravi Tender Coconut On {D} Ref 601244815532|a=85 e=4821 m=Ravi_Tender_Coconut r=601244815532
upi|Money Sent! INR 1,250.00 from HDFC Bank A/c XX4821 to greenleaf.store@okaxis on {d}. UPI Ref 602331907741.|a=1250 e=4821 m=Greenleaf_Store r=602331907741
credit|Update! INR 92,400.00 deposited in HDFC Bank A/c XX4821 on {d} for SALARY-NIMBUS SOFTWORKS. Avl bal INR 1,31,220.45|a=92400 e=4821 m=Nimbus_Softworks b=131220.45
credit|Credit Alert! Rs.500.00 credited to HDFC Bank A/c XX4821 from VPA tanvi.k@okbank (UPI 603118224409)|a=500 e=4821 m=Tanvi_K r=603118224409
debit|UPDATE: INR 18,000.00 debited from HDFC Bank XX4821 on {d}. Info: NEFT-RENT-SHOBHA IYENGAR. Avl bal: INR 54,002.10|a=18000 e=4821 m=Shobha_Iyengar b=54002.1
balance|Available Bal in HDFC Bank A/c XX4821 as on yesterday: {d} is INR 48,311.75. Cheques are subject to clearing.|b=48311.75 e=4821
balance|ALERT: Balance in your HDFC Bank A/c XX4821 is below Rs.10,000.00. Current balance Rs.7,904.60|b=7904.6 e=4821
upcoming_debit|Reminder: INR 649.00 for StreamBox will be debited from HDFC Bank A/c XX4821 on {due} via UPI AutoPay. Ref 6044AP9912|a=649 e=4821 m=StreamBox r=6044AP9912 due=2
upcoming_debit|EMI of Rs.6,215.00 for HDFC Bank Loan XX3390 is due on {due}. Keep sufficient balance in A/c XX4821.|a=6215 e=4821 m=HDFC_Bank_Loan due=4
debit|EMI Rs.6,215.00 debited from HDFC Bank A/c XX4821 towards Loan XX3390 on {d}.|a=6215 e=4821 m=HDFC_Bank_Loan
failed|UPI txn of Rs.2,300.00 from HDFC Bank A/c XX4821 to Quick Fuels failed on {d}. No money has been debited. Ref 604455120983|a=2300 e=4821 m=Quick_Fuels r=604455120983
reversed|Rs.1,100.00 debited for UPI Ref 604990013322 has been reversed to your HDFC Bank A/c XX4821 on {d}.|a=1100 e=4821 r=604990013322
refund|Refund of Rs.399.00 from BookNest has been credited to HDFC Bank A/c XX4821 on {d}. Ref 605100772314|a=399 e=4821 m=BookNest r=605100772314
own_transfer|Rs.25,000.00 debited from HDFC Bank A/c XX4821 on {d} to your own A/c XX1176 via IMPS. Ref 605712340091|a=25000 e=4821 dir=d r=605712340091 p=X01
own_transfer|Sent Rs.5,000.00 From HDFC Bank A/C *4821 To SELF Kotak XX8815 On {D} Ref 606001928374|a=5000 e=4821 dir=d r=606001928374 p=X02
card_bill_debit|Rs.14,872.00 debited from HDFC Bank A/c XX4821 towards HDFC Bank Credit Card XX9034 bill payment on {d}.|a=14872 e=4821 p=C01
upi|Paid Rs.212.00 from HDFC Bank A/c XX4821 to Namma Metro Recharge on {d}. UPI Ref 606733019284.|a=212 e=4821 m=Namma_Metro r=606733019284 p=P01
credit|INR 3,000.00 cash deposited in HDFC Bank A/c XX4821 at Jayanagar branch on {d}. Avl bal INR 36,540.00|a=3000 e=4821 b=36540
debit|Cheque No 000417 for Rs.7,500.00 has been paid from your HDFC Bank A/c XX4821 on {d}.|a=7500 e=4821 r=000417
""", "HDFC Bank")
G("AD-HDFCBK-S", """
card_spend|Rs.2,349.00 spent on HDFC Bank Card x9034 at FRESHBASKET MART on {d}. Not you? Call 1800 0000 0000|a=2349 e=9034 i=c m=FreshBasket_Mart
card_spend|Spent Rs.459.00 On HDFC Bank Card 9034 At CHAI POINTWALA On {d}|a=459 e=9034 i=c m=Chai_Pointwala
card_spend|You've spent INR 11,999.00 on HDFC Bank Credit Card ending 9034 at VOLTMART ELECTRONICS on {d}. Avl limit INR 1,38,001.00|a=11999 e=9034 i=c m=Voltmart_Electronics b=138001 n=balance_is_available_limit
card_spend|USD 12.99 spent on HDFC Bank Card x9034 at CLOUDPAD APPS on {d}. Forex markup applies.|a=12.99 cur=USD e=9034 i=c m=CloudPad_Apps
failed|Transaction of Rs.4,500.00 on HDFC Bank Card x9034 at SKYLINE TRAVELS was declined on {d}: incorrect PIN.|a=4500 e=9034 i=c m=Skyline_Travels
refund|Refund of INR 1,599.00 from URBAN LOOMS credited to your HDFC Bank Credit Card XX9034 on {d}.|a=1599 e=9034 i=c m=Urban_Looms
card_bill_received|Payment of Rs.14,872.00 received towards your HDFC Bank Credit Card XX9034 on {d}. Thank you.|a=14872 e=9034 i=c p=C01
bill_due|HDFC Bank Credit Card XX9034 statement: Total due Rs.14,872.00, Min due Rs.744.00, payable by {due}.|a=14872 e=9034 i=c due=18 cat=transaction
upcoming_debit|AutoPay: Rs.1,499.00 for FitSpace Gym will be charged to HDFC Bank Card x9034 on {due}.|a=1499 e=9034 i=c m=FitSpace_Gym due=1
upi|UPI: Rs.212.00 debited from HDFC Bank A/c **4821 for NAMMA METRO. Ref 606733019284. Bal Rs.36,328.00|a=212 e=4821 m=Namma_Metro r=606733019284 b=36328 p=P01
card_spend|Rs.780.00 spent on HDFC Bank Card x9034 at SAGAR BOOK HOUSE on {d}. Not you? Call 1800 0000 0000|a=780 e=9034 i=c m=Sagar_Book_House
""", "HDFC Bank")
G("VM-HDFCBK-T", """
otp|482913 is the OTP for your txn of Rs.11,999.00 at VOLTMART ELECTRONICS on HDFC Bank Card ending 9034. Do not share it with anyone.|o=482913 a=11999 e=9034 i=c m=Voltmart_Electronics
otp|OTP is 730154 to add payee MEERA NAIR in HDFC Bank NetBanking. Valid for 30 mins. Bank never asks for OTP.|o=730154
otp|Use 115908 as your one time password to login to HDFC Bank MobileBanking. -HDFC Bank|o=115908
otp|OTP for Rs.2,499.00 at BLUEKART on HDFC Bank card XX9034 is 664201. Valid 10 min.|o=664201 a=2499 e=9034 i=c m=BlueKart
""", "HDFC Bank")
G("VK-HDFCBK-P", """
promo|Get up to Rs.10,00,000 Personal Loan on your HDFC Bank account in 10 seconds. T&C apply. https://offers.example.com/hdfc-pl|
fake_transaction_promo|Rs.5,00,000 is ready to be credited to your A/c XX4821! Pre-approved loan, no documents. Accept: https://offers.example.com/pl|a=500000 e=4821
promo|Shop on EMI with HDFC Bank Card this weekend and get 10% instant discount at Voltmart. Max Rs.1,500.|
""", "HDFC Bank", sim=1)
G("HDFCBK", """
debit|Rs 450.00 debited from a/c **4821 on {D} to VPA cabride@okhdfc. UPI Ref No 512209384756.|a=450 e=4821 m=cabride r=512209384756 n=old_header_without_suffix
credit|Rs 1,200.00 credited to a/c **4821 on {D} by a/c linked to VPA rohit.s@okbank. UPI Ref No 512877001245.|a=1200 e=4821 r=512877001245
""", "HDFC Bank")

# ---------------- ICICI Bank (account 1176, card 5508) ----------------
G("JD-ICICIT-S", """
own_transfer|ICICI Bank Acct XX176 is credited with Rs 25,000.00 on {d} from your linked account XX4821. IMPS Ref 605712340091.|a=25000 e=176 dir=c r=605712340091 p=X01
debit|ICICI Bank Acct XX176 debited for Rs 3,540.00 on {d}; SUNRISE PHARMA credited. UPI:607112093847.|a=3540 e=176 m=Sunrise_Pharma r=607112093847
credit|Dear Customer, Acct XX176 is credited with Rs 15,750.00 on {d} from PIXELFORGE STUDIO. UPI:607554903321-ICICI Bank.|a=15750 e=176 m=Pixelforge_Studio r=607554903321
debit|ICICI Bank Acc XX176 debited Rs. 999.00 on {d} InfoACH*FIBERNET. Avl Bal Rs. 22,410.30.|a=999 e=176 m=Fibernet b=22410.3
upi|ICICI Bank Acct XX176 debited for Rs 60.00 on {d}; Lakshmi Flowers credited. UPI:608221765409.|a=60 e=176 m=Lakshmi_Flowers r=608221765409
failed|Your ICICI Bank UPI transaction of Rs 1,875.00 to DAILY DAIRY is declined due to insufficient balance in Acct XX176 on {d}.|a=1875 e=176 m=Daily_Dairy
balance|Balance in ICICI Bank Acct XX176 as of {d} is Rs 18,204.55. Dial 1800 0000 0000 for help.|b=18204.55 e=176
refund|Acct XX176 credited with Rs 249.00 on {d}: refund from CineSeat. UPI:608900127745.|a=249 e=176 m=CineSeat r=608900127745
upcoming_debit|Your ICICI Bank Acct XX176 will be debited with Rs 5,000.00 on {due} for SIP in Steady Growth Fund.|a=5000 e=176 m=Steady_Growth_Fund due=2
card_bill_debit|Rs 6,310.00 debited from ICICI Bank Acct XX176 on {d} for Credit Card XX5508 payment.|a=6310 e=176 p=C02
debit|ICICI Bank Acct XX176 debited for Rs 14,000.00 on {d}; Harsha Gowda credited. IMPS:609440021188.|a=14000 e=176 m=Harsha_Gowda r=609440021188
upi|Acct XX176 debited Rs 1,340.00 on {d} for Spice Route Kitchen. UPI:609812234455. Call 18000000000 to block.|a=1340 e=176 m=Spice_Route_Kitchen r=609812234455
credit|Rs 8,200.00 credited to ICICI Bank Acct XX176 on {d}. Info: DIVIDEND-ORCHID INDUSTRIES.|a=8200 e=176 m=Orchid_Industries
""", "ICICI Bank", sim=2)
G("AX-ICICIB-S", """
card_spend|INR 1,849.00 spent using ICICI Bank Card XX5508 on {d} on TRAILGEAR. Avl Limit: INR 93,151.00.|a=1849 e=5508 i=c m=Trailgear b=93151
card_spend|INR 320.00 spent using ICICI Bank Card XX5508 on {d} on METRO CINEMAS. Avl Limit: INR 92,831.00.|a=320 e=5508 i=c m=Metro_Cinemas b=92831
card_spend|SGD 46.50 spent using ICICI Bank Card XX5508 on {d} on HARBOUR BITES SG. Not you? SMS BLOCK 5508.|a=46.5 cur=SGD e=5508 i=c m=Harbour_Bites
card_spend|INR 7,420.00 spent using ICICI Bank Card XX5508 on {d} on PETALS & PINE FURNITURE.|a=7420 e=5508 i=c m=Petals_&_Pine
reversed|Transaction of INR 7,420.00 on ICICI Bank Card XX5508 at PETALS & PINE has been reversed on {d}.|a=7420 e=5508 i=c m=Petals_&_Pine
card_bill_received|We have received payment of INR 6,310.00 on your ICICI Bank Credit Card XX5508 on {d}.|a=6310 e=5508 i=c p=C02
atm|Rs 4,000.00 withdrawn from ICICI Bank Acct XX176 at ATM BTM LAYOUT on {d}. Avl Bal Rs 14,204.55.|a=4000 e=176 m=ATM_BTM_Layout b=14204.55
atm|Rs 2,500.00 withdrawn using ICICI Bank Debit Card XX6021 at ATM KORAMANGALA on {d}.|a=2500 e=6021 i=c m=ATM_Koramangala
""", "ICICI Bank", sim=2)
G("VM-ICICIT-T", """
otp|529004 is OTP for transaction of INR 5,499.00 at SKYLINE TRAVELS on ICICI Bank Card XX5508. OTPs are SECRET.|o=529004 a=5499 e=5508 i=c m=Skyline_Travels
otp|Your OTP to reset ICICI Bank iMobile PIN is 908127. It expires in 5 minutes.|o=908127
otp|Do not share OTP with anyone. 340586 is the code to register your device with ICICI Bank.|o=340586
""", "ICICI Bank", sim=2)
G("JK-ICICIB-P", """
promo|ICICI Bank: Upgrade your Card XX5508 and earn 5X rewards on dining. Know more https://cards.example.com/up|
fake_transaction_promo|Congrats! Rs 2,000 cashback credited* to your ICICI Card. *On spends of Rs 50,000 by 31 Dec. T&C https://cards.example.com/cb|a=2000
""", "ICICI Bank", sim=2)

# ---------------- State Bank of India (account 6650, card 2291) ----------------
G("BZ-SBIUPI-S", """
upi|Dear UPI user A/C X6650 debited by 40.0 on date {D} trf to Manjunath Stores Refno 610223344551. -SBI|a=40 e=6650 m=Manjunath_Stores r=610223344551
upi|Dear UPI user A/C X6650 debited by 1150.0 on date {D} trf to Anand Gas Agency Refno 610887766120. -SBI|a=1150 e=6650 m=Anand_Gas_Agency r=610887766120
upi|Dear SBI UPI User, ur A/cX6650 credited by Rs2000 on {D} by (Ref no 611456098712)|a=2000 e=6650 r=611456098712 dir=c
upi|Dear UPI user A/C X6650 debited by 275.0 on date {D} trf to Auto Kumar Refno 612001456987. -SBI|a=275 e=6650 m=Auto_Kumar r=612001456987
failed|Dear UPI user, your payment of Rs 500.00 to Sri Sai Medicals from A/C X6650 has failed. Refno 612330011223. -SBI|a=500 e=6650 m=Sri_Sai_Medicals r=612330011223
reversed|Rs 500.00 reversed to your A/C X6650 for failed UPI txn Refno 612330011223 on {D}. -SBI|a=500 e=6650 r=612330011223
""", "SBI")
G("VM-SBIINB-S", """
debit|Your A/C XXXXX6650 Debited INR 8,500.00 on {D} -Transferred to Mrs. Padma Rao. Avl Balance INR 41,087.25-SBI|a=8500 e=6650 m=Padma_Rao b=41087.25
credit|Your A/C XXXXX6650 Credited INR 32,000.00 on {D} -Deposit by transfer from LOTUS PUBLIC SCHOOL. Avl Bal INR 73,087.25-SBI|a=32000 e=6650 m=Lotus_Public_School b=73087.25
credit|A/C XXXXX6650 credited with INR 412.00 on {D} towards savings interest. -SBI|a=412 e=6650 m=Interest
debit|A/C XXXXX6650 debited INR 236.00 on {D} towards annual debit card charges incl GST. -SBI|a=236 e=6650 m=Card_charges
upcoming_debit|Dear customer, premium of INR 2,830.00 under your standing instruction will be debited from A/C X6650 on {due}. -SBI|a=2830 e=6650 m=Premium due=3
own_transfer|A/C XXXXX6650 Debited INR 10,000.00 on {D} -Transfer to own PPF A/C XXXXX7714. -SBI|a=10000 e=6650 dir=d p=X03
own_transfer|PPF A/C XXXXX7714 Credited INR 10,000.00 on {D} from your A/C XXXXX6650. -SBI|a=10000 e=7714 dir=c p=X03
atm|Dear Customer, Rs.3000 withdrawn at SBI ATM S1BW004417 from A/cX6650 on {D}. Avl Bal Rs.38,087.25|a=3000 e=6650 b=38087.25 m=SBI_ATM r=S1BW004417
balance|Available balance in your A/C XXXXX6650 as on {D} is INR 37,851.25. -SBI|b=37851.25 e=6650
card_bill_debit|Your A/C X6650 is debited INR 9,204.00 on {D} towards SBI Card XX2291 payment. -SBI|a=9204 e=6650 p=C03
""", "SBI")
G("AD-SBICRD-S", """
card_spend|Rs.1,099.00 spent on your SBI Credit Card ending 2291 at PETPAL SUPPLIES on {D}.|a=1099 e=2291 i=c m=PetPal_Supplies
card_spend|Rs.5,560.00 spent on your SBI Credit Card ending 2291 at INDUS FUELS on {D}.|a=5560 e=2291 i=c m=Indus_Fuels
card_bill_received|Payment of Rs.9,204.00 has been received on your SBI Credit Card XX2291 through BillDesk on {D}.|a=9204 e=2291 i=c p=C03
upcoming_debit|E-mandate: Rs.299.00 for CloudPad will be debited on {due} from SBI Credit Card XX2291.|a=299 e=2291 i=c m=CloudPad due=1
failed|Your SBI Card XX2291 transaction of Rs.18,450.00 at GEMSTONE JEWELS was declined as it exceeds your limit.|a=18450 e=2291 i=c m=Gemstone_Jewels
""", "SBI")
G("VK-SBIOTP-T", """
otp|771204 is your OTP for Rs.5,560.00 at INDUS FUELS with SBI Card ending 2291. Valid for 10 minutes.|o=771204 a=5560 e=2291 i=c m=Indus_Fuels
otp|OTP to login to YONO is 209944. SBI never calls asking for OTP.|o=209944
""", "SBI")
G("SBIPSG", """
otp|Your OTP for the online payment of Rs 850.00 to KARNATAKA EXAM PORTAL is 58213906. -State Bank of India|o=58213906 a=850 m=Karnataka_Exam_Portal n=old_header_without_suffix
""", "SBI")

# ---------------- Axis (3307 / card 7742), Kotak (8815), wallet ----------------
G("AX-AXISBK-S", """
debit|INR 1,620.00 debited A/c no. XX3307 {D} UPI/P2M/613224455667/MARIGOLD CAFE Not you? SMS BLOCKUPI. Axis Bank|a=1620 e=3307 m=Marigold_Cafe r=613224455667
credit|INR 4,500.00 credited to A/c no. XX3307 on {D}. Info- UPI/P2A/613998877001/KIRAN BHAT - Axis Bank|a=4500 e=3307 m=Kiran_Bhat r=613998877001
card_spend|Spent INR 2,875 Axis Bank Card no. XX7742 {D} HILLTOP RESORT Avl Limit: INR 71,125|a=2875 e=7742 i=c m=Hilltop_Resort b=71125
card_spend|Spent INR 189 Axis Bank Card no. XX7742 {D} QUICKBYTE Avl Limit: INR 70,936|a=189 e=7742 i=c m=QuickByte b=70936
card_bill_debit|INR 12,064.00 debited from A/c no. XX3307 on {D} towards Axis Bank Credit Card XX7742.|a=12064 e=3307 p=C04
card_bill_received|Payment of INR 12,064.00 has been received towards your Axis Bank Credit Card XX7742 on {D}.|a=12064 e=7742 i=c p=C04
atm|INR 10,000.00 withdrawn from A/c no. XX3307 at AXIS ATM INDIRANAGAR on {D}. Bal INR 26,430.90|a=10000 e=3307 m=Axis_ATM_Indiranagar b=26430.9
failed|ATM withdrawal of INR 5,000.00 from A/c XX3307 on {D} was unsuccessful. Any debit will be reversed in 5 working days.|a=5000 e=3307
reversed|INR 5,000.00 credited back to A/c XX3307 on {D} towards failed ATM transaction.|a=5000 e=3307
balance|Your A/c XX3307 Avl Bal is INR 31,430.90 as on {D}. - Axis Bank|b=31430.9 e=3307
""", "Axis Bank")
G("VM-AXISBK-T", """
otp|903318 is your OTP to pay INR 3,299.00 to STRIDE FOOTWEAR using Axis Bank Card XX7742. Never share it.|o=903318 a=3299 e=7742 i=c m=Stride_Footwear
""", "Axis Bank")
G("JM-AXISBK-P", """
fake_transaction_promo|Rs 1,50,000 credited limit unlocked for you! Convert to cash in A/c XX3307 at 0% fee. Apply https://axis-offers.example.com|a=150000 e=3307
""", "Axis Bank")
G("BP-KOTAKB-S", """
own_transfer|Received Rs.5,000.00 in your Kotak Bank AC X8815 from your HDFC Bank AC X4821 on {D}. UPI Ref 606001928374.|a=5000 e=8815 dir=c r=606001928374 p=X02
upi|Sent Rs.730.00 from Kotak Bank AC X8815 to pedalworks@okicici on {D}. UPI Ref 614556677889.|a=730 e=8815 m=PedalWorks r=614556677889
debit|Rs.3,200.00 is debited from Kotak Bank AC X8815 for NACH-HOUSING SOCIETY MAINT on {D}.|a=3200 e=8815 m=Housing_Society
credit|Rs.2,150.00 is credited to Kotak Bank AC X8815 by IMPS from NEHA JOSHI on {D}. Ref 615001112223.|a=2150 e=8815 m=Neha_Joshi r=615001112223
upi|Sent Rs.1,999.00 from Kotak Bank AC X8815 to Lumen Optics on {D}. UPI Ref 615667788990.|a=1999 e=8815 m=Lumen_Optics r=615667788990 p=P02
debit|Kotak Bank: Rs.1,999.00 debited from AC X8815 towards LUMEN OPTICS, ref 615667788990.|a=1999 e=8815 m=Lumen_Optics r=615667788990 p=P02
""", "Kotak Mahindra Bank", sim=2)
G("QUIKPY", """
debit|Paid Rs.90 to Gokul Snacks from QuickPay Wallet. Txn ID QP88120456. Wallet balance Rs.410.|a=90 i=w m=Gokul_Snacks r=QP88120456 b=410
own_transfer|Rs.500 added to your QuickPay Wallet from bank A/c XX4821. Txn ID QP88134470.|a=500 i=w dir=c r=QP88134470
refund|Rs.120 refunded to QuickPay Wallet for cancelled order at Curry Leaf. Txn ID QP88200913.|a=120 i=w m=Curry_Leaf r=QP88200913
""", "QuickPay")
G("VM-QWKPAY-S", """
debit|Rs.245.00 paid from QuickPay Wallet to CITY BUS PASS on {d}. Ref QP90011233.|a=245 i=w m=City_Bus_Pass r=QP90011233
balance|Your QuickPay Wallet balance is Rs.42.50. Add money to keep paying without interruption.|b=42.5 i=w
credit|Cashback of Rs.25.00 credited to your QuickPay Wallet for Txn QP90011233.|a=25 i=w r=QP90011233
""", "QuickPay")

# ---------------- later traffic: banks ----------------
G("VM-HDFCBK-S", """
upi|Sent Rs.30.00 From HDFC Bank A/C *4821 To Muthu Flower Stall On {D} Ref 620011223344.|a=30 e=4821 m=Muthu_Flower_Stall r=620011223344
upi|Sent Rs.1,480.00 From HDFC Bank A/C *4821 To Cauvery Handlooms On {D} Ref 620044556677.|a=1480 e=4821 m=Cauvery_Handlooms r=620044556677
debit|INR 2,000.00 debited from HDFC Bank A/c XX4821 on {d} via IMPS to FARAH QURESHI. Ref 620199887766.|a=2000 e=4821 m=Farah_Qureshi r=620199887766
credit|Rs.64.00 credited to HDFC Bank A/c XX4821 on {d} towards interest paid till last quarter.|a=64 e=4821 m=Interest
""", "HDFC Bank")
G("AD-HDFCBK-S", """
card_spend|Rs.135.00 spent on HDFC Bank Card x9034 at FILTER KAAPI CO on {d}.|a=135 e=9034 i=c m=Filter_Kaapi_Co
card_spend|Rs.3,875.50 spent on HDFC Bank Card x9034 at NOVA DENTAL STUDIO on {d}.|a=3875.5 e=9034 i=c m=Nova_Dental_Studio
atm|Rs.6,000 withdrawn from HDFC Bank Card x4417 at HDFC ATM MALLESWARAM on {d}. Avl bal Rs.29,115.40|a=6000 e=4417 i=c m=HDFC_ATM_Malleswaram b=29115.4
""", "HDFC Bank")
G("BZ-SBIUPI-S", """
upi|Dear UPI user A/C X6650 debited by 18.0 on date {D} trf to BMTC Bus Ticket Refno 621100220033. -SBI|a=18 e=6650 m=BMTC_Bus_Ticket r=621100220033
upi|Dear UPI user A/C X6650 debited by 3400.0 on date {D} trf to Green Valley School Books Refno 621455667788. -SBI|a=3400 e=6650 m=Green_Valley_School_Books r=621455667788
""", "SBI")
G("JD-ICICIT-S", """
upi|ICICI Bank Acct XX176 debited for Rs 455.00 on {d}; Corner Stationery credited. UPI:621900112233.|a=455 e=176 m=Corner_Stationery r=621900112233
credit|ICICI Bank Acct XX176 is credited with Rs 1,875.00 on {d} from ANIKA M. UPI:622001133557.|a=1875 e=176 m=Anika_M r=622001133557
""", "ICICI Bank", sim=2)
G("AX-ICICIB-S", """
card_spend|INR 649.00 spent using ICICI Bank Card XX5508 on {d} on STREAMBOX. Avl Limit: INR 92,182.00.|a=649 e=5508 i=c m=StreamBox b=92182
""", "ICICI Bank", sim=2)
G("AD-SBICRD-S", """
card_spend|Rs.249.00 spent on your SBI Credit Card ending 2291 at QUICKBYTE on {D}.|a=249 e=2291 i=c m=QuickByte
""", "SBI")
G("AX-AXISBK-S", """
credit|INR 68,000.00 credited to A/c no. XX3307 on {D}. Info- NEFT/QUARTZ ANALYTICS SALARY - Axis Bank|a=68000 e=3307 m=Quartz_Analytics
debit|INR 850.00 debited A/c no. XX3307 {D} UPI/P2A/622334455669/SURESH K. Axis Bank|a=850 e=3307 m=Suresh_K r=622334455669
""", "Axis Bank")
