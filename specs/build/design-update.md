# Design update of 24 Dec 2026

Every change between the design the app was built from (exported 23 Dec 20:19) and the new one (24 Dec 14:07), found by comparing the two exports file by file. 32 new boards, 57 changed, each with its dark twin. `messages-tokens.css` and `app-icon/` are the same.
**Status:** `todo`, `built`, `checked` (seen beside its board, light and dark).

## Kept as the owner asked, where the board differs
| Board says | The app keeps | Why |
|---|---|---|
| Blurred fade beside the category button | A soft 16 dp fade | D45 |
| Eight categories | Nine, with Bills | D46 |
| Hint "Text message" | "Message" | D43 |
| Welcome tour only in Settings | Also behind the profile icon | Owner, 24 Dec 2026 |

## Everywhere
| # | Change | Boards | Status |
|---|---|---|---|
| 1 | "Category" in place of "chip" in all visible words | `SetChips`, `SetHome`, `Settings`, `ChipSheet` ("Edit categories"), `EmptyStates`, `HomeFirstCard`, `DeleteAsk`, `Analytics` ("By category"), `AddCondition` ("Sender's category is"), `SetOtp` ("Copy button on an OTP preview") | checked |
| 2 | "Blocked contacts" in place of "Blocked senders" | `BlockedContacts`, `SetBlocked`, `Settings`, `Spam` | checked |
| 3 | Overflow menus: one floating panel in groups, 3 dp gaps in surface-container-highest, corners 24 outside and 8 inside, icons in primary, dangerous rows last on a 10% error tint, scrim 36%, the button turns into a filled primary rounded square | `ChatMenu`, `HomeSelectMenu`, `ScheduledMenu`, `Motion` | checked |
| 4 | Menu motion: groups grow from 0.8 out of the button, 25 ms apart, springDefault; closing fades in 100 ms. Subtle: a 150 ms fade. Off: appears | `Motion` | checked |

## Chat
| # | Change | Boards | Status |
|---|---|---|---|
| 5 | Four round quick actions on top: Pin, Mute, Archive, Move to. One that is on is a filled primary rounded square, with Unpin or Unmute | `ChatMenu`, `ChatMenuOn` | checked |
| 6 | Order below: Search in chat, Starred in this chat, Media and links, Chat details; Add to contacts, Report a problem; Block, Delete chat | `ChatMenu` | checked |
| 7 | No microphone in the field; the round button is the microphone while the field is empty | `ChatEmptyField`, `Chat`, `ChatGroup`, `ChatSameSim`, `ChatScam`, `ComposeMms`, `ComposeTooBig`, `Dictating`, `LargeChat`, `PictureStates`, `SendDelay`, `SendStates` | built before (D43) |
| 8 | Microphone to Send: from 0.8 with a fade, 150 ms, primary-container to primary | `Motion` | checked |
| 9 | The count sits inside the field, bottom right: "131 left" and "2 SMS" in a pill, the plus on the same line | `ComposeCounter` | checked |
| 10 | "Draft saved, 6:36 PM" and Delete draft above the field | `DraftChat` | checked |

## Home and drafts
| # | Change | Boards | Status |
|---|---|---|---|
| 11 | A Draft tag with a pencil in the row | `HomeDraft`, `Home`, `HomeCompact`, `HomeNormal`, `HomeScrolled`, `HomeSelect`, `HomeSorting`, `HomeUndo`, `RowStates` | checked |
| 12 | A chat with a draft sits at the draft's time | `HomeDraft` | checked |
| 13 | Drafts page, its empty state, "New message, no chat yet" | `Drafts`, `DraftsEmpty` | checked |
| 14 | Mark as read: "All messages across all categories" | `MarkRead` | checked |

## New message
| # | Change | Boards | Status |
|---|---|---|---|
| 15 | Opens on favourites: a sideways strip of large pictures in different shapes | `NewMessage` | checked |
| 16 | A picked favourite turns into a primary rounded square with a tick, on springFast; the strip does not move | `NewMessagePicked`, `Motion` | checked |
| 17 | New group and all contacts below. Hint "Name or number", a keypad button in the field | `NewMessage`, `Recipients` | checked |

## Behind the profile icon
| # | Change | Boards | Status |
|---|---|---|---|
| 18 | A plain list that opens part way and scrolls up to the full screen, corners 28 to 0, then a close button | `ProfileSheet`, `ProfileSheetFull`, `Motion` | checked |
| 19 | Drafts, Scheduled and Starred as three tiles with counts | `ProfileSheet` | checked |
| 20 | New order: Archived, Spam, Blocked contacts, Recycle bin; Settings, Permissions, Analytics, Backup; Rate the app, Feedback, FAQ, About. Welcome tour is added by the owner | `ProfileSheetFull` | checked |
| 21 | Spam and Blocked contacts are two pages. Unblock on each row, "Block a contact or number" | `Spam`, `BlockedContacts` | checked |
| 22 | Rate the app | `RateSheet` | checked |
| 23 | Feedback, and the error for an empty message | `Feedback`, `FeedbackEmpty` | checked |
| 24 | Report a problem: a dropdown that opens a sheet, "Describe the issue" up to 500 characters, "Add masked message" | `Report`, `ReportPick` | checked |
| 25 | About ends with "More apps from me" as a normal row | `About` | checked |

## Backup
| # | Change | Boards | Status |
|---|---|---|---|
| 26 | Two entries, Export and Restore. Restore finds out which kind of file it is | `Backup` | checked |
| 27 | Export page: all messages with count and dates, then switches for OTP messages (off), pictures and files, settings, rules and blocks; then the password | `BackupExport`, `BackupPassword` | checked |
| 28 | "Restore running", "Restore finished", "Restored 9,980 of 10,000." | `BackupProgress`, `ImportDone` | checked |

## First run and Settings
| # | Change | Boards | Status |
|---|---|---|---|
| 29 | Welcome is a tour of seven animated pages, 8 seconds each in a loop, Skip on top, dots, Next, and Get started on the last. Reduced motion: the last frame | `Welcome` to `Welcome7` | checked |
| 30 | Skip goes to the first screen that can't be skipped | `Welcome` | checked |
| 31 | The tour again from Settings, Help, Welcome tour, with Close in place of Skip | `WelcomeReplay`, `Settings` | checked |
| 32 | The tour again from the profile sheet | owner | checked |
| 33 | Permissions at setup: "This data stays on your phone" | `SetupPermissions` | checked |
| 34 | Terms: two cards for the documents | `Terms` | checked |

## Other
| # | Change | Boards | Status |
|---|---|---|---|
| 35 | Play Store pictures: eight in light, eight in dark, the feature graphic and the icon, in `specs/playstore/pictures`. `Store7` still draws the old message box | `Store1Light` to `Store8Dark`, `StoreFeature`, `StoreIcon` | checked |

Changed in the export with nothing to see: `LinkConfirm`, `MessageInfo`, `ScamWhy`, `MessageMenu`, `MoveTo`, `ScheduleCustom`, `SchedulePast`, `ScheduleSheet`, `SimSheet`, `ScheduleDate` (attribute spelling only).

## Differences kept, with the reason
- The microphone at the end of `Store7` is on a store picture, not in the app.
- In light, red words in menus are one step darker than the board: on the red tint the board's red has a contrast of 4.2, and small text needs 4.5. In dark they are the board's red.
- Banks are circles, not squares (D52), and a chat's header floats (D54).
- "Your icon" has a grid of icons, not an emoji field (D55).
- The header is normal by default, and the tall one is One UI's height with the icon and name in its middle (D57). Floating header has a card with a moving picture for each choice (D59).
- "Category on app open", not "Category on opening" (D57).
- The dots of the tour can't be tapped: seven in a row are under 48 dp. Swiping and Next do the same.
- The report's preview also shows what was typed and the versions, because the line above it says "This is what gets sent".
- A draft's date is written as everywhere else in the app: "Thu", not "Thu 7 Jan".
- `ImportDone` has a "See details" button. The app has no details to show, so the button is left out.
- `Recipients` shows "Send as a group" with one person picked. The app shows it from two on.

## Found and fixed on the way
- Contact photos never showed, only initials: Flutter can't open Android's addresses for them (D51).
- The count of scheduled messages behind the profile icon was always 0.
- A sheet or menu left the strip behind the status bar bright. Pages now keep to below it themselves (`BelowStatusBar`), and what lies over them covers all.
- A button that left a row slid 18 dp down on its way out (`MsgReveal`).
- A person's colour under New message could differ from their colour in the chat list.
- The dark chat menu had Material's icons, wider letter spacing and a paler red than `ChatMenu`. Its icons are now the board's own, in `MsgIcons.ttf` (`tool/icons/build.py`).
- That font left out the margin on the left of each icon, so New message's stood 1 to 2 dp too far left.
- The band round a message opened from a search had no room around the bubble. It is now as on `ChatBalance`.
- Search showed the shop icon for every business, not that of the message's category.
