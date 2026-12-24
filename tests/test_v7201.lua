-- 7.20.1: nomes no idioma escolhido, letra mínima e a pergunta do Pomodoro.
local T = require("testlib")
require("stubs")
local I18n = require("repouso_i18n")
local Panels = require("repouso_panels")
local Weather = require("repouso_weather")
local Focus = require("repouso_standfocus")
local Style = require("repouso_style")
local lang = I18n.lang
local function at(m, d, h) return os.time{ year = 2026, month = m, day = d, hour = h or 0 } end
local one = { start = at(3, 10), finish = at(3, 11), all_day = true }
local days = { start = at(12, 11), finish = at(12, 14), all_day = true }
local cross = { start = at(1, 30), finish = at(2, 3), all_day = true }

T.suite("7.20.1: meses, dias e UV no idioma escolhido")
for _, w in ipairs({
    { "pt", "Março 2026", "DSTQQSS", "Dia todo · terça-feira, 10 de março", "11 a 13 de dezembro (dia todo)",
        "30 de janeiro a 2 de fevereiro (dia todo)", "UV muito alto hoje (9)" },
    { "en", "March 2026", "SMTWTFS", "All day · Tuesday, March 10", "December 11 – 13 (all day)",
        "January 30 – February 2 (all day)", "UV very high today (9)" },
    { "es", "Marzo 2026", "DLMMJVS", "Todo el día · martes, 10 de marzo", "11 a 13 de diciembre (todo el día)",
        "30 de enero a 2 de febrero (todo el día)", "UV muy alto hoy (9)" },
}) do
    I18n.lang = w[1]
    T.eq(Panels.monthData({}, at(3, 10, 12), 0).title, w[2], w[1] .. ": o título do mês")
    T.eq(table.concat(I18n.weekLetters()), w[3], w[1] .. ": as letras da semana")
    T.eq(Panels.eventWhen(one), w[4], w[1] .. ": um dia todo")
    T.eq(Panels.eventWhen(days), w[5], w[1] .. ": vários dias")
    T.eq(Panels.eventWhen(cross), w[6], w[1] .. ": de um mês a outro")
    T.eq(Weather.uvText({ daily = { { date = at(3, 10, 12), uv = 9 } } }, at(3, 10, 9)), w[7], w[1] .. ": o aviso de UV")
end
I18n.lang = lang

T.suite("7.20.1: a letra pequena não passa do mínimo")
for _, r in ipairs({ 0.019, 0.020, 0.021, 0.024 }) do
    T.ok(Style.fsize(r, 12, 0.8) >= 12, r .. ": 12 px ou mais")
end

T.suite("7.20.1: parar o Pomodoro pergunta antes")
local scr = {}
Focus.start(scr)
local cell = Focus.menuCell(scr)
T.ok(cell.page and not cell.fn and scr.focus, "o botão abre a pergunta")
scr.menu = cell.page
local rows = Focus.cardRows(scr)
T.ok(rows[1][1].label and #rows[2] == 2, "Parar ou Cancelar")
T.ok(rows[2][2].close and not rows[2][2].fn, "Cancelar só fecha")
rows[2][1].fn(); T.ok(scr.focus == nil, "Parar encerra")
