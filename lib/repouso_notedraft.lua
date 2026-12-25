--[[--
7.1: rascunho automático das notas e barra de Markdown do editor.

Ideia do Fleeting Notes (salvar enquanto digita, "Salvar e nova" e botões de
Markdown; veja o README). Adaptada ao Kindle: o texto vai para um rascunho
local poucos segundos depois de você parar de digitar (não a cada tecla, e
sem sincronizar com o servidor a cada vez). Se o KOReader fechar, a bateria
acabar ou a janela fechar por engano, o texto volta na próxima vez que você
abrir a mesma nota. "Salvar" grava a nota de verdade e apaga o rascunho.
]]
local lfs = require("libs/libkoreader-lfs")

local Draft = {}

Draft.DELAY = 3          -- segundos sem digitar até gravar o rascunho
Draft.MAX = 256 * 1024   -- rascunho maior que isso não é gravado
Draft.MAX_AGE = 30 * 86400 -- rascunho esquecido some depois de 30 dias

function Draft.dir()
    local ok, DataStorage = pcall(require, "datastorage")
    local base = ok and DataStorage and DataStorage.getSettingsDir and DataStorage:getSettingsDir()
    base = base or os.getenv("TESTDIR") or "/tmp"
    return base .. "/repouso-rascunhos"
end

--- Nome do arquivo do rascunho: o tipo ("edit", "append") e a nota.
local function hash(s)
    local h1, h2 = 5381, 52711
    for i = 1, #s do
        local b = s:byte(i)
        h1 = (h1 * 33 + b) % 4294967296
        h2 = (h2 * 31 + b) % 4294967296
    end
    return string.format("%08x%08x", h1, h2)
end

function Draft.key(kind, rel)
    return tostring(kind or "nota") .. "-" .. hash(tostring(rel or ""))
end

function Draft.path(key) return Draft.dir() .. "/" .. key .. ".md" end

--- 7.24: a marca de um texto: diz se a nota ainda é a de quando a edição começou.
function Draft.mark(text) return hash(text) .. "-" .. #text end
local MARK = "^%[repouso:([%w%-]+)%]\n" -- a 1ª linha do arquivo do rascunho

--- Nada de disco com o Kindle bloqueando ou dormindo (`asleep`: o plugin diz).
local function quiet(asleep)
    local okS, Safe = pcall(require, "repouso_safe")
    if okS and Safe.locking then return true end
    return asleep and asleep() and true or false
end

--- `mark`: a marca do texto da nota de que ele partiu (só no Editar).
function Draft.save(key, text, mark)
    if type(text) ~= "string" or #text > Draft.MAX then return false end
    lfs.mkdir(Draft.dir())
    local p = Draft.path(key)
    local f = io.open(p .. ".tmp", "wb")
    if not f then return false end
    local ok = f:write(mark and "[repouso:" .. mark .. "]\n" or "", text)
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end
    if not f:close() or not ok then os.remove(p .. ".tmp"); return false end
    if not os.rename(p .. ".tmp", p) then return false end
    pcall(Safe.syncDirs, { [Draft.dir()] = true })
    return true
end

--- O rascunho guardado: texto, hora em que foi gravado e a marca (ou nil).
--- (A validade de 30 dias fica só na limpeza diária: um relógio que pula
--- para a frente não apaga um rascunho na hora de abrir a nota.)
function Draft.load(key)
    local p = Draft.path(key)
    local mtime = lfs.attributes(p, "modification")
    if not mtime then return nil end
    local f = io.open(p, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    local mark = s and s:match(MARK)
    if mark then s = s:gsub(MARK, "", 1) end
    if not s or s == "" then return nil end
    return s, mtime, mark
end

--- O Kindle mexeu na nota de `old` para `new` (`fn`: um nome trocado): o
--- rascunho que partiu de `old` recebe a mesma troca e continua valendo.
function Draft.follow(key, old, new, fn)
    local s, at, mark = Draft.load(key)
    if not mark or mark ~= Draft.mark(old) then return end
    if Draft.save(key, fn(s), Draft.mark(new)) then lfs.touch(Draft.path(key), at) end
end

function Draft.clear(key) os.remove(Draft.path(key)) end

--- Liga o rascunho automático a uma caixa de texto (InputDialog).
--- Devolve a função para `edited_callback` e um objeto com `flush()` (grava
--- agora, se mudou) e `stop()` (esquece o que estava agendado).
--- `base`: o texto inicial (o rascunho só é gravado se for diferente).
--- `asleep`: função que diz se o Kindle está dormindo (aí espera acordar).
--- `mark`: a marca que vai com o rascunho (Draft.save).
function Draft.watch(get_dialog, key, base, asleep, mark)
    local UIManager = require("ui/uimanager")
    local w = { last = base or "", gen = 0, stopped = false, writes = 0 }
    function w.flush()
        if w.stopped then return false end
        local d = get_dialog()
        if not d or not d.getInputText then return false end
        local ok, text = pcall(d.getInputText, d)
        if not ok or type(text) ~= "string" or text == w.last then return false end
        if text == (base or "") then
            Draft.clear(key)
        elseif not Draft.save(key, text, mark) then
            return false
        end
        w.last = text
        w.writes = w.writes + 1
        return true
    end
    function w.stop() w.stopped = true; w.gen = w.gen + 1 end
    local function fire(gen)
        if w.stopped or gen ~= w.gen then return end
        if quiet(asleep) then
            -- bloqueado: tenta de novo depois de acordar
            UIManager:scheduleIn(Draft.DELAY, function() fire(gen) end)
            return
        end
        pcall(w.flush)
    end
    local function edited()
        if w.stopped then return end
        w.gen = w.gen + 1
        local gen = w.gen
        UIManager:scheduleIn(Draft.DELAY, function() fire(gen) end)
    end
    return edited, w
end

-- 7.28: os que já pareceram velhos: { [nome] = { hora do arquivo, quando foi visto } }
local function seenPath() return Draft.dir() .. "/.velhos" end
local function readSeen()
    local out, f = {}, io.open(seenPath(), "rb")
    if not f then return out end
    for line in f:lines() do
        local name, m, at = line:match("^(%S+) (%d+) (%d+)$")
        if name then out[name] = { tonumber(m), tonumber(at) } end
    end
    f:close()
    return out
end

--- Apaga os rascunhos esquecidos (mais de 30 dias). Devolve quantos. 7.28: na
--- primeira vez que um parece velho, só anota: pode ser o relógio, que estava
--- atrasado e se acertou. Sai 30 dias depois, se ninguém mexer nele.
function Draft.prune(now)
    now = now or os.time()
    local n = 0
    local ok, iter, dobj = pcall(lfs.dir, Draft.dir())
    if not ok then return 0 end
    local seen, keep, changed = readSeen(), {}, false
    for name in iter, dobj do
        if name:match("%.md$") or name:match("%.tmp$") then
            local p = Draft.dir() .. "/" .. name
            local m = lfs.attributes(p, "modification")
            local gone = m and name:match("%.tmp$")
            if m and not gone and now - m > Draft.MAX_AGE then
                local was = seen[name]
                if was and was[1] == m and was[2] <= now then gone = now - was[2] > Draft.MAX_AGE
                else was, changed = { m, now }, true end
                if not gone then keep[#keep + 1] = string.format("%s %d %d", name, was[1], was[2]) end
            end
            if gone and os.remove(p) then n = n + 1 end
        end
    end
    if changed then
        require("repouso_safe").writeFile(seenPath(), table.concat(keep, "\n") .. "\n")
    elseif #keep == 0 and next(seen) then
        os.remove(seenPath())
    end
    return n
end

---------------------------------------------------------------------------
-- Barra de Markdown (o teclado do Kindle não tem esses símbolos à mão)
---------------------------------------------------------------------------
--- { rótulo, texto a inserir, quantos caracteres voltar o cursor, começa linha }
Draft.TOOLBAR = {
    { "B", "****", 2 },
    { "I", "__", 1 },
    { "#", "## ", 0, true },
    { "•", "- ", 0, true },
    { "☐", "- [ ] ", 0, true },
    { "[[ ]]", "[[]]", 2 },
}

--- Insere no cursor. Itens que começam linha ganham uma quebra antes, se o
--- cursor não estiver no começo de uma linha.
function Draft.insert(dialog, spec)
    local iw = dialog and dialog._input_widget
    local s, back, line = spec[2], spec[3] or 0, spec[4]
    if line and iw and type(iw.charlist) == "table" and type(iw.charpos) == "number" then
        local prev = iw.charlist[iw.charpos - 1]
        if prev and prev ~= "\n" then s = "\n" .. s end
    end
    dialog:addTextToInput(s)
    if iw and iw.leftChar then
        for _ = 1, back do pcall(iw.leftChar, iw) end
    end
end

--- A linha de botões da barra, para `buttons` do InputDialog.
function Draft.toolbarRow(get_dialog)
    local row = {}
    for _, spec in ipairs(Draft.TOOLBAR) do
        row[#row + 1] = { text = spec[1], callback = function()
            local d = get_dialog()
            if d then pcall(Draft.insert, d, spec) end
        end }
    end
    return row
end

return Draft
