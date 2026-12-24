#!/usr/bin/env python3
"""Writes invented messages as a file the app can import: Settings, Backup, Import.
For a phone with no texts or no SIM, where the seeder must not run. Times move so that the newest is now.

    tool/sms/make_import.py build/test-messages.xml
"""
import json, pathlib, sys, time
from datetime import datetime
from xml.sax.saxutils import quoteattr

CORPUS = pathlib.Path(__file__).parent.parent / 'corpus'
NOW = int(time.time() * 1000) - 5 * 60_000
ms = lambda s: int(datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp() * 1000)

rows = []
main = json.loads((CORPUS / 'messages.json').read_text())
shift = NOW - max(ms(m['time']) for m in main)
for m in main:
    rows.append((m['sender'], m['body'], ms(m['time']) + shift, m['box'], m.get('contact_name')))
# Parcels on their way, so that Delivery has cards.
for s in json.loads((CORPUS / 'delivery_design4.json').read_text())[:12]:
    shift = NOW - ms(s['now'])
    for m in s['messages']:
        rows.append((m['sender'], m['body'], ms(m['sent']) + shift, 'inbox', None))

rows.sort(key=lambda r: r[2])
assert rows and all(r[0] and r[2] <= NOW for r in rows)
unread = {r for r in rows if r[3] == 'inbox'} & set(rows[-25:])
out = ['<?xml version="1.0" encoding="UTF-8" standalone="yes"?>', f'<smses count="{len(rows)}">']
for r in rows:
    body = quoteattr(r[1], {'\n': '&#10;', '\r': '&#13;'})
    out.append(f'<sms protocol="0" address={quoteattr(r[0])} date="{r[2]}" type="{1 if r[3] == "inbox" else 2}" '
               f'body={body} read="{0 if r in unread else 1}" status="-1" date_sent="{r[2]}" sub_id="-1"/>')
pathlib.Path(sys.argv[1]).write_text('\n'.join(out + ['</smses>']) + '\n')
print(len(rows), 'invented messages')
