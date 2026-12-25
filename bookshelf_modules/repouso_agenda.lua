-- Repouso card for Bookshelf. The design and data: repouso_cards.lua
-- and repouso_cards_data.lua, in the plugin's lib/ folder.
local DIR = ...
local ok, Cards = pcall(require, "repouso_cards")
if not ok then
    -- Repouso has not been loaded yet: its files, by folder
    package.path = package.path .. ";" .. tostring(DIR or ".") .. "/../lib/?.lua;" .. tostring(DIR or ".") .. "/../?.lua"
    Cards = require("repouso_cards")
end
return Cards.spec("agenda", DIR)
