--[[--
7.24: memória em conjunto com outros plugins.

O Storefront traz um "Memory Conductor": uma fila para o trabalho em segundo
plano dos plugins (um por vez, com memória livre) e um pedido de memória a
todos quando ela aperta. O Repouso só conversa com ele: usa o que já está
carregado, nunca o carrega, não muda os ajustes dele e, sem ele (ou se ele der
erro), funciona como antes. A fila é pedida em repouso_bg.lua.
]]
local Memory = { ID = "repouso", MIN_API = 2 }

local known -- o Conductor em que o Repouso já se apresentou

local function main()
    local D = package.loaded["repouso_main"]
    return type(D) == "table" and D or nil
end

--- Uma janela do Repouso aberta (painel, relógio de mesa, caderno, jogo…)?
function Memory.windowOpen()
    local ok, UIManager = pcall(require, "ui/uimanager")
    for _, e in ipairs(ok and type(UIManager._window_stack) == "table" and UIManager._window_stack or {}) do
        local w = type(e) == "table" and e.widget
        if type(w) == "table" and (tostring(w.name):find("^repouso") or w.is_repouso_popup) then return true end
    end
    return false
end

--- O relógio, o Pomodoro, o caderno e o preparo do bloqueio têm hora: enquanto
--- um deles está em uso, o Conductor não segura os temporizadores do Repouso.
function Memory.foreground()
    local D = main()
    if D and (D._prep_until or 0) >= os.time() then return true end
    return Memory.windowOpen()
end

--- Solta o que se refaz sozinho. "soft": só com as janelas do Repouso fechadas.
--- "critical": também com elas abertas (o que está na tela continua lá) e
--- cancela o que baixa em segundo plano. Nunca: o retrato do bloqueio, o que
--- ainda não foi gravado, uma imagem na tela. Não desenha nada nem lê o disco.
function Memory.reclaim(level)
    local critical = level == "critical"
    if critical then pcall(function() require("repouso_bg").cancelIdle("pouca memória") end) end
    local open = Memory.windowOpen()
    if open and not critical then return end
    local function call(mod, name)
        local m = package.loaded[mod] -- só o que já foi carregado
        if type(m) == "table" and type(m[name]) == "function" then pcall(m[name]) end
    end
    call("repouso_main", "dropSpareCovers")
    call("repouso_handnote_notes", "forget") -- a nota à mão da página Notas
    call("repouso_handtext", "release") -- os desenhos das notas
    call("repouso_cards_data", "reset") -- os cartões do Bookshelf
    call("repouso_vaultnav", "invalidate") -- a lista das notas do cofre
    -- (o índice das ligações é lido ao abrir a janela: com ela aberta, fica)
    if not open then call("repouso_vaultindex", "release") end
    local D = main()
    local cur = D and D.current
    local ok, tpl = pcall(function() return cur and cur:currentLockTemplate() end)
    -- as notícias: o Almanaque do bloqueio mostra manchetes
    if ok and cur and tpl ~= "almanac" and tpl ~= "sheet" then call("repouso_rss", "invalidate") end
end

--- O Conductor carregado pelo Storefront, se serve; nil sem ele.
function Memory.conductor()
    local C = package.loaded["storefront_conductor"]
    if type(C) ~= "table" or type(C.requestSlot) ~= "function" then return nil end
    if (tonumber(C.API_VERSION) or 0) < Memory.MIN_API then return nil end
    if known ~= C and type(C.registerPlugin) == "function" then
        known = C
        pcall(C.registerPlugin, {
            plugin = Memory.ID, on_reclaim = Memory.reclaim, is_foreground = Memory.foreground,
        })
    end
    return C
end

--- A linha do Diagnóstico. `free_kb`: a memória livre.
function Memory.text(free_kb)
    local C = package.loaded["storefront_conductor"]
    local state = "ausente"
    if type(C) == "table" then
        state = "versão que o Repouso não usa"
        if Memory.conductor() then
            local function ask(name)
                local ok, v = pcall(function() return C[name]() end)
                return ok and v
            end
            state = ask("isEnabled") == false and "desligado"
                or ask("isManagingOtherPlugins") and "presente, cuida também dos outros plugins" or "presente"
        end
    end
    return "Memory Conductor (Storefront): " .. state
        .. (free_kb and string.format(" · %d MB livres", math.floor(free_kb / 1024)) or "")
end

return Memory
