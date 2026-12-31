-- Runs all tests:            cd repouso.koplugin && luajit tests/run_all.lua
-- Just one:                  luajit tests/run_all.lua test_ics
-- Needs luafilesystem. Each file runs in its own process.
package.path = "./?.lua;./lib/?.lua;./tests/?.lua;" .. package.path
local FILES = { "test_ics", "test_store", "test_extras", "test_books", "test_view", "test_panels", "test_screensaver", "test_updater", "test_simpleui", "test_perf", "test_features", "test_globals", "test_dark", "test_mindwtr", "test_v29", "test_v210", "test_v3", "test_v301", "test_v31", "test_v34", "test_v35", "test_v36", "test_v37", "test_v38", "test_v39", "test_v310", "test_v3101", "test_v40", "test_v40_lock", "test_v40_sync", "test_fuzz", "test_v45", "test_v46", "test_v461", "test_v47", "test_v471", "test_v48", "test_v481", "test_v482", "test_v483", "test_v484", "test_v487", "test_v488", "test_v50", "test_v51", "test_v52", "test_v53", "test_v531", "test_v54_sweep", "test_v54", "test_v541", "test_v542", "test_v55", "test_v56", "test_v57", "test_v571", "test_v58", "test_v59", "test_coexist", "test_v60", "test_v601", "test_v602", "test_v603", "test_v61", "test_v62", "test_v63", "test_v64", "test_v65", "test_v66", "test_v661", "test_v662", "test_v665", "test_v666", "test_v667", "test_v668", "test_v70", "test_v70b", "test_v701", "test_v702", "test_v703", "test_v704", "test_v705", "test_v706", "test_v707", "test_v71", "test_v72", "test_v73", "test_v73_qa", "test_v73_ui", "test_v75", "test_v751", "test_v753", "test_v754", "test_v760", "test_v760b", "test_v761", "test_v763", "test_v764", "test_v765", "test_v766", "test_v767", "test_v768", "test_v769", "test_v770", "test_v771", "test_v780", "test_v790", "test_v792", "test_v7100", "test_v7120_ink", "test_v7120_cards", "test_v7132_agenda", "test_v7140_fill", "test_v7141_select", "test_v7150_cards", "test_v7160_stand", "test_v7160_menu", "test_v7180_sources", "test_v7201", "test_v7210", "test_v7220", "test_v7221", "test_v7221_folder", "test_v7230", "test_v7230_note", "test_v7230_games", "test_v7230_stability", "test_v7240_memory", "test_v7240_audit", "test_v7240_pages", "test_v7250_pages", "test_v7260_order", "test_v7260_recipe_screens", "test_v7260_recipe_sleep", "test_v7260_recipe_time", "test_v7261", "test_v7270", "test_v7270_pen", "test_v7280_integration", "test_v7280_screens", "test_v7280_stability", "test_v7280_design", "test_v7280_data", "test_v7280_agenda", "test_v7280_texts", "test_v7290_fixes", "test_v7290_use", "test_v7290_drawing", "test_v7300_fixes", "test_v7300_network", "test_v7300_use", "test_v7310_code", "test_v7310_security", "test_v7310_integration", "test_v7310_design", "test_v7310_use", "test_v7310_removals", "test_v7310_panel", "test_v7310_network", "test_v7320_integra", "test_v7320_qa", "test_v7320_uiux", "test_v7320_estab", "test_v7320_otim", "test_v7320_sleep", "test_v7320_settings", "test_v7320_agenda", "test_v7330_leitura", "test_v7330_toque", "test_v7331_contas", "test_v7331_letra", "test_v7342_battery", "test_v7341_ink", "test_v7340_abas", "test_v7340_qa", "test_v7340_spoiler", "test_v7340_telas", "test_v7342_redraw", "test_v7260_improvements", "test_v7260_today", "test_v7240_modules", "test_v7240_menus", "test_v7240_security", "test_v7240_clock", "test_v7240_notes", "test_v7240_use", "test_v7240_access", "test_v7250_options", "test_v7260_same_page", "test_v7260_card_modules", "test_v7260_auto_sleep", "test_v7260_pomodoro", "test_v7260_recipe_data", "test_v7260_receive", "test_v7260_audit", "test_v7260_audit2", "test_v7260_lean", "test_v7200_clock", "test_v7190_offline", "test_v7190_tls", "test_koreader_api", "test_v7260_lean_menus" }

local one = arg and arg[1]
if one then
    local T = require("testlib")
    local ok, err = xpcall(function() require(one) end, debug.traceback)
    if not ok then
        T.failed = T.failed + 1
        print("ERRO em " .. one .. ": " .. tostring(err))
    end
    local okS, S = pcall(require, "stubs")
    -- group measured and then enlarged: on the Kindle painting breaks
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

-- "all" mode: one process per file (plugin state isolated)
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
