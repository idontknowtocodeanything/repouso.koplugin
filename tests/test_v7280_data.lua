-- 7.28: what the person created isn't lost: settings with a full storage, clock
-- behind (drawing and draft), Mindwtr queue and the link coming from the phone.
-- The full storage is /dev/full; with KOREADER_SRC, the reading is KOReader's.
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local lfs = require("libs/libkoreader-lfs")
local UIManager = require("ui/uimanager")
local function ser(v)
    if type(v) == "number" then return string.format("%.10g", v) end
    if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
    local o = {}
    for _, x in ipairs(v) do o[#o + 1] = ser(x) end
    for k, x in pairs(v) do if type(k) == "string" then o[#o + 1] = string.format("[%q]=", k) .. ser(x) end end
    return "{" .. table.concat(o, ",") .. "}"
end
-- the writing is also KOReader's, if available
local real = os.getenv("KOREADER_SRC") and loadfile(os.getenv("KOREADER_SRC") .. "/frontend/dump.lua")
local okr, dump = pcall(real or error)
if not pcall(require, "ffi/util") then package.loaded["ffi/util"] = { orderedPairs = pairs } end
package.loaded["dump"] = okr and type(dump) == "function" and dump or ser

-- the windows shown
local shown = {}
local o_show = UIManager.show
UIManager.show = function(self, w, ...) shown[#shown + 1] = tostring(w and w.text or ""); return o_show(self, w, ...) end
local function told(s)
    local n = 0
    for _, t in ipairs(shown) do if t:find(s, 1, true) then n = n + 1 end end
    return n
end

local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current, plug._closed = plug, nil
plug:setSetting("language", "pt")

---------------------------------------------------------------------------
T.suite("7.28: ajustes com o cartão cheio")
local st = Dashboard._store()
local path = st.file
local tmp, old = path .. ".tmp", path .. ".old"
local src = os.getenv("KOREADER_SRC")
local function openReal()
    local chunk = src and loadfile(src .. "/frontend/luasettings.lua")
    if not chunk then
        for _, p in ipairs({ path, old }) do local ok, t = pcall(dofile, p); if ok and t then return t end end
        return {}
    end
    local quiet = { warn = function() end, dbg = function() end, info = function() end }
    setfenv(chunk, setmetatable({ require = function(n)
        return n == "logger" and quiet or (n == "util" or n == "ffi/util") and {} or require(n)
    end }, { __index = _G }))
    return chunk():open(path).data
end
local function age(p, secs) lfs.touch(p, os.time() - secs) end
local function full(on) os.remove(tmp); if on then assert(lfs.link("/dev/full", tmp, true)) end end
plug:setSetting("hide_words", "palavra um")
T.eq(openReal().hide_words, "palavra um", "o KOReader lê o que gravamos")
T.ok(S.read(path):match("^%-%- " .. path:gsub("%p", "%%%0") .. "\nreturn "), "no mesmo formato")
T.eq(lfs.attributes(tmp, "mode"), nil, "sem provisório sobrando")
age(path, 500)
plug:setSetting("hide_words", "palavra dois")
T.eq(openReal().hide_words, "palavra dois", "gravado")
T.ok(dofile(old).hide_words == "palavra um", "o de antes vira a cópia")
local good, copy = S.read(path), S.read(old)
for i = 1, 4 do
    age(path, 500); full(true)
    plug:setSetting("hide_words", "cheio " .. i)
end
T.eq(S.read(path), good, "cartão cheio, várias vezes: o arquivo fica como estava")
T.eq(S.read(old), copy, "e a cópia também")
T.eq(plug:getSetting("hide_words"), "cheio 4", "o ajuste vale enquanto isso")
T.eq(told("Não deu para gravar os ajustes"), 1, "o aviso aparece uma vez só")
T.ok(Dashboard._soft_dirty and Dashboard._soft_fn, "e a gravação fica para depois")
full(true); S.runScheduled()
T.ok(Dashboard._soft_dirty and Dashboard._soft_fn, "ainda cheio: tenta mais tarde")
T.eq(told("Não deu para gravar os ajustes"), 1, "sem novo aviso")
full(false); S.runScheduled()
T.eq(openReal().hide_words, "cheio 4", "com espaço, grava sozinho")
T.ok(not Dashboard._soft_dirty, "nada pendente")
full(true); plug:setSettings({ hide_words = "de novo" }); full(false)
T.eq(told("Não deu para gravar os ajustes"), 2, "encheu outra vez: avisa outra vez (setSettings)")
T.ok(Dashboard.flushSoft(true) and openReal().hide_words == "de novo", "flushSoft pelo mesmo caminho")
-- locked: no window and no retry until waking
Dashboard._suspended = true
full(true); plug:setSetting("hide_words", "dormindo")
T.eq(told("Não deu para gravar os ajustes"), 2, "bloqueado: nenhuma janela")
full(false); S.runScheduled()
T.ok(openReal().hide_words == "de novo" and Dashboard._soft_dirty, "bloqueado: não grava, espera")
Dashboard._suspended = nil
S.runScheduled()
T.eq(openReal().hide_words, "dormindo", "acordou: grava")

T.suite("7.28: ajustes: um arquivo já cortado")
local Store = require("repouso_store")
S.write(old, "return { hide_words = 'da copia' }\n")
S.write(path, "return { hide_words = 'cor"); age(path, 500)
T.eq(openReal().hide_words, "da copia", "cortado: vale a cópia")
local st2 = Store.wrap(require("luasettings"):open(path))
st2.data = { hide_words = "novo" }
st2:flush()
T.ok(dofile(old).hide_words == "da copia", "o arquivo cortado nunca vira a cópia")
T.eq(dofile(path).hide_words, "novo", "e o novo entra no lugar dele")
-- the rename fails at the end: everything reverts
age(path, 500)
local o_rename = os.rename
os.rename = function(a, b) if a == tmp then return nil, "não" end return o_rename(a, b) end -- luacheck: ignore
st2.data.hide_words = "outro"
T.eq(st2:flush(), false, "a troca falhou: diz que não gravou")
os.rename = o_rename -- luacheck: ignore
T.eq(dofile(path).hide_words, "novo", "e o arquivo continua no lugar")
plug:setSetting("hide_words", nil)

---------------------------------------------------------------------------
T.suite("7.28: relógio atrasado: desenho")
local HN, Ink = require("repouso_handnote"), require("repouso_handnote_ink")
local o_project = package.loaded["ink/project"]
package.loaded["ink/project"] = {
    serializeNotebook = function(nb)
        return "return " .. ser{ v = 2, w = nb.w, h = nb.h, template = nb.template, pages = nb.pages }
    end,
    loads = function(s) return load(s) ~= nil end,
    load = function(p) local c = load(S.read(p) or "", "x", "t", {}); return c and c() end,
}
local Project = package.loaded["ink/project"]
local dir, root = TESTDIR .. "/d728/maos", TESTDIR .. "/d728/lib"
os.execute("mkdir -p '" .. dir .. "' '" .. root .. "'")
local O, book = { root = root, w = 600, h = 800, paper = "lines", gap = 32 }, root .. "/Repouso/" .. Ink.BOOK
local A, T0 = "2026-01-02-101010", os.time() - 100000
local function line(p, y) HN.begin(p, 10, y, 4, 0); HN.extend(p, 200, y); HN.finish(p) end
local function put(p, at) HN.save(dir, A, p); lfs.touch(HN.path(dir, A), at) end
local bump = 0
local function inBook(y)
    local d = Project.load(book)
    local ops = d.pages[1].ops
    ops[#ops + 1] = { kind = "ink", width = 3, pts = { 5, y, 50, y } }
    S.write(book, Project.serializeNotebook(d))
    bump = bump + 10; lfs.touch(book, os.time() + bump)
end
local page = HN.new(580, 640); line(page, 20); put(page, T0)
Ink.sync(dir, O)
page = HN.load(dir, A); line(page, 100); put(page, T0 - 30 * 86400)
local r = Ink.sync(dir, O)
T.ok(r.updated == 1 and #Project.load(book).pages[1].ops == 2, "nota gravada com a hora de antes: vai para o caderno")
r = Ink.sync(dir, O)
T.eq(r.updated + r.sent + r.pulled + r.came, 0, "e uma vez só")
page = HN.load(dir, A); line(page, 140); line(page, 180); put(page, T0 - 60 * 86400)
inBook(300)
r = Ink.sync(dir, O)
T.eq(#HN.load(dir, A).strokes, 4, "mudou dos dois lados, com o relógio atrasado: a daqui fica inteira")
T.ok(r.came == 1 and #HN.list(dir) == 2, "e a de lá vira outra nota")
for _ = 1, 3 do r = Ink.sync(dir, O) end
T.ok(#HN.list(dir) == 2 and r.updated + r.sent + r.pulled + r.came == 0, "sem cópias repetidas nem vai e vem")
-- only the time changed (timezone, file copy): not a change
os.execute("rm -f '" .. dir .. "'/* '" .. book .. "'")
page = HN.new(580, 640); line(page, 20); put(page, T0)
Ink.sync(dir, O)
lfs.touch(HN.path(dir, A), T0 - 3600); inBook(300)
r = Ink.sync(dir, O)
T.ok(r.pulled == 1 and #HN.list(dir) == 1 and #HN.load(dir, A).strokes == 2, "só a hora mudou: o traço de lá entra, sem cópia")
-- the notebook goes to storage before the swap
local Safe, synced = require("repouso_safe"), 0
local o_sync = Safe.syncFile
Safe.syncFile = function(f) synced = synced + 1; return o_sync(f) end
page = HN.load(dir, A); line(page, 400); put(page, T0 + 50); synced = 0
Ink.sync(dir, O)
T.ok(synced >= 1, "o caderno do Ink Away vai para o cartão antes de trocar o nome")
Safe.syncFile = function() return false end
page = HN.load(dir, A); line(page, 420)
Safe.syncFile = o_sync; put(page, T0 + 90); Safe.syncFile = function() return false end
local kept = S.read(book)
local _, why = Ink.sync(dir, O)
Safe.syncFile = o_sync
T.ok(why == "write" and S.read(book) == kept, "cartão cheio: o caderno de antes fica")
package.loaded["ink/project"] = o_project

T.suite("7.28: relógio atrasado: rascunho")
local Draft, DAY = require("repouso_notedraft"), 86400
local NOW, key = os.time(), Draft.key("edit", "Bolo inventado.md")
Draft.save(key, "texto inventado"); lfs.touch(Draft.path(key), 1262304000) -- 2010
T.ok(Draft.prune(NOW) == 0 and Draft.load(key), "o relógio se acertou: o rascunho fica")
T.ok(Draft.prune(NOW + 29 * DAY) == 0 and Draft.load(key), "29 dias depois, ainda")
Draft.save(key, "mexido"); lfs.touch(Draft.path(key), 1262304500)
T.eq(Draft.prune(NOW + 31 * DAY), 0, "mexeu nele: a conta recomeça")
T.eq(Draft.prune(NOW + 10 * DAY), 0, "o relógio voltou: recomeça também")
T.eq(Draft.prune(NOW + 41 * DAY), 1, "30 dias depois de anotado, sai")
Draft.prune(NOW + 42 * DAY)
T.eq(lfs.attributes(Draft.dir() .. "/.velhos", "mode"), nil, "sem rascunho velho, sem lista")

---------------------------------------------------------------------------
T.suite("7.28: fila do Mindwtr")
local Q, M, VN = require("repouso_mwqueue"), require("repouso_mindwtr"), require("repouso_vaultnotes")
plug.mindwtrSource = function() return "http://servidor.exemplo/data.json", "u", "p" end
local body, puts = nil, 0
local http = { request = function(_, o)
    if o.method == "PUT" then body = o.body; puts = puts + 1; return "" end
    return body, nil, 200, { etag = '"1"' }
end }
local function server(fields) body = '{"tasks":[{"id":"t1",' .. fields .. '}]}' end
local function task() return require("json_mini").decode(body).tasks[1] end
local note = VN.localDir(plug) .. "/Edições do Mindwtr.md"
local function noteText() return S.read(note) or "" end

server('"title":"Nome novo do celular","dueDate":"2027-02-09","status":"next","rev":9')
Q.pushEdit(plug, "t1", "Nome do Kindle", { title = "Nome do Kindle", due = "2027-01-02", start = "2027-01-01",
    base_title = "Nome velho", base_due = "2027-02-09", base_start = "" })
local sent, dropped, err, name = Q.flush(plug, http)
T.ok(sent == 1 and dropped == 0 and not err and #Q.list(plug) == 0, "a edição vai")
T.eq(task().title, "Nome novo do celular", "o nome mudou lá: fica o de lá")
T.ok(task().dueDate == "2027-01-02" and task().startTime == "2027-01-01", "o que não mudou lá é trocado")
T.eq(name, "Edições do Mindwtr", "diz a nota")
T.ok(noteText():find("Nome: Nome do Kindle", 1, true) and not noteText():find("Prazo", 1, true), "com o que não entrou")

server('"title":"Tarefa","description":"velha e mais linhas do celular","status":"next","rev":9')
Q.pushEdit(plug, "t1", "Tarefa", { description = "", base_description = "velha" })
puts = 0; _, _, err = Q.flush(plug, http)
T.ok(puts == 0 and not err and #Q.list(plug) == 0 and task().description == "velha e mais linhas do celular",
    "apagada aqui e aumentada lá: fica a de lá")

server('"title":"Nome novo do celular","status":"next","rev":9')
Q.pushEdit(plug, "t1", "X", { title = "Nome antigo da fila" })
Q.flush(plug, http)
T.eq(task().title, "Nome antigo da fila", "uma ação antiga, sem valor de partida, vai como antes")

server('"title":"Tarefa","dueDate":"2027-01-05","status":"next","rev":2')
local before = noteText()
Q.pushEdit(plug, "t1", "Tarefa", { due = "2027-01-06", base_due = "2027-01-05" })
Q.push(plug, "postpone", "t1", "Tarefa")
Q.pushEdit(plug, "t1", "Tarefa", { due = "2027-03-01", base_due = "2027-01-05" })
_, _, err = Q.flush(plug, http)
T.ok(not err and task().dueDate == "2027-03-01" and noteText() == before, "editar, adiar e editar: não é mudança do servidor")
Q.pushEdit(plug, "t1", "Tarefa", { due = "2027-03-09", base_due = "2027-01-05" })
Q.flush(plug, http)
T.eq(task().dueDate, "2027-03-09", "nem o prazo que este Kindle já tinha mudado")

Q.pushEdit(plug, "t1", "A", { title = "um", base_title = "Tarefa" })
Q.pushEdit(plug, "t1", "A", { title = "dois", base_title = "um" })
T.eq(Q.list(plug)[1].fields.base_title, "Tarefa", "edições juntas: vale o primeiro valor de partida")
Q.dropEdit(plug, "t1")

server('"title":"Regar o cacto","status":"done","rev":3')
Q.pushEdit(plug, "t1", "Regar o cacto", { description = "parágrafo longo\ncom duas linhas", base_description = "" })
local item = Q.list(plug)[1]
local o_append = VN.append
VN.append = function() return nil, "cheio" end
_, dropped, err = Q.flush(plug, http)
T.ok(#Q.list(plug) == 1 and err and dropped == 0, "não deu para guardar o texto: a edição continua na fila")
VN.append = o_append
shown = {}
S.runScheduled()
_, dropped, err = Q.flush(plug, http)
Q.notice(name)
T.ok(dropped == 1 and not err and #Q.list(plug) == 0, "tarefa já feita: a edição sai da fila")
T.ok(noteText():find("Regar o cacto", 1, true) and noteText():find("parágrafo longo\ncom duas linhas", 1, true), "com o texto na nota local")
T.ok(told("Edições do Mindwtr") >= 1, "e o aviso diz o nome dela")
before = noteText()
Q.keepText(plug, "Regar o cacto", { description = item.fields.description }, "concluída ou apagada no Mindwtr antes do envio")
T.eq(noteText(), before, "um envio repetido não a escreve de novo")
Q.pushEdit(plug, "t1", "Regar o cacto", { due = "2027-01-02", base_due = "" })
_, dropped, _, name = Q.flush(plug, http)
T.ok(dropped == 1 and not name and noteText() == before, "só uma data: sem nota")
-- from the separate process, the name reaches KOReader
shown = {}
plug:applyJobResult({ diag = { mindwtr_queue_note = "1\tEdições do Mindwtr" } }, {})
T.ok(told("Edições do Mindwtr") == 1, "do processo separado: avisa ao voltar")

-- direct writing (with Wi-Fi)
server('"title":"Do celular","status":"next","rev":3')
puts = 0
local ok, e2, lost = M.edit(plug:icsDir(), "http://servidor.exemplo/data.json", "u", "p", "t1",
    { title = "Do Kindle", base_title = "Velho" }, http)
T.ok(ok and not e2 and lost.title == "Do Kindle" and puts == 0 and task().title == "Do celular", "direto: fica o de lá, e volta o que não entrou")

---------------------------------------------------------------------------
T.suite("7.28: o link do celular")
local got = require("repouso_recipe_inbox").take("https://receitas.exemplo.com.br/bolo-inventado")
local entries = (openReal().recipes_inbox or {}).entries or {}
T.ok(got and got.wait and entries[got.wait:sub(2)], "já está no cartão, sem esperar")
UIManager.show = o_show
