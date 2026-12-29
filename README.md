<p align="center"><img src="docs/icon.svg" width="112" alt="Repouso icon: an e-reader with a moon on its screen"></p>
<h1 align="center">Repouso</h1>
<p align="center">Your day on the Kindle screen: agenda, weather, tasks, news and books,<br>while the device is locked or in a panel you open.</p>
<p align="center">A free plugin (add-on) for <a href="https://github.com/koreader/koreader">KOReader</a>, the reading app.</p>
<p align="center"><b>English</b> · <a href="README.pt.md">Português</a></p>
<p align="center"><a href="#will-it-work-on-my-device">Will it work for me?</a> · <a href="#install">Install</a> · <a href="#first-steps">First steps</a> · <a href="#update">Update</a> · <a href="#help">Help</a> · <a href="docs/manual.md">Manual</a></p>

## What it does

- **Sleep screen:** while the Kindle is locked, it shows the date, the weather, your agenda and the book you are reading. It stays still until you unlock.
- **Panel:** opens when you ask, with the tabs Today, Week, Tasks, Notes and News.

| Sleep screen | Panel | News |
|---|---|---|
| ![Locked Kindle: the date, 24 degrees, four tasks, two appointments and the covers of the current and next books](docs/en/sleep-covers.png) | ![Today page of the panel: clock, weather, tasks, agenda, two books and the tab bar below](docs/en/panel.png) | ![News tab: one headline with a summary on top and the others grouped by day](docs/en/news.png) |

*Screenshots use made-up data. "Repouso" is Portuguese for "rest".*

Everything is optional. You choose what to use:

- **Agenda:** Google Calendar and other calendars, holidays and reminders
- **Weather:** now, the next hours and the next days
- **Tasks:** from the Mindwtr or TaskNotes apps, also offline
- **Notes:** typed on the Kindle or coming from Obsidian; handwritten, with the [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) plugin
- **News:** from the sites you choose, kept for reading offline
- **Books:** current book, suggestions, goals and highlights
- **And more:** desk clock with Pomodoro (focus and break times), recipes sent from your phone, and games

The interface is in English, Portuguese and Spanish. Only the diagnostic report is just in Portuguese.

## Will it work on my device?

- **KOReader must already be installed**, in a recent version. On a Kindle, that first requires unlocking the system (a *jailbreak*): see the [KOReader installation guide for Kindle](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices).
- **It needs a touch screen.** Repouso is made and tuned for the Kindle Basic 3; other devices have not been tested.
- **Kindle with ads:** the ad appears instead of the sleep screen. The panel still works.

## Install

You need a computer and the USB cable.

1. Open the [downloads page](../../releases/latest) and download the file `repouso.koplugin-….zip`.
2. Unzip the file. The folder you get must be called `repouso.koplugin`.
3. Connect the Kindle to the computer and copy that folder into `koreader/plugins`.
4. Eject the Kindle safely, close KOReader and open it again.

The download may be older than the newest version: after installing, [check for updates](#update).

## First steps

1. In KOReader, tap the top of the screen to open the menu and go to **Tools › Repouso (dashboard) › Guided setup…**
2. Do only the steps you want: city for the weather, Google calendar and Mindwtr tasks.
3. Tap **Open the dashboard**; it is the panel. To see the sleep screen, lock the Kindle.

Then, inside the panel:

- **More › Templates** changes what the panel and the sleep screen show.
- **More › Panel settings** changes the open tab. In **Tabs**, you choose the order and can add Recipes, Games and Desk clock to the bar.
- **Handwritten notes:** install Ink Away. You write in its "Notas do Repouso" notebook, and the pages also appear in Repouso. Without Ink Away, a notice explains what is missing.

The **[manual](docs/manual.md)** explains each part: Google Calendar, Obsidian, news, recipes and the rest.

## Update

1. With Wi-Fi on, open **Repouso (dashboard) › Updates and help › Check for updates**.
2. When it finishes, restart KOReader.

Your settings, calendars and notes are not touched. If you do not like the result, **Go back to the previous version**, in the same place, undoes the change, offline. See [what changed in the latest versions](NOVIDADES.md).

## Help

| What happens | What to do |
|---|---|
| Something does not update | **Updates and help › Test setup** tells what failed and how to fix it |
| An ad appears instead of the sleep screen | it is a Kindle with ads; use the panel |
| You want only the panel | turn off **Use as sleep screen**, in **Sleep screen template** |
| KOReader does not open after an update | over the cable, delete `koreader/plugins/repouso.koplugin` and install again |

There are more fixes in [Troubleshooting, in the manual](docs/manual.md#16-troubleshooting).

**Still stuck?** [Report the problem here](../../issues) (you need a GitHub account), with the Repouso version, the device and what you did. If you can, attach the report from **Updates and help › Tests and diagnostics › Save report**. It has no passwords, but read it before attaching: the page is public.

## Works with

Only KOReader is required. The rest is optional: install just what you already use or want to use.

| Works with | What Repouso does |
|---|---|
| [KOReader](https://github.com/koreader/koreader) | **required**: Repouso runs inside it, draws the sleep screen, reads books, highlights and statistics |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | handwritten notes are written and kept there, in the "Notas do Repouso" notebook; Repouso shows them |
| [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin) | counts highlights due for review and opens Study |
| X-Ray ([1](https://github.com/ultimatejimmy/xray.koplugin), [2](https://github.com/0zd3m1r/koreader-xray-plugin)) and [Offline X-Ray](https://github.com/lambda3141/offlinexray.koplugin) | shows the chapter's characters, spoiler-free |
| [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) | adds quick actions, matches its reading streak |
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) | adds Repouso cards |
| [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) | opens its store from Games, shares its memory queue |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | shows a book's exported highlights (read-only) |
| [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) | uses its list of news sites (read-only) |
| [AI Assistant](https://github.com/omer-faruq/assistant.koplugin) | opens its recap |
| [Mindwtr](https://github.com/dongdongbh/Mindwtr) (WebDAV) | shows, adds, edits and completes tasks |
| [Obsidian](https://obsidian.md) (WebDAV) | syncs notes, keeps both copies on conflict |
| [TaskNotes](https://github.com/callumalpass/tasknotes) | shows, adds and completes tasks |
| CalDAV calendars and `.ics` files | shows events (read-only) |

**WebDAV** is a way to keep files online, offered by services such as Koofr and Nextcloud. **CalDAV** is the same for calendars, and **`.ics`** is a calendar file.

## Battery, privacy and security

- **Battery:** while locked, Repouso does not use the internet; it shows what it prepared before. Automatic downloads only happen with Wi-Fi already on.
- **Who it talks to:** only the services you set up, the sites linked from your news and recipes, and GitHub, for updates.
- **Passwords:** WebDAV passwords stay in KOReader's Cloud storage settings. One typed by hand for Mindwtr is kept on the device unprotected (plain text). Logs, reports and exported settings carry no passwords.
- **Exported settings:** the file may contain secret calendar addresses and the weather key. Do not share it.
- **Connections:** if a server's identity (its certificate) does not check out, Repouso asks before sending the password. Your answer holds only for that server and that certificate; if it changes, it asks again. In the background it neither sends nor asks. The password is never passed on to another server or to an unprotected connection (from HTTPS to HTTP).
- **From your phone** (recipes and calendar addresses): works only while the window with the code is open, on your own network, at a random address. The connection is not encrypted: use a Wi-Fi you trust.
- **Updates:** they come from this repository, all from one same version of the code, and each file is checked when GitHub provides its signature (Git hash).

## Credits and references

According to the notes in the source files, **no third-party code was copied**. The only outside works included are part of the icon set and a list of public certificates.

- **Art used:** [Solar Icons](https://icon-sets.iconify.design/solar/) by 480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), adjusted for e-ink. The other icons were drawn for Repouso.
- **Reserve public roots** (`exemplo/raizes-https.pem`): [certifi](https://github.com/certifi/python-certifi) 2026.10.18, Mozilla's certificate list, MPL 2.0, with the certificates unchanged.
- **Base:** [KOReader](https://github.com/koreader/koreader), and through it [LuaSec](https://github.com/lunarmodules/luasec) and [LuaSocket](https://github.com/lunarmodules/luasocket).
- **Ideas for the design:** [EinkDashboard](https://einkdashboard.com) (bands, clocks, calendar, Sudoku, Schulte Table), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) (windows, reading counts), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) by Emir Devlet Ertörer, MIT (notebook format, receiving by code).
- **Data:** [Open-Meteo](https://open-meteo.com) (CC BY 4.0) and [Pirate Weather](https://pirateweather.net).
- **Recipes:** [schema.org/Recipe](https://schema.org/Recipe), [recipe-scrapers](https://github.com/hhursev/recipe-scrapers), [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) and [Koofr](https://app.koofr.net/help/webdav).

The full list, with every project, author and license, is in [docs/credits.md](docs/credits.md).

## For developers

<details>
<summary>How the code works, tests and how to contribute</summary>

### How the code works

Plain Lua (LuaJIT) on top of KOReader's own APIs: widgets, gestures, network, SQLite statistics. There is nothing else to install and nothing to build.

| Path | What is there |
|---|---|
| `main.lua` | entry point: registers the menu, gestures and events |
| `carregar.lua` | finds the modules in `lib/` |
| `lib/` | all modules, named `repouso_*.lua` (groups below) |
| `bookshelf_modules/` | the cards Bookshelf loads |
| `icons/` | SVG icons |
| `exemplo/` | sample files and the reserve list of certificates |
| `tests/` | tests, run outside the device |

| Group in `lib/` | Main modules |
|---|---|
| Sleep screen | `lock` (takes over the screensaver, with a safe mode), `warm` (prepares it ahead), `autolock` (picks the template) |
| Drawing | `view` and `view_*` (one per part or template), `style` (sizes), `popup` |
| Panel | `screen`, `panels` and `panels_*` (one per window), `actions` |
| Data | `context` (gathers what each screen shows), `calendarstore`, `icsparser`, `caldav`, `weather`, `rss`, `mindwtr*`, `tasknotes` |
| Notes | `vault*` (Obsidian sync, search, links), `handnote*` (handwritten notes, from Ink Away) |
| Books | `bookadvisor`, `reading`, `extras` (statistics) |
| Network | `sync` (what to download and when), `bg` (separate process), `http`, `tls` |
| Extras | `stand*` (desk clock), `recipe*`, `game*`, `sudoku`, `schulte` |
| Upkeep | `store` (settings), `safe` (error protection), `diag`, `updater`, `i18n*` (translations) |

**How data flows**

```text
awake, Wi-Fi on          awake                     locking
download in a       →    save to the cache    →    draw only what
separate process         and prepare the           is already there
(the screen is free)     sleep screen
```

A failed download keeps the previous data. An error while drawing falls back to a simpler screen, so the device can always lock.

**Tests** run on a computer with LuaJIT and luafilesystem, using stand-ins for KOReader:

```sh
luajit tests/run_all.lua                # everything
luajit tests/run_all.lua test_ics       # one file
KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api
luajit tests/check_plugins.lua FOLDER [KOREADER]
```

The third line checks that the KOReader functions Repouso uses still exist in its source code. The fourth does the same for copies of the integrated plugins. GitHub Actions runs the tests on every push, in three time zones, and once a week against the latest stable KOReader.

The base texts of the screens in the code, and a few file names, are in Portuguese: the updater and existing installations rely on them.

### Contributing

Run the tests, keep each change small, and add nothing that uses the network while locked.

</details>

## License

[GNU AGPL v3.0](LICENSE) or later, the same family of license as KOReader. Two parts keep their own license: the Solar icons, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), and the certificate list `exemplo/raizes-https.pem`, [MPL 2.0](https://www.mozilla.org/MPL/2.0/).
