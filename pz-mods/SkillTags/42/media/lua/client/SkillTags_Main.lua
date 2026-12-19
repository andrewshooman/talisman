-- SkillTags entry point (client only). Display only: no items, recipes or server state are changed.
local Log = require("SkillTags/Log")
require("SkillTags/Options") -- creates the mod options page at load time
local Index = require("SkillTags/Index")
local Tooltip = require("SkillTags/Tooltip")
local Inventory = require("SkillTags/Inventory")
local Lines = require("SkillTags/Lines")

SkillTags = SkillTags or {}
SkillTags.Index = Index
SkillTags.Inventory = Inventory

-- Debug console helpers:
--   SkillTags.dump("Base.Needle")   print the index entry for an item
--   SkillTags.rebuild()             rebuild the index (e.g. after reloading scripts)
function SkillTags.dump(fullType)
    local entry = Index.get(fullType)
    if not entry then
        Log.info(tostring(fullType) .. ": no crafting uses")
        return
    end
    Log.info(string.format("%s: %d crafting recipes, common=%s, skills=%d, primary=%s",
        fullType, entry.total, tostring(entry.common), entry.skillCount, tostring(entry.primarySkill)))
    for _, g in ipairs(entry.groupList) do
        Log.info(string.format("  %s %s x%d Lv %s-%s", Index.skillName(g.skillId), g.role, #g.recipes,
            tostring(g.min), tostring(g.max)))
        for _, r in ipairs(g.recipes) do
            Log.info("    - " .. r.name .. " (Lv " .. tostring(r.level) .. ")")
        end
    end
end

function SkillTags.rebuild()
    Index.reset()
    Lines.clearCache()
    Index.build()
end

local function onGameStart()
    local ok, err = pcall(Index.build)
    if not ok then Log.error("index build failed: " .. tostring(err)) end
    ok, err = pcall(Tooltip.install)
    if not ok then Log.error("tooltip install failed: " .. tostring(err)) end
    ok, err = pcall(Inventory.install)
    if not ok then Log.error("inventory install failed: " .. tostring(err)) end
end

Events.OnGameStart.Add(onGameStart)
Log.info("loaded")
