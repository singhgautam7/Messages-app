# SMS test corpus

438 invented messages. No real message was read or copied; people, numbers, account endings and references are made up.
Real bank and agency names appear only as sender context for invented text.

`messages.json` came from the study's generator and is edited by hand since then: the 20 delivery messages have the category `delivery`.

| File | For | May be read by whoever writes the rules |
|---|---|---|
| `messages.json` | Building sorting and money | Yes |
| `sorting_design2.json` | Building sorting. The first held-back set, spent on 23 Dec 2026: recall was 69% for Transactions and 54% for Delivery | Yes |
| `sorting_design3.json` | Building sorting. Half of the second held-back set, opened on 23 Dec 2026 | Yes |
| `sorting_batch_a.json`, `sorting_batch_b.json` | Building sorting. Each is scored once before anybody reads it, so it shows whether the rules generalise | After its first score |
| `heldout_sorting.json` | Measuring sorting and money | **No.** Totals only, from `HeldoutSortingTest`. A message somebody has looked at moves to `messages.json` |
| `delivery_design.json` | Building the parcel matcher | Yes |
| `delivery_design2.json` | The first held-back set, spent on 23 Dec 2026: 64% of statuses and 77% of links right, 3 wrong merges | Yes |
| `delivery_batch_c.json` | Building the matcher. Scored once before anybody reads it | After its first score |
| `delivery_design3.json` | The second held-back set, spent on 24 Dec 2026: 86.4% of statuses and 91.9% of links right, 1 wrong merge. Read in two halves (even and odd scenarios) | Yes |
| `delivery_design4.json` | The first sealed set, spent on 24 Dec 2026: 92.8% of statuses and 97.4% of links right, no wrong merge. Read in two halves (even and odd scenarios) | Yes |
| `delivery_sealed.json` | Measuring the parcel matcher. The next one is not written yet; the test skips without it | **No** |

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
| delivery | the state of an order or parcel, from a business sender |
| others | bookings, travel, utility bills, recharges, service notices, merchant/biller receipts, scams |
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

## Bank messages
`money_design.json` (120, spent on 24 Dec 2026: first score status 71%, amount 88%, direction 89%, due day 33%, name 47%). `money_design2.json` (120, spent the same day, scores in decision D38). `money_design3.json` (120, spent on 24 Dec 2026, scores in D40). The next sealed file is `money_sealed.json`: whoever writes the money rules never opens it, `HeldoutMoneyTest` prints totals only.
