--[[--
7.6.1: convivência com o Bookshelf (github.com/AndyHazz/bookshelf.koplugin).

O Bookshelf procura a pasta `bookshelf_modules/` em todo plugin instalado e
mostra cada arquivo dela como um cartão (micro-módulo) na tela inicial, no
menu Iniciar ou numa prateleira. O Repouso traz o cartão "Repouso" (o dia, o
clima, os próximos compromissos e as tarefas) e, desde a 7.12, um para cada
assunto: veja repouso_cards.lua (o desenho) e repouso_cards_data.lua.

Este arquivo junta os dados do cartão só do que já está guardado (calendário,
tarefas e clima baixados antes): nada de rede. O Bookshelf desenha o cartão
várias vezes seguidas para achar o tamanho; o resumo fica na memória por um
minuto, para não ler os arquivos a cada vez.
]]
local Bookshelf = { KEY = "repouso_today", MAX = 10 }

--- O Bookshelf está carregado?
function Bookshelf.present()
    return package.loaded["lib/bookshelf_settings_store"] ~= nil or package.loaded["lib/bookshelf_module_kit"] ~= nil
end

--- Volta à tela inicial do Bookshelf (como o SimpleUIGoHomescreen do SimpleUI).
function Bookshelf.goHome()
    if not Bookshelf.present() then return false end
    local UIManager = require("ui/uimanager")
    return pcall(function() UIManager:broadcastEvent(require("ui/event"):new("BookshelfGoHome")) end)
end

local function kit()
    local ok, Kit = pcall(require, "lib/bookshelf_module_kit")
    if ok and type(Kit) == "table" and type(Kit.setOnHomeShelf) == "function" then return Kit end
    return nil
end

--- O cartão "Repouso" está na prateleira inicial do Bookshelf?
function Bookshelf.onHomeShelf(key)
    local Kit = kit()
    if not Kit then return false end
    local ok, on = pcall(Kit.onHomeShelf, key or Bookshelf.KEY)
    return ok and on == true
end

--- Põe ou tira o cartão da prateleira inicial (só quando você escolhe no menu).
--- 7.7: devolve true, ou false e o motivo ("old": o Bookshelf não tem essa
--- função; "refused": ele não achou o cartão ou uma prateleira de livros;
--- "error": deu erro, com a mensagem).
function Bookshelf.setOnHomeShelf(on, key)
    local okk, K = pcall(require, "lib/bookshelf_module_kit")
    if not okk or type(K) ~= "table" then return false, "absent" end
    if type(K.setOnHomeShelf) ~= "function" then return false, "old" end
    local ok, res = pcall(K.setOnHomeShelf, key or Bookshelf.KEY, on and true or false)
    if not ok then return false, "error", tostring(res) end
    if res == false then return false, "refused" end
    return true
end

--- 7.7: o aviso para cada motivo de não ter dado certo.
Bookshelf.WHY = {
    absent = "O Bookshelf não está carregado agora. Abra o Bookshelf uma vez e tente de novo.",
    old = "Esta versão do Bookshelf não deixa outro plugin pôr cartões na prateleira. Atualize o Bookshelf, ou ponha "
        .. "o cartão à mão: no Bookshelf, toque e segure uma prateleira › Módulos › Adicionar › Repouso.",
    refused = "O Bookshelf não achou onde pôr o cartão: ele vai na primeira prateleira de livros (não numa "
        .. "prateleira de prateleiras nem numa escondida), e os módulos do Bookshelf precisam estar ligados. Também "
        .. "dá para pôr à mão: no Bookshelf, toque e segure uma prateleira › Módulos › Adicionar › Repouso.",
    error = "O Bookshelf deu erro ao pôr o cartão. O erro ficou no Diagnóstico.",
}

local memo = { key = nil, data = nil }

--- Resumo do dia para o cartão: { date, weather, events = { {time, title} },
--- tasks = { título... }, task_count }. `plugin`: a instância do Repouso.
function Bookshelf.summary(plugin, now)
    now = now or os.time()
    local key = math.floor(now / 60) .. ":" .. tostring(plugin and plugin.settings_rev or "")
    if memo.key == key and memo.data then return memo.data end
    -- 7.8: com o Kindle bloqueando, só o que já estava na memória (nada de disco)
    local okS, Safe = pcall(require, "repouso_safe")
    if okS and Safe and Safe.locking and memo.data then return memo.data end
    local out = { events = {}, tasks = {}, task_count = 0 }
    local okv, View = pcall(require, "repouso_view")
    if okv and View and View.formatLongDate then
        local okd, d = pcall(View.formatLongDate, now)
        if okd then out.date = d end
    end
    local dir = plugin and plugin.icsDir and plugin:icsDir()
    if not dir then memo.key, memo.data = key, out; return out end
    -- clima já baixado
    pcall(function()
        if plugin:sectionEnabled("weather") == false then return end
        local Weather = require("repouso_weather")
        local w = Weather.load(dir)
        local cur = w and w.current
        if cur and cur.temp then
            out.temp = string.format("%d°", math.floor(cur.temp + 0.5))
            out.desc = Weather.describe(cur.code)
            out.short = Weather.describe(cur.code, true)
            out.icon = Weather.icon(cur.code, Weather.isNight(w, now))
        end
    end)
    -- compromissos de hoje e amanhã ainda por vir
    pcall(function()
        local urls, labels = plugin:calendarUrls()
        local evs = require("repouso_calendarstore").upcoming(dir, urls, 1, now, labels) or {}
        evs = plugin:filterCalendars(plugin:dropSyncedEvents(evs), now)
        local total = 0
        for _, e in ipairs(evs) do
            if e.start and (e.finish or e.start) >= now then total = total + 1 end
        end
        out.events.total = total -- 7.8: para o "+N"
        for _, e in ipairs(evs) do
            if #out.events >= Bookshelf.MAX then break end
            if e.start and (e.finish or e.start) >= now then
                local day = os.date("%Y%m%d", e.start) == os.date("%Y%m%d", now) and "" or "Amanhã"
                out.events[#out.events + 1] = { time = e.all_day and "" or os.date("%H:%M", e.start),
                    title = e.summary or "", day = day, all_day = e.all_day or nil }
            end
        end
    end)
    -- tarefas: foco, para hoje e próximas ações (do cache do Mindwtr)
    pcall(function()
        if not plugin:mindwtrConfigured() then return end
        local Mindwtr = require("repouso_mindwtr")
        local tasks = Mindwtr.load(dir)
        if not tasks then return end
        local sel = Mindwtr.select(tasks, now)
        out.task_count = sel.count_today or 0
        local total = 0
        for _, grp in ipairs({ sel.focus or {}, sel.today or {}, sel.next or {} }) do
            for _, it in ipairs(grp) do
                total = total + 1
                if #out.tasks < Bookshelf.MAX then out.tasks[#out.tasks + 1] = it.title end
            end
        end
        out.tasks.total = total
    end)
    memo.key, memo.data = key, out
    return out
end

function Bookshelf._reset() memo.key, memo.data = nil, nil end

return Bookshelf
