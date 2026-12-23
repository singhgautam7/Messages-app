# Drives the app on an emulator by the words on screen. In a bash script: SER=emulator-5572; . tool/emulator/lib.sh
# t "Label" [long] [wait] taps, words prints the screen, shot NAME saves S/s_NAME.png, crashes prints ours only.
case $SER in emulator-*) ;; *) echo refuse; exit 1;; esac
S=${S:-$(mktemp -d)}; P=com.grs.sms
a(){ ~/Library/Android/sdk/platform-tools/adb -s $SER "$@"; }
dump(){ a shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; a exec-out cat /sdcard/u.xml > $S/u.xml; }
# tap the first node whose text or description contains $1; $2 = long for a long press
t(){ dump; read x y < <(python3 -I - "$S/u.xml" "$1" <<'PY'
import re,sys,html
s=open(sys.argv[1],encoding='utf8',errors='ignore').read(); w=sys.argv[2].lower(); best=None
for n in re.findall(r'<node [^>]*>',s):
    tx=' '.join(html.unescape(x) for x in re.findall(r'(?:text|content-desc|hint)="([^"]*)"',n)).lower()
    if w in tx:
        b=[int(v) for v in re.findall(r'\d+',re.search(r'bounds="([^"]*)"',n)[1])]; ar=(b[2]-b[0])*(b[3]-b[1])*(1 if tx.strip()==w else 10**7)
        if ar>0 and (best is None or ar<best[0]): best=(ar,(b[0]+b[2])//2,(b[1]+b[3])//2)
print(*(best[1:] if best else ('','')))
PY
); [ -z "$x" ] && { echo "NOT FOUND: $1"; return 1; }; if [ "$2" = long ]; then a shell input swipe $x $y $x $y 700; else a shell input tap $x $y; fi; sleep ${3:-1.5}; }
shot(){ a exec-out screencap -p > $S/s_$1.png; }
words(){ dump; python3 -I - "$S/u.xml" <<'PY'
import re,sys,html
s=open(sys.argv[1],encoding='utf8',errors='ignore').read()
print(' | '.join(html.unescape(v).replace('\n',' / ')[:70] for v in re.findall(r'(?:text|content-desc)="([^"]+)"',s))[:1500])
PY
}
crashes(){ a logcat -d -b crash | grep -A12 "com.grs.sms" | head -20; a logcat -d | grep -E "E flutter|E AndroidRuntime" | cut -c1-200 | head -8; }
pid(){ a shell pidof $P | tr -d '\r'; }
ms(){ python3 -c 'import time;print(int(time.time()*1000))'; }
