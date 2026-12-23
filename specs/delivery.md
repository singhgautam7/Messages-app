# Deliveries

From section 7 of the kickoff prompt. Pure Kotlin in `android/engine`, package `com.grs.sms.delivery`. Screens: handoff D1 to D12.

## What qualifies
Decided by sorting rule 10, or by the user's "Move to". Besides that:
- **A mobile number never creates or updates a card**, even when the user moves its message to Delivery (D24).
- Suffix `P` never qualifies. Travel and hotel bookings stay in Others.
- A delivery code stays in OTP. If it matches an open card by ID, or by shop with one candidate, the card shows the code until it closes.
- A refund text stays in Transactions. If its order ID matches a return card, the card becomes Refunded (D25).

## Keys
Tracking ID: after AWB, tracking, shipment, consignment, waybill, or inside a tracking link. Order ID: after order, order ID, order no. Also item, shop, courier, expected date, amount to pay in cash.
Compared in upper case without spaces and hyphens. Links are text and are never opened.

## Which parcel
First match wins. "Live" means open, or with a message in the last 45 days.

| # | Test | Result | `linked_by` |
|---|---|---|---|
| 1 | Same tracking ID, live | Same parcel, any sender | `tracking` |
| 2 | Same order ID and shop | Same order. A different tracking ID on each side makes two parcels of it | `order` |
| 3 | One message has both IDs | Joins them. Cards holding one of each become one | `both` |
| 4 | No shared ID, the courier's text names the shop or the other way round, exactly one open parcel of that shop has no tracking ID, within 10 days | Linked, shown as "Linked automatically", with Separate | `named` |
| 5 | No ID, same sender, exactly one open parcel fits: item agrees or is missing, and the status could follow | Attached | `sender` |
| 6 | More than one could fit | New card, and "Same parcel?" | `none` |
| 7 | Otherwise | New card | `none` |

**Safety, above every row**
- Two different tracking IDs are never merged by a rule or suggested. Only the user can.
- An ID of digits only and under 10 characters matches only within the same shop or courier.
- An ID seen after 45 quiet days is a new parcel. A return may point to an order from the last 120 days, and makes its own card linked to it.
- The user's Separate and Same as are stored in `parcel_override` and win over every row, for later messages and when sorting again.
- The same message twice, or the same status from two senders, is one step that lists both messages.

Rule 3 can meet rule "never merge": if the two cards hold different tracking IDs, they stay two parcels of one order.

## Status
Ordered 1, Packed 2, Shipped 3, In transit 4, Out for delivery 5, Ready for pickup 5, Delivered 6. Aside: Delayed, Delivery failed, Held. Ends: Cancelled, Returning, Returned. Return card: Pickup scheduled, Picked up, Refunded.
- The newest message by **sent** time decides. Within 30 minutes the further step wins.
- Delivery failed can go back to Out for delivery. After Delivered, only a return changes it.
- Not Delivered: "could not be delivered", "will be delivered", "delivered by 8 PM", "not delivered?".
- Expected dates count from the message's sent time.
- The time shown is always that of the message the status came from.

## Closing
- Delivered, Cancelled and Returned close by themselves, at once or at the end of the day (setting), with Undo.
- The user can mark a card at any time. Later texts join its history quietly. Only Delivery failed, Held or a return reopens it, with the reason shown.
- "Did this arrive?": 2 days after the expected date, or after 7 quiet days without one. Not yet: again after 3 days. After 21 quiet days: history, "No final SMS".
- Food and quick orders close 4 hours after their last text and are never asked about.
- First import: cards only from the last 30 days. Older parcels go to history, without questions or notifications.

## Same answer in any order
Cards are a function of the messages (sorted by sent time) and the overrides. Adding a message re-runs the group it touches: every parcel that shares a key, shop or sender within the time limits. So a late text, an import and a re-sort all end in the same cards. A property test shuffles arrival order and compares.

## Measuring
- `tool/corpus/delivery_design.json`: what the matcher is built against.
- `tool/corpus/delivery_heldout.json`: written by somebody who has not seen the matcher or the design set. (The first one, 30% of the scenarios split by a script, showed 64% of statuses right against 98% on the design set, and joined the design set.) The agent that writes the matcher must not open it. Only the scorer prints totals from it, never the misses.

| Gate, held-back | Limit |
|---|---|
| Two different parcels merged | 0 |
| Cards from a mobile number or an offer | 0 |
| Status right, of messages | 95% |
| Linking right, of messages that belong together | 90% |
| The chip itself | Recall 90%, precision 95% |
