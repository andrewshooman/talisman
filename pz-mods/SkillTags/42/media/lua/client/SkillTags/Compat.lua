-- SkillTags: detection of other mods.
local Compat = {}

-- GUESSED ids for "Mutie's Tooltips" (see NOTES.md). Add the real id here if it differs.
local MUTIE_IDS = { "MutiesTooltips", "MutieTooltips", "Muties_Tooltips" }

local cache = {}

local function isModActive(id)
    if cache[id] ~= nil then return cache[id] end
    local active = false
    pcall(function()
        local mods = getActivatedMods()
        if mods then
            active = mods:contains(id) or mods:contains("\\" .. id)
        end
    end)
    cache[id] = active
    return active
end
Compat.isModActive = isModActive

function Compat.mutieActive()
    for _, id in ipairs(MUTIE_IDS) do
        if isModActive(id) then return true end
    end
    return false
end

-- Starlit Library's tooltip API, or nil if it is not loaded.
local starlitChecked, starlitUI = false, nil
function Compat.starlitInventoryUI()
    if starlitChecked then return starlitUI end
    starlitChecked = true
    local ok, mod = pcall(require, "Starlit/client/ui/InventoryUI")
    if ok and type(mod) == "table" and mod.onFillItemTooltip and mod.onFillItemTooltip.addListener then
        starlitUI = mod
    end
    return starlitUI
end

return Compat
