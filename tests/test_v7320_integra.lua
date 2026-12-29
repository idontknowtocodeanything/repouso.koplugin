-- 7.32 review: integra
local T = require("testlib")
local S = require("stubs") -- luacheck: ignore
T.suite("7.32: integra")
-- KOReader's ReaderUI:onClose runs updateLastBookTime() on hist[1] before
-- CloseDocument: an empty history while the newspaper is open crashes it.
do
    local Dashboard = require("main")
    local paper = "/mnt/us/koreader/.cache/jornal/jornal-2026-12-29.html"
    local RH = { hist = { { file = paper } } }
    local saved = package.loaded["readhistory"]
    package.loaded["readhistory"] = RH
    local reader = { ui = { document = { file = paper } } }
    Dashboard.hideJornal(reader)
    T.eq(#RH.hist, 1, "jornal é o único do histórico: fica enquanto está aberto")
    Dashboard.hideJornal(reader, true)
    T.eq(#RH.hist, 0, "fechado: sai do histórico")
    RH.hist = { { file = paper }, { file = "/mnt/us/livros/horta.epub" } }
    Dashboard.hideJornal(reader)
    T.eq(#RH.hist, 1, "com outro livro no histórico: o jornal sai já na abertura")
    T.eq(RH.hist[1].file, "/mnt/us/livros/horta.epub", "fica o livro")
    package.loaded["readhistory"] = saved
end

-- Closing the paper goes to the home the reader chose.
do
    local Dashboard = require("main")
    local UIManager = require("ui/uimanager")
    local paper = "/mnt/us/koreader/.cache/jornal/jornal-2026-12-29.html"
    local function close(start)
        local sent, scheduled = {}, nil
        local keep = { broadcast = UIManager.broadcastEvent, schedule = UIManager.scheduleIn,
            event = package.loaded["ui/event"], start = S.settings.start_with }
        package.loaded["ui/event"] = { new = function(_, name) return { name = name } end }
        UIManager.broadcastEvent = function(_, ev) sent[#sent + 1] = ev.name end
        UIManager.scheduleIn = function(_, _, fn) scheduled = scheduled or fn end
        package.loaded["engines/sui_screen_engine"] = {}
        package.loaded["lib/bookshelf_settings_store"] = {}
        S.settings.start_with = start
        Dashboard.hideJornal({ ui = { document = { file = paper } } }, true)
        scheduled()
        UIManager.broadcastEvent, UIManager.scheduleIn = keep.broadcast, keep.schedule
        package.loaded["engines/sui_screen_engine"] = nil
        package.loaded["lib/bookshelf_settings_store"] = nil
        package.loaded["ui/event"], S.settings.start_with = keep.event, keep.start
        return table.concat(sent, ",")
    end
    T.eq(close("bookshelf"), "BookshelfGoHome", "início no Bookshelf: volta para ele")
    T.eq(close("filemanager"), "SimpleUIGoHomescreen", "senão: a tela inicial do SimpleUI, como antes")
end
