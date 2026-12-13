--[[--
Reading Insights (plugin de terceiros), só leitura.

Se o Reading Insights estiver instalado, o Repouso:
  - abre a janela dele ao tocar nos cartões de leitura (com volta para a
    janela do Repouso se algo falhar);
  - usa a meta de livros do ano dele quando a meta do Repouso está em 0;
  - conta os livros terminados no ano pelo cache dele (o mesmo número que o
    Reading Insights mostra).

Nada aqui escreve nos arquivos ou nas configurações do Reading Insights.
Tudo protegido: sem o plugin, ou com um formato diferente, devolve nil.
]]

local RI = {}

local GOAL_PREFIX = "reading_insights_reading_goal_"

--- Instância do plugin no leitor ou na biblioteca (nil se não houver).
function RI.instance(ui)
    if type(ui) ~= "table" then return nil end
    local ok, inst = pcall(function() return ui.readinginsights end)
    if ok and type(inst) == "table" and type(inst.onShowReadingInsightsPopup) == "function" then
        return inst
    end
    return nil
end

--- Abre uma janela do Reading Insights ("ReadingInsightsPopup", "ReadingStreakPopup"...).
-- Devolve true se abriu; false para o chamador usar a janela do Repouso.
function RI.open(ui, what)
    local inst = RI.instance(ui)
    if not inst then return false end
    local fn = inst["onShow" .. (what or "ReadingInsightsPopup")]
    if type(fn) ~= "function" then fn = inst.onShowReadingInsightsPopup end
    local ok, res = pcall(fn, inst)
    return ok and res ~= false
end

--- Meta de livros do ano configurada no Reading Insights (nil se nunca configurada).
function RI.yearGoal(year)
    if not G_reader_settings or not G_reader_settings.readSetting then return nil end
    local ok, v = pcall(G_reader_settings.readSetting, G_reader_settings, GOAL_PREFIX .. tostring(year))
    v = ok and tonumber(v) or nil
    if v and v > 0 and v < 10000 then return math.floor(v) end
    return nil
end

--- Caminho do cache do Reading Insights (onde ele guarda os livros terminados por ano).
function RI.cachePath()
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage or not DataStorage.getSettingsDir then return nil end
    return DataStorage:getSettingsDir() .. "/readinginsights/cache/insights.lua"
end

--- Quantos livros o Reading Insights conta como terminados no ano (nil se não souber).
function RI.finishedCount(year, path)
    path = path or RI.cachePath()
    if not path then return nil end
    local okl, lfs = pcall(require, "libs/libkoreader-lfs")
    if not okl or not lfs or lfs.attributes(path, "mode") ~= "file" then return nil end
    -- o cache dele pode ser grande: só relê quando o arquivo muda
    local mtime, size = lfs.attributes(path, "modification"), lfs.attributes(path, "size")
    local memo = RI._memo
    if memo and memo.path == path and memo.mtime == mtime and memo.size == size and memo.year == year then
        return memo.n
    end
    -- arquivo enorme: não carrega na memória do Kindle
    local n = (tonumber(size) or 0) <= 3 * 1024 * 1024 and RI._readCount(path, year) or nil
    RI._memo = { path = path, mtime = mtime, size = size, year = year, n = n }
    return n
end

function RI._readCount(path, year)
    -- o arquivo é uma tabela Lua (LuaSettings); lido sem executar nada além dela
    local okf, chunk = pcall(loadfile, path)
    if not okf or type(chunk) ~= "function" then return nil end
    if setfenv then setfenv(chunk, {}) end
    local okr, data = pcall(chunk)
    if not okr or type(data) ~= "table" then return nil end
    local books = type(data.goal_finished_books) == "table" and data.goal_finished_books or nil
    local list = books and (books[tostring(year)] or books[tonumber(year)])
    if type(list) ~= "table" then return nil end
    local n = 0
    for _ in pairs(list) do n = n + 1 end
    return n
end

return RI
