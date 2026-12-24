-- Cartão do Repouso para o Bookshelf. O desenho e os dados: repouso_cards.lua
-- e repouso_cards_data.lua, na pasta lib/ do plugin.
local DIR = ...
local ok, Cards = pcall(require, "repouso_cards")
if not ok then
    -- o Repouso ainda não foi carregado: os arquivos dele, pela pasta
    package.path = package.path .. ";" .. tostring(DIR or ".") .. "/../lib/?.lua;" .. tostring(DIR or ".") .. "/../?.lua"
    Cards = require("repouso_cards")
end
return Cards.spec("shortcuts", DIR)
