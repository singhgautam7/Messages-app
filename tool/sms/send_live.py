"""Deliver inbox corpus messages to an EMULATOR as SMS-DELIVER PDUs (3GPP TS 23.040) via `adb emu sms pdu`.
`send_live.py --selftest` checks the encoder."""
import argparse, json, os, random, subprocess, sys, time

# GSM 7-bit default alphabet (index = code; \x1b is the escape to the extension table)
GSM = ("@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞ\x1bÆæßÉ !\"#¤%&'()*+,-./0123456789:;<=>?"
       "¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà")
EXT = {"\f": 10, "^": 20, "{": 40, "}": 41, "\\": 47, "[": 60, "~": 61, "]": 62, "|": 64, "€": 101}


def septets(ch):
    """Septet codes of one character, or None if it needs UCS-2."""
    if ch in EXT:
        return [27, EXT[ch]]
    return [GSM.index(ch)] if ch in GSM and ch != "\x1b" else None


def pack(codes, fill=0):
    value = sum(c << (fill + 7 * i) for i, c in enumerate(codes))
    return value.to_bytes((fill + 7 * len(codes) + 7) // 8, "little")


def address(sender):
    digits = sender.removeprefix("+")
    if digits.isdigit():
        swapped = digits + "F" * (len(digits) % 2)
        swapped = "".join(swapped[i + 1] + swapped[i] for i in range(0, len(swapped), 2))
        return bytes([len(digits), 0x91 if sender.startswith("+") else 0x81]) + bytes.fromhex(swapped)
    codes = [septets(c) for c in sender]
    if None in codes or sum(map(len, codes)) > 11:
        raise ValueError(f"alphanumeric sender must be at most 11 GSM characters: {sender!r}")
    flat = sum(codes, [])
    return bytes([(7 * len(flat) + 3) // 4, 0xD0]) + pack(flat)


def split(units, single, multi):
    """units: one list of code units per character, so escapes and surrogate pairs are never cut."""
    if sum(map(len, units)) <= single:
        return [sum(units, [])]
    parts = [[]]
    for u in units:
        if len(parts[-1]) + len(u) > multi:
            parts.append([])
        parts[-1] += u
    return parts


def pdus(sender, body, ref=None, when=None):
    gsm = [septets(c) for c in body]
    ucs = None in gsm
    if ucs:
        raw = [c.encode("utf-16-be") for c in body]
        parts = split([[r[i:i + 2] for i in range(0, len(r), 2)] for r in raw], 70, 67)
    else:
        parts = split(gsm, 160, 153)
    ref = random.randrange(256) if ref is None else ref
    t = time.localtime(when)
    quarters = abs(t.tm_gmtoff) // 900
    stamp = [t.tm_year % 100, t.tm_mon, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec, quarters]
    scts = bytearray((v % 10) << 4 | v // 10 for v in stamp)
    if t.tm_gmtoff < 0:
        scts[6] |= 0x08
    out = []
    for seq, part in enumerate(parts, 1):
        udh = bytes([5, 0, 3, ref, len(parts), seq]) if len(parts) > 1 else b""
        if ucs:
            data = udh + b"".join(part)
            length = len(data)
        else:
            fill = 1 if udh else 0  # 6 header octets + 1 fill bit = 7 septets
            data = udh + pack(part, fill)
            length = len(part) + (7 if udh else 0)
        pdu = (bytes([0, 0x44 if udh else 0x04]) + address(sender) + bytes([0, 8 if ucs else 0])
               + bytes(scts) + bytes([length]) + data)
        out.append(pdu.hex().upper())
    return out


def selftest():
    assert pack([septets(c)[0] for c in "hellohello"]).hex().upper() == "E8329BFD4697D9EC37"
    assert address("+919800000001").hex().upper() == "0C91198900000010"
    a = address("VM-HDFCBK-S")
    assert a[0] == 20 and a[1] == 0xD0 and len(a) == 12
    assert len(pdus("A", "x" * 160)) == 1 and len(pdus("A", "x" * 161)) == 2
    assert len(pdus("A", "क" * 70)) == 1 and len(pdus("A", "क" * 71)) == 2
    assert len(split([septets(c) for c in "x" * 152 + "€" + "x" * 10], 160, 153)[0]) == 152
    print("selftest ok")


def main():
    p = argparse.ArgumentParser(prog="send_live.sh")
    p.add_argument("-s", dest="serial", default=os.environ.get("ANDROID_SERIAL", ""))
    p.add_argument("--limit", type=int)
    p.add_argument("--category")
    p.add_argument("--delay", type=float, default=1.0)
    p.add_argument("--selftest", action="store_true")
    a = p.parse_args()
    if a.selftest:
        return selftest()
    if not a.serial.startswith("emulator-"):
        sys.exit(f"refusing: give -s emulator-NNNN (got {a.serial!r})")
    sdk = os.environ.get("ANDROID_HOME", os.path.expanduser("~/Library/Android/sdk"))
    adb = [sdk + "/platform-tools/adb", "-s", a.serial]

    def run(*cmd):
        return subprocess.run(adb + list(cmd), capture_output=True, text=True, check=True).stdout

    if "1" not in run("shell", "getprop ro.kernel.qemu; getprop ro.boot.qemu"):
        sys.exit(f"refusing: {a.serial} is not an emulator")
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.environ.get("CORPUS", here + "/../corpus/messages.json"), encoding="utf-8") as f:
        rows = [m for m in json.load(f)
                if m["box"] == "inbox" and (not a.category or m["category"].lower() == a.category.lower())]
    rows = rows[:a.limit]
    # Android 16 images answer OK to `sms pdu` but deliver nothing; plain `sms send` works (drops emoji).
    plain = int(run("shell", "getprop ro.build.version.sdk")) >= 36
    sent = skipped = 0
    for i, m in enumerate(rows):
        try:
            parts = [] if plain else pdus(m["sender"], m["body"])
        except ValueError as e:
            print(f"skip id={m['id']}: {e}", file=sys.stderr)
            skipped += 1
            continue
        if plain:
            body = m["body"].replace("\\", "\\\\").replace("\n", "\\n")  # console escapes
            reply = run("emu", "sms", "send", m["sender"], body)
            if "KO" in reply:
                sys.exit(f"console rejected id={m['id']}: {reply.strip()}")
        for pdu in parts:
            reply = run("emu", "sms", "pdu", pdu)
            if "KO" in reply:
                sys.exit(f"console rejected id={m['id']}: {reply.strip()}")
        sent += 1
        if i < len(rows) - 1:
            time.sleep(a.delay)
    print(f"sent {sent} messages, skipped {skipped}")


if __name__ == "__main__":
    main()
