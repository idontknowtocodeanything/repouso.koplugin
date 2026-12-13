-- Decodificador JSON mínimo, só para os testes (o KOReader tem o rapidjson).
local M = {}
function M.decode(s)
    local i = 1
    local function ws() i = s:find("[^ \t\r\n]", i) or #s + 1 end
    local val
    local function str()
        local out, j = {}, i + 1
        while true do
            local c = s:sub(j, j)
            if c == "" then error("string sem fim") end
            if c == '"' then i = j + 1; return table.concat(out) end
            if c == "\\" then
                local e = s:sub(j + 1, j + 1)
                if e == "u" then
                    local cp = tonumber(s:sub(j + 2, j + 5), 16)
                    if cp < 128 then out[#out + 1] = string.char(cp)
                    elseif cp < 2048 then out[#out + 1] = string.char(192 + math.floor(cp / 64), 128 + cp % 64)
                    else out[#out + 1] = string.char(224 + math.floor(cp / 4096), 128 + math.floor(cp / 64) % 64, 128 + cp % 64) end
                    j = j + 6
                else
                    out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e
                    j = j + 2
                end
            else out[#out + 1] = c; j = j + 1 end
        end
    end
    function val()
        ws()
        local c = s:sub(i, i)
        if c == "{" then
            local t = {}; i = i + 1; ws()
            if s:sub(i, i) == "}" then i = i + 1; return t end
            while true do
                ws(); local k = str(); ws()
                assert(s:sub(i, i) == ":", "esperava :"); i = i + 1
                t[k] = val(); ws()
                local d = s:sub(i, i); i = i + 1
                if d == "}" then return t end
                assert(d == ",", "esperava ,")
            end
        elseif c == "[" then
            local t = {}; i = i + 1; ws()
            if s:sub(i, i) == "]" then i = i + 1; return t end
            while true do
                t[#t + 1] = val(); ws()
                local d = s:sub(i, i); i = i + 1
                if d == "]" then return t end
                assert(d == ",", "esperava ,")
            end
        elseif c == '"' then return str()
        elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
        elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
        else
            local n = s:match("^-?[%d%.eE+-]+", i)
            assert(n, "valor inválido")
            i = i + #n
            return tonumber(n)
        end
    end
    local r = val(); ws()
    assert(i > #s, "sobrou texto")
    return r
end
return M
