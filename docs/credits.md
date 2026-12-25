# Credits

**English** · [Português](credits.pt.md)

[README](../README.md) · [Manual](manual.md)

Repouso uses ideas from these projects and talks to some of them. According to the notes in the source files, **no code was copied**. The only outside works included are the [Solar icons](#icons) and the [certificate list](#certificates). "What was used" means the idea, the format or the connection to the project, not its code.

## Base and design

| Project | What was used |
|---|---|
| [KOReader](https://github.com/koreader/koreader) | the reader everything runs in: screens, gestures, network and Cloud storage |
| [LuaSec](https://github.com/lunarmodules/luasec) and [LuaSocket](https://github.com/lunarmodules/luasocket) | HTTPS connections and certificates, through KOReader itself |
| [EinkDashboard](https://einkdashboard.com) | the band layout, the clock styles; the [desk clock](https://einkdashboard.com/templates/kindle-clock); the [month calendar](https://einkdashboard.com/templates/kindle-calendar) and the [countdown](https://einkdashboard.com/life-calendar); the [Sudoku](https://einkdashboard.com/games/sudoku) and the [Schulte Table](https://einkdashboard.com/games/schulte) |
| [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) | the window style, the quick actions, the "Want to read" list and the reading count |

## Integrations

| Project | What was used |
|---|---|
| [Bookshelf](https://github.com/AndyHazz/bookshelf.koplugin) (AndyHazz) | the module and style guide, for the cards |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) (Emir Devlet Ertörer, MIT license) | the toolbar layout, direct touch and zoom of handwritten notes; the notebook format, for syncing |
| [Mindwtr](https://github.com/dongdongbh/Mindwtr) | the task format, the rule for the Upcoming section and the idea of picking a task for the Pomodoro ([documentation](https://docs.mindwtr.app/use/pomodoro-focus)) |
| [Obsidian](https://obsidian.md) | daily notes, templates and links |
| [TaskNotes](https://github.com/callumalpass/tasknotes) | the task format and its settings |
| [Storefront](https://github.com/ultimatejimmy/storefront.koplugin) | its store, opened from Games; and the Memory Conductor queue, to download one at a time and give memory back |
| [RSS Reader](https://github.com/omer-faruq/rssreader.koplugin) | the feed list |
| [Tomedown](https://github.com/imanubdesigner/tomedown.koplugin) | the book note |
| [Page Scrubber](https://github.com/lautaroelkin/page_scrubber.koplugin) | the highlights to review |
| X-Ray ([ultimatejimmy](https://github.com/ultimatejimmy/xray.koplugin), [0zd3m1r](https://github.com/0zd3m1r/koreader-xray-plugin), [offline](https://github.com/lambda3141/offlinexray.koplugin)) | the chapter's characters |
| [AI Assistant](https://github.com/omer-faruq/assistant.koplugin) | the book recap |

## Ideas

| Project | What it inspired |
|---|---|
| [QuickRSS](https://github.com/qewer33/quickrss.koplugin) | news cleanup |
| [E-Ink Feeder](https://github.com/indicreader/feedreader.koplugin) and [Deckle](https://github.com/CasaVargas/deckle) | the Daily paper and the figures |
| [Fleeting Notes](https://github.com/monch1962/fleeting-notes.koplugin) | the automatic draft and the Markdown bar |
| [gitnotes](https://github.com/artengin/gitnotes.koplugin) and [markdownreader](https://github.com/denialbb/markdownreader.koplugin) | links, task boxes and headings in notes |
| [obsidian-sync](https://github.com/right9code/obsidian-sync.koplugin) and [RemoteLibrary](https://github.com/dani84bs/RemoteLibrary.koplugin) | the vault over WebDAV and the offline copy |
| [Quick Switcher++](https://github.com/darlal/obsidian-switcher-plus) and [Another Quick Switcher](https://github.com/tadashi-aikawa/obsidian-another-quick-switcher) | search, pinned and recent notes |
| [SuspendHack](https://github.com/shezik/SuspendHack) | keeping the sleep screen on a Kindle without the framework |
| [Customisable Sleep Screen](https://github.com/pxlflux/customisablesleepscreen.koplugin) | sharing the sleep screen |

## Recipes

| Project | What was used |
|---|---|
| [schema.org/Recipe](https://schema.org/Recipe) | how sites describe a recipe |
| [recipe-scrapers](https://github.com/hhursev/recipe-scrapers) | the idea of reading the recipe from the page |
| [HTTP Shortcuts](https://github.com/Waboodoo/HTTP-Shortcuts) and [Koofr](https://app.koofr.net/help/webdav) | sending from away from home |
| [Ink Away](https://github.com/EmirErtorer/ink-away.koplugin) | the idea of receiving over Wi-Fi with a code on screen |

## Data and formats

- **Weather:** [Open-Meteo](https://open-meteo.com) (CC BY 4.0) and [Pirate Weather](https://pirateweather.net).
- **Example WebDAV:** [Koofr](https://koofr.eu).
- **Dates:** [Howard Hinnant's algorithms](https://howardhinnant.github.io/date_algorithms.html).
- **Image sizes:** [PNG](https://www.w3.org/TR/png/), [JPEG](https://www.w3.org/Graphics/JPEG/itu-t81.pdf), [GIF](https://www.w3.org/Graphics/GIF/spec-gif89a.txt) and [WebP](https://developers.google.com/speed/webp/docs/riff_container).

## Icons

[Solar Icons](https://icon-sets.iconify.design/solar/), by 480 Design, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Adjusted for e-ink: black, with a thicker stroke. In `qa_leitura` and `qa_livro`, only the frame is from Solar.

Drawn for Repouso: `cadeado`, `hn_formas`, `pin`, `pin_on`, `tomate`, `nav_ajustes`, `nav_fechar`, `nav_mais`, `nav_notas`, `qa_relogio`, `repouso`, the game icons (`jogo_*`) and the repository icon (`docs/icon.svg`).

## Certificates

Reserve public roots (`exemplo/raizes-https.pem`): [certifi](https://github.com/certifi/python-certifi) 2026.10.18, Mozilla's certificate list, with the certificates unchanged. The file stays under the [MPL 2.0](https://www.mozilla.org/MPL/2.0/), apart from the plugin's license.
