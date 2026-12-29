-- Writes files.txt, the list the updater reads when GitHub's API refuses:
--     luajit tests/files_list.lua
-- Run it before each commit that changes the plugin (test_v7300_network checks).
package.path = "./?.lua;./lib/?.lua;./tests/?.lua;" .. package.path

local List = {}

--- The text files.txt must have for the plugin in the current folder; nil without git.
function List.build(files)
    local names = os.tmpname()
    local f = assert(io.open(names, "w")); f:write(table.concat(files, "\n"), "\n"); f:close()
    local p = io.popen("git hash-object --no-filters --stdin-paths < " .. names .. " 2>/dev/null")
    local out, i = {}, 0
    for sha in p:lines() do
        i = i + 1
        local d = assert(io.open(files[i], "rb")); local size = d:seek("end"); d:close()
        out[i] = sha .. " " .. size .. " " .. files[i]
    end
    p:close(); os.remove(names)
    if i ~= #files then return nil end
    return table.concat(out, "\n") .. "\n"
end

if arg and arg[0] and arg[0]:find("files_list%.lua$") then
    local files = {}
    local Updater = require("repouso_updater")
    local seen = {} -- (in the middle of a merge, git names a file up to three times)
    for path in io.popen("git ls-files"):lines() do
        if Updater.wanted(path) and not seen[path] then seen[path] = true; files[#files + 1] = path end
    end
    table.sort(files)
    local text = assert(List.build(files), "git?")
    local f = assert(io.open("files.txt", "w")); f:write(text); f:close()
    print("files.txt: " .. #files)
end
return List
