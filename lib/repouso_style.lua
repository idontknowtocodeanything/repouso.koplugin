--[==[--
7.3: medidas do Repouso num lugar só (plano 7.3, seção 2.3).

Os números são para 600×800 a 167 dpi; `Style.px` converte para a tela do
aparelho. A letra segue o lado menor da tela e a escala escolhida no menu
(pequena 0,9 · média 1 · grande 1,12), em todas as telas, janelas incluídas.

    local Style = require("repouso_style")
    Style.fsize(0.026)          -- tamanho de letra (pt do KOReader)
    Style.px(Style.TOUCH_MIN)   -- 54 px na tela do aparelho
]==]

local Device = require("device")
local Screen = Device.screen

local Style = {
    TOUCH_MIN = 54,   -- 7.3: alvo de toque mínimo (área tocável)
    TAB_H = 64,       -- 7.3: altura da barra de abas
    MIN_FONT = 12,    -- 7.27: a menor letra (px de 600×800), também na letra pequena
    RULE = 3,         -- 7.3: marcador da aba atual e régua dos avisos
    DIVIDER = 1,      -- 7.3: divisória
    GRAY_LINE = 0x88, -- 7.3: cinza das linhas (grade de 16 tons)
    SIZES = { hero = 42, title = 22, lead = 18, body = 16, detail = 14, label = 13 },
    -- 7.3: o mesmo que Dashboard.FONT_SCALES (repouso_context.lua)
    SCALES = { small = 0.9, medium = 1, large = 1.12 },
}

local current     -- escala guardada (número) ou nil
Style.source = nil -- 7.3: função que lê a escala dos ajustes (posta pelo plugin)

local function valid(v)
    if type(v) == "string" then v = Style.SCALES[v] end
    v = tonumber(v)
    if v and v >= 0.8 and v <= 1.3 then return v end
    return nil
end

--- 7.3: guarda a escala da letra ("small"/"medium"/"large" ou o número).
--- Sem valor (nil), volta a ler dos ajustes na próxima vez.
--- 7.8: a escala de letras das telas (fração da largura, mínimo em px):
--- ~14, 18, 24, 48 e 100 px num Kindle de 600 px.
Style.TYPE = {
    label = { 0.024, 9 }, body = { 0.030, 10 }, body_lock = { 0.036, 12 }, title = { 0.040, 13 },
    big = { 0.080, 22 }, clock = { 0.17, 34 },
}

function Style.setScale(v)
    current = valid(v)
    return current
end

--- 7.3: escala da letra; lê os ajustes uma vez se ninguém guardou ainda (a
--- janela de tarefas aberta por gesto, com o painel nunca aberto).
function Style.scale()
    if current then return current end
    if type(Style.source) == "function" then
        local ok, v = pcall(Style.source)
        current = ok and valid(v) or nil
    end
    return current or 1
end

local function shortSide()
    return math.min(Screen:getWidth(), Screen:getHeight())
end

--- 7.3: px de 600×800 a 167 dpi → px da tela do aparelho.
function Style.px(n)
    n = tonumber(n) or 0
    if Screen.scaleBySize then
        local ok, v = pcall(Screen.scaleBySize, Screen, n)
        if ok and tonumber(v) then return math.floor(v + 0.5) end
    end
    return math.floor(n * shortSide() / 600 + 0.5)
end

local function scaled(ratio, scale)
    local base = shortSide() * 100 / Screen:scaleBySize(100) -- 7.24: por 100: scaleBySize arredonda para cima
    return math.floor(base * ratio * (tonumber(scale) or Style.scale()) + 0.5)
end

--- 7.27: MIN_FONT nesta tela, em pt do KOReader.
function Style.minFont() return scaled(Style.MIN_FONT / 600, 1) end

--- 7.3: tamanho de letra proporcional ao lado menor da tela, na escala
--- escolhida. `scale` força outra escala (só quem já tem a sua).
--- 7.27: nunca menos que minFont(), mesmo com um `min` menor.
function Style.fsize(ratio, min, scale)
    return math.max(Style.minFont(), min or 8, scaled(ratio, scale))
end

--- 7.27: um espaço que acompanha a letra (não é letra: sem o mínimo dela).
function Style.gap(ratio, min, scale)
    return math.max(min or 1, scaled(ratio, scale))
end

--- 7.3: área tocável de pelo menos TOUCH_MIN (px da tela).
function Style.touchMin()
    return Style.px(Style.TOUCH_MIN)
end

--- 7.3: folga de toque. Sem acerto exato, o retângulo `r` cresce até
--- TOUCH_MIN (centrado, na vertical e na horizontal). Devolve a distância²
--- do toque ao centro se o ponto cai na área ampliada, ou nil.
function Style.nearDistance(r, pos, m)
    if not (r and pos and r.x and r.y and r.w and r.h) then return nil end
    m = m or Style.touchMin()
    local cx, cy = r.x + r.w / 2, r.y + r.h / 2
    local hw, hh = math.max(r.w, m) / 2, math.max(r.h, m) / 2
    if pos.x >= cx - hw and pos.x < cx + hw and pos.y >= cy - hh and pos.y < cy + hh then
        return (pos.x - cx) ^ 2 + (pos.y - cy) ^ 2
    end
    return nil
end

--- 7.3: o ponto está dentro do retângulo (toque exato)?
function Style.inside(r, pos)
    return r and pos and r.x and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

return Style
