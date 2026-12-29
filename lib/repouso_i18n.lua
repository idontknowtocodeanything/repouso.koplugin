--[[--
Repouso translations (English and Spanish).

T("texto em português") returns the text in the chosen language; without a
translation, returns the Portuguese itself. The language follows KOReader's ("auto")
or the one chosen in Repouso › Advanced › Language.
]]
local I18n = { lang = "pt" }

-- Texts per language, read on first use: in Portuguese none of this takes
-- memory; in English or Spanish, only the language in use.
local FILES = { "repouso_i18n_texts", "repouso_i18n_cards", "repouso_i18n_menu", "repouso_i18n_recipes", "repouso_i18n_help" }
local COLUMN = { en = 2, es = 3 }

local function load(lang)
    local col, dict = COLUMN[lang], {}
    local function add(list) -- pairs { pt, en, es }
        for _, row in ipairs(list) do
            if row[col] then dict[row[1]] = row[col] end
        end
    end
    for _, name in ipairs(FILES) do -- a failure in one file does not bring down the others
        pcall(function() require(name)(add) end)
        package.loaded[name] = nil -- the tables of the three languages leave memory
    end
    return dict
end

I18n.DICT = setmetatable({}, { __index = function(t, lang)
    if not COLUMN[lang] then return nil end
    local dict = load(lang)
    rawset(t, lang, dict)
    return dict
end })

function I18n.T(s)
    if type(s) ~= "string" or I18n.lang == "pt" then return s end
    local d = I18n.DICT[I18n.lang]
    return d and d[s] or s
end

--- Text built on the fly ("Label: value"): translates whole, otherwise label and value
--- separately. Numbers and names not in the dictionary stay as they are.
-- with numbers: "Calor a partir de 30°" looks for "Calor a partir de %d°"
-- returns the translated text and whether there was a translation (even if equal to Portuguese)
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

--- 7.28: short sentences joined ("2 notas baixadas, 1 enviada", "HTTP 404 → confira
--- a URL"): each in the language; one not in the dictionary stays as is.
function I18n.list(s)
    if type(s) ~= "string" or I18n.lang == "pt" then return s end
    for _, sep in ipairs({ " → ", ": ", ", " }) do
        local whole, found = withNumbers(s)
        if found then return whole end
        local a, b = s:find(sep, 1, true)
        if a then return I18n.list(s:sub(1, a - 1)) .. sep .. I18n.list(s:sub(b + 1)) end
    end
    return (withNumbers(s))
end

--- "pt", "en" or "es" from a KOReader code ("pt_BR", "en", "es_AR"...).
--- Other languages use English.
function I18n.fromCode(code)
    code = type(code) == "string" and code:lower() or ""
    if code == "" or code == "c" then return "en" end
    if code:sub(1, 2) == "pt" then return "pt" end
    if code:sub(1, 2) == "es" then return "es" end
    return "en"
end

--- KOReader language ("en" if not set).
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
    for lang in pairs(COLUMN) do
        if lang ~= I18n.lang then rawset(I18n.DICT, lang, nil) end
    end
    local _ = I18n.DICT[I18n.lang] -- reads now: the sleep screen cannot read disk
    return I18n.lang
end

-- Day and month names (the other texts are in repouso_i18n_texts.lua)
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

--- 7.20.1: the same names in a table that follows the chosen language.
function I18n.live(kind)
    return setmetatable({}, { __index = function(_, k) return I18n.names(kind)[k] end })
end

--- 7.20.1: the letters atop the calendar, Sunday to Saturday: D S T Q Q S S.
function I18n.weekLetters()
    local out = {}
    for i, n in ipairs(I18n.names("WEEKDAYS_SHORT")) do out[i] = n:sub(1, 1):upper() end
    return out
end

--- 7.34: "30/12", or "30/12/2025" when it is not the year of `now`.
function I18n.shortDate(t, now)
    return os.date(os.date("%Y", t) == os.date("%Y", now) and "%d/%m" or "%d/%m/%Y", t)
end

--- 7.20.1: "11 de dezembro" / "December 11" / "11 de diciembre"
function I18n.dayMonth(t)
    local d = os.date("*t", t)
    local mo = I18n.names("MONTHS")[d.month]
    if I18n.lang == "en" then return string.format("%s %d", mo, d.day) end
    return string.format("%d de %s", d.day, mo)
end

--- "sexta-feira, 11 de dezembro" / "Friday, December 11" / "viernes, 11 de diciembre"
function I18n.longDate(t)
    local d = os.date("*t", t)
    local wd, mo = I18n.names("WEEKDAYS")[d.wday], I18n.names("MONTHS")[d.month]
    if I18n.lang == "en" then return string.format("%s, %s %d", wd, mo, d.day) end
    return string.format("%s, %d de %s", wd, d.day, mo)
end

return I18n
