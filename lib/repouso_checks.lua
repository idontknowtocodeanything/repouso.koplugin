--[[--
Testar configuração: checks calendars, weather, Mindwtr, news and what is local, saving nothing.
Loaded by main.lua: require("repouso_checks")(Dashboard, shared).
]]
return function(Dashboard, shared)
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Mindwtr = shared.Mindwtr
local Safe = shared.Safe
local UIManager = shared.UIManager
local Updater = shared.Updater
local Weather = shared.Weather
local I18n = require("repouso_i18n")
local T = I18n.T

--- Downloads calendar and/or weather, turning Wi-Fi on if needed; then calls done.
--[[ Testar configuração: queries each source on the network and says what is right,
     without saving anything to the cache (the screen keeps the previous data).
     Never shows the URLs (the Google Calendar ones are secret). Returns lines. ]]
function Dashboard:testSetup(http)
    http = http or require("repouso_http")
    local lines = {}
    local function line(ok, txt, kind, err)
        lines[#lines + 1] = (ok and "✓ " or "✗ ") .. txt .. (err and (": " .. I18n.list(Dashboard.explainError(err, kind))) or "")
    end
    -- calendars
    local urls, labels = self:calendarUrls()
    if #urls == 0 then
        lines[#lines + 1] = T("· Calendários: nenhum endereço (arquivos .ics locais não precisam de rede)")
    end
    for i, u in ipairs(urls) do
        if i > 10 then
            lines[#lines + 1] = string.format(T("· e mais %d calendário(s) não testado(s)"), #urls - 10)
            break
        end
        local name = (labels and labels[u])
            or (T("Calendário") .. " " .. i .. " (" .. (u:match("^[%a%+]+://([^/?#]+)") or "?"):gsub("^.*@", "") .. ")")
        local ok, text, err = pcall(function() -- 7.31: as when downloading (before, webcal and CalDAV gave an error here)
            local CalDav = require("repouso_caldav")
            if not CalDav.isCalDav(u) then return http.get((u:gsub("^webcal://", "https://")), "text/calendar") end
            local srv, now = CalDav.findServer(u, Mindwtr.cloudServers()), os.time()
            if not srv then return nil, "cadastre este servidor no Armazenamento em nuvem do KOReader (usuário e senha)" end
            return CalDav.fetch(u, srv, now - 14 * 86400, now + 400 * 86400, http)
        end)
        if not ok then text, err = nil, text end
        if text and text:find("BEGIN:VCALENDAR", 1, true) then
            local n = 0
            for _ in text:gmatch("BEGIN:VEVENT") do n = n + 1 end
            line(true, string.format(T("%s: %d evento(s) no arquivo"), name, n))
        elseif text then
            line(
                false,
                name,
                "calendar",
                "a resposta não é um calendário (confira se é o endereço secreto no formato iCal)"
            )
        else
            line(false, name, "calendar", err or "falha de rede")
        end
        text = nil -- luacheck: ignore
        collectgarbage("collect")
    end
    -- tasks
    if self:mindwtrConfigured() then
        local src, user, pass = self:mindwtrSource()
        if not src then
            line(false, "Mindwtr", "mindwtr", user)
        else
            local url = Mindwtr.dataUrl(src)
            local headers = (user and user ~= "") and http.basicAuth(user, pass) or nil
            local ok, text, err, code, resp_headers
            if http.request then
                ok, text, err, code, resp_headers =
                    pcall(http.request, url, { accept = "application/json", headers = headers })
            else
                ok, text, err, code = pcall(http.get, url, "application/json", 0, headers)
            end
            if not ok then text, err = nil, text end
            if text then
                local data = http.decodeJSON(text)
                text = nil -- luacheck: ignore
                local n = type(data) == "table" and type(data.tasks) == "table" and #data.tasks
                if n then line(true, string.format(T("Mindwtr: data.json lido (%d tarefa(s) no total)"), n))
                else line(false, "Mindwtr", "mindwtr", "resposta não é o data.json do Mindwtr") end
                data = nil -- luacheck: ignore
                collectgarbage("collect")
                -- 5.2: will Feita, Amanhã and + Nova be able to save? (without saving anything)
                if n and http.request then
                    local okw, lines_w = pcall(Dashboard.mindwtrWriteCheck, http, url, headers, resp_headers)
                    for _, l in ipairs(okw and lines_w or {}) do lines[#lines + 1] = l end
                end
            elseif code == 401 or code == 403 then
                line(false, "Mindwtr", "mindwtr", "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")")
            else
                line(false, "Mindwtr", "mindwtr", err or "falha de rede")
            end
        end
    else
        lines[#lines + 1] = T("· Mindwtr: não configurado")
    end
    -- weather
    local lat, lon = self:getSetting("weather_lat"), self:getSetting("weather_lon")
    if not (self:getSetting("show_weather") and lat and lon) then
        lines[#lines + 1] = T("· Clima: cidade não definida ou clima desligado")
    else
        local key = self:pirateKey()
        if key then
            local ok, text, err, code = pcall(http.get, Weather.pirateUrl(key, lat, lon), "application/json")
            if not ok then text, err = nil, text end
            if text and Weather.parse(text, os.time()) then
                line(true, T("Pirate Weather: chave aceita"))
            elseif code == 401 or code == 403 then
                line(false, "Pirate Weather", "weather", "chave do Pirate Weather recusada")
            elseif code == 429 then
                line(false, "Pirate Weather", "weather", "limite de consultas do Pirate Weather atingido")
            else
                local msg = tostring(text and "resposta inválida" or err or "falha de rede")
                line(false, "Pirate Weather", "weather", (msg:gsub(key:gsub("%p", "%%%0"), "…")))
            end
        end
        local ok, text, err = pcall(http.get, Weather.forecastUrl(lat, lon), "application/json")
        if not ok then text, err = nil, text end
        if text and Weather.parse(text, os.time()) then
            line(true, key and T("Open-Meteo: previsão recebida (reserva)") or T("Open-Meteo: previsão recebida"))
        else
            line(false, "Open-Meteo", "weather", text and "resposta inválida" or err or "falha de rede")
        end
    end
    return lines
end

--- 5.2: does the Mindwtr server accept writes? Asks with OPTIONS (does not
--- write anything) and checks the ETag, which protects against overwriting.
function Dashboard.mindwtrWriteCheck(http, url, auth, get_headers)
    local out = {}
    local _, _, code, h = http.request(url, { method = "OPTIONS", headers = auth, ok_codes = { 200, 204 } })
    local allow = h and (h.allow or h.Allow)
    if type(allow) == "string" and allow ~= "" then
        if allow:upper():find("PUT", 1, true) then
            out[#out + 1] = T("✓ Mindwtr: o servidor aceita gravação (Feita, Amanhã e + Nova)")
        else
            out[#out + 1] =
                T("✗ Mindwtr: o servidor não aceita gravação nessa pasta (só leitura): Feita, Amanhã e + Nova não vão "
                    .. "funcionar")
        end
    elseif code == 401 or code == 403 then
        out[#out + 1] = T("✗ Mindwtr: usuário sem permissão para gravar")
    else
        out[#out + 1] = T("· Mindwtr: o servidor não diz se aceita gravação; Feita, Amanhã e + Nova avisam se não der")
    end
    local etag = get_headers and (get_headers.etag or get_headers.ETag or get_headers.Etag)
    if etag then
        out[#out + 1] = T("✓ Mindwtr: gravação protegida contra mudanças feitas ao mesmo tempo (ETag)")
    else
        out[#out + 1] =
            T("· Mindwtr: o servidor não manda ETag; evite marcar tarefas no Kindle enquanto o Mindwtr sincroniza")
    end
    return out
end

--- 5.2: what does not depend on the network: saved news folder and highlights.
function Dashboard:testLocal()
    local lines = {}
    local okS, Saved = pcall(require, "repouso_saved")
    if okS then
        local ok, dir, err = pcall(Saved.writable, self)
        if ok and dir then
            lines[#lines + 1] = string.format(T("✓ Notícias salvas: a pasta aceita gravar (%s)"), dir:match("([^/]+)$") or dir)
        else
            lines[#lines + 1] = "✗ " .. T("Notícias salvas") .. ": " .. I18n.list(tostring(ok and err or dir))
        end
    end
    if self:usesLockTemplate("quote") or self:getSetting("show_quote") then
        local okq, q = pcall(self.todayQuote, self)
        if okq and q and q.text then
            local snip = q.text
            if #snip > 60 then snip = snip:sub(1, 60):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
            lines[#lines + 1] = "✓ " .. T("Grifo do dia") .. ": “" .. snip .. "”"
        else
            lines[#lines + 1] =
                T("· Grifo do dia: nenhum grifo nos livros recentes; a tela de descanso mostra o Compromisso")
        end
    end
    local okP, power = pcall(function() return require("repouso_standpower").line(self) end)
    if okP then lines[#lines + 1] = power end -- 7.21
    local okU, prev = pcall(Updater.backupVersion)
    prev = okU and prev or nil
    lines[#lines + 1] = prev and string.format(T("✓ Versão anterior guardada: %s (dá para voltar sem internet)"), prev)
        or T("· Versão anterior: será guardada na próxima atualização")
    return lines
end

function Dashboard:testSetupInteractive()
    local run = function()
        local msg = InfoMessage:new{ text = T("Testando calendários, tarefas, clima e pastas…") }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local ok, lines = pcall(self.testSetup, self)
        if ok then
            local okl, extra = pcall(self.testLocal, self)
            for _, l in ipairs(okl and extra or {}) do lines[#lines + 1] = l end
        end
        local text = ok and table.concat(lines, "\n") or (T("Erro no teste: ") .. tostring(lines))
        -- 7.19: HTTPS certificates. The log goes in the report: the person's server does not appear there
        local okt, screen, anon, summary, refused = pcall(function() return require("repouso_tls").run(self) end)
        if okt then self:setSetting("tls_text", summary)
        else screen, anon = { T("✗ Certificados: não deu para testar") }, { "✗ Certificados: " .. tostring(screen) } end
        -- 7.22: updated from an old version, files may be missing (the Bookshelf cards)
        local okm, missing = pcall(Updater.missing)
        missing = okm and missing or nil
        if missing then
            text = text .. "\n" .. (#missing == 0 and T("✓ Arquivos do Repouso: completos")
                or string.format(T("✗ Arquivos do Repouso: faltam %d"), #missing))
        end
        UIManager:close(msg)
        Log.add("info", "teste de configuração: " .. (text .. "\n" .. table.concat(anon, "\n")):gsub("\n", " | "))
        text = text .. "\n" .. table.concat(screen, "\n")
        local viewer = require("ui/widget/textviewer"):new{ title = T("Testar configuração"), text = text }
        UIManager:show(viewer)
        if missing and #missing > 0 then
            local cards = 0
            for _, f in ipairs(missing) do if f:match("^bookshelf_modules/") then cards = cards + 1 end end
            require("repouso_popup").confirm({
                text = string.format(cards > 0 and T("Faltam %d arquivos do Repouso neste Kindle, entre eles os cartões do "
                    .. "Bookshelf. Baixar de novo a mesma versão? As configurações são mantidas.")
                    or T("Faltam %d arquivos do Repouso neste Kindle. Baixar de novo a mesma versão? As configurações "
                    .. "são mantidas."), #missing),
                ok_text = T("Reinstalar"),
                cancel_text = T("Agora não"),
                ok_callback = Safe.later("reinstalar", function() self:installUpdate() end),
            })
        end
        -- 7.21/7.31: those that stopped because of the certificate: trusted, tests again
        require("repouso_tls").ask(self, { list = okt and refused or nil, force = true, again = function()
            UIManager:close(viewer)
            self:testSetupInteractive()
        end })
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("teste", run))
    else
        Safe.call("teste", run)
    end
end
end
