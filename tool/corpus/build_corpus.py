#!/usr/bin/env python3
"""Generates messages.json (invented SMS corpus). Every body is hand-written; see README.md for schema and rules.
Row = "kind|body|fields". Placeholders {d} {D} = message date, {due} {DUE} = date `due=N` days later.
Fields: a=amount b=balance e=ending i=a|c|w dir=d|c m=merchant(_=space) r=reference o=otp due=days p=pair/link id
        box=sent, cat=category override, bank=, n=note(_=space)"""
import json, random, re, collections, pathlib, sys
from datetime import datetime, timedelta, timezone
sys.dont_write_bytecode = True

NOW = datetime(2026, 12, 23, 20, 0)
OFF = {"IN": 330, "US": -300, "GB": 0, "AE": 240, "SG": 480, "DE": 60, "AU": 660}  # ponytail: no DST, one zone per country
CUR = {"IN": "INR", "US": "USD", "GB": "GBP", "AE": "AED", "SG": "SGD", "DE": "EUR", "AU": "AUD"}
from rows_common import GROUPS
import rows_money, rows_other, rows_chat  # noqa: F401 (registers rows)

MONEY = {"debit", "credit", "upi", "card_spend", "atm", "refund", "failed", "reversed", "upcoming_debit",
         "balance", "card_bill_debit", "card_bill_received", "own_transfer"}
COUNTED = {"debit", "credit", "upi", "card_spend", "atm", "refund", "reversed"}
CAT = {**{k: "transaction" for k in MONEY}, "otp": "otp", "promo": "promotional",
       "fake_transaction_promo": "promotional", "gov_notice": "government", "chat": "personal",
       **{k: "others" for k in "delivery booking travel bill_due recharge service scam_bank scam_tax scam_delivery scam_link".split()}}
DIR = {**{k: "debit" for k in "debit upi card_spend atm failed upcoming_debit card_bill_debit".split()},
       **{k: "credit" for k in "credit refund reversed card_bill_received".split()}}
INSTR = {"a": "account", "c": "card", "w": "wallet"}

def build():
    rng = random.Random(7)
    ago = lambda: timedelta(days=int(545 * rng.random() ** 2.2), minutes=rng.randrange(720))
    linked, out = {}, []
    for sender, rows, bank, cc, name, sim, thread in GROUPS:
        t0 = NOW - ago() if thread else None
        for row in rows:
            kind, body, fs = row.split("|")
            f = dict(x.split("=", 1) for x in fs.split())
            p = f.get("p")
            if p in linked:
                t = linked[p] = linked[p] + timedelta(minutes=1)
            elif thread:
                t = t0 = min(t0 + timedelta(minutes=rng.randrange(1, 45)), NOW)
            else:
                t = NOW - ago()
                if p: linked[p] = t
            due = t + timedelta(days=int(f["due"])) if "due" in f else None
            for k, v in (("{d}", f"{t:%d-%b-%y}"), ("{D}", f"{t:%d/%m/%y}"),
                         ("{due}", due and f"{due:%d-%b-%y}"), ("{DUE}", due and f"{due:%d/%m/%y}")):
                if k in body: body = body.replace(k, v)
            txt = lambda k: f[k].replace("_", " ") if k in f else None
            num = lambda k: float(f[k]) if k in f else None
            cat = f.get("cat", CAT[kind])
            sent = f.get("box") == "sent"
            second = bool(p and p[0] == "P" and any(m["pair_id"] == p for m in out))
            direction = {"d": "debit", "c": "credit"}[f["dir"]] if "dir" in f else DIR.get(kind)
            instr = INSTR[f["i"]] if "i" in f else ("account" if cat == "transaction" else None)
            m = dict(sender=sender, contact_name=name, box="sent" if sent else "inbox", body=body,
                     time=t.replace(second=rng.randrange(60), tzinfo=timezone(timedelta(minutes=OFF[cc]))).isoformat(),
                     sim=sim, country=cc, category=cat, kind=kind, scam=kind.startswith("scam_"),
                     counts_in_totals=cat == "transaction" and kind in COUNTED and not second
                     and not (kind == "reversed" and "failed" in body), pair_id=p,
                     fields=dict(amount=num("a"), currency=f.get("cur", CUR[cc]) if ("a" in f or "b" in f) else None,
                                 direction=direction, account_ending=f.get("e"), instrument=instr, merchant=txt("m"),
                                 bank=txt("bank") or bank, reference=f.get("r"), otp=f.get("o"),
                                 due_date=f"{due:%Y-%m-%d}" if due else None, balance=num("b")))
            if "n" in f: m["note"] = txt("n")
            out.append(m)
    # Nothing may be later than the seeding day's late morning, or it sorts above live test messages.
    cut = datetime.fromisoformat("2026-12-23T11:00:00+05:30")
    for m in out:
        t = datetime.fromisoformat(m["time"])
        if t > cut:
            m["time"] = (t - timedelta(days=1)).isoformat()
    out.sort(key=lambda m: datetime.fromisoformat(m["time"]))
    return [{"id": f"m{i:04d}", **m} for i, m in enumerate(out, 1)]

SAFE = re.compile(r"(^|\.)(example\.(com|org|net)|test|example|gov|gov\.(in|uk|sg))$")
DOMAIN = re.compile(r"(?<![@\w.-])(?:https?://)?((?:[a-z0-9-]+\.)+(?:com|org|net|in|co|io|ly|me|uk|sg|de|au|ae|app|info|xyz|link|gov|test|example))(?![\w-])", re.I)

def in_body(x, body):
    """amount/balance appears in body in Indian/US or German number format"""
    nums = re.findall(r"\d[\d.,]*", body)
    vals = {n.rstrip(".,").replace(",", "") for n in nums} | {n.rstrip(".,").replace(".", "").replace(",", ".") for n in nums}
    return any(re.fullmatch(r"\d+(\.\d+)?", v) and abs(float(v) - x) < .001 for v in vals)

def check(ms):
    assert len(ms) >= 400, len(ms)
    assert len({m["id"] for m in ms}) == len(ms)
    assert len({(m["sender"], m["body"], m["time"]) for m in ms}) == len(ms)
    cats = {m["category"] for m in ms}
    assert cats == set(CAT.values()), cats
    assert {m["kind"] for m in ms} == set(CAT), set(CAT) - {m["kind"] for m in ms}
    for m in ms:
        f, b = m["fields"], m["body"]
        for k in ("amount", "balance"):
            assert f[k] is None or in_body(f[k], b), (k, f[k], b)
        for k in ("otp", "reference", "account_ending"):
            assert f[k] is None or f[k] in b, (k, f[k], b)
        assert (m["category"] == "otp") <= bool(f["otp"]), b
        assert not (m["counts_in_totals"] and (m["scam"] or f["amount"] is None)), b
        assert not (m["category"] == "government" and m["sender"].startswith("+")), b
        if m["category"] == "government" and m["country"] == "IN": assert m["sender"].endswith("-G"), m["sender"]
        for d in DOMAIN.findall(b):
            assert SAFE.search(d.lower()), ("unreserved link", d, b)
        if m["sender"].startswith("+"):
            assert re.fullmatch(r"\+(9190000\d{5}|1555555 ?01\d\d|447700900\d{3}|97150000\d{4}|49151000\d{5})", m["sender"]), m["sender"]
    s = [m["sender"] for m in ms]
    for suf in "STPG": assert any(x.endswith("-" + suf) for x in s), suf
    assert "HDFCBK" in s and "57575" in s
    have = lambda **kw: [m for m in ms if all(m.get(k, m["fields"].get(k)) == v for k, v in kw.items())]
    for bank in ("HDFC Bank", "ICICI Bank", "SBI"):
        assert len({m["sender"] for m in have(bank=bank) if not m["scam"]}) >= 4, bank
        for ins in ("account", "card"): assert have(bank=bank, instrument=ins), (bank, ins)
    assert have(kind="card_bill_debit") and have(kind="card_bill_received")
    links = collections.defaultdict(list)
    for m in ms:
        if m["pair_id"]: links[m["pair_id"]].append(m)
    for p, g in links.items():
        assert len(g) == 2 and len({x["fields"]["amount"] for x in g}) == 1, p
        assert sum(x["counts_in_totals"] for x in g) == (p[0] == "P"), p
    assert {p[0] for p in links} == set("PXC")
    assert any(m["fields"]["amount"] for m in have(category="otp"))
    assert have(box="sent") and have(box="inbox", category="personal")
    assert any(m["category"] == "personal" and not m["contact_name"] for m in ms)
    assert any(len(m["body"]) > 320 for m in ms)
    for lo, hi in ((0x1F300, 0x1FAFF), (0x900, 0x97F), (0xB80, 0xBFF), (0xC80, 0xCFF), (0x980, 0x9FF)):
        assert any(lo <= ord(c) <= hi for m in ms for c in m["body"]), hex(lo)
    assert any("Theek hai" in m["body"] for m in ms)  # Hinglish
    assert len({m["country"] for m in ms} - {"IN"}) >= 5
    assert all("2025-06" <= m["time"][:7] and m["time"][:10] <= "2026-12-23" for m in ms)

if __name__ == "__main__":
    ms = build()
    check(ms)
    path = pathlib.Path(__file__).with_name("messages.json")
    path.write_text("[\n" + ",\n".join(json.dumps(m, ensure_ascii=False) for m in ms) + "\n]\n", encoding="utf-8")
    print("total", len(ms))
    for key in ("category", "kind", "country"):
        print(key, dict(collections.Counter(m[key] for m in ms).most_common()))
    print("counts_in_totals", sum(m["counts_in_totals"] for m in ms), "scam", sum(m["scam"] for m in ms),
          "recent_6m", sum(m["time"] >= "2026-06-23" for m in ms), "range", ms[0]["time"][:10], ms[-1]["time"][:10])
