#!/bin/bash
# Records Google Play's SMS permission video (kickoff-prompt.md 13.1) on an emulator: prepare, record, join.
#   tool/emulator/permission_video.sh APK [SERIAL] [WORKDIR]
# APK is the release build. SERIAL defaults to emulator-5576, a booted, throwaway Google Play image (API 36,
# 1080x2400, gesture navigation, hw.keyboard=no). The run ERASES its texts and contacts. Invented data only.
# Needs ffmpeg, swift (captions) and JDK 17 (tool/sms/seeder). Record before 10:00, the demo status bar time,
# or texts that arrive live show a later time than the clock.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd); cd "$ROOT"
APK=${1:?usage: permission_video.sh APK [SERIAL] [WORKDIR]}
SER=${2:-emulator-5576}
S=${3:-$(mktemp -d)}; mkdir -p "$S"
OUT=$ROOT/specs/playstore/sms-permission-demo.mp4
. tool/emulator/lib.sh   # a, t, words; refuses a serial that isn't emulator-*
GM=com.google.android.apps.messaging
KEYBOARDS="com.google.android.inputmethod.latin com.google.android.tts"   # keyboard and voice typing
# As in lib.sh, but retried: a dump fails while something animates, and would leave the last screen's file.
dump() { a shell rm -f /sdcard/u.xml; : > "$S/u.xml"; local i; for i in 1 2 3 4 5; do
  a shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1 || true; a exec-out cat /sdcard/u.xml > "$S/u.xml" 2>/dev/null || true
  grep -q "<node" "$S/u.xml" && return 0; sleep 1; done; }
ASHA=+919000000012 KABIR=+919000000027

# ---------- prepare ----------
prepare() {
  a shell 'wm size reset; wm density reset; settings put system font_scale 1.0; cmd uimode night no'
  a uninstall $P >/dev/null 2>&1 || true
  a shell cmd role add-role-holder android.app.role.SMS $GM
  a shell pm clear com.android.providers.contacts >/dev/null

  # 17 invented texts, dated back from today
  python3 -I - > "$S/seed.json" <<'PY'
import json, datetime as D
now = D.datetime.now().astimezone()
def at(days, hm):
    h, m = map(int, hm.split(':'))
    return (now - D.timedelta(days=days)).replace(hour=h, minute=m, second=0, microsecond=0)
def ago(minutes): return now - D.timedelta(minutes=minutes)
def day(n): return (now + D.timedelta(days=n)).strftime('%d-%b-%y')
A, K = '+919000000012', '+919000000027'
rows = [  # time, sender, text, unread, box
    (at(29, '11:05'), 'VM-HDFCBK-S', f'Rs.64.00 credited to HDFC Bank A/c XX4821 on {day(-29)} towards interest paid till last quarter.'),
    (at(14, '10:30'), 'AD-CRTRUS-S', f'CareTrust Clinic: invoice of Rs.1,150 is pending. Please clear it by {day(3)}.'),
    (at(11, '17:40'), 'AD-VOLTMT-P', 'Voltmart preview: TVs from Rs.8,999, no-cost EMI on all cards.'),
    (at(8, '12:10'), A, 'Lunch on Sunday at our place?'),
    (at(8, '12:18'), A, 'Yes, we will be there by one.', False, 'sent'),
    (at(7, '09:15'), 'VM-BESCOM-S', f'Your electricity bill of Rs.1,240 for account 0000123 is due on {day(6)}. -BESCOM'),
    (at(5, '20:02'), 'JD-ICICIT-S', f'ICICI Bank Acc XX176 debited Rs. 999.00 on {day(-5)} InfoACH*FIBERNET. Avl Bal Rs. 22,410.30.'),
    (at(3, '13:25'), 'AX-AXISBK-S', f'INR 1,620.00 debited A/c no. XX3307 {day(-3)} UPI/P2M/613224455667/MARIGOLD CAFE Not you? SMS BLOCKUPI. Axis Bank'),
    (at(2, '16:45'), 'JD-BLUKRT-S', f'Shipped: your BlueKart order OD00012345 (Pressure Cooker) will arrive by {day(0)}.'),
    (at(2, '21:30'), K, 'Can you send me the photos from the trip?'),
    (at(1, '11:50'), 'VM-HDFCBK-S', f'Rs.2,450.00 debited from HDFC Bank A/c XX4821 on {day(-1)} to VPA greenbasket@okaxis. UPI Ref 635544332211.'),
    (at(1, '15:00'), 'AD-LUMEDU-P', 'New year offer: 30% off on all courses. Register today.'),
    (at(1, '19:20'), 'VM-HDFCBK-T', '730154 is your OTP to add a payee in HDFC Bank NetBanking. Valid for 30 mins.'),
    (ago(130), 'AX-AXISBK-S', f'INR 45,000.00 credited to A/c no. XX3307 on {day(0)} by NEFT from NIMBUS SOFTWARE. Axis Bank'),
    (ago(70), 'JD-BLUKRT-S', 'Out for delivery: your BlueKart order OD00012345 (Pressure Cooker) will reach you before 8 PM.'),
    (ago(40), K, 'Reached home. Thank you for the lift!', True),
    (ago(15), A, 'Are we still on for dinner tonight?', True),
]
print(json.dumps([{'sender': r[1], 'body': r[2], 'time': r[0].isoformat(), 'read': not (len(r) > 3 and r[3]),
                   'box': r[4] if len(r) > 4 else 'inbox', 'sim': 1} for r in rows]))
PY
  CORPUS="$S/seed.json" tool/sms/seeder/seed.sh -s $SER --clear --seed
  a uninstall dev.study.seeder >/dev/null
  # Otherwise Android's settings can still list the seeder in shot 10.
  a shell 'am force-stop com.android.settings; am force-stop com.google.android.permissioncontroller'
  # No keyboard at all: `input text` makes Gboard float a toolbar over the chat. Put back on exit.
  for k in $KEYBOARDS; do a shell pm disable-user --user 0 $k >/dev/null; done
  contact "Asha Rao" $ASHA
  contact "Kabir Mehta" $KABIR

  a shell am force-stop $GM
  demo enter
  demo clock -e hhmm 1000
  demo battery -e level 100 -e plugged false
  demo network -e wifi show -e level 4 -e fully true -e mobile hide
  demo notifications -e visible false
  a install -r "$APK" >/dev/null
  a shell input keyevent HOME; sleep 3
}
demo() { a shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
contact() {
  local data=content://com.android.contacts/data id
  a shell content insert --uri content://com.android.contacts/raw_contacts --bind account_type:n: --bind account_name:n: >/dev/null
  id=$(a shell content query --uri content://com.android.contacts/raw_contacts --projection _id | tail -1 | sed 's/.*_id=//' | tr -d '\r')
  a shell "content insert --uri $data --bind raw_contact_id:i:$id --bind mimetype:s:vnd.android.cursor.item/name --bind data1:s:'$1'"
  a shell content insert --uri $data --bind raw_contact_id:i:$id --bind mimetype:s:vnd.android.cursor.item/phone_v2 --bind data1:s:$2 --bind data2:i:2
}

# ---------- record ----------
# One part per caption. screenrecord writes frames only when the screen changes, so the wall-clock
# length is kept and the join holds the last frame up to it.
N=0 REC=
rec() { N=$((N+1)); NAME=$(printf %02d $N); echo "$1" > "$S/$NAME.txt"; echo ${2:-1.8} > "$S/$NAME.hold"; echo "part $NAME: $1"
  a shell screenrecord --size 1080x2400 --bit-rate 8000000 /sdcard/pv_$NAME.mp4 & REC=$!; sleep 1; T0=$(ms); }
cut_() { python3 -c "print(($(ms)-$T0)/1000+0.5)" > "$S/$NAME.dur"
  a shell pkill -INT screenrecord; wait $REC; REC=; sleep 1; a pull /sdcard/pv_$NAME.mp4 "$S/$NAME.mp4" >/dev/null; a shell rm /sdcard/pv_$NAME.mp4; }
trap '[ -z "$REC" ] || a shell pkill -INT screenrecord; for k in $KEYBOARDS; do a shell pm enable $k >/dev/null; done' EXIT
see() { words | grep -qF "$1" || { echo "expected on screen: $1" >&2; words >&2; return 1; }; }
open_app() { a shell am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n $P/.MainActivity >/dev/null 2>&1; }

record() {
  # 1 welcome
  rec "Messages opened for the first time"
  sleep 1; open_app; sleep 4; see "Every SMS, in its place"; sleep 3; cut_
  rec "Setup begins. Nothing is asked for yet"
  t "Skip" "" 2; see "Done, continue"; cut_
  # 2 permissions, each in Android's own dialog: the button in the app, then the one in the dialog
  rec "Three permissions, each allowed in Android's own dialog"
  t "Done, continue" "" 3; see "Three permissions"
  for _ in 1 2 3; do t "Allow" "" 2; t "Allow" "" 2; done; see "Allowed"; cut_
  # 3 default SMS app, then Android's own dialog
  rec "Messages asks to be the SMS app"
  t "Continue" "" 4; see "Make Messages your SMS app"; cut_
  rec "Android's default SMS app dialog, accepted"
  t "Set as default" "" 3; see "default SMS app?"
  a shell input tap 540 1387; sleep 2    # the second "Messages" row is this app
  a shell input tap 833 1554; sleep 1; cut_
  rec "Terms and privacy policy, then in" 0.7
  sleep 2; t "I agree to the Terms" "" 0; t "I have read the Privacy" "" 0; t "I understand that bank" "" 1
  t "Agree and continue" "" 1; cut_
  # 4 existing messages
  rec "The messages already on the phone, sorted into categories"
  sleep 4; see "Your texts are sorted"; t "Close" "" 1; t "All, " "" 3; cut_
  # 5 app closed, a text arrives
  rec "Messages is closed. A new text arrives"
  a shell input keyevent HOME; sleep 1; a shell am kill $P; sleep 1
  a emu sms send $ASHA "Running ten minutes late. Order for me?" >/dev/null; sleep 3.5; cut_
  rec "Tapping the notification opens the chat"
  # From the shade: the pop-up is gone by now, and a tap there would hit the launcher.
  a shell cmd statusbar expand-notifications; sleep 2; t "Running ten" "" 3; see "Call"; cut_   # the chat header
  # 6 reply. The field is tapped by place (its hint changes); "Send" is the button once something is typed.
  rec "Reply from the chat. The bubble shows Sent"
  a shell input tap 450 2250; sleep 2; a shell input text "Yes%sof%scourse.%sSee%syou%ssoon."; sleep 1.5
  t "Send" "" 3; see "Sent"; cut_
  # 7 one-time code
  a shell input keyevent HOME; sleep 2
  rec "A one-time code arrives, with Copy code"
  sleep 0.5; a emu sms send VM-HDFCBK-T "482913 is your OTP to log in to HDFC Bank NetBanking. Valid for 10 mins." >/dev/null; sleep 3
  # Then the shade: screenrecord has stopped on a half-drawn pop-up.
  a shell cmd statusbar expand-notifications; sleep 2.5; cut_; a shell cmd statusbar collapse
  # 8 transactions and delivery
  sleep 5; open_app; sleep 3; for _ in 1 2; do words | grep -qF "New message" || { a shell input keyevent BACK; sleep 2; }; done   # keyboard, then chat
  see "New message"
  rec "Transactions. Sorted on the phone. No internet permission."
  sleep 0.5; t "Transactions" "" 4; cut_
  rec "Delivery. Sorted on the phone. No internet permission."
  a shell input swipe 700 320 400 320 400; sleep 1; t "Delivery" "" 4;   # out from under the category button
  see "Out for delivery"; cut_
  # 9 schedule
  a shell input swipe 200 320 900 320 200; sleep 1; a shell input swipe 200 320 900 320 200; sleep 1.5; t "All, " "" 2   # categories back to the start
  rec "Schedule a message: hold Send"
  t "Asha Rao" "" 2; a shell input tap 450 2250; sleep 1.5; a shell input text "Happy%sbirthday!"; sleep 1
  t "Send" long 3; see "Send later"; cut_
  rec "The message waits in the chat until its time"
  t "Schedule" "" 4; cut_
  # 10 another app becomes the default
  a shell input keyevent HOME; sleep 1
  rec "In Android settings, another app is made the SMS app"
  a shell am start -a android.settings.MANAGE_DEFAULT_APPS_SETTINGS >/dev/null; sleep 3; t "SMS app" "" 3
  a shell input tap 500 676; sleep 3; cut_   # the first row, Google Messages
  rec "Messages stops, and shows Set as default"
  open_app; sleep 5; see "no longer your SMS app"; cut_
}

# ---------- join ----------
# Static stretches are cut to each part's hold (rec's second argument, seconds), and each part gets its
# caption in a band above the screen, so it hides nothing.
captions() {
  cat > "$S/captions.swift" <<'SWIFT'
import AppKit
let a = CommandLine.arguments   // font, text file, png
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: a[1]) as CFURL, .process, nil)
let text = try! String(contentsOfFile: a[2], encoding: .utf8).trimmingCharacters(in: .newlines)
let img = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1080, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: img)
NSColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1080, height: 200).fill()
let base = NSFontDescriptor(fontAttributes: [.family: "Inter Variable"])
let font = NSFont(descriptor: base.addingAttributes([.variation: [2003265652: 600]]), size: 46)!
let p = NSMutableParagraphStyle(); p.alignment = .center
let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: p])
let h = s.boundingRect(with: NSSize(width: 980, height: 200), options: .usesLineFragmentOrigin).height
s.draw(with: NSRect(x: 50, y: (200 - h) / 2, width: 980, height: h), options: .usesLineFragmentOrigin)
try! img.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3]))
SWIFT
  swiftc -o "$S/captions" "$S/captions.swift"
}
join() {
  captions
  : > "$S/list.txt"
  local f n dur drop
  for f in "$S"/[0-9][0-9].mp4; do
    n=${f%.mp4}; dur=$(cat $n.dur); hold=$(cat $n.hold)
    "$S/captions" "$ROOT/assets/fonts/InterVariable.ttf" $n.txt $n.png
    ffmpeg -v error -y -i $f -vf "fps=30,tpad=stop_mode=clone:stop_duration=60,trim=duration=$dur" -c:v libx264 -crf 12 -preset fast -an $n.full.mp4
    # frames past HOLD seconds inside each static stretch are dropped
    drop=$(ffmpeg -hide_banner -i $n.full.mp4 -vf freezedetect=n=0.001:d=$hold -f null - 2>&1 | python3 -I -c '
import re, sys
hold, end = float(sys.argv[1]), float(sys.argv[2]); log = sys.stdin.read()
a = [float(x) for x in re.findall(r"freeze_start: ([\d.]+)", log)]
b = [float(x) for x in re.findall(r"freeze_end: ([\d.]+)", log)]
b += [end] * (len(a) - len(b))
print("+".join(f"between(t,{s+hold},{e-0.05})" for s, e in zip(a, b) if e - s > hold) or "0")' $hold $dur)
    ffmpeg -v error -y -i $n.full.mp4 -i $n.png -filter_complex \
      "[0:v]select='not($drop)',setpts=N/30/TB,pad=1080:2600:0:200[v];[v][1:v]overlay=0:0,format=yuv420p" \
      -r 30 -c:v libx264 -crf 23 -preset slow -an $n.cap.mp4
    echo "file '$n.cap.mp4'" >> "$S/list.txt"
  done
  mkdir -p "$(dirname "$OUT")"
  ffmpeg -v error -y -f concat -safe 0 -i "$S/list.txt" -c copy -movflags +faststart "$OUT"
  local t=0 d
  for f in "$S"/[0-9][0-9].cap.mp4; do
    d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 $f)
    printf '%6.1f  %s\n' $t "$(cat ${f%.cap.mp4}.txt)"; t=$(python3 -c "print($t+$d)")
  done
  ffprobe -v error -show_entries stream=codec_name,pix_fmt,width,height:format=duration,size -of default=nw=1 "$OUT"
}

# STEPS=join with the same WORKDIR rebuilds the file from parts already recorded.
for step in ${STEPS:-prepare record join}; do $step; done
