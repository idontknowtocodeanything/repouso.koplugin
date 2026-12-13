--[[--
Traduções do Repouso (inglês e espanhol).

T("texto em português") devolve o texto no idioma escolhido; sem tradução,
devolve o próprio português. O idioma segue o do KOReader ("auto") ou o
escolhido em Repouso › Tela e aparência › Idioma.
]]
local I18n = { lang = "pt" }

local EN, ES = {}, {}
I18n.DICT = { en = EN, es = ES }

--- Acrescenta pares { pt, en, es } aos dicionários.
local function add(list)
    for _, row in ipairs(list) do
        if row[2] then EN[row[1]] = row[2] end
        if row[3] then ES[row[1]] = row[3] end
    end
end
I18n.add = add

function I18n.T(s)
    if type(s) ~= "string" then return s end
    local d = I18n.DICT[I18n.lang]
    return d and d[s] or s
end

--- Texto montado na hora ("Rótulo: valor"): traduz inteiro, senão rótulo e valor
--- separadamente. Números e nomes que não estão no dicionário ficam como estão.
-- com números: "Calor a partir de 30°" procura "Calor a partir de %d°"
-- devolve o texto traduzido e se havia tradução (mesmo que igual ao português)
local function withNumbers(s)
    local d = I18n.DICT[I18n.lang]
    if not d then return s, false end
    if d[s] then return d[s], true end
    local nums = {}
    local key = s:gsub("%d+", function(n) nums[#nums + 1] = n; return "%d" end)
    local t = #nums > 0 and d[key]
    if not t then return s, false end
    local i = 0
    return (t:gsub("%%d", function() i = i + 1; return nums[i] or "" end)), true
end

function I18n.dynamic(s)
    if type(s) ~= "string" or I18n.lang == "pt" then return s end
    local whole, found = withNumbers(s)
    if found then return whole end
    local label, value = s:match("^(.-): (.*)$")
    if not label then return s end
    local tl, known = withNumbers(label)
    if not known then return s end
    return tl .. ": " .. (withNumbers(value))
end

--- "pt", "en" ou "es" a partir de um código do KOReader ("pt_BR", "en", "es_AR"...).
--- Outros idiomas usam inglês.
function I18n.fromCode(code)
    code = type(code) == "string" and code:lower() or ""
    if code == "" or code == "c" then return "en" end
    if code:sub(1, 2) == "pt" then return "pt" end
    if code:sub(1, 2) == "es" then return "es" end
    return "en"
end

--- Idioma do KOReader ("en" se não estiver definido).
function I18n.koreaderLanguage()
    local code
    pcall(function() code = G_reader_settings and G_reader_settings:readSetting("language") end)
    return I18n.fromCode(code)
end

--- choice: "auto" | "pt" | "en" | "es"
function I18n.setLanguage(choice)
    if choice == "pt" or choice == "en" or choice == "es" then
        I18n.lang = choice
    else
        I18n.lang = I18n.koreaderLanguage()
    end
    return I18n.lang
end

-- Nomes de dias e meses (os outros textos ficam em repouso_i18n_texts.lua)
I18n.WEEKDAYS = {
    pt = { "domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado" },
    en = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" },
    es = { "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado" },
}
I18n.WEEKDAYS_SHORT = {
    pt = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" },
    en = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
    es = { "dom", "lun", "mar", "mié", "jue", "vie", "sáb" },
}
I18n.MONTHS = {
    pt = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro" },
    en = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
    es = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre" },
}
I18n.MONTHS_SHORT = {
    pt = { "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez" },
    en = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" },
    es = { "ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic" },
}

function I18n.names(kind)
    local t = I18n[kind]
    return t and (t[I18n.lang] or t.pt) or {}
end

--- "sexta-feira, 11 de dezembro" / "Friday, December 11" / "viernes, 11 de diciembre"
function I18n.longDate(t)
    local d = os.date("*t", t)
    local wd, mo = I18n.names("WEEKDAYS")[d.wday], I18n.names("MONTHS")[d.month]
    if I18n.lang == "en" then return string.format("%s, %s %d", wd, mo, d.day) end
    return string.format("%s, %d de %s", wd, d.day, mo)
end

-- os textos traduzidos ficam num arquivo à parte (falha nele não derruba nada)
pcall(function() require("repouso_i18n_texts")(add) end)
pcall(function() require("repouso_i18n_menu")(add) end)

return I18n
