--[[--
7.24: a network or server error in one short sentence, with what to do. The
technical text ("host or service not provided…") stays only in the log (Diagnostics).
]]
local T = require("repouso_i18n").T

local NetError = {}
local LATER = "Tente de novo mais tarde."
local WIFI = { "Sem internet.", "Confira o Wi-Fi." }
local SLOW = { "O servidor demorou a responder.", LATER }
local CERT = { "A conexão segura falhou.", "Confira a data e a hora do Kindle." }
local OTHER = { "Não deu certo agora.", LATER }
-- the most specific first (with the sentences of Dashboard.explainError)
local RULES = {
    { "usuário ou senha", { "Usuário ou senha recusados.", "Confira no Armazenamento em nuvem do KOReader." } },
    { "certificado do servidor", { "O certificado do servidor não confere.", "Veja em Testar configuração." } },
    { "HTTP 40[13]", { "O servidor recusou o acesso.", "Confira o usuário e a senha." } },
    { "HTTP 404", { "O servidor não achou o arquivo.", "Confira a pasta escolhida." } },
    { "HTTP 429", { "Muitas consultas ao servidor.", LATER } },
    { "HTTP 5%d%d", { "O servidor está fora do ar.", LATER } },
    { "servidor fora do ar", { "O servidor está fora do ar.", LATER } },
    { "[Cc]ertificat", CERT },
    { "[Hh]andshake", CERT },
    { "data e a hora", CERT },
    { "[Tt]imeout", SLOW },
    { "wantread", SLOW },
    { "closed", SLOW },
    { "conexão lenta", SLOW },
    { "tempo esgotado", SLOW },
    { "refused", { "O servidor recusou a conexão.", "Confira o endereço." } },
    { "recusou a conexão", { "O servidor recusou a conexão.", "Confira o endereço." } },
    { "host not found", WIFI },
    { "not known", WIFI },
    { "not provided", WIFI },
    { "[Tt]emporary failure", WIFI },
    { "[Uu]nreachable", WIFI },
    { "[Nn]o route", WIFI },
    { "[Nn]etwork is down", WIFI },
    { "falha de rede", WIFI },
    { "sem internet", WIFI },
}
-- from here on the text is the network library's
local WRAPPED = { "^não deu para baixar as tarefas: ", "^o servidor não aceitou a gravação: " }

--- The sentence to show. `opts`: own = the error may be a reason of ours ("the
--- task was already done"): with no rule, appears as is; queued = already
--- stored and goes by itself (without "try again").
function NetError.text(err, opts)
    err, opts = tostring(err or ""), opts or {}
    local own = opts.own and err ~= "" and not err:find("%.lua:%d")
    for _, p in ipairs(WRAPPED) do if err:find(p) then own = false end end
    local hit
    for _, r in ipairs(RULES) do if err:find(r[1]) then hit = r[2]; break end end
    if not hit then
        if own then return T(err) end
        hit = OTHER
    end
    if opts.queued and hit[2] == LATER then return T(hit[1]) end
    return T(hit[1]) .. " " .. T(hit[2])
end

--- 7.28: is the error from the password or the connection? Typing another path would not fix it.
function NetError.notPath(err)
    err = tostring(err or "")
    if err:find("HTTP 404") or err:find("HTTP 5%d%d") then return false end
    for _, r in ipairs(RULES) do if err:find(r[1]) then return true end end
    return false
end

return NetError
