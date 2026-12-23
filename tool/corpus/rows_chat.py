"""Personal chats (rows are read by build_corpus.py)."""
from rows_common import G

# ---------------- Personal: saved contacts ----------------
G("+919000000001", """
chat|Beta, khana khaya? Phone nahi utha rahe ho.|
chat|Haan mummy, meeting mein tha. Abhi kha raha hoon 🍲|box=sent
chat|Theek hai. Sunday ko aa rahe ho na?|
chat|Pakka. Saturday raat ki bus le lunga.|box=sent
chat|आते समय वो मिठाई वाली दुकान से काजू कतली लेते आना।|
chat|ठीक है, आधा किलो लाऊँगा 👍|box=sent
""", name="Mummy", thread=True)
G("+919000000002", """
chat|Did you pay the electrician? He said 1200.|
chat|Yes, GPay'd him Rs 1200 just now.|box=sent a=1200 n=money_talk_in_chat_is_not_a_transaction
chat|Cool. Also we're out of coffee ☕|
chat|Adding to the list. Anything else?|box=sent
chat|Milk, curd, coriander. And batteries for the doorbell.|
""", name="Anika", sim=1, thread=True)
G("+919000000003", """
chat|ಏನ್ ಮಚ್ಚಾ, ಇವತ್ತು ಕ್ರಿಕೆಟ್ ಆಡೋಕೆ ಬರ್ತೀಯಾ?|
chat|Barthini, 6 gantege ground hatra sigona|box=sent
chat|ಬ್ಯಾಟ್ ತಗೊಂಡು ಬಾ, ನನ್ನದು ಮುರಿದಿದೆ 😅|
chat|Ok da. Ball neene tarbeku|box=sent
""", name="Manu K", thread=True)
G("+919000000004", """
chat|அம்மா உங்களை ஞாயிறு சாப்பாட்டுக்கு அழைக்கிறாங்க, வருவீங்களா?|
chat|கண்டிப்பா வருவோம்! ஏதாவது கொண்டு வரணுமா?|box=sent
chat|எதுவும் வேண்டாம், நீங்க வந்தா போதும் 🙂|
chat|Super, see you at 12:30|box=sent
""", name="Karthik Subramanian", thread=True)
G("+919000000005", """
chat|কেমন আছিস? অনেকদিন কথা হয় না।|
chat|ভালো আছি রে! কাল সন্ধ্যায় ফোন করব।|box=sent
chat|আচ্ছা, ভুলিস না 😄|
""", name="Riya Sen", sim=2, thread=True)
G("+919000000006", """
chat|శుభోదయం! రేపటి ఫంక్షన్‌కి ఎన్ని గంటలకు వస్తున్నారు?|
chat|10 గంటలకల్లా వచ్చేస్తాం అండి.|box=sent
""", name="Lakshmi Aunty", thread=True)
G("+919000000007", """
chat|Guys I've written the whole Coorg plan so nobody asks me again. Friday: leave Bengaluru by 5:30 AM sharp (Dev, sharp means sharp), breakfast near Ramanagara, reach the homestay by noon. Afternoon is the coffee estate walk, evening bonfire if it doesn't rain. Saturday: falls in the morning, monastery after lunch, market for spices on the way back. Sunday: sleep in, check out at 11, lunch at Kushalnagar and drive home. Split is roughly 4,500 per head including fuel. Carry ID, one warm layer, and your own charger this time.|n=long_multipart
chat|This is extremely organised and slightly frightening. I'm in.|box=sent
chat|Good. Send me 4500 by Wednesday|a=4500
chat|👍👍|box=sent
""", name="Nisha Trip", thread=True)
G("+919000000008", """
chat|Can you review the deck before 4? Slide 7 numbers look off.|
chat|On it. The Q3 column was pulling last year's sheet, fixing.|box=sent
chat|Legend. Ping me when done.|
chat|Done, uploaded as v4.|box=sent
chat|Client moved the call to tomorrow 11. Phew 😮‍💨|
""", name="Sameer (Office)", sim=2, thread=True)
G("+919000000009", """
chat|Sir gas cylinder delivery aaj 2 baje ke baad. Cash ready rakhna.|
chat|Ok bhaiya, ghar pe koi rahega|box=sent
chat|Gate pe aa gaya hoon|
""", name="Gas Wala", thread=True)
G("+919000000010", """
chat|Happy birthday!! 🎂🎉 Have the best year yet. When's the party?|
chat|Thank youuu ❤️ Saturday at mine, 7 onwards. Bring your speaker!|box=sent
chat|Done deal 🔊|
chat|Also, sorry, can't find your building. Which gate?|
chat|The blue one next to the bakery, 3rd floor|box=sent
""", name="Zoya", thread=True)
G("+919000000011", """
chat|Appa's report is normal. Doctor said continue the same tablets for 3 months.|
chat|Such a relief. Did he eat?|box=sent
chat|Had two idlis and argued about the TV remote, so yes 😂|
chat|Perfectly healthy then|box=sent
""", name="Divya Didi", thread=True)
G("+919000000012", """
chat|Bro the OTP came to your phone I think, can you forward? I entered your number for the turf booking|
chat|Ha ha no forwarding OTPs. I'll book it myself.|box=sent
chat|Fair. 7 to 8 slot|
""", name="Vikram", sim=2, thread=True)
G("+919000000013", """
chat|Tuition is cancelled today, ma'am has fever. Tell Aarav.|
chat|Okay, noted. Hope she feels better.|box=sent
chat|ഇന്ന് വൈകിട്ട് പായസം ഉണ്ടാക്കി, വന്ന് കൊണ്ടുപോ|
chat|അയ്യോ സൂപ്പർ! 6 മണിക്ക് വരാം|box=sent
""", name="Deepa Teacher Mom", thread=True)
G("+919000000014", """
chat|ગુડ મોર્નિંગ! આજે સોસાયટીમાં ગરબા છે, ચોક્કસ આવજો.|
chat|Pakka aavshu! 🪔|box=sent
chat|ਸਤ ਸ੍ਰੀ ਅਕਾਲ ਜੀ, ਲੋਹੜੀ ਦੀਆਂ ਬਹੁਤ ਬਹੁਤ ਵਧਾਈਆਂ!|
chat|उद्या सकाळी लवकर निघू, तयार राहा.|
""", name="Hetal Ben", thread=True)
G("+919000000015", """
chat|Car servicing done. 3,850 total, brake pads changed. Pick up anytime before 7.|
chat|Coming at 6. Can I pay by card?|box=sent
chat|Card, UPI, anything sir|
""", name="Joseph Garage", thread=True)

# ---------------- Personal: unsaved numbers ----------------
G("+919000000201", """
chat|Hello, I'm calling about the second-hand study table you listed. Is it still available?|
chat|Yes it is. You can see it this weekend.|box=sent
chat|Can you do 1800 instead of 2500?|
chat|2200 final, sorry.|box=sent
""", thread=True)
G("+919000000202", """
chat|Madam courier boy here, which floor?|
chat|4th floor, lift is working|box=sent
""", thread=True)
G("+919000000203", """
chat|Hi, this is Meera from the pottery class. Saving your number! 🏺|
chat|Hey Meera! Saved. See you Tuesday.|box=sent
""", sim=2, thread=True)
G("+919000000204", """
chat|Is this Ramesh? I got this number from the flat owner.|
chat|No, wrong number sorry.|box=sent
""", thread=True)
G("+919000000205", """
chat|Reached the PG. Using roommate's phone, mine died. Don't worry. - Aditya|
chat|Okay, charge it and call me.|box=sent
""", thread=True)
G("+919000000206", """
chat|Your plumbing work estimate is 2,400 including fittings. Shall I come Monday?|a=2400
chat|Monday 10 AM is fine|box=sent
""", thread=True)
G("+919000000207", """
chat|सर, मैं दूध वाला बोल रहा हूँ। इस महीने का हिसाब 1860 रुपये हुआ है।|a=1860
chat|ठीक है, शाम को दे दूँगा।|box=sent
""", thread=True)

# ---------------- More day-to-day chats ----------------
G("+919000000002", """
chat|Running 20 min late, start without me|
chat|No way, the dosa can wait for you 😌|box=sent
chat|you're sweet. order me a filter kaapi|
chat|Already did|box=sent
chat|Forgot my keys inside. Are you home??|
chat|Yes yes, ring the bell|box=sent
""", name="Anika", thread=True)
G("+919000000008", """
chat|Leave approved. Enjoy your break!|
chat|Thanks! I've handed over the open tickets to Farah.|box=sent
chat|One quick thing, where's the latest budget file?|
chat|Shared drive > 2026 > Finance > v_final_FINAL2 😅|box=sent
""", name="Sameer (Office)", sim=2, thread=True)
G("+919000000010", """
chat|Watched it. That ending!!! 🤯|
chat|RIGHT? I've been waiting for someone to talk to about it|box=sent
chat|Call you after dinner, no spoilers to Vik|
""", name="Zoya", thread=True)
G("+919000000003", """
chat|Match gedde guru! 🏆|
chat|Super! Treat yavaga?|box=sent
chat|Next Sunday, biryani fix|
""", name="Manu K", thread=True)
G("+919000000016", """
chat|Good morning 🌞 May your day be filled with joy and positivity 🌸🌸|
chat|Good morning uncle 🙏|box=sent
chat|Please send this to 10 people for good luck. Share and see the miracle. https://forward.example.com/luck|
chat|The society WiFi password is changed, I'll tell you when we meet.|
""", name="Ramesh Uncle", thread=True)

# ---------------- later chats ----------------
G("+919000000001", """
chat|Beta dawai le li?|
chat|Haan le li, chinta mat karo ❤️|box=sent
chat|Ghar pahunch ke phone karna.|
""", name="Mummy", thread=True)
G("+919000000017", """
chat|Are we still on for badminton tomorrow 6:30?|
chat|Yes! I booked court 2.|box=sent
chat|I'll bring shuttles 🏸|
chat|Last time you brought one. ONE.|box=sent
chat|It was a very good one|
""", name="Farah", sim=2, thread=True)
G("+919000000011", """
chat|Can you pick up Amma's spectacles on your way? Shop closes at 8.|
chat|Yes, leaving office now.|box=sent
chat|Thank you 🙏 receipt is in the blue folder, photo coming on WhatsApp|
""", name="Divya Didi", thread=True)
G("+919000000018", """
chat|Hey, long shot, do you still have that drill machine?|
chat|I do. Collect it whenever.|box=sent
chat|Sunday morning then. I'll bring jalebi as rent.|
chat|Accepted 🤝|box=sent
""", name="Imran Neighbour", thread=True)
G("+919000000208", """
chat|Hello sir, painting quotation ready. When can I show?|
chat|Saturday after 11.|box=sent
""", thread=True)
