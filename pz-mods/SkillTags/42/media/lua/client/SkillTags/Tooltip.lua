-- SkillTags: item tooltip section.
-- Uses Starlit Library's tooltip event when it is loaded; otherwise wraps ISToolTipInv.render
-- without replacing it (the original, and any other mod's wrapper, always runs).
require "ISUI/ISToolTipInv"

local Log = require("SkillTags/Log")
local Options = require("SkillTags/Options")
local Lines = require("SkillTags/Lines")
local Compat = require("SkillTags/Compat")

local Tooltip = {}
Tooltip.mode = nil -- "starlit" or "render", once installed

local function tooltipFont()
    local name = nil
    pcall(function() name = getCore():getOptionTooltipFont() end)
    if name == "Large" then return UIFont.Large end
    if name == "Medium" then return UIFont.Medium end
    return UIFont.Small
end

local function fullTypeOf(item)
    if item == nil then return nil end
    local ok, ft = pcall(function() return item:getFullType() end)
    if ok and ft then return tostring(ft) end
    return nil
end

local function playerFor(tip)
    if tip and tip.character then return tip.character end
    return getPlayer()
end

local function linesFor(item, player)
    if not Options.get("showTooltip") then return nil end
    local ft = fullTypeOf(item)
    if not ft then return nil end
    return Lines.get(ft, player)
end

---------------------------------------------------------------------------
-- Measuring and drawing (render-hook path)
---------------------------------------------------------------------------

local function measure(lines, font)
    local tm = getTextManager()
    local lineH = tm:getFontHeight(font) + 1
    local pad = tm:MeasureStringX(font, "0")
    local maxW = 0
    for _, line in ipairs(lines) do
        local w = (line.indent or 0) * pad * 2
        for _, s in ipairs(line.segments) do
            w = w + tm:MeasureStringX(font, s.text)
        end
        if w > maxW then maxW = w end
    end
    local gap = math.floor(lineH / 3)
    return {
        lineH = lineH, pad = pad, gap = gap,
        width = maxW + pad * 2,
        height = gap + #lines * lineH + gap,
    }
end

local function draw(panel, lines, m, font, top)
    local tm = getTextManager()
    -- thin rule above the section
    panel:drawRect(m.pad, top + math.floor(m.gap / 2), panel.width - m.pad * 2, 1, 0.35, 1, 1, 1)
    local y = top + m.gap
    for _, line in ipairs(lines) do
        local x = m.pad + (line.indent or 0) * m.pad * 2
        for _, s in ipairs(line.segments) do
            panel:drawText(s.text, x, y, s.r, s.g, s.b, s.a or 1, font)
            x = x + tm:MeasureStringX(font, s.text)
        end
        y = y + m.lineH
    end
end

local function installRenderHook()
    local originalRender = ISToolTipInv.render
    if type(originalRender) ~= "function" then
        Log.error("ISToolTipInv.render not found; tooltip section disabled")
        return false
    end

    function ISToolTipInv:render()
        -- Fast path: nothing to add, run the original as-is.
        local lines = nil
        if self.item ~= nil and not (ISContextMenu and ISContextMenu.instance and ISContextMenu.instance.visibleCheck) then
            local ok, res = pcall(linesFor, self.item, playerFor(self))
            if ok then lines = res else Log.once("tiplines", "tooltip line build failed: " .. tostring(res)) end
        end
        if not lines or #lines == 0 then
            return originalRender(self)
        end

        local font = tooltipFont()
        local okM, m = pcall(measure, lines, font)
        if not okM then
            Log.once("tipmeasure", "tooltip measure failed: " .. tostring(m))
            return originalRender(self)
        end

        -- Grow the panel while the original render sizes it. Swapped on the instance only and
        -- restored afterwards; the wrappers call whatever was there before (class method or
        -- another mod's wrapper), so several mods can stack.
        local prevSetH, prevSetW = rawget(self, "setHeight"), rawget(self, "setWidth")
        local callSetH, callSetW = self.setHeight, self.setWidth
        local baseH = nil
        self.setHeight = function(s, h, ...)
            baseH = h
            return callSetH(s, h + m.height, ...)
        end
        self.setWidth = function(s, w, ...)
            if w < m.width then w = m.width end
            return callSetW(s, w, ...)
        end

        local ok, err = pcall(originalRender, self)

        self.setHeight = prevSetH
        self.setWidth = prevSetW

        if not ok then
            Log.once("tiprender", "tooltip render error (passed through): " .. tostring(err))
            return
        end
        if baseH == nil then
            Log.once("tipnoheight", "vanilla tooltip render did not call setHeight; section not drawn (see NOTES.md)")
            return
        end
        local okD, errD = pcall(draw, self, lines, m, font, baseH)
        if not okD then Log.once("tipdraw", "tooltip draw failed: " .. tostring(errD)) end
    end
    return true
end

---------------------------------------------------------------------------
-- Starlit path
---------------------------------------------------------------------------

local function installStarlit(ui)
    ui.onFillItemTooltip:addListener(function(tooltip, layout, item)
        local ok, err = pcall(function()
            local lines = linesFor(item, getPlayer())
            if not lines then return end
            for _, line in ipairs(lines) do
                local first = line.segments[1]
                local el = layout:addItem()
                local indent = line.indent and "    " or ""
                el:setLabel(indent .. first.text, first.r, first.g, first.b, first.a or 1)
                if #line.segments > 1 then
                    local rest = {}
                    for i = 2, #line.segments do
                        rest[#rest + 1] = (string.gsub(line.segments[i].text, "^%s+", ""))
                    end
                    local s2 = line.segments[2]
                    el:setValue(table.concat(rest, "  "), s2.r, s2.g, s2.b, s2.a or 1)
                end
            end
        end)
        if not ok then Log.once("starlitfill", "Starlit tooltip fill failed: " .. tostring(err)) end
    end)
end

function Tooltip.install()
    if Tooltip.mode then return end
    local ui = Compat.starlitInventoryUI()
    if ui then
        local ok, err = pcall(installStarlit, ui)
        if ok then
            Tooltip.mode = "starlit"
            Log.info("tooltip: using Starlit Library tooltip API")
            return
        end
        Log.error("Starlit hookup failed, using render hook instead: " .. tostring(err))
    end
    if installRenderHook() then
        Tooltip.mode = "render"
        Log.info("tooltip: wrapped ISToolTipInv.render")
    end
end

return Tooltip
