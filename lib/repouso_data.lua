--[[--
Capas, sugestões e estatísticas do livro (6.1: saíram do main.lua).
Carregado por main.lua: require("repouso_data")(Dashboard, P).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local Device = P.Device
local Extras = P.Extras
local Safe = P.Safe
local TbrList = P.TbrList
local cover_cache = P.cover_cache
local logger = P.logger
-- Capas já reduzidas ao tamanho da tela, por livro e tamanho: o painel
-- é montada a cada minuto e reduzir cada capa de novo custa no Kindle.
local scaled_cache = P.scaled_cache

--- Tamanho que cabe em w×h mantendo a proporção; um dos lados fica exato.
local function fitSize(bw, bh, w, h)
    if w / bw <= h / bh then
        return w, math.max(1, math.min(h, math.floor(bh * w / bw + 0.5)))
    end
    return math.max(1, math.min(w, math.floor(bw * h / bh + 0.5))), h
end
Dashboard._fitSize = fitSize

--[[ 5.8: capa do livro aberto para o bloqueio. Pequena (cabe em qualquer
     tela do Repouso), preparada uma vez por livro com o aparelho acordado e
     guardada fora do cache das capas: limpezas de memória e o painel não a
     descartam. Antes o bloqueio com o livro aberto só achava a capa se o
     preparo da leitura tivesse rodado (adiado com memória apertada ou o
     X-Ray ocupado) e se o painel não a tivesse tirado do cache: na prática
     a tela Leitura saía sem capa. Sem a capa no cache do KOReader, usa a
     do próprio documento (como a tela de descanso do KOReader). ]]
Dashboard._lock_cover = nil

--- Tamanho máximo da capa guardada para o bloqueio (proporcional à tela).
function Dashboard.lockCoverBox()
    local w, h = 600, 800
    pcall(function() w, h = Device.screen:getWidth(), Device.screen:getHeight() end)
    local short, long = math.min(w, h), math.max(w, h)
    return math.floor(short * 0.6), math.floor(long * 0.7)
end

--- Reduz `bb` para caber em w×h (a original é liberada). Devolve a nova.
local function shrinkOwned(bb, w, h)
    local okd, bw, bh = pcall(function() return bb:getWidth(), bb:getHeight() end)
    if not okd or not bw or bw < 1 or bh < 1 then pcall(bb.free, bb); return nil end
    if bw <= w and bh <= h then return bb end
    local nw, nh = fitSize(bw, bh, w, h)
    local ok, small = pcall(function()
        return require("ui/renderimage"):scaleBlitBuffer(bb, nw, nh, true)
    end)
    if ok and small then return small end
    pcall(bb.free, bb)
    return nil
end

--- A capa do documento aberto (como a tela de descanso do KOReader).
local function documentCover(ui)
    local doc = ui and ui.document
    if not (doc and type(doc.getCoverPageImage) == "function") then return nil end
    local ok, bb = pcall(doc.getCoverPageImage, doc)
    if ok and bb then return bb end
    return nil
end

--- 7.26.1: um livro aberto nesta janela, também com o painel por cima dele.
function Dashboard:hasBook()
    return self.ui ~= nil and self.ui.document ~= nil and self:isReading(true)
end

function Dashboard:prepareLockCover()
    if self._closed or Dashboard._suspended or not self:hasBook() then return nil end
    if self:getSetting("show_covers") == false or self:getSetting("show_current") == false then return nil end
    if Dashboard.low_memory then return nil end
    local file = self.ui.document.file
    local lc = Dashboard._lock_cover
    local tries = lc and lc.file == file and (lc.tries or 0) or 0
    -- 7.26.1: uma falha (o leitor ainda abrindo, memória curta) não vale até
    -- fechar o livro: tenta de novo, até Dashboard.LOCK_COVER_TRIES vezes
    if lc and lc.file == file and (lc.bb or tries >= Dashboard.LOCK_COVER_TRIES) then return lc.bb or nil end
    local bb
    pcall(function() bb = BookAdvisor.getCover(file) end)
    if not bb then bb = documentCover(self.ui) end
    if bb then
        local bw, bh = Dashboard.lockCoverBox()
        bb = shrinkOwned(bb, bw, bh)
    end
    Dashboard._lock_cover = { file = file, bb = bb or false, tries = tries + 1 }
    -- o que uma tela já tentou sem capa não esconde a que chegou agora
    if bb and cover_cache[file] == false then cover_cache[file] = nil end
    return bb
end

--- 7.26.1: marca o preparo da capa do livro aberto (ao abrir o livro e ao
--- acordar): sem ela, bloquear logo em seguida mostrava o livro sem capa. É uma
--- imagem só, e com ela pronta não faz nada. Bloqueou antes: onResume marca de novo.
Dashboard.LOCK_COVER_SECS, Dashboard.LOCK_COVER_AGAIN, Dashboard.LOCK_COVER_TRIES = 3, 30, 3
function Dashboard:scheduleLockCover(secs, n)
    -- 7.27: só o documento: no fim de abrir o livro, o KOReader ainda não registrou o
    -- leitor, e hasBook diria que não há livro (a capa saía só aos 8 s); quem prepara confere
    if self._closed or self._lock_cover_fn or not (self.ui and self.ui.document) then return end
    if self:getSetting("show_covers") == false or self:getSetting("show_current") == false then return end
    local lc = Dashboard._lock_cover
    if lc and lc.file == self.ui.document.file and (lc.bb or (lc.tries or 0) >= Dashboard.LOCK_COVER_TRIES) then return end
    secs, n = secs or Dashboard.LOCK_COVER_SECS, n or 1
    -- (o Memory Conductor do Storefront não segura este preparo)
    Dashboard._prep_until = math.max(Dashboard._prep_until or 0, os.time() + secs + 30)
    self._lock_cover_fn = function()
        self._lock_cover_fn = nil
        if Dashboard.quiet_session or Dashboard._suspended or self._closed then return end
        Safe.background("capa do livro aberto", function()
            if not self:prepareLockCover() and n < Dashboard.LOCK_COVER_TRIES then
                self:scheduleLockCover(Dashboard.LOCK_COVER_AGAIN, n + 1)
            end
        end)
    end
    require("ui/uimanager"):scheduleIn(secs, self._lock_cover_fn)
end

--- Para o Diagnóstico: a capa do livro aberto está pronta para o bloqueio?
function Dashboard:lockCoverText()
    if not self:hasBook() then return "sem livro aberto" end
    if self:getSetting("show_covers") == false then return "capas desligadas no menu" end
    if self:getSetting("show_current") == false then return "livro aberto desligado no menu" end
    if Dashboard.lockCover(self.ui.document.file) then return "pronta" end
    if Dashboard.quiet_session then return "preparos pausados até reiniciar o KOReader" end
    if Dashboard.low_memory then return "não preparada: pouca memória" end
    local lc = Dashboard._lock_cover
    if lc and lc.file == self.ui.document.file then return "não encontrada no livro" end
    return "ainda não preparada"
end

--- 7.5: a capa do jornal do dia, feita pelo Repouso (já do tamanho do
--- bloqueio). Fica como a capa do "livro aberto" enquanto o jornal estiver
--- no leitor: a tela de bloqueio não decodifica nada.
function Dashboard.setLockCover(file, bb)
    local lc = Dashboard._lock_cover
    if lc and lc.bb and lc.bb ~= bb then pcall(lc.bb.free, lc.bb) end
    Dashboard._lock_cover = { file = file, bb = bb or false }
    if cover_cache[file] == false then cover_cache[file] = nil end
end

--- 7.5: o livro aberto antes do jornal (volta a ser o "último livro").
function Dashboard.setJornalPrev(file) Dashboard._jornal_prev = file end

--- 7.5: o jornal do dia não aparece fora do Repouso: sai do histórico de
--- leitura (e o "último livro" volta a ser o de antes) e não conta nas
--- estatísticas de leitura do KOReader.
function Dashboard:hideJornal(closing)
    local doc = self.ui and self.ui.document
    local file = doc and doc.file
    if not require("repouso_digest").isJornal(file) then return end
    local st = self.ui.statistics
    if st and not closing and not st._repouso_off then
        -- só nesta janela do leitor: a configuração geral não muda
        st._repouso_off = true
        st.settings = setmetatable({ is_enabled = false }, { __index = st.settings })
        st.is_doc, st.is_doc_not_frozen, st.id_curr_book = false, false, nil
    end
    -- 7.5.1: na seleção de texto do jornal, sem "Destacar" (o jornal é
    -- refeito todo dia; o grifo ficaria num arquivo que some). Só nesta janela.
    local hl = self.ui.highlight
    if hl and not closing and not hl._repouso_nohl and hl.removeFromHighlightDialog then
        hl._repouso_nohl = true
        pcall(hl.removeFromHighlightDialog, hl, "02_highlight")
    end
    local Digest = require("repouso_digest")
    local function forget()
        local okh, RH = pcall(require, "readhistory")
        -- 7.5: o histórico guarda o caminho "real" (realpath) e compara o
        -- texto exato: com // ou um atalho no caminho, a 7.4.2 não achava a
        -- entrada. Agora sai toda entrada que seja um jornal.
        if okh and RH and type(RH.hist) == "table" then
            local removed = false
            for i = #RH.hist, 1, -1 do
                local v = RH.hist[i]
                if type(v) == "table" and Digest.isJornal(v.file) then table.remove(RH.hist, i); removed = true end
            end
            if removed and RH._flush then pcall(RH._flush, RH) end
        end
        local prev = Dashboard._jornal_prev
        local lfs = require("libs/libkoreader-lfs")
        if prev and lfs.attributes(prev, "mode") == "file" then
            pcall(G_reader_settings.saveSetting, G_reader_settings, "lastfile", prev)
        elseif okh and RH and RH.ensureLastFile then
            pcall(RH.ensureLastFile, RH)
        end
    end
    forget()
    -- ao fechar, o leitor ainda grava o histórico depois de nós
    -- e a tela inteira é redesenhada com um "flash": o texto do jornal não
    -- fica como fantasma por trás da tela inicial
    if closing then
        local UIManager = require("ui/uimanager")
        UIManager:scheduleIn(0.5, function()
            forget()
            -- 7.5: fechou o jornal: volta à tela inicial do SimpleUI (não à
            -- biblioteca), se não abriu outro livro no lugar
            local RUI = package.loaded["apps/reader/readerui"]
            if package.loaded["engines/sui_screen_engine"] and not (RUI and RUI.instance) then
                pcall(function() UIManager:broadcastEvent(require("ui/event"):new("SimpleUIGoHomescreen")) end)
            elseif not (RUI and RUI.instance) then
                -- 7.6.1: o mesmo com a tela inicial do Bookshelf
                pcall(function() require("repouso_bookshelf").goHome() end)
            end
            UIManager:setDirty(nil, "full")
        end)
        -- a capa do jornal sai da memória com ele
        Dashboard.setLockCover(nil, nil)
    end
end

--- A capa preparada para o bloqueio, se for deste livro (nunca decodifica).
function Dashboard.lockCover(file)
    local lc = Dashboard._lock_cover
    if lc and lc.bb and lc.file == file then return lc.bb end
    return nil
end

local function getCover(file, w, h)
    local c = cover_cache[file]
    -- 5.8: a capa pequena do livro aberto, preparada para o bloqueio
    if not c then c = Dashboard.lockCover(file) or c end
    -- 5.4.2: bloqueio com livro aberto: só capas já decodificadas com o
    -- aparelho acordado (decodificar abre o banco de capas e pede memória)
    -- 5.8: pouca memória: também só o que já está pronto
    if c == nil and (Dashboard.lock_light or Dashboard.low_memory) then return nil end
    if c == nil then
        Safe.lockMiss("capas")
        c = BookAdvisor.getCover(file) or false
        cover_cache[file] = c
    end
    if not c or not w or not h then return c or nil end
    local key = file .. "|" .. w .. "x" .. h
    local sc = scaled_cache[key]
    if sc and sc.src == c then return sc.bb end
    local ok, scaled = pcall(function()
        local bw, bh = c:getWidth(), c:getHeight()
        local nw, nh = fitSize(bw, bh, w, h)
        if nw == bw and nh == bh then return c end
        local RenderImage = require("ui/renderimage")
        -- false: NÃO liberar a original. Sem ele o KOReader liberava a capa
        -- guardada no cache, e a próxima redução (outro tamanho, outra página
        -- do painel, tela de descanso) lia memória já liberada: capa listrada.
        return RenderImage:scaleBlitBuffer(c, nw, nh, false)
    end)
    if not ok or not scaled then return c end
    scaled_cache[key] = { src = c, bb = scaled }
    return scaled
end


-- Tira do cache as capas que saíram da tela. NUNCA chama bb:free(): uma tela
-- ainda aberta (tela de descanso, pré-visualização, painel) pode
-- estar usando a imagem, e pintar uma imagem já liberada derruba o KOReader
-- sem mensagem. As capas do BookInfoManager são liberadas pelo coletor de
-- lixo (setAllocated(1)) quando nenhum widget as usa mais.
local function pruneCovers(books, current, open_file)
    local keep = {}
    for _, b in ipairs(books) do keep[b.file] = true end
    if current and current.file then keep[current.file] = true end
    -- 5.8: a capa do livro aberto fica, mesmo com os livros escondidos
    if open_file then keep[open_file] = true end
    -- 7.26.1: as do último retrato do bloqueio: o Compromisso (sem livros) não faz a
    -- Automática decodificar de novo as capas do Dia a cada preparo
    for file in pairs(Dashboard._lock_files or {}) do keep[file] = true end
    for file in pairs(cover_cache) do
        if not keep[file] then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if not keep[key:match("^(.*)|[^|]*$")] then scaled_cache[key] = nil end
    end
end

function Dashboard:currentAndExclude()
    local exclude = self:skippedBooks()
    if self.ui and self.ui.document and self.ui.document.file then
        exclude[self.ui.document.file] = true
    end
    local current
    if self:getSetting("show_current") then
        local okc, cur = pcall(BookAdvisor.current, self.ui)
        if okc and cur then
            current = cur
            exclude[cur.file] = true
        elseif not okc then
            logger.warn("Repouso: livro atual:", cur)
        end
    end
    return current, exclude
end

--- Sugestões de leitura. `allow_stale`: aceita a última lista calculada.
function Dashboard:suggestions(allow_stale, exclude)
    if not exclude then
        local _
        _, exclude = self:currentAndExclude()
    end
    local tbr = {}
    if self:getSetting("next_source") ~= "algo" then
        -- no bloqueio reaproveita a lista lida há pouco (evita ler coleções
        -- e configurações de outros plugins na hora de mostrar a tela)
        local coll = self:getSetting("tbr_collection")
        local memo = Dashboard._tbr_memo
        -- no painel (a cada minuto) também: ler as configurações do
        -- SimpleUI e as coleções toda hora custa; 10 min de folga bastam
        if memo and memo.coll == coll and os.time() - memo.at < (allow_stale and 1800 or 600) then
            tbr = memo.files
        elseif allow_stale then
            -- 5.3.1: no bloqueio não lê coleções nem as configurações do SimpleUI
            tbr = memo and memo.files or {}
        else
            local okt, files = pcall(TbrList.get, coll)
            if okt and files then tbr = files end
            Dashboard._tbr_memo = { coll = coll, at = os.time(), files = tbr }
        end
    end
    return BookAdvisor.suggest{
        home_dir = self:booksDir(),
        count = self:getSetting("book_count"),
        exclude = exclude,
        max_scan = self:getSetting("max_scan"),
        source = self:getSetting("next_source"),
        tbr = tbr,
        allow_stale = allow_stale,
        never_compute = allow_stale,
    }
end

-- partial_md5_checksum do livro (para achar o livro no banco de estatísticas)
-- 6.0: guardado por livro (não muda); no bloqueio, só o guardado
local md5_memo = {}
local function bookMd5(ui, file)
    if not file then return nil end
    if md5_memo[file] ~= nil then return md5_memo[file] or nil end
    if ui and ui.doc_settings and ui.document and ui.document.file == file then
        local ok, v = pcall(ui.doc_settings.readSetting, ui.doc_settings, "partial_md5_checksum")
        if ok and v then md5_memo[file] = v; return v end
    end
    if Safe.locking then Safe.lockMiss("identificação do livro"); return nil end
    local v = Dashboard._bookMd5Disk(file)
    md5_memo[file] = v or false
    return v
end

function Dashboard._bookMd5Disk(file)
    local ok, DocSettings = pcall(require, "docsettings")
    if ok then
        local ok2, ds = pcall(DocSettings.open, DocSettings, file)
        if ok2 and ds then
            local v = ds:readSetting("partial_md5_checksum")
            if v then return v end
        end
    end
    local okU, util = pcall(require, "util")
    if okU and util.partialMD5 then
        local ok3, v = pcall(util.partialMD5, file)
        if ok3 then return v end
    end
    return nil
end

--- Opções das estatísticas para `mode` e o livro atual. 5.4.2: na tela de
--- descanso com um livro aberto, só o que já está na memória (sem banco).
function Dashboard:statsOpts(mode, current)
    local opts = { cards = (mode == "standby" and self:shows(mode, "cards")) and true or nil }
    if current and current.pages and (current.page or current.percent) then
        opts.md5 = bookMd5(self.ui, current.file)
        opts.page, opts.pages, opts.percent = current.page, current.pages, current.percent
        -- 6.0.2: como o SimpleUI, sem a média do banco vale a do plugin
        -- Estatísticas do livro aberto (memória)
        local ok, avg = pcall(function()
            local ui = self.ui
            if ui and ui.document and ui.document.file == current.file and ui.statistics then
                return tonumber(ui.statistics.avg_time)
            end
        end)
        if ok and avg and avg > 0 then opts.live_avg = avg end
    end
    -- 6.0: o bloqueio nunca abre o banco de estatísticas: usa o resultado
    -- preparado com o aparelho acordado
    if mode == "screensaver" and (Dashboard.lock_light or Safe.locking) then opts.cache_only = true end
    return opts
end

--- 5.4.2: lendo, prepara com o aparelho acordado o que o bloqueio vai usar:
--- estatísticas do livro (consulta ao banco aqui, não ao bloquear) e a capa
--- do livro atual já decodificada. Leve: não varre a biblioteca.
function Dashboard:warmReading()
    if self._closed or Dashboard._suspended or not self:isReading(true) then return end
    -- chamado de dentro do preparo do bloqueio: esse já conferiu
    if (Dashboard._activity_depth or 0) == 0 and self:holdWarm("reading") then return end
    if type(self.withActivity) ~= "function" then return self:_warmReading() end
    return self:withActivity("preparo da leitura", self._warmReading, self)
end

function Dashboard:_warmReading()
    Dashboard._warm_reading_at = os.time()
    local okc, cur = pcall(BookAdvisor.current, self.ui)
    if not okc then cur = nil end
    if self:getSetting("show_stats") ~= false then
        local okb, opts = pcall(self.statsOpts, self, "screensaver", cur)
        if okb then
            opts.cache_only = nil
            pcall(Extras.Stats.get, opts)
        end
    end
    if cur and cur.file and self:getSetting("show_current") ~= false and self:getSetting("show_covers") ~= false
        and not Dashboard.low_memory then
        pcall(getCover, cur.file)
    end
    pcall(self.prepareLockCover, self)
    -- 5.6: personagens do capítulo (X-Ray), prontos antes do bloqueio
    if self:lockMayShow("xray") then pcall(self.prepareXrayPeople, self) end
    -- 6.6.6: capítulo e último grifo, para quando o livro estiver fechado
    pcall(self.rememberReading, self)
end

--[[ 6.0: retrato do bloqueio. Com o aparelho acordado e parado, lê tudo o
que a tela de descanso vai usar (agenda, feriados, tarefas, clima,
estatísticas, personagens e capas), do mesmo jeito que o bloqueio faria. No
bloqueio o Repouso só usa a memória (Safe.locking): sem disco, sem banco de
estatísticas, sem banco de capas. ]]
function Dashboard:prepareLockSnapshot()
    if self._closed or Dashboard._suspended or Safe.locking then return end
    if not self:getSetting("screensaver_enabled") then return end
    local reading = self:isReading(true)
    pcall(self.prepareLockHandnote, self) -- 7.7: a nota à mão mais nova, na memória
    -- 6.6.6: fora do livro, o último grifo do livro atual (para o modelo Leitura)
    if not reading and self:usesReadingTemplate() then pcall(self.prepareBookHighlight, self) end
    local saved = Dashboard.lock_light
    Dashboard.lock_light = reading or nil -- como o bloqueio vai estar
    local ok, ctx = pcall(self.lockSnapshotContext, self)
    Dashboard.lock_light = saved
    if not ok then
        logger.warn("Repouso: retrato do bloqueio:", ctx)
        Dashboard.diag.snapshot_error = tostring(ctx)
        return
    end
    Dashboard.diag.snapshot_error = nil
    -- sem livro aberto o bloqueio mostra as capas das sugestões: decodifica
    -- agora (lendo, a do livro aberto já é preparada à parte)
    if ctx.show_covers and not reading and not Dashboard.low_memory then
        for _, b in ipairs(ctx.books or {}) do
            if b.file then pcall(getCover, b.file) end
        end
        if ctx.current_book and ctx.current_book.file then pcall(getCover, ctx.current_book.file) end
    end
    Dashboard._snapshot_at = os.time()
    local keep = {} -- 7.24: as capas que Dashboard.dropSpareCovers não solta
    for _, b in ipairs(ctx.books or {}) do if b.file then keep[b.file] = true end end
    if ctx.current_book and ctx.current_book.file then keep[ctx.current_book.file] = true end
    Dashboard._lock_files = keep
    return ctx
end

--- 7.28: as capas que o próximo bloqueio usa estão na memória? (só confere)
function Dashboard:lockCoversReady(ctx)
    if self:getSetting("show_covers") == false then return true end
    if self:isReading(true) then
        return self:getSetting("show_current") == false
            or Dashboard.lockCover(self.ui and self.ui.document and self.ui.document.file) ~= nil
    end
    if not ctx.show_covers then return true end
    -- (false: já se viu que o livro não tem capa)
    local function ready(b) return not b.file or cover_cache[b.file] ~= nil or Dashboard.lockCover(b.file) ~= nil end
    for _, b in ipairs(ctx.books or {}) do if not ready(b) then return false end end
    return ctx.current_book == nil or ready(ctx.current_book)
end

--- 7.24: pediram memória: solta as capas que o próximo bloqueio não usa (só a
--- referência, como em pruneCovers). Sem retrato ainda, não solta nenhuma.
function Dashboard.dropSpareCovers()
    local keep, ui = Dashboard._lock_files, Dashboard.current and Dashboard.current.ui
    if not keep then return end
    local open_file = ui and ui.document and ui.document.file
    for file in pairs(cover_cache) do
        if not keep[file] and file ~= open_file then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if cover_cache[key:match("^(.*)|[^|]*$")] == nil then scaled_cache[key] = nil end
    end
end

-- usados pela montagem dos dados (repouso_context.lua)
Dashboard._getCover, Dashboard._pruneCovers = getCover, pruneCovers

end
