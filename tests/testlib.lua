-- Mini framework de testes (sem dependências).
local T = { passed = 0, failed = 0, current = "" }

local function fmt(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function T.suite(name) T.current = name; print("== " .. name) end

function T.eq(got, expected, msg)
    if got == expected then
        T.passed = T.passed + 1
    else
        T.failed = T.failed + 1
        print(string.format("  FALHOU [%s] %s\n    esperado: %s\n    obtido:   %s",
            T.current, msg or "", fmt(expected), fmt(got)))
    end
end

function T.ok(cond, msg) T.eq(not not cond, true, msg) end

function T.list(got, expected, msg)
    T.eq(table.concat(got, ", "), table.concat(expected, ", "), msg)
end

return T
