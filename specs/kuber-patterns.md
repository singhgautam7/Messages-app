# Kuber patterns for Messages

Code came from Trawl, which had already copied Kuber's widgets and motion and tested them (`../Trawl/specs/kuber-patterns.md` lists the origin of each file). What Trawl lacked was taken from Kuber directly. All of these folders are read-only.

| Here | From | Changed |
|---|---|---|
| `core/motion/**`, `core/theme/**`, `core/utils/**` | Trawl, from Kuber and Mull | Airmail added first and default. All of Kuber's families kept |
| `core/theme/msg_tokens.dart` | New values | Compared with `messages-tokens.css` by a test |
| `core/settings/**`, `features/settings/**` | Trawl | One table makes the pages, the search and Kotlin's defaults |
| `shared/widgets/**` | Trawl | Download and browser parts removed |
| `category_icon`, `person_avatar` | Kuber | Avatar colours are the five `av` pairs |
| `MsgExtendedFab` | Kuber `kuber_extended_fab` | Folds to its icon, does not hide. Left, centre or right. Collapse belongs to one screen |
| Header | Kuber `KuberHeaderPage` | Tall form, 184 to 74 dp, then the 56 dp pill |
| Button stack in sheets | Kuber `sheet_button_section` | The main button is the lowest one |
| Search query parsing, lock screen, feedback, permissions, about | Kuber | When their phases come |

## Rules taken from Kuber
- Theme settings are read before `runApp`, so the first frame has the right colours.
- Built `ThemeData` is cached and rebuilt only when a theme setting changes.
- Lists are lazy and keyed by id. Loops stop when a row is off screen or the app is hidden.
- Motion level is Auto, Expressive, Subtle or Off, and follows Android's "Remove animations".
- Bottom padding comes from the two helpers in `core/utils/breakpoints.dart`, which is the fix for three-button navigation.

## Not taken
- Kuber's SMS reader. It found 66% of the counted bank messages in our corpus, with 37 false ones among 291 (study `05` §10.4).
- Its backup: plain JSON, no version check.
- `flutter_local_notifications`: ours must work without Flutter running.
