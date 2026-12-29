# Repouso manual

**English** · [Português](manual.pt.md)

[README](../README.md) · [Credits](credits.md)

1. [Getting started](#1-getting-started)
2. [Sleep screen and panel](#2-sleep-screen-and-panel)
3. [Appearance](#3-appearance)
4. [Agenda](#4-agenda)
5. [Weather](#5-weather)
6. [Tasks](#6-tasks)
7. [Notes](#7-notes)
8. [Handwritten note](#8-handwritten-note)
9. [News](#9-news)
10. [Books and reading](#10-books-and-reading)
11. [Bookshelf, SimpleUI and gestures](#11-bookshelf-simpleui-and-gestures)
12. [Desk clock](#12-desk-clock)
13. [Recipes](#13-recipes)
14. [Games](#14-games)
15. [Battery and network](#15-battery-and-network)
16. [Troubleshooting](#16-troubleshooting)
17. [For developers](#17-for-developers)

The menu is in **Tools › Repouso (dashboard)**. Paths in this manual start inside it. Screenshots use made-up data.

## 1. Getting started

**Install:** see the [README](../README.md#install). Then, in **Guided setup…**, do only the steps you need and finish with **Open the dashboard**.

**Update:** **Updates and help › Check for updates**. With Wi-Fi already on, there is also one notice a day. **Go back to the previous version** undoes the update, offline. Settings, calendars and notes are not touched.

| Menu item | What it has |
|---|---|
| Open the dashboard | the panel |
| Panel template · Sleep screen template | what each screen shows |
| Desk clock · Handwritten note | keep the time on screen; write with your finger |
| View now | the sleep screen without locking, the battery, the book note and data from your plugins |
| Update now | calendars, tasks, weather, news and vault, all at once |
| Battery saver | saver, travel mode, open panel and how often the clock changes |
| Advanced | calendar, tasks, weather, news, vault, books, screen and language |
| Updates and help | version, tests, diagnostics, export and import |

Coming from the old `dashboard.koplugin`: delete the old folder, install this one, and copy `calendarios.txt` and the `.ics` files from `koreader/dashboard/` to `koreader/repouso/`.

## 2. Sleep screen and panel

| | Sleep screen | Panel |
|---|---|---|
| Appears | by itself, when the Kindle locks | when you open it: menu, gesture or shortcut |
| Clock | stopped at the time it locked, because the Kindle is asleep | running |
| Tap | unlocks | opens the item you tapped |

To use only the panel, turn off **Use as sleep screen**, in **Sleep screen template**.

### Templates

<p>
<img src="en/sleep-covers.png" width="24%" alt="Day, with covers">
<img src="en/sleep-bands.png" width="24%" alt="Day, in bands">
<img src="en/sleep-book.png" width="24%" alt="Book">
<img src="en/sleep-event.png" width="24%" alt="Appointment">
</p>

**On the panel:** **Day** (in bands or with covers) or **Book**, in **More › Templates › Panel**.

**On the sleep screen**, in **Sleep screen template** (in the menu or in **More › Templates**):

| Row | What it does |
|---|---|
| **Automatic** | picks the most useful screen each time you lock; on by default |
| **Open book** | what it shows with a book open: details, only the cover, or the Day |
| **Day** | in bands or with covers, and which parts appear |
| **Always the same** | one fixed template: Day, Book, Cover only, Highlight, Handwritten note or Calendar |

**Automatic** shows the first one that applies:

1. an appointment in progress or starting within 3 hours;
2. the open book;
3. the **Day**. From 20:00 on, with nothing left today, **Tomorrow** comes first.

The choice is made when you lock and only changes at the next lock. **Tests and diagnostics › View diagnostics** says which one it was and why. If you were using a template that left the list, it stays until you pick another.

### Using the panel

<p>
<img src="en/panel.png" width="32%" alt="Light panel">
<img src="en/panel-dark.png" width="32%" alt="Dark panel">
<img src="en/more.png" width="32%" alt="More window">
</p>

- **Tabs:** tap, or swipe sideways. **More › Panel settings › Tabs** changes the order and adds **Recipes**, **Games** and **Desk clock** as tabs; the panel always opens on Today.
- **Tap:** an appointment, the weather, a task or a book opens its details. The clock and the date open the month. **N more ›** shows what did not fit, and **Week ›** or **+ N today ›** opens the Week. There, a day with nothing but a trip under way names it and opens it.
- **Long press:** on a book, details; on the clock, light or dark; anywhere else, updates everything.
- **More:** desk clock, recipes, games, the templates and the settings of the current tab. What you turned into a tab leaves this window.
- **Update:** tap "updated 21:10" at the top, or **Update now**, in **More** and in the menu. "Updated 7 h ago" means there was no Wi-Fi.
- **Back:** ‹ returns to the list you came from; × or a tap outside closes the window.

## 3. Appearance

- **Theme** (**Advanced › Screen and font**): light, dark, KOReader's night mode, sunset or fixed hours.
- **Font** (**Advanced › Screen and font**): serif or KOReader's own, in three sizes.
- **On wake** (**Advanced › Screen and font**): keeps the sleep screen for a few seconds, so you can tap an item.
- **Countdown** (**Advanced › Calendar**): up to 8 dates, written day/month. `30/12/2026 Trip` counts once; `25/12 Christmas`, every year.
- **Highlight of the day** (**Advanced › Books and reading**): which books it comes from.
- **Language** (**Advanced › Language / Idioma**): Portuguese, English or Spanish.

## 4. Agenda

<p><img src="en/week.png" width="32%" alt="Week tab"></p>

### Adding calendars

| Source | How |
|---|---|
| File | copy the `.ics` files to `koreader/repouso/` ([example](../exemplo/exemplo.ics)) |
| Address | **Advanced › Calendar › Calendars by address › Add address…** |
| Several addresses | `koreader/repouso/calendarios.txt`, one per line ([example](../exemplo/calendarios.txt)) |
| CalDAV with a password | add the server to KOReader's **Cloud storage** (WebDAV), then add `caldav https://…` |

**Google Calendar:** on a computer, **Settings › your calendar › Integrate calendar › Secret address in iCal format**. Treat that address like a password: anyone who has it can see your calendar.

**From your phone:** in the address window, tap **From phone ›**, point the camera at the code, paste the address on the page and send it. Then tap **Add** on the Kindle. The connection is not encrypted, so use a Wi-Fi you trust. The list shows only the name and the server.

To name a calendar, write `Work | https://…`.

### Choosing what appears

- **Note**, in an appointment's window, opens its note or creates one named after the date and the title (`2026-12-11 Planning meeting.md`), in the open section of Notes. Each date of a repeating event has its own; if the title or the date changes, the button creates another note.
- If a repeating event has a rule Repouso does not fully understand, the Agenda window says which one may be incomplete.
- **Advanced › Calendar:** days ahead (today plus that many whole days), reminder, automatic refresh, which calendars appear and when, **Hide events by word**, and Brazilian state holidays.
- **Your own holidays:** in `koreader/repouso/feriados.txt` ([example](../exemplo/feriados.txt)).
- **More › Panel settings**, on the Week page: national holidays (Brazil), the calendar and location of each event, tasks with due dates.

Recurring events, time zones and edited occurrences are understood. Repetition by hour or week number (`BYHOUR`, `BYWEEKNO`) shows only the first date.

## 5. Weather

<p><img src="en/weather.png" width="32%" alt="Weather window"></p>

- **City:** in **Advanced › Weather › City**.
- **Source:** [Open-Meteo](https://open-meteo.com), no key needed, or [Pirate Weather](https://pirateweather.net), with a free key. If Pirate Weather fails, Open-Meteo is used.
- **Full forecast:** tap the weather on the panel.
- **Heat and cold warning:** at the limits you choose. The UV index appears when it is 8 or more.

## 6. Tasks

<p><img src="en/tasks.png" width="32%" alt="Tasks tab"></p>

The tab uses **Mindwtr** or **TaskNotes**. Choose in **More › Panel settings**, with the tab open. The choice applies everywhere in Repouso.

### Mindwtr

1. In Mindwtr, turn on WebDAV sync, without encryption.
2. In KOReader, add the same server to **Cloud storage**.
3. In Repouso, in **Advanced › Tasks (Mindwtr)**, choose the server and the Mindwtr folder.

You can create tasks, mark them **Done ✓**, postpone them to **Tomorrow**, check list items and **Edit** the name, due date, start and description. **Undo** stays on screen for 20 seconds; only then is the change sent. Without Wi-Fi, it waits in a queue.

If the task changed on another device before sending, Mindwtr's version wins, and what you wrote on the Kindle is kept in the local note **Mindwtr edits**.

### TaskNotes

Reads the tasks from the copy of your vault on the Kindle ([Notes](#7-notes)), using TaskNotes' own settings. You can create, complete and undo. Recurring tasks are completed in Obsidian.

## 7. Notes

<p><img src="en/notes.png" width="32%" alt="Notes tab"></p>

The tab has two sections: **Local**, only on the Kindle and with nothing to set up, and **Obsidian**, the copy of your vault.

### Connecting the Obsidian vault

1. In KOReader, add the WebDAV server (Koofr, Nextcloud…) to **Cloud storage**. For Koofr, the address is `https://app.koofr.net/dav/Koofr`, with an app password.
2. In Repouso, in **Advanced › Obsidian vault › WebDAV server**, choose the vault folder or a single note. **Sync now** makes the first copy.

Without a server, choose the **Folder on the Kindle** and copy the vault by cable or Syncthing. To use only local notes, turn off **Obsidian integration**.

### How it syncs

- Both ways, in the background and only with Wi-Fi already on. **Sync ›** does it right away.
- If a note changed on both sides, both are kept: the Kindle's becomes `note (Kindle).md`.
- A note left empty on the Kindle is not uploaded: the server's comes back. To remove a note from both sides, use **Delete**.
- `.md` notes up to 2 MB are included. Images, `.base` files and hidden folders are not, and stay untouched on the server.

### Reading and writing

- **+ Note:** the first line is the title. The draft is saved as you type; the note is created when you tap **Save**.
- **Today's note:** created if missing. In Obsidian, it uses the folder, name and template of your Daily notes.
- **All ›** and **Vault ›:** every note, with search by name and, if nothing is found, in the text. The vault also has folders, tags, pinned and recent notes.
- **While reading:** a tap turns the page, a long press edits or selects text, ○ checks a task, and the pin puts the note at the top of the list.
- **Note** appends to the end of the text. **More… › Rename** also fixes the `[[ ]]` links in other notes.
- **Text and drawing in the same note:** **Handwritten note** opens the page with the text on top and space for the pen below. If the text grows, the drawing moves down with it. With an Obsidian server, the drawing's image is uploaded to the vault's `Repouso` folder, one way only.
- **Links:** the notes this one points to and the ones that point to it. **+ Link** adds one.
- **Queries (Dataview and Bases):** they become the line "Obsidian query: open it on your computer". The note keeps its text.

## 8. Handwritten note

<p><img src="en/notebook.png" width="32%" alt="Handwritten note with a drawing"></p>

Write and draw with your finger. Open it with **Handwritten note**, in the Notes tab or in the menu, or with the pen on the desk clock. Each one is a note and appears in the tab's list.

- **Toolbar:** tap a tool to use it, and again for its settings.
- **Pen:** pen, pencil or marker, in three sizes. **Smooth shaky lines** steadies the stroke; **Hold to straighten** makes the line straight when you pause at the end.
- **Eraser:** the whole stroke or just the area. **Clear the page** can be undone; **File › Delete this page** cannot.
- **Undo:** with the button or a two-finger tap.
- **Zoom:** with the magnifier or by spreading two fingers, up to 400%.
- **Pages:** in a note's pages, ‹ and › turn the page and **+** adds one.
- **Resting hand:** a still palm is ignored.

Pages are saved automatically in `koreader/repouso/maos`.

### With Ink Away

With [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) installed, handwritten notes are also kept in one of its notebooks, in the "Repouso" folder of its library.

- Closing the note on one side updates the other. **Sync with Ink Away now** does it right away.
- If the same page changed on both sides, both versions are kept. Deleting on one side does not delete on the other.
- Text, images and fills stay in Ink Away only.

To use only Repouso's own, turn off **Use Ink Away, if installed**.

## 9. News

<p><img src="en/news.png" width="32%" alt="News tab"></p>

Headlines come from the [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) plugin's list or, without it, from `koreader/repouso/feeds.txt` ([example](../exemplo/feeds.txt)). In **Groups**, choose the feeds: only the checked ones are downloaded. **Add address ›** adds a new one.

- **Read:** a tap opens the full text, which is kept for reading offline. **More… › View figures** downloads the images.
- **Select text:** long press and drag. The menu copies, translates or looks up the dictionary.
- **Daily paper:** gathers the news into one file and opens it in the reader, outside your history and statistics.
- **Save:** writes Markdown to `Para ler depois` ("read later"), in the synced vault; without one, to `koreader/repouso/salvas`.
- **Automatic cleanup:** in **More › Panel settings**, with the tab open. The 3 newest of each feed and the saved ones always stay.

## 10. Books and reading

- **Reading now:** cover, progress and time left (an estimate). A long press opens the details and, if installed, **X-Ray**, **Study** (Page Scrubber) and **Annotations** (Ink Away).
- **Up next:** SimpleUI's "Want to read" list or a KOReader collection, then suggestions: next in the series, same author, new books. **Not today** and **Never** dismiss a suggestion.
- **Goals:** daily and yearly, in **Advanced › Books and reading**.
- **Reading this week:** tap the statistics. Needs KOReader's Statistics plugin.
- **From other plugins:** chapter characters (X-Ray), book note (Tomedown), highlights to review (Page Scrubber) and recap (AI Assistant). Repouso only reads their data.

## 11. Bookshelf, SimpleUI and gestures

Repouso does not change the files or screens of Bookshelf and SimpleUI.

| Bookshelf card | Shows |
|---|---|
| Repouso | the day, weather, agenda and tasks |
| Agenda | the next days |
| Tasks · Weather · News | each subject on its own |
| Countdown | how many days are left |
| Handwritten note | the newest page |
| Pinned note | the pinned note's text, all of it or only what is left to do |
| Shortcuts | panel, note, new task, desk clock and others |

- **Adding:** in Bookshelf's module list, Repouso group, or in **Advanced › Repouso cards in Bookshelf**.
- **Tap:** an event, a task or a headline opens itself, if its row is tall enough for a finger; on the Repouso card, the weather and the AGENDA and TASKS titles open their own screens. The rest of the card follows **On tap**.
- **"TASKS +8":** there are 8 tasks and none fit.
- **"Agenda SUN 13 +1":** one event on Sunday did not fit. **"LATER +4":** four, on more than one day. A **"+9"** after the date counts what was left out.
- **Bookshelf's start menu:** the cards show up to 3 items; for more, set **Items** in the card's settings.
- **Empty countdown:** a tap adds the first date.
- **Adjusting:** in Bookshelf, press and hold the card and open its module settings.
- **Empty space or extra pages when you change the zoom:** turn on **Fill the width in Bookshelf**, in the same card list.
- **SimpleUI's quick actions** and **KOReader gestures:** Repouso's actions (panel, agenda, new task, notes, desk clock…) are in the list for you to choose.

## 12. Desk clock

<p><img src="en/desk-clock.png" width="100%" alt="Desk clock, Pomodoro, a task and the weather in landscape"></p>

It is in **More › Desk clock**. The Kindle does not sleep while it is open, so keep it plugged in. Below 15% battery, it locks again.

| ≡ button | Options |
|---|---|
| Style | Classic or Flip |
| Position | One line, Stacked or Rotate |
| What appears | Time only, the next Appointment or the Day band |
| Theme | Light, Dark or **Night ›**, with hours and light level |

- **Night:** the light turns on at the hours and level you choose, and the clock moves every 5 minutes. When you leave, the light goes back to what it was.
- **Pomodoro** (the tomato): 25 minutes of focus, 5 of break and, after four rounds, 15. Pick one of today's tasks or **Timer only**. The screen flashes at the end of each stage. The break starts by itself; the next focus waits for **Start**. **Stop the timer** pauses the count.
- **Handwritten note** (the pen): a page to write on, with the time on top.

## 13. Recipes

<p>
<img src="en/recipe.png" width="32%" alt="One recipe step, with the timer running">
<img src="en/tabs.png" width="32%" alt="Recipes tab, with the three optional tabs on">
</p>

They are in **More › Recipes ›**, or in their own tab, and open offline. There is room for 30, in `koreader/repouso/receitas`.

### Receiving from your phone

1. On the Kindle, tap **Receive ›**. A code appears on the screen.
2. Point your phone's camera at it, on the same Wi-Fi.
3. On the page that opens, paste the recipe's link or text and tap **Send**.

If the page does not open, check whether the phone is on mobile data, a VPN or a guest network. If a site does not allow the download, paste the text. The connection is not encrypted, so use a Wi-Fi you trust. The address is random each time and only works while the window is open; the window closes by itself after 10 minutes without use, when you lock, or if Wi-Fi drops.

### Away from home, through Koofr (optional)

1. With a Koofr account in KOReader's Cloud storage, tap **Sync ›**. Repouso creates the **Receitas** folder there.
2. Put a `.txt` or `.md` file in it with the link or the recipe. On Android, [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) can do it from the share menu: a **PUT** to `https://app.koofr.net/dav/Koofr/Receitas/{time}.txt`, with the text in the body and an **app password**, never your main one.
3. The Kindle downloads the recipe at the next update, saves it, and only then deletes the file from Koofr.

### Cooking

- **Cook ›** shows one step at a time, in large type. **Next ›** or the right half moves on; **‹** or the left half goes back. **Rotate** turns the screen.
- **Ingredients** opens the list and returns to the same step; tap one to check it off.
- **Time 30 min** appears when the step mentions a time, up to 3 hours. At the end, the screen flashes and shows a notice: the Kindle has no sound.
- **The screen stays on** with the recipe open and may sleep after half an hour without a tap.
- **When you lock**, the sleep screen shows the recipe or, if it does not fit, the current step and the next ones. The timer's notice only appears when you wake the Kindle.

## 14. Games

In **More › Games ›**, or in their own tab: Sudoku, Schulte Table and the games installed as KOReader plugins.

**Show in the list ›** picks which ones appear. With [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) installed, **More games in Storefront ›** opens its store.

## 15. Battery and network

- While locked, Repouso does not use the network: it shows what it prepared with the Kindle awake.
- Automatic downloads wait for Wi-Fi that is already on. Repouso only turns Wi-Fi on when you ask.
- On a bad network, the wait between attempts grows up to 2 hours.

| Option | What it does |
|---|---|
| **Battery saver** | clock every 5 minutes and nothing downloaded by itself; turns on by itself below 20% |
| **Travel mode** | no weather and no automatic downloads |
| **Open panel** | whether the Kindle locks with the panel in front |
| Screen cleaning | follows the refresh rate in KOReader's **E-ink settings** |
| **View now › Battery** | how many days are left and how much the panel used |

## 16. Troubleshooting

| What happens | What to do |
|---|---|
| Something does not update | **Updates and help › Test setup** says what failed and how to fix it |
| The sleep screen does not appear, or locking is slow | **Tests and diagnostics › View diagnostics**, right after waking. If **Sono sem aviso** is above 0, the Kindle slept without telling KOReader: restart KOReader and send the report |
| An ad appears instead | it is a Kindle with ads; the panel still works |
| The screen lost its covers and icons | safe mode turned on after a failure; turn it off in **Tests and diagnostics › Sleep screen safe mode**, which only appears while it is on |
| KOReader closes by itself | turn off **Use as sleep screen**; if it continues, the cause is something else |
| The time or day is wrong | set the Kindle's clock and time zone |
| Books without covers | open the folder once in KOReader's mosaic mode |
| Mindwtr cannot be read | turn off encryption in its sync settings |
| Characters do not appear, or only their names | analyze the book first, in X-Ray. A description shows only when it surely comes from pages you have read, so there are no spoilers; in X-Ray's full book mode, only names |
| Cards missing in Bookshelf | **Test setup** notices the missing files and offers **Reinstall** |
| KOReader does not open after an update | by cable, delete `koreader/plugins/repouso.koplugin` and copy the new version's folder |

**HTTPS certificates:** if a server's certificate does not check out, Repouso asks before sending the password: **Don't send** or **Trust this server**. The answer holds for that server and that certificate; if it changes, it asks again. In the background it neither sends nor asks. "Expired" or "not yet valid": check the Kindle's date.

**Asking for help:** **Tests and diagnostics › Save report** writes `koreader/repouso/repouso-relatorio.txt`, without passwords or secret addresses. If KOReader closed by itself, also attach `koreader/crash.log`, after reading it.

**Changing Kindles:** **Export settings and notes** and **Import settings** use `repouso-config.lua`. Do not share that file: it may contain calendar addresses and the weather key (passwords are not included). Local notes and handwritten pages go to `repouso-notas-YYYY-MM-DD.zip`; to restore them, copy the `notas` and `maos` folders from the zip to `koreader/repouso`.

**Known limit:** CalDAV has only been tested with simulated responses.

## 17. For developers

The code layout and the tests are in the [README](../README.md#how-the-code-works). Settings are in `koreader/settings/repouso.lua`; calendars, local notes and caches, in `koreader/repouso/`.

Other plugins can use:

```lua
local R = require("pluginshare").repouso
R.show()             -- opens the panel
R.build("standby")   -- the sleep screen, as a widget
R.getEvents()        -- events
R.getWeather()       -- cached forecast
R.getSuggestions()   -- suggested books
```
