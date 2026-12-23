# Add to Kuber

What Kuber accepts today, and the smallest change that would let Messages also pass the date, account and reference. Kuber is a read-only folder here: nothing below has been made. Paths are inside `../Kuber - Expense Manager/kuber`.

## Today

Kuber's manifest takes `VIEW` on the whole `kuber` scheme. The route `/add-transaction` (`lib/core/router/app_router.dart`) reads:

```
kuber://app/add-transaction?type=expense&amount=2450.00&name=Blue%20Lotus%20Cafe
```

| Parameter | Value | Note |
|---|---|---|
| `type` | `expense` or `income` | `expense` when absent |
| `amount` | a plain number with a point | Ignored when not above zero. In the currency Kuber is set to, so Messages hides the button for other currencies (D6) |
| `name` | text, URL encoded | |

The route also reads `accountId`, `categoryId`, `sourceNoteId` and `reminderId`. Those are Kuber's own database ids, which another app cannot know.

Nothing is saved by the link: the user sees the form and taps save.

## The change

Three optional parameters. A Kuber without them ignores them, so Messages can send them at any time.

| Parameter | Value | Fills |
|---|---|---|
| `date` | the message time, milliseconds since 1970 | the date and time |
| `account` | the last digits from the bank SMS, such as `4821` | the account whose `last4Digits` ends the same way, only when exactly one does |
| `ref` | the bank's reference | the notes, as `Ref 401234567890` |

1. `app_router.dart`, the `/add-transaction` route: pass three more arguments.

```dart
initialDate: switch (int.tryParse(state.uri.queryParameters['date'] ?? '')) {
  final ms? when ms > 0 && ms < 4102444800000 => DateTime.fromMillisecondsSinceEpoch(ms),
  _ => null,
},
initialAccountDigits: state.uri.queryParameters['account'],
initialNote: state.uri.queryParameters['ref'],
```

2. `add_transaction_screen.dart`: the three fields on the widget, and in the `else` branch of `initState`:

```dart
_selectedDate = widget.initialDate ?? _selectedDate;
final note = widget.initialNote;
if (note != null && note.isNotEmpty) _notesController.text = 'Ref $note';
```

3. The account is matched where the account list is already loaded, once, and only while none is chosen, because on a cold start the list is not there yet in `initState`:

```dart
final digits = widget.initialAccountDigits;
if (!_isEditing && _selectedAccountId == null && digits != null && digits.length >= 3) {
  final matches = accounts.where((a) => a.last4Digits?.endsWith(digits) ?? false).toList();
  if (matches.length == 1) _selectedAccountId = matches.single.id;
}
```

Hidden accounts should be left out of `accounts`, as in the pickers.

## On the Messages side

Send `date`, `account` and `ref` only when the message gives them. Never send the message text. The sheet that confirms the link shows every value that is sent.
