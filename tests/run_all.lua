-- Executa todos os testes:   cd repouso.koplugin && luajit tests/run_all.lua
-- Um só:                     luajit tests/run_all.lua test_ics
-- Precisa de luafilesystem. Cada arquivo roda num processo próprio.
package.path = "./?.lua;./lib/?.lua;./tests/?.lua;" .. package.path
local FILES = { "test_ics", "test_store", "test_extras", "test_books", "test_view", "test_panels", "test_screensaver", "test_updater", "test_simpleui", "test_perf", "test_features", "test_globals", "test_dark", "test_mindwtr", "test_v29", "test_v210", "test_v3", "test_v301", "test_v31", "test_v34", "test_v35", "test_v36", "test_v37", "test_v38", "test_v39", "test_v310", "test_v3101", "test_v40", "test_v40_lock", "test_v40_sync", "test_fuzz", "test_v45", "test_v46", "test_v461", "test_v47", "test_v471", "test_v48", "test_v481", "test_v482", "test_v483", "test_v484", "test_v487", "test_v488", "test_v50", "test_v51", "test_v52", "test_v53", "test_v531", "test_v54_sweep", "test_v54", "test_v541", "test_v542", "test_v55", "test_v56", "test_v57", "test_v571", "test_v58", "test_v59", "test_coexist", "test_v60", "test_v601", "test_v602", "test_v603", "test_v61", "test_v62", "test_v63", "test_v64", "test_v65", "test_v66", "test_v661", "test_v662", "test_v665", "test_v666", "test_v667", "test_v668", "test_v70", "test_v70b", "test_v701", "test_v702", "test_v703", "test_v704", "test_v705", "test_v706", "test_v707", "test_v71", "test_v72", "test_v73", "test_v73_qa", "test_v73_ui", "test_v75", "test_v751", "test_v753", "test_v754", "test_v760", "test_v760b", "test_v761", "test_v763", "test_v764", "test_v765", "test_v766", "test_v767", "test_v768", "test_v769", "test_v770", "test_v771", "test_v780", "test_v790", "test_v792", "test_v7100", "test_v7120_ink", "test_v7120_cards", "test_v7132_agenda", "test_v7140_fill", "test_v7141_select", "test_v7150_cards", "test_v7160_stand", "test_v7160_menu", "test_v7180_origens", "test_v7200_notas", "test_v7201", "test_v7210", "test_v7220", "test_v7221", "test_v7221_pasta", "test_v7230", "test_v7230_nota", "test_v7230_jogos", "test_v7230_estab", "test_v7240_memoria", "test_v7240_auditoria", "test_v7240_paginas", "test_v7250_paginas", "test_v7260_ordem", "test_v7260_receitas_telas", "test_v7260_receitas_descanso", "test_v7260_receitas_tempo", "test_v7261", "test_v7270", "test_v7270_caneta", "test_v7280_integracao", "test_v7280_telas", "test_v7280_estabilidade", "test_v7280_design", "test_v7280_dados", "test_v7280_agenda", "test_v7280_textos", "test_v7290_defeitos", "test_v7290_uso", "test_v7290_desenho", "test_v7300_defeitos", "test_v7300_rede", "test_v7300_uso", "test_v7310_codigo", "test_v7310_seguranca", "test_v7310_integracao", "test_v7310_design", "test_v7310_uso", "test_v7310_tira", "test_v7310_tela", "test_v7310_rede", "test_v7260_melhorias", "test_v7260_hoje", "test_v7240_modulos", "test_v7240_menus", "test_v7240_seg", "test_v7240_relogio", "test_v7240_notas", "test_v7240_uso", "test_v7240_acesso", "test_v7250_opcoes", "test_v7260_mesma_pagina", "test_v7260_modulos_cartoes", "test_v7260_descanso_auto", "test_v7260_pomodoro", "test_v7260_receitas_dados", "test_v7260_receber", "test_v7260_auditoria", "test_v7260_auditoria2", "test_v7260_enxuto", "test_v7200_relogio", "test_v7190_queda", "test_v7190_tls", "test_koreader_api", "test_v7260_menus_enxutos" }

local one = arg and arg[1]
if one then
    local T = require("testlib")
    local ok, err = xpcall(function() require(one) end, debug.traceback)
    if not ok then
        T.failed = T.failed + 1
        print("ERRO em " .. one .. ": " .. tostring(err))
    end
    local okS, S = pcall(require, "stubs")
    -- grupo medido e depois aumentado: no Kindle a pintura quebra
    if okS and S.late_inserts and #S.late_inserts > 0 then
        local seen, list = {}, {}
        for _, w in ipairs(S.late_inserts) do if not seen[w] then seen[w] = true; list[#list + 1] = w end end
        T.failed = T.failed + 1
        print("  FALHOU [grupos] filho incluído depois da medida:\n    " .. table.concat(list, "\n    "))
    end
    if okS and package.loaded["stubs"] and S.cleanup then S.cleanup() end
    print(string.format("RESULTADO %d %d", T.passed, T.failed))
    os.exit(T.failed == 0 and 0 or 1)
end

-- modo "todos": um processo por arquivo (estado do plugin isolado)
local interp = arg and arg[-1] or "luajit"
local total_ok, total_fail = 0, 0
for _, f in ipairs(FILES) do
    local p = io.popen(string.format("%s tests/run_all.lua %s 2>&1", interp, f))
    local out = p:read("*a"); p:close()
    local a, b = out:match("RESULTADO (%d+) (%d+)")
    io.write((out:gsub("RESULTADO %d+ %d+\n?", "")))
    if a then
        total_ok, total_fail = total_ok + tonumber(a), total_fail + tonumber(b)
    else
        total_fail = total_fail + 1
        print("  (processo terminou sem resultado: " .. f .. ")")
    end
end
print(string.format("\n%d ok, %d falhas", total_ok, total_fail))
os.exit(total_fail == 0 and 0 or 1)
