# SMS test corpus

438 invented messages. No real message was read or copied; people, numbers, account endings and references are made up.
Real bank and agency names appear only as sender context for invented text.

Build: `python3 build_corpus.py` (stdlib only; fixed seed; runs assertions, writes `messages.json`, prints counts).
Bodies live in `rows_money.py`, `rows_other.py`, `rows_chat.py`; edit those, not the JSON. Ids follow time order, so adding rows renumbers them.

## Schema (one object per message)
`id, sender, contact_name, box (inbox|sent), body, time (ISO 8601 + offset), sim (1|2), country, category, kind, scam,
counts_in_totals, pair_id, fields{amount, currency, direction, account_ending, instrument, merchant, bank, reference,
otp, due_date, balance}, note?`

## Category rules
| category | what goes in |
|---|---|
| transaction | money movement or account state from a bank, card or wallet, incl. upcoming debits, balances, card statements |
| otp | any one-time code, even with an amount |
| promotional | offers, incl. fake "credited" offers |
| government | only official senders: India `-G` headers; `GOV.UK`, `gov.sg`, US short code `43210`. Never a mobile number |
| others | deliveries, bookings, travel, utility bills, recharges, service notices, merchant/biller receipts, scams |
| personal | saved contacts and unsaved numbers chatting |

`counts_in_totals` is true only for transaction debit, credit, upi, card_spend, atm, refund, reversed (except the reversal of a failed payment).
It is false for failed, upcoming, balance, statements, card bill payments, own transfers, the second alert of a pair, and every non-transaction.

`pair_id` prefixes: `P` two alerts for one payment (first counts), `X` both sides of an own-account transfer,
`C` card bill bank debit + card "payment received".

## Judgement calls (check against the spec)
- `reversed` counts, so it nets out an earlier counted debit. A reversal of a **failed** payment does not count: nothing was ever debited.
- Wallet top-up from a bank is `own_transfer`.
- A bank card statement is kind `bill_due`, category `transaction`.
- Times use one fixed UTC offset per country (no daylight saving).

## Counts
| category | n |
|---|---|
| transaction | 136 |
| personal | 122 |
| others | 95 |
| otp | 31 |
| promotional | 29 |
| government | 25 |

Countries: IN 383, US 18, GB 15, AE 7, DE 6, SG 5, AU 4. Counted in totals 93, scam 18.
