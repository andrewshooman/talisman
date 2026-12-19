-- Minimal mock of the Project Zomboid B42 Lua/Java API surface SkillTags uses.
-- Method names and signatures follow the Umbrella 42.23.0 stubs (see NOTES.md).
-- This tests our logic, not the game: behaviour of the real engine is not emulated.
local M = {}

local MOD_ROOT = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
M.MOD_ROOT = MOD_ROOT
package.path = MOD_ROOT .. "/42/media/lua/client/?.lua;" .. package.path

M.printed = {}
local realPrint = print
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
    local line = table.concat(parts, "\t")
    table.insert(M.printed, line)
    if os.getenv("VERBOSE") then realPrint(line) end
end

-- Java-style list (0-based get)
local JList = {}
JList.__index = JList
function M.list(t) return setmetatable({ t = t or {} }, JList) end
function JList:size() return #self.t end
function JList:get(i) return self.t[i + 1] end
function JList:contains(x) for _, v in ipairs(self.t) do if v == x then return true end end return false end
function JList:add(x) table.insert(self.t, x) end
ArrayList = { new = function() return M.list({}) end }

-- Translations: read the mod's JSON files
local translations = {}
local function loadJson(path)
    local f = assert(io.open(path, "r"))
    local s = f:read("*a"); f:close()
    for k, v in s:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do translations[k] = v end
end
loadJson(MOD_ROOT .. "/42/media/lua/shared/Translate/EN/IG_UI.json")
loadJson(MOD_ROOT .. "/42/media/lua/shared/Translate/EN/UI.json")
function getText(key, ...)
    local s = translations[key] or key
    local args = { ... }
    for i = 1, #args do s = s:gsub("%%" .. i, (tostring(args[i]):gsub("%%", "%%%%"))) end
    return s
end
M.translations = translations

-- Perks
local Perk = {}
Perk.__index = Perk
function Perk:getId() return self.id end
function Perk:getName() return self.name end
local perks = {}
local function perk(id, name) perks[id] = setmetatable({ id = id, name = name }, Perk); return perks[id] end
perk("Tailoring", "Tailoring"); perk("Woodwork", "Carpentry"); perk("MetalWelding", "Welding")
perk("Mechanics", "Mechanics"); perk("Cooking", "Cooking"); perk("Electricity", "Electrical")
Perks = { FromString = function(s) return perks[s] end }
M.perks = perks

-- Items
local Item = {}
Item.__index = Item
function Item:getFullName() return self.fullName end
function Item:getDisplayName() return self.display end
function Item:getLearnedRecipes() return self.learned and M.list(self.learned) or nil end
M.items = {}
M.itemList = {}
function M.item(fullName, display, learned)
    local it = setmetatable({ fullName = fullName, display = display, learned = learned }, Item)
    M.items[fullName] = it
    table.insert(M.itemList, it)
    return it
end

-- Recipes
local RT_MT = { __tostring = function(e) return e.name end }
ResourceType = { Item = setmetatable({ name = "Item" }, RT_MT), Fluid = setmetatable({ name = "Fluid" }, RT_MT) }
M.ResourceType = ResourceType
local Input = {}
Input.__index = Input
function Input:getResourceType() return self.rt or M.ResourceType.Item end
function Input:isAcceptsAnyItem() return self.any == true end
function Input:isKeep() return self.keep == true end
function Input:isTool() return self.tool == true end
function Input:getPossibleInputItems()
    local out = {}
    for _, n in ipairs(self.items or {}) do out[#out + 1] = M.items[n] end
    return M.list(out)
end
function M.input(t) return setmetatable(t, Input) end

local Recipe = {}
Recipe.__index = Recipe
function Recipe:getName() return self.name end
function Recipe:getTranslationName() return self.display or self.name end
function Recipe:getRequiredSkillCount() return #(self.skills or {}) end
function Recipe:getRequiredSkill(i)
    local s = self.skills[i + 1]
    return { getPerk = function() return perks[s[1]] end, getLevel = function() return s[2] end }
end
function Recipe:getXPAwardCount() return #(self.xp or {}) end
function Recipe:getXPAward(i)
    local id = self.xp[i + 1]
    return { getPerk = function() return perks[id] end, getAmount = function() return 1 end }
end
function Recipe:getInputs()
    if self.explode then error("bad modded recipe") end
    return M.list(self.inputs or {})
end
M.recipes, M.buildables = {}, {}
function M.recipe(t, buildable)
    local r = setmetatable(t, Recipe)
    table.insert(buildable and M.buildables or M.recipes, r)
    return r
end

-- Fixing
M.fixings = {}
function M.fixing(name, required, fixers, globalItem)
    local function mkFixer(f)
        local skills = {}
        for _, s in ipairs(f.skills or {}) do
            skills[#skills + 1] = { getSkillName = function() return s[1] end, getSkillLevel = function() return s[2] end }
        end
        return { getFixerName = function() return f.name end, getFixerSkills = function() return M.list(skills) end }
    end
    local fx = {}
    for _, f in ipairs(fixers) do fx[#fx + 1] = mkFixer(f) end
    table.insert(M.fixings, {
        getName = function() return name end,
        getRequiredItem = function() return M.list(required) end,
        getFixers = function() return M.list(fx) end,
        getGlobalItem = function() return globalItem and mkFixer(globalItem) or nil end,
    })
end

local SM = {}
function SM:getAllCraftRecipes() return M.list(M.recipes) end
function SM:getAllBuildableRecipes() return M.list(M.buildables) end
function SM:getAllFixing(result) for _, f in ipairs(M.fixings) do result:add(f) end return result end
function SM:getAllItems() return M.list(M.itemList) end
function SM:getItem(name) return M.items[name] end
function SM:getCraftRecipe(name)
    for _, r in ipairs(M.recipes) do if r.name == name then return r end end
    for _, r in ipairs(M.buildables) do if r.name == name then return r end end
    return nil
end
function getScriptManager() return SM end

-- Player
M.levels = {}
M.known = {}
M.player = {
    getPerkLevel = function(self, p) return M.levels[p.id] or 0 end,
    isRecipeKnown = function(self, name) return M.known[name] == true end,
}
function getPlayer() return M.player end
function getSpecificPlayer() return M.player end

M.shift = false
function isShiftKeyDown() return M.shift end
M.time = 0
function getTimestampMs() return M.time end
M.activeMods = {}
function getActivatedMods() return M.list(M.activeMods) end

-- UI
UIFont = { Small = "Small", Medium = "Medium", Large = "Large" }
M.missingGlyphs = {}
function getTextManager()
    return {
        MeasureStringX = function(_, font, s)
            if M.missingGlyphs[s] then return 0 end
            return #s * 7
        end,
        getFontHeight = function() return 14 end,
    }
end
function getCore() return { getOptionTooltipFont = function() return "Small" end } end

-- PZAPI.ModOptions stand-in that records values
M.optionValues = {}
PZAPI = { ModOptions = {} }
function PZAPI.ModOptions:create(id, name)
    local o = { opts = {} }
    local function add(self, oid, _name, value)
        self.opts[oid] = { getValue = function()
            if M.optionValues[oid] ~= nil then return M.optionValues[oid] end
            return value
        end }
    end
    function o:addTitle() end
    function o:addDescription() end
    o.addTickBox = add
    o.addKeyBind = add
    function o:getOption(oid) return self.opts[oid] end
    return o
end

-- Events
M.handlers = {}
Events = setmetatable({}, { __index = function(t, name)
    local ev = { Add = function(fn) M.handlers[name] = M.handlers[name] or {}; table.insert(M.handlers[name], fn) end }
    rawset(t, name, ev)
    return ev
end })
function M.fire(name, ...)
    for _, fn in ipairs(M.handlers[name] or {}) do fn(...) end
end

-- ISUI: minimal ISToolTipInv / ISInventoryPane whose render follows the flow PhobosLib
-- documents for vanilla: measure, setWidth/setHeight, drawRect background, DoTooltip.
local function element()
    local e = { width = 0, height = 0, draws = {} }
    function e:setHeight(h) self.height = h end
    function e:setWidth(w) self.width = w end
    function e:getWidth() return self.width end
    function e:getHeight() return self.height end
    function e:drawRect(x, y, w, h, a, r, g, b) table.insert(self.draws, { "rect", x, y, w, h, a }) end
    function e:drawRectStatic(x, y, w, h, a) table.insert(self.draws, { "rectStatic", x, y, w, h, a }) end
    function e:drawRectBorderStatic(x, y, w, h, a) table.insert(self.draws, { "borderStatic", x, y, w, h, a }) end
    function e:drawText(s, x, y, r, g, b, a) table.insert(self.draws, { "text", s, x, y, r, g, b, a }) end
    function e:drawTextStatic(s, x, y) table.insert(self.draws, { "textStatic", s, x, y }) end
    function e:drawTextRight(s, x, y, r, g, b, a) table.insert(self.draws, { "textRight", s, x, y, r, g, b, a }) end
    return e
end
M.element = element

ISToolTipInv = {}
ISToolTipInv.__index = ISToolTipInv
function ISToolTipInv:setHeight(h) self.height = h end
function ISToolTipInv:setWidth(w) self.width = w end
function ISToolTipInv:drawRect(...) table.insert(self.draws, { "rect", ... }) end
function ISToolTipInv:drawText(s, x, y, r, g, b, a) table.insert(self.draws, { "text", s, x, y, r, g, b, a }) end
function ISToolTipInv:render()
    self:setWidth(120)          -- tooltip:getWidth()
    self:setHeight(80)          -- tooltip:getHeight()
    self:drawRect(0, 0, self.width, self.height, 0.9, 0, 0, 0)
    table.insert(self.draws, { "javaTooltip", self.width, self.height })
end
function M.newTooltip(item)
    return setmetatable({ item = item, draws = {}, width = 0, height = 0 }, ISToolTipInv)
end

ISInventoryPane = {}
ISInventoryPane.__index = ISInventoryPane
function ISInventoryPane:drawItemDetails(item, y, xoff, yoff, red) table.insert(self.draws, { "vanillaDetails", y }) end
function ISInventoryPane:render() table.insert(self.draws, { "vanillaRender" }) end
function M.newPane()
    local p = element()
    p.headerHgt, p.itemHgt, p.column2, p.width, p.height = 17, 18, 60, 300, 400
    return setmetatable(p, { __index = function(t, k) return rawget(t, k) or ISInventoryPane[k] end })
end

ISContextMenu = { instance = nil }

-- `require "ISUI/..."` in mod files: vanilla is already "loaded" above.
local realRequire = require
function require(name)
    if name:match("^ISUI/") then return true end
    return realRequire(name)
end

function M.invItem(fullType)
    return { getFullType = function() return fullType end }
end

return M
