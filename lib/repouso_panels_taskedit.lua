--[[--
7.9: edit a Mindwtr task from Repouso: name, due date, start
day and description. A window with large buttons (finger, no pen); each
field opens the keyboard or date picker. "Salvar" writes like the other
changes (Feita, Amanhã): downloads data.json, replaces only that task's
fields, checks and writes; without Wi-Fi, it is queued.

Loaded by repouso_panels.lua: require("repouso_panels_taskedit")(Panels, P).
]]
return function(Panels, deps)
local UIManager = deps.UIManager
local T = deps.T

local DESC_EDIT_MAX = 4000 -- the description stored on the Kindle is truncated at this

-- due date stored in UTC (…Z): the local day, the same the list shows
local function localDay(s) return require("repouso_mindwtr").localDay(s) end
local function shown(s)
    if s == "" then return T("nenhum") end
    local y, m, d = s:match("^(%d+)%-(%d+)%-(%d+)$")
    if not y then return s end
    local t = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }
    return os.date("%d/%m", t) .. (tonumber(y) ~= tonumber(os.date("%Y")) and ("/" .. y) or "")
end
local function plus(days)
    local n = os.date("*t")
    return os.date("%Y-%m-%d", os.time{ year = n.year, month = n.month, day = n.day + days, hour = 12 })
end
local function cut(s, n)
    s = tostring(s or ""):gsub("\n", " ")
    if #s <= n then return s end
    return s:sub(1, n):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…"
end

--- What changed between `a` (as it was) and `b` (as it is): the fields to write.
function Panels.taskEditDiff(a, b)
    local out, any = {}, false
    for _, k in ipairs({ "title", "due", "start", "description" }) do
        if b[k] ~= nil and b[k] ~= a[k] then out[k] = b[k]; any = true end
    end
    return any and out or nil
end

--- The editing start values (with what already awaits Wi-Fi on top).
function Panels.taskEditStart(plugin, it, d)
    local st = { title = it.title or "", due = localDay(it.due_raw), start = localDay(it.start),
        description = d and d.description or "" }
    local queued = d and d.id and require("repouso_mwqueue").edits(plugin, d.id)
    for k, v in pairs(queued or {}) do st[k] = v end
    return st
end

function Panels.editTask(plugin, it, d, back, after)
    if not (d and d.id) then return end
    local orig = Panels.taskEditStart(plugin, it, d)
    local cur = {}
    for k, v in pairs(orig) do cur[k] = v end
    -- a too long description arrived truncated: editing here would erase the rest
    local desc_cut = #(orig.description or "") >= DESC_EDIT_MAX
    local ButtonDialog = require("ui/widget/buttondialog")
    local Safe = require("repouso_safe")
    local dlg
    local show

    local function typeText(title, key, multi)
        local InputDialog = require("ui/widget/inputdialog")
        local input
        input = InputDialog:new{
            title = title,
            input = cur[key] or "",
            allow_newline = multi or nil,
            buttons = require("repouso_popup").tall(Safe.buttons({{
                { text = T("Cancelar"), id = "close", callback = function() UIManager:close(input); show() end },
                { text = T("Pronto"), is_enter_default = not multi or nil, callback = function()
                    local v = (input:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    UIManager:close(input)
                    if key == "title" and v == "" then
                        UIManager:show(require("ui/widget/infomessage"):new{
                            text = T("A tarefa precisa de um nome."),
                            timeout = 3,
                        })
                    else
                        cur[key] = v
                    end
                    show()
                end },
            }}, "Janela editar tarefa")),
        }
        UIManager:show(input)
        pcall(input.onShowKeyboard, input)
    end

    local function pickDate(title, key)
        local choose
        local function set(v) UIManager:close(choose); cur[key] = v; show() end
        local rows = {
            { { text = T("Hoje"), callback = function() set(plus(0)) end },
              { text = T("Amanhã"), callback = function() set(plus(1)) end } },
            { { text = T("Em uma semana"), callback = function() set(plus(7)) end },
              { text = T("Escolher a data…"), callback = function()
                UIManager:close(choose)
                local y, m, dd = (cur[key] ~= "" and cur[key] or plus(0)):match("^(%d+)%-(%d+)%-(%d+)$")
                local DateTimeWidget = require("ui/widget/datetimewidget")
                UIManager:show(DateTimeWidget:new{
                    year = tonumber(y), month = tonumber(m), day = tonumber(dd),
                    ok_text = T("Pronto"), title_text = title,
                    callback = function(w)
                        cur[key] = string.format("%04d-%02d-%02d", w.year, w.month, w.day)
                        show()
                    end,
                    cancel_callback = function() show() end,
                })
            end } },
            { { text = T("‹ Voltar"), callback = function() UIManager:close(choose); show() end },
              { text = T("Sem data"), callback = function() set("") end } },
        }
        choose = ButtonDialog:new{ title = title, title_align = "center", info_face = require("repouso_popup").titleFace(),
            buttons = require("repouso_popup").tall(rows),
            tap_close_callback = function() show() end } -- tapping outside = Voltar
        UIManager:show(choose)
    end

    local function save()
        local fields = Panels.taskEditDiff(orig, cur)
        if not fields then return end
        if fields.description and desc_cut then fields.description = nil end
        if not next(fields) then return end
        local id = d.id
        -- 7.9.2: what was already queued goes along (otherwise the old edit,
        -- sent later, undid this one)
        local Queue = require("repouso_mwqueue")
        for k, v in pairs(Queue.edits(plugin, id) or {}) do if fields[k] == nil then fields[k] = v end end
        -- 7.28: what each field had: if it changes on the server before sending, the server's stays
        local base = { title = it.title or "", due = localDay(it.due_raw), start = localDay(it.start),
            description = d.description or "" }
        for k, v in pairs(base) do
            if fields[k] ~= nil and fields["base_" .. k] == nil then fields["base_" .. k] = v end
        end
        Panels.mindwtrWrite(plugin, "editar tarefa", function(dir, url, user, pass)
            local ok, err, lost = require("repouso_mindwtr").edit(dir, url, user, pass, id, fields)
            if not lost then return ok, err end
            local note = Queue.keepText(plugin, base.title, lost, T("mudou no Mindwtr antes do envio"))
            if not note then return nil, "não deu para guardar o texto numa nota local (cartão cheio?)" end
            return ok, err, note
        end, T("Tarefa alterada. O Mindwtr recebe na próxima sincronização."), T("Não deu para alterar: "),
            { op = "edit", id = id, title = cur.title, fields = fields, again = show }, after)
    end

    show = function()
        local changed = Panels.taskEditDiff(orig, cur) ~= nil
        local rows = {
            { { text = T("Nome") .. ": " .. cut(cur.title, 40), align = "left",
                callback = function() UIManager:close(dlg); typeText(T("Nome da tarefa"), "title") end } },
            { { text = T("Prazo") .. ": " .. shown(cur.due),
                callback = function() UIManager:close(dlg); pickDate(T("Prazo"), "due") end },
              { text = T("Começa") .. ": " .. shown(cur.start),
                callback = function() UIManager:close(dlg); pickDate(T("Começa"), "start") end } },
            { { text = desc_cut and T("Descrição longa: edite no Mindwtr")
                    or (T("Descrição") .. ": " .. (cur.description ~= "" and cut(cur.description, 32) or T("nenhuma"))),
                enabled = not desc_cut, align = "left",
                callback = function() UIManager:close(dlg); typeText(T("Descrição"), "description", true) end } },
            { { text = T("Cancelar"), callback = function()
                    UIManager:close(dlg)
                    if back then back() end
                end },
              { text = T("Salvar"), enabled = changed, callback = function()
                    UIManager:close(dlg)
                    Safe.call("editar tarefa", save)
                end } },
        }
        dlg = ButtonDialog:new{
            title = T("Editar tarefa"),
            title_align = "center", info_face = require("repouso_popup").titleFace(),
            buttons = require("repouso_popup").tall(rows),
            dismissable = not changed,
            tap_close_callback = back,
        } -- with changes, only Cancelar or Salvar close
        UIManager:show(dlg)
    end
    show()
end

end
