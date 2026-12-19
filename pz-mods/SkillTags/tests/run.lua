-- Run from anywhere:  lua5.1 pz-mods/SkillTags/tests/run.lua [render|starlit|stacked|noglobals]
-- Mock-based logic tests. They cannot replace an in-game test (see README "Testing").
local mode = arg[1] or "render"
local M = dofile((arg[0]:match("^(.*)/") or ".") .. "/mock_pz.lua")

local failures, passes = 0, 0
local function check(cond, msg)
    if cond then passes = passes + 1 else failures = failures + 1; io.stderr:write("FAIL: " .. msg .. "\n") end
end
local function eq(a, b, msg) check(a == b, msg .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end

---------------------------------------------------------------------------
-- Fixture: a small slice shaped like vanilla B42 data
---------------------------------------------------------------------------
M.item("Base.Needle", "Needle")
M.item("Base.Thread", "Thread")
M.item("Base.ScrapMetal", "Scrap Metal")
M.item("Base.BlowTorch", "Propane Torch")
M.item("Base.Hammer", "Hammer")
M.item("Base.Plank", "Plank")
M.item("Base.Nails", "Nails")
M.item("Base.Rubberband", "Rubber Band") -- junk: no uses
M.item("Base.SheetMetal", "Sheet Metal")
M.item("Base.DuctTape", "Duct Tape")
M.item("Base.Glue", "Glue")
M.item("Base.Axe", "Axe")
M.item("Base.MetalworkMag1", "Metalwork Magazine Vol. 1", { "MakeMetalPipe", "MakeMetalSheet", "NotARecipe" })

-- Tailoring: needle kept (tool), thread consumed
M.recipe({ name = "RipClothing", display = "Rip Clothing", inputs = {} })
M.recipe({ name = "SewPatch", display = "Sew Patch", skills = { { "Tailoring", 1 } }, inputs = {
    M.input({ items = { "Base.Needle" }, keep = true }),
    M.input({ items = { "Base.Thread" } }),
} })
M.recipe({ name = "SewLeatherPatch", display = "Sew Leather Patch", skills = { { "Tailoring", 4 } }, inputs = {
    M.input({ items = { "Base.Needle" }, tool = true }),
    M.input({ items = { "Base.Thread" } }),
} })
-- Welding: torch kept, scrap metal consumed; tag-like input with several items
M.recipe({ name = "MakeMetalPipe", display = "Make Metal Pipe", skills = { { "MetalWelding", 2 } }, inputs = {
    M.input({ items = { "Base.BlowTorch" }, keep = true }),
    M.input({ items = { "Base.ScrapMetal", "Base.SheetMetal" } }),
} })
M.recipe({ name = "MakeMetalSheet", display = "Make Metal Sheet", skills = { { "MetalWelding", 5 } }, inputs = {
    M.input({ items = { "Base.BlowTorch" }, keep = true }),
    M.input({ items = { "Base.ScrapMetal" } }),
} })
-- xpAward only (no SkillRequired) -> skill at level 0
M.recipe({ name = "MakeTorchFuel", display = "Refuel Torch", xp = { "MetalWelding" }, inputs = {
    M.input({ items = { "Base.BlowTorch" } }),
} })
-- No skill at all -> General
M.recipe({ name = "OpenNails", display = "Open Box of Nails", inputs = { M.input({ items = { "Base.Nails" } }) } })
-- Fluid input and wildcard input are ignored
M.recipe({ name = "FluidThing", inputs = {
    M.input({ rt = M.ResourceType.Fluid, items = { "Base.Rubberband" } }),
    M.input({ any = true, items = { "Base.Rubberband" } }),
} })
-- A broken modded recipe must not stop indexing
M.recipe({ name = "BrokenModRecipe", explode = true })
-- 30 carpentry builds using the hammer (common item) and planks
for i = 1, 30 do
    M.recipe({ name = "Build" .. i, display = "Build Thing " .. i, skills = { { "Woodwork", (i % 8) } }, inputs = {
        M.input({ items = { "Base.Hammer" }, keep = true }),
        M.input({ items = { "Base.Plank" } }),
        M.input({ items = { "Base.Nails" } }),
    } }, true)
end
-- Duplicate recipe name in both lists is counted once
M.recipe({ name = "Build1", display = "Build Thing 1 (dup)", inputs = { M.input({ items = { "Base.Hammer" }, keep = true }) } })

-- Repairs
M.fixing("Fix Axe", { "Base.Axe" }, {
    { name = "DuctTape", skills = {} },
    { name = "Base.Glue", skills = { { "Woodwork", 2 } } },
    { name = "NoSuchItem" },
}, { name = "Screws_missing" })

if mode == "noglobals" then
    ResourceType = nil -- engine may not expose the enum to Lua
end

if mode == "starlit" then
    local LuaEvent = { listeners = {} }
    function LuaEvent:addListener(fn) table.insert(self.listeners, fn) end
    package.preload["Starlit/client/ui/InventoryUI"] = function()
        return { onFillItemTooltip = LuaEvent }
    end
    M.starlitEvent = LuaEvent
end

if mode == "stacked" then
    -- Another tooltip mod that wraps render the same way, loaded before SkillTags' install.
    local prev = ISToolTipInv.render
    function ISToolTipInv:render()
        local base
        local call = self.setHeight
        self.setHeight = function(s, h) base = h; return call(s, h + 20) end
        prev(self)
        self.setHeight = nil
        table.insert(self.draws, { "otherMod", base })
    end
end

---------------------------------------------------------------------------
-- Load the mod and start the game
---------------------------------------------------------------------------
dofile(M.MOD_ROOT .. "/42/media/lua/client/SkillTags_Main.lua")
M.fire("OnGameStart")

local Index = require("SkillTags/Index")
local Lines = require("SkillTags/Lines")
local Tooltip = require("SkillTags/Tooltip")
local Inventory = require("SkillTags/Inventory")

local function logHas(pat)
    for _, l in ipairs(M.printed) do if l:find(pat) then return true end end
    return false
end

-- Logging and robustness
check(logHas("^%[SkillTags%] loaded"), "logs loaded with prefix")
check(logHas("recipe 'BrokenModRecipe' skipped"), "broken recipe logged and skipped")
check(logHas("index built:"), "index build summary logged")
for _, l in ipairs(M.printed) do
    check(l:sub(1, 11) == "[SkillTags]", "every log line has prefix: " .. l)
end

-- Index contents
local needle = Index.get("Base.Needle")
eq(#needle.groupList, 1, "needle groups")
eq(needle.groupList[1].skillId, "Tailoring", "needle skill")
eq(needle.groupList[1].role, "TOOL", "needle role")
eq(needle.groupList[1].min, 1, "needle min level"); eq(needle.groupList[1].max, 4, "needle max level")
eq(Index.get("Base.Thread").groupList[1].role, "MATERIAL", "thread role")

local scrap = Index.get("Base.ScrapMetal")
eq(scrap.groupList[1].skillId, "MetalWelding", "scrap skill"); eq(#scrap.groupList[1].recipes, 2, "scrap recipes")
check(Index.get("Base.SheetMetal") ~= nil, "multi-item input resolved to second item")

local torch = Index.get("Base.BlowTorch")
eq(#torch.groupList, 2, "torch has TOOL and MATERIAL groups")
eq(torch.groupList[1].role, "TOOL", "torch first group TOOL"); eq(torch.groupList[1].min, 2, "torch tool min")
eq(torch.groupList[2].role, "MATERIAL", "torch refuel is MATERIAL"); eq(torch.groupList[2].min, 0, "xpAward recipe level 0")

local hammer = Index.get("Base.Hammer")
eq(hammer.total, 30, "hammer recipe count (duplicate name counted once)")
check(hammer.common, "hammer flagged common (>= 25)")
eq(hammer.groupList[1].min, 0, "hammer min"); eq(hammer.groupList[1].max, 7, "hammer max")
check(not Index.get("Base.Needle").common, "needle not common")

local nails = Index.get("Base.Nails")
eq(nails.groupList[#nails.groupList].skillId, "General", "General sorts last")
eq(nails.primarySkill, "Woodwork", "primary skill prefers a real skill over General")

check(Index.get("Base.Rubberband") == nil, "fluid/wildcard inputs ignored, junk has no uses")

local tape = Index.get("Base.DuctTape")
eq(tape.groupList[1].role, "REPAIR", "duct tape REPAIR"); eq(tape.groupList[1].skillId, "General", "skill-less fixer -> General")
eq(tape.groupList[1].recipes[1].name, "Repair Axe", "repair display name")
local glue = Index.get("Base.Glue")
eq(glue.groupList[1].skillId, "Woodwork", "glue repair skill"); eq(glue.groupList[1].min, 2, "glue repair level")
eq(tape.total, 0, "repairs do not count toward recipe total")
eq(Index.stats.unresolvedFixers, 2, "unresolved fixer names counted")

local mag = Index.get("Base.MetalworkMag1")
local unlockWeld, unlockGeneral
for _, g in ipairs(mag.groupList) do
    if g.skillId == "MetalWelding" then unlockWeld = g end
    if g.skillId == "General" then unlockGeneral = g end
end
eq(unlockWeld and unlockWeld.role, "UNLOCK", "magazine role UNLOCK")
eq(unlockWeld and #unlockWeld.recipes, 2, "magazine teaches 2 welding recipes")
eq(unlockGeneral and #unlockGeneral.recipes, 1, "unknown taught recipe -> General")

-- skill list for highlight cycling
eq(Index.skillList[#Index.skillList], "General", "skill list ends with General")

---------------------------------------------------------------------------
-- Lines
---------------------------------------------------------------------------
local function texts(lines)
    local out = {}
    for _, l in ipairs(lines) do
        local t = {}
        for _, s in ipairs(l.segments) do t[#t + 1] = s.text end
        out[#out + 1] = (l.indent and "    " or "") .. table.concat(t)
    end
    return out
end

M.levels = { Tailoring = 2 }
local t = texts(Lines.build("Base.Needle", M.player, false))
eq(t[1], "─ Crafting Uses ─", "header")
eq(t[2], "Tailoring  TOOL  2 recipes  Lv 1–4", "needle collapsed line")
eq(t[3], "Hold Shift for full list", "shift hint")

t = texts(Lines.build("Base.Needle", M.player, true))
eq(t[3], "    ✓ Sew Patch (Lv 1)", "met recipe ✓")
eq(t[4], "    ✗ Sew Leather Patch (Lv 4)", "unmet recipe ✗")
local exp = Lines.build("Base.Needle", M.player, true)
eq(exp[3].segments[1].g, 0.95, "met line green"); eq(exp[4].segments[1].r, 0.55, "unmet line grey")

t = texts(Lines.build("Base.Hammer", M.player, false))
eq(t[2], "Common material (30 recipes)", "common collapses")
t = texts(Lines.build("Base.Hammer", M.player, true))
eq(t[2], "Carpentry  TOOL  29 recipes  Lv 0–7", "common expands with shift (skill-less dup goes to General)")
check(table.concat(t, "\n"):find("    ...and 17 more", 1, true), "long list capped")
eq(t[#t], "    ✓ Build Thing 1 (dup)", "General group listed last")

t = texts(Lines.build("Base.Rubberband", M.player, false))
eq(t[2], "No crafting uses", "no uses line")
eq(Lines.build("Base.Rubberband", M.player, false)[2].segments[1].a, 0.75, "no uses faded")

t = texts(Lines.build("Base.BlowTorch", M.player, false))
eq(t[3], "Welding  MATERIAL  1 recipe", "level 0 range omitted, singular")

M.known = { MakeMetalPipe = true }
t = texts(Lines.build("Base.MetalworkMag1", M.player, true))
local joined = table.concat(t, "\n")
check(joined:find("Welding  UNLOCK  teaches 2 recipes", 1, true), "unlock line")
check(joined:find("✓ Make Metal Pipe", 1, true), "known taught recipe ✓")
check(joined:find("✗ Make Metal Sheet", 1, true), "unknown taught recipe ✗")

-- options
M.optionValues.onlyMySkills = true
M.levels = {}
t = texts(Lines.build("Base.Needle", M.player, false))
eq(t[2], "No uses for your skills", "only-my-skills filter")
M.levels = { Tailoring = 1 }
t = texts(Lines.build("Base.Needle", M.player, false))
eq(t[2], "Tailoring  TOOL  2 recipes  Lv 1–4", "only-my-skills keeps known skill")
M.optionValues.onlyMySkills = nil

M.optionValues.collapseCommon = false
t = texts(Lines.build("Base.Hammer", M.player, false))
eq(t[2], "Carpentry  TOOL  29 recipes  Lv 0–7", "collapse option off")
M.optionValues.collapseCommon = nil

M.optionValues.alwaysExpand = true
check(Lines.isExpanded(), "always expand option")
M.optionValues.alwaysExpand = nil
M.shift = true; check(Lines.isExpanded(), "shift expands"); M.shift = false

-- glyph fallback (font without ✓)
M.missingGlyphs["✓"] = true
package.loaded["SkillTags/Lines"] = nil
local Lines2 = require("SkillTags/Lines")
M.levels = { Tailoring = 2 }
t = texts(Lines2.build("Base.Needle", M.player, true))
eq(t[3], "    + Sew Patch (Lv 1)", "ASCII fallback when glyph missing")
M.missingGlyphs = {}

---------------------------------------------------------------------------
-- Tooltip integration
---------------------------------------------------------------------------
M.levels = { Tailoring = 2 }
M.time = M.time + 1000
if mode == "starlit" then
    eq(Tooltip.mode, "starlit", "Starlit path chosen")
    local rows = {}
    local layout = { addItem = function()
        local r = {}
        function r:setLabel(s, cr, cg, cb, ca) self.label = s; self.lr = cr end
        function r:setValue(s) self.value = s end
        rows[#rows + 1] = r
        return r
    end }
    M.starlitEvent.listeners[1](nil, layout, M.invItem("Base.Needle"))
    eq(rows[2].label, "Tailoring", "starlit label = skill")
    eq(rows[2].value, "TOOL  2 recipes  Lv 1–4", "starlit value")
    local tip = M.newTooltip(M.invItem("Base.Needle"))
    tip:render()
    eq(tip.height, 80, "render untouched in Starlit mode")
else
    eq(Tooltip.mode, "render", "render hook path chosen")
    local tip = M.newTooltip(M.invItem("Base.Needle"))
    tip:render()
    local extra = (mode == "stacked") and 20 or 0
    check(tip.height > 80 + extra, "panel grew (" .. tip.height .. ")")
    eq(rawget(tip, "setHeight"), nil, "instance setHeight restored")
    eq(rawget(tip, "setWidth"), nil, "instance setWidth restored")
    local firstText, javaIdx, textIdx
    for i, d in ipairs(tip.draws) do
        if d[1] == "javaTooltip" then javaIdx = i end
        if d[1] == "text" and not firstText then firstText = d; textIdx = i end
    end
    check(firstText ~= nil, "section drawn")
    check(firstText and firstText[4] >= 80, "section drawn below vanilla content (y=" .. tostring(firstText and firstText[4]) .. ")")
    check(textIdx and javaIdx and textIdx > javaIdx, "drawn after vanilla content")
    if mode == "stacked" then
        local other
        for _, d in ipairs(tip.draws) do if d[1] == "otherMod" then other = d end end
        eq(other and other[2], 80, "other mod still sees vanilla height")
        local h = getTextManager():getFontHeight() + 1
        check(firstText[4] >= 80 and firstText[4] < 80 + h * 2, "our block starts at vanilla bottom")
        check(tip.height >= 80 + 20 + 3 * h, "both mods' extra height applied (" .. tip.height .. ")")
    end

    -- disabled option: original untouched
    M.optionValues.showTooltip = false
    local tip2 = M.newTooltip(M.invItem("Base.Needle"))
    tip2:render()
    eq(tip2.height, 80 + extra, "tooltip option off leaves render alone")
    M.optionValues.showTooltip = nil

    -- an item that errors is passed through
    local tip3 = M.newTooltip({ getFullType = function() error("boom") end })
    tip3:render()
    eq(tip3.height, 80 + extra, "item error falls back to original")
end

---------------------------------------------------------------------------
-- Inventory
---------------------------------------------------------------------------
local pane = M.newPane()
pane:drawItemDetails(M.invItem("Base.Needle"), 2, 0, 0, false)
local badge
for _, d in ipairs(pane.draws) do if d[1] == "textRight" and d[8] == 1 then badge = d end end
eq(badge and badge[2], "T", "single-skill badge initial")
eq(badge and badge[4], 17 + 2 * 18, "badge row top")

pane = M.newPane()
pane:drawItemDetails(M.invItem("Base.Nails"), 0, 0, 0, false)
badge = nil
for _, d in ipairs(pane.draws) do if d[1] == "textRight" and d[8] == 1 then badge = d end end
eq(badge and badge[2], "+", "multi-skill badge")

M.optionValues.showBadges = false
pane = M.newPane()
pane:drawItemDetails(M.invItem("Base.Needle"), 0, 0, 0, false)
eq(#pane.draws, 1, "badges off: only vanilla draw")

-- highlight cycling (hotkey unbound by default -> no effect)
M.fire("OnKeyPressed", 30)
eq(Inventory.activeSkill, nil, "unbound hotkey does nothing")
M.optionValues.highlightKey = 30
M.fire("OnKeyPressed", 30)
eq(Inventory.activeSkill, Index.skillList[1], "first press selects first skill")
pane = M.newPane()
local tailorFound = false
for _ = 1, #Index.skillList do
    if Inventory.activeSkill == "Tailoring" then tailorFound = true break end
    M.fire("OnKeyPressed", 30)
end
check(tailorFound, "can cycle to Tailoring")
pane:drawItemDetails(M.invItem("Base.Needle"), 1, 0, 0, false)
pane:drawItemDetails(M.invItem("Base.Hammer"), 2, 0, 0, false)
local tints = 0
for _, d in ipairs(pane.draws) do if d[1] == "rect" then tints = tints + 1; eq(d[3], 17 + 18, "tint on needle row") end end
eq(tints, 1, "only matching row tinted")
pane:render()
local label
for _, d in ipairs(pane.draws) do if d[1] == "textStatic" then label = d[2] end end
eq(label, "Highlight: Tailoring", "active skill label")
local presses = 0
repeat M.fire("OnKeyPressed", 30); presses = presses + 1 until Inventory.activeSkill == nil or presses > 50
eq(Inventory.activeSkill, nil, "cycles back to off")
M.fire("OnKeyPressed", 30)
eq(Inventory.activeSkill, Index.skillList[1], "wraps to first skill after off")

check(not logHas("ERROR: .*failed"), "no unexpected errors logged")

print(("%s: %d passed, %d failed"):format(mode, passes, failures))
io.stdout:write(("%s: %d passed, %d failed\n"):format(mode, passes, failures))
os.exit(failures == 0 and 0 or 1)
