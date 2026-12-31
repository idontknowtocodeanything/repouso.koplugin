# What is new

This version and the ones it fixes. Earlier ones are in [Releases](https://github.com/idontknowtocodeanything/repouso.koplugin/releases).

## 7.34.2

Less battery:

- **Wi-Fi that Repouso turned on goes off by itself**, about 20 seconds after the last download or as soon as you lock the Kindle. The Wi-Fi you turned on stays as you left it.
- **The panel no longer redraws a screen that did not change:** Week, Tasks, Notes and News refresh only what moved.
- **Desk clock:** with the battery saver on and unplugged, the Kindle locks as usual.
- **The Battery window tells where it went:** panel open, locked and other use, since the last recharge, with the Wi-Fi and the light that are on now.
- **When the Kindle itself restarts**, the log says when and the Battery window counts it.

## 7.34.1

- **Handwritten notes are written only in [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin)**, in the "Notas do Repouso" notebook. **Handwritten note** starts a new sheet there, and tapping a note opens its own sheet. Without Ink Away, a notice says what to install.
- **Nothing you wrote is lost:** notes from older versions go to the notebook the first time you open it, and still appear in the Notes tab, on the cards and on the sleep screen.
- **A sheet deleted in Ink Away** also leaves Repouso's lists; its file stays on the Kindle.
- **Gone:** Repouso's own drawing screen, the pen on the desk clock and the handwriting button inside a typed note. Drawings already in a note still appear.
- **Fixed:** a new sheet in Ink Away could take the place of a note whose sheet had been deleted there.

## 7.34

- **New tabs, if you want them:** **Recipes**, **Games** and **Desk clock** can sit in the panel's bar. Turn them on in **More › Panel settings › Tabs**. What becomes a tab leaves the More window, and what you open from a tab returns to it.
- **More window:** the button of the last game is gone. Games live in **Games**, the last one first.
- **Agenda window:** no more **Tasks** button; tasks have their own tab.
- **Clearer names:** "Mark read", "‹ News", "‹ Templates" and "Reading this week" say what the buttons do. A tap outside closes the desk clock's menu.
- **Reading sleep screen:** a long chapter title wraps instead of being cut, and is no longer repeated beside the characters. Tomorrow's appointment can take two lines.
- **No spoilers in the characters:** whatever X-Ray's own setting, only who already appeared up to your page, and a description only when it comes from what you have read; otherwise, just the name. Going back in the book hides the list until it is redone.
- **Overnight:** agenda, weather, news, month and reading windows left open close when you wake the Kindle on a new day, so they no longer show yesterday as today.
- **Fixed:** a calendar cut off during the download no longer replaces the good one; due dates from another year show the year; the news card keeps its times current.

## 7.33.1

Fixes for the Bookshelf cards.

- **Mark as done** now reaches every task on the card: "12 more tasks ›" shows the next ones.
- **Agenda card:** it tells which day did not fit ("SUN 13 +1"). The one-row Repouso card and the pinned note say how much they leave out.
- **Start menu:** the cards are short, and every event, task and headline can be tapped. Set **Items** for a longer list.
- **Large letters:** no line is cut in half, the smallest cards never cut the number or the time, and Countdown has its own icon.

## 7.33

The Bookshelf cards. Coming from 7.31 or older, restart KOReader right after installing.

- **Tap an item to open it:** an event, a task or a headline opens itself when its row is tall enough for a finger. On the Repouso card, the weather and the AGENDA and TASKS titles open their own screens. The rest of the card follows **On tap**, as before.
- **Nothing hidden without a word:** the Repouso card says "TASKS +8" when no task fits, and the full-width strip shows agenda and tasks side by side.
- **Easier to read:** narrow cards use two lines before cutting a title, the smallest Agenda and Countdown cards show the start of the name, and overdue tasks are in bold.
- **Weather:** larger day icons, the chance of rain next to its day, and an empty card that no longer looks like a forecast.
- **Fixed:** the empty countdown card cut its own instructions (a tap now adds a date); replacing a card on the shelf from Repouso's menu kept showing the old one for a while.

## 7.32

**Restart KOReader right after installing this one.** From the next update on, waiting is safe: windows opened before the restart keep using the version in memory.

- **Event notes:** an appointment's window has a **Note** button. It opens the note for that date or creates one, offline, in your vault or in the local notes.
- **Simpler screens:** both templates, panel and sleep screen, are in **More › Templates**, with the one in use marked. Today says **Week ›** instead of a misleading count, and the weather no longer repeats itself. The panel clock settings and the morning summary are gone; a clock style you had already chosen stays.
- **Dark theme:** More, the guided setup and the other button boxes are dark too, and long button labels no longer disappear.
- **Clearer agenda:** a day in the middle of a trip no longer looks free: it names the event and opens it. **Days ahead** counts whole days. Cancelled dates and custom holidays are respected, and the Agenda window names repeating events that may be incomplete.
- **Sleep screen:** it no longer disappears when you lock again while it waits for a tap, and the Handwritten note template shows the note from the first lock. Without the Kindle framework, the lock service is checked again when the Kindle is slow to answer.
- **Diagnostics:** Repouso notices when the Kindle slept without telling KOReader, writes it in the log and checks the lock service. It also shows the last lock and the last wake.
- **Fixed:** closing the daily paper with no other book in the history closed KOReader; the highlight and the book of the day kept repeating; a task postponed without Wi-Fi lost its buttons the next day; some news showed the wrong time; recipe times such as "1 1/2 hours" were misread.
- **Checked with** Bookshelf 7.0.2 and SimpleUI 3.2.1.

## 7.31.3

- **Updates:** they still work when GitHub limits the requests from your network, a quota shared with your other plugins. If GitHub refuses anyway, the message says so and when to try again.

## 7.31.2

- **Games:** in More, the shortcut to the last game you opened no longer looks like a second Games button. A game plugin that calls itself only "Games" now shows its own name, there and in the list.

## 7.31.1

- **State holidays:** SC (Brazil) is now on the list, in Advanced › Calendar › State holidays: August 11, or the following Sunday when it falls on another day.
- **In English:** these notes and the code comments. The screens stay in the language you chose.
- **Larger download, just this once:** almost every file changed. The next updates go back to fetching only what is new.

## 7.31

- **Simpler:** the panel always has its tabs. Games keeps Sudoku, Schulte and the ones you already installed; with Storefront, a button opens its store. The Obsidian graph is gone, and Obsidian queries now show as one line in the note, without changing the file.
- **Handwritten notes:** one name on every screen, and no layers. Old notes open with all their strokes, including the ones that were hidden.
- **Easier to tap and read:** rows in Today and Tasks are taller, and **+ N events** takes you to the rest. Nothing is cut off with large text.
- **Calendar from your phone:** point the camera at the code on the screen, paste the secret address and tap **Add** on the Kindle.
- **Safer:** if a server's certificate does not check out, Repouso asks before sending the password. Exported settings no longer include a password that is part of a calendar address.
- **More stable:** a damaged file no longer closes the panel or its windows. If the Kindle cannot save, the previous version of your notes stays intact.
- **Right dates and tasks:** agenda and tasks get the day right when daylight saving time changes, and Mindwtr can now save to servers that used to refuse it.
- **First steps and languages:** the guided setup ends by opening the panel, and the whole menu is also available in English and Spanish.
