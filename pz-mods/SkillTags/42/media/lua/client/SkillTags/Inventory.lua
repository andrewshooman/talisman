-- SkillTags: inventory/loot pane decorations.
--  * Skill highlight mode: a hotkey cycles Off -> skill 1 -> skill 2 -> ... -> Off. Rows whose item is
--    used by the active skill get a soft tint, and the pane shows the active skill name.
--  * Badges: a small skill-coloured initial at the item icon ("+" when several skills).
require "ISUI/ISInventoryPane"

local Log = require("SkillTags/Log")
local Options = require("SkillTags/Options")
local Index = require("SkillTags/Index")
local Lines = require("SkillTags/Lines")

local Inventory = {}
Inventory.activeSkill = nil -- skillId or nil (off)
Inventory.installed = false

---------------------------------------------------------------------------
-- Highlight mode
---------------------------------------------------------------------------

function Inventory.cycle()
    if not Index.built then Index.build() end
    local list = Index.skillList
    if #list == 0 then
        Inventory.activeSkill = nil
        return
    end
    if Inventory.activeSkill == nil then
        Inventory.activeSkill = list[1]
    else
        local nextId = nil
        for i, id in ipairs(list) do
            if id == Inventory.activeSkill then nextId = list[i + 1]; break end
        end
        Inventory.activeSkill = nextId -- nil after the last skill = off
    end
    Log.info("highlight: " .. (Inventory.activeSkill and Index.skillName(Inventory.activeSkill) or "off"))
end

local function onKeyPressed(key)
    local bound = Options.get("highlightKey")
    if not bound or bound == 0 or key ~= bound then return end
    local ok, err = pcall(Inventory.cycle)
    if not ok then Log.once("cycle", "highlight cycle failed: " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- Per-row drawing
---------------------------------------------------------------------------

local function decorateRow(pane, item, y, xoff, yoff)
    local showBadges = Options.get("showBadges")
    local active = Inventory.activeSkill
    if not showBadges and not active then return end

    local entry = Index.get(tostring(item:getFullType()))
    if not entry then return end

    -- INFERRED row geometry (B41 vanilla): top = headerHgt + rowIndex * itemHgt + yoff
    local rowH = pane.itemHgt
    local top = (pane.headerHgt or 0) + y * rowH + (yoff or 0)

    if active and entry.skills[active] then
        local r, g, b = Lines.skillColor(active)
        pane:drawRect(1, top, pane:getWidth() - 2, rowH, 0.18, r, g, b)
    end

    if showBadges and entry.primarySkill then
        local text, r, g, b
        if entry.skillCount > 1 then
            text = "+"
            r, g, b = Lines.skillColor(entry.primarySkill)
        else
            text = string.sub(Index.skillName(entry.primarySkill), 1, 1)
            r, g, b = Lines.skillColor(entry.primarySkill)
        end
        local x = (pane.column2 or 40) - 2
        pane:drawTextRight(text, x + 1, top + 1, 0, 0, 0, 0.8, UIFont.Small) -- shadow
        pane:drawTextRight(text, x, top, r, g, b, 1, UIFont.Small)
    end
end

local function drawActiveLabel(pane)
    local active = Inventory.activeSkill
    if not active then return end
    local text = getText("IGUI_SkillTags_Highlighting", Index.skillName(active))
    local tm = getTextManager()
    local w = tm:MeasureStringX(UIFont.Small, text) + 8
    local h = tm:getFontHeight(UIFont.Small) + 2
    local x = pane:getWidth() - w - 18 -- leave room for the scrollbar
    local y = pane:getHeight() - h - 2
    local r, g, b = Lines.skillColor(active)
    pane:drawRectStatic(x, y, w, h, 0.75, 0, 0, 0)
    pane:drawRectBorderStatic(x, y, w, h, 0.9, r, g, b)
    pane:drawTextStatic(text, x + 4, y + 1, r, g, b, 1, UIFont.Small)
end

function Inventory.install()
    if Inventory.installed then return end
    Inventory.installed = true

    local origDetails = ISInventoryPane.drawItemDetails
    if type(origDetails) == "function" then
        function ISInventoryPane:drawItemDetails(item, y, xoff, yoff, red)
            local result = origDetails(self, item, y, xoff, yoff, red)
            if item ~= nil then
                local ok, err = pcall(decorateRow, self, item, y, xoff, yoff)
                if not ok then Log.once("row", "row decoration failed: " .. tostring(err)) end
            end
            return result
        end
    else
        Log.error("ISInventoryPane.drawItemDetails not found; badges and highlight disabled")
    end

    local origRender = ISInventoryPane.render
    if type(origRender) == "function" then
        function ISInventoryPane:render(...)
            local result = origRender(self, ...)
            if Inventory.activeSkill then
                local ok, err = pcall(drawActiveLabel, self)
                if not ok then Log.once("label", "highlight label failed: " .. tostring(err)) end
            end
            return result
        end
    end

    Events.OnKeyPressed.Add(onKeyPressed)
    Log.info("inventory: hooks installed")
end

return Inventory
