<p align="center"><img src="docs/icon.svg" width="112" alt="Repouso icon: an e-reader with a moon on its screen"></p>
<h1 align="center">Repouso</h1>
<p align="center">A sleep screen and daily panel for <a href="https://github.com/koreader/koreader">KOReader</a>, made for e-ink.</p>
<p align="center"><b>English</b> · <a href="README.pt.md">Português</a></p>

| Sleep screen | Panel | News |
|---|---|---|
| ![Date, weather, tasks, agenda and book covers](docs/en/sleep-covers.png) | ![Clock, weather, agenda, books and the tabs below](docs/en/panel.png) | ![Headlines grouped by day](docs/en/news.png) |

*Screenshots use made-up data. "Repouso" is Portuguese for "rest".*

## What it does

- **Locked**, the Kindle shows the date, weather, agenda and current book on a still screen.
- **When you ask**, the panel opens with the tabs Today, Week, Tasks, Notes and News.

What you can put on them:

- **Agenda:** `.ics` and CalDAV calendars, holidays, reminders
- **Weather:** now, the next hours and the next days
- **Tasks:** from Mindwtr or TaskNotes, also offline
- **Notes:** typed and handwritten, on the Kindle or in your Obsidian vault
- **News:** your feeds, kept for reading offline
- **Books:** current book, suggestions, goals and highlights
- **More:** desk clock with Pomodoro, recipes sent from your phone, games; each can also be a tab

Everything is optional. The interface is in English, Portuguese and Spanish; only the text of the diagnostic report is still in Portuguese.

## Install

**You need** a recent KOReader on a touch device. Repouso is made and tuned for the Kindle Basic 3 (600×800); other devices have not been tested. On Kindles with ads, the system shows the ad instead of the sleep screen; the panel still works.

1. Download `repouso.koplugin-X.Y.zip` from [Releases](../../releases/latest) and unzip it. (Or use **Code › Download ZIP** and rename the folder.) The folder must be called `repouso.koplugin`.
2. Copy it to `koreader/plugins/` on the device.
3. Restart KOReader.

### First setup

1. Open **Tools › Repouso (dashboard) › Guided setup…**
2. Do only the steps you need: city, calendar, tasks, notes.
3. Tap **Open the dashboard**. The sleep screen appears the next time you lock.

### Update

**Repouso › Updates and help › Check for updates**. It downloads only what changed and keeps the previous version, so you can go back. Your data is not touched. Changes in each version are in [Releases](../../releases).

Everything else is in the **[manual](docs/manual.md)**.

## Integrations

| Works with | What Repouso does | |
|---|---|---|
| [KOReader](https://github.com/koreader/koreader) | runs inside it, draws the sleep screen, reads books, highlights and statistics | required |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | keeps handwritten notes in one shared notebook | optional |
| [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin) | counts highlights due for review and opens Study | optional |
| X-Ray ([1](https://github.com/ultimatejimmy/xray.koplugin), [2](https://github.com/0zd3m1r/koreader-xray-plugin)) and [Offline X-Ray](https://github.com/lambda3141/offlinexray.koplugin) | shows the chapter's characters, spoiler-free | optional |
| [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) | adds quick actions, matches its reading streak | optional |
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) | adds Repouso cards | optional |
| [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) | opens its store from Games, shares its memory queue | optional |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | shows a book's exported highlights (read-only) | optional |
| [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) | uses its feed list (read-only) | optional |
| [AI Assistant](https://github.com/omer-faruq/assistant.koplugin) | opens its recap | optional |
| [Mindwtr](https://github.com/dongdongbh/Mindwtr) (WebDAV) | shows, adds, edits and completes tasks | optional |
| [Obsidian](https://obsidian.md) (WebDAV) | syncs notes, keeps both copies on conflict | optional |
| [TaskNotes](https://github.com/callumalpass/tasknotes) | shows, adds and completes tasks | optional |
| CalDAV and `.ics` | shows events (read-only) | optional |

## Battery, privacy and security

- **Battery:** while locked, Repouso does not use the network. The screen is drawn once, from what was prepared while the device was awake. Automatic downloads only happen with Wi-Fi already on.
- **Who it talks to:** only the services you set up, the sites linked from your feeds and recipes, and GitHub, for updates.
- **Passwords:** WebDAV passwords stay in KOReader's Cloud storage settings. One typed by hand for Mindwtr is saved as plain text on the device. Logs, reports and exported settings leave them out.
- **Connections:** a redirect never carries a password to another server, nor from HTTPS to HTTP. If a server's certificate does not check out, Repouso asks before sending the password. Your answer holds for that server and that certificate; if it changes, it asks again. In the background it neither sends nor asks.
- **Updates:** they come from this repository, all from a single commit, each file checked against its Git hash when GitHub provides it.
- **From your phone** (recipes and calendar addresses): runs only while the window with the code is open, on the private network, at a random address. It is plain HTTP, so use a Wi-Fi you trust.

The exported settings file may contain secret calendar addresses and the weather key: do not share it.

## How the code works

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
| Notes | `vault*` (Obsidian sync, search, links), `handnote*` (handwriting) |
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

## Credits and references

According to the notes in the source files, **no third-party code was copied**. The only outside works included are part of the icon set and a list of public certificates.

- **Art used:** [Solar Icons](https://icon-sets.iconify.design/solar/) by 480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), adjusted for e-ink. The other icons were drawn for Repouso.
- **Reserve public roots** (`exemplo/raizes-https.pem`): [certifi](https://github.com/certifi/python-certifi) 2026.10.18, Mozilla's certificate list, MPL 2.0, with the certificates unchanged.
- **Base:** [KOReader](https://github.com/koreader/koreader), and through it [LuaSec](https://github.com/lunarmodules/luasec) and [LuaSocket](https://github.com/lunarmodules/luasocket).
- **Ideas for the design:** [EinkDashboard](https://einkdashboard.com) (bands, clocks, calendar, Sudoku, Schulte Table), [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) (windows, reading counts), [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) by Emir Devlet Ertörer, MIT (toolbar, direct touch, zoom, receiving by code).
- **Data:** [Open-Meteo](https://open-meteo.com) (CC BY 4.0) and [Pirate Weather](https://pirateweather.net).
- **Recipes:** [schema.org/Recipe](https://schema.org/Recipe), [recipe-scrapers](https://github.com/hhursev/recipe-scrapers), [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) and [Koofr](https://app.koofr.net/help/webdav).

The full list, with every project, author and license, is in [docs/credits.md](docs/credits.md).

## Contributing

Found a problem? Open an [issue](../../issues) with the version, the device and what you did.
**Tests and diagnostics › Save report** writes a file without passwords; read it before attaching.
For code, run the tests, keep each change small, and add nothing that uses the network while locked.

## License

[GNU AGPL v3.0](LICENSE) or later, the same family of license as KOReader. Two parts keep their own license: the Solar icons, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), and the certificate list `exemplo/raizes-https.pem`, [MPL 2.0](https://www.mozilla.org/MPL/2.0/).
