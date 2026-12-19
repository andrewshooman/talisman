-- SkillTags: turns an index entry into tooltip lines. Pure data, no drawing, so both
-- the plain render hook and the Starlit layout path share it.
local Index = require("SkillTags/Index")
local Options = require("SkillTags/Options")
local Compat = require("SkillTags/Compat")

local Lines = {}

-- Max recipe names listed per group when expanded; the rest become "...and N more".
Lines.MAX_RECIPES_PER_GROUP = 12

---------------------------------------------------------------------------
-- Colours
---------------------------------------------------------------------------

local SKILL_COLORS = {
    Woodwork      = { 0.85, 0.62, 0.35 },
    Carving       = { 0.80, 0.55, 0.30 },
    Cooking       = { 1.00, 0.55, 0.35 },
    Farming       = { 0.55, 0.85, 0.35 },
    Doctor        = { 1.00, 0.40, 0.45 },
    Electricity   = { 1.00, 0.90, 0.30 },
    MetalWelding  = { 0.65, 0.75, 0.90 },
    Blacksmith    = { 0.55, 0.65, 0.80 },
    Mechanics     = { 0.45, 0.70, 1.00 },
    Tailoring     = { 0.95, 0.55, 0.90 },
    Fishing       = { 0.35, 0.80, 0.95 },
    Trapping      = { 0.70, 0.80, 0.45 },
    PlantScavenging = { 0.45, 0.90, 0.60 },
    Pottery       = { 0.90, 0.65, 0.50 },
    Masonry       = { 0.75, 0.72, 0.68 },
    Glassmaking   = { 0.60, 0.95, 0.95 },
    FlintKnapping = { 0.70, 0.70, 0.60 },
    Butchering    = { 0.90, 0.35, 0.35 },
    Husbandry     = { 0.80, 0.75, 0.45 },
    Tracking      = { 0.65, 0.85, 0.55 },
    Maintenance   = { 0.80, 0.80, 0.85 },
    General       = { 0.75, 0.75, 0.75 },
}

local FALLBACK_COLORS = {
    { 0.95, 0.70, 0.40 }, { 0.50, 0.85, 0.75 }, { 0.75, 0.60, 0.95 }, { 0.95, 0.85, 0.50 },
    { 0.55, 0.75, 0.95 }, { 0.95, 0.60, 0.70 }, { 0.70, 0.90, 0.50 }, { 0.85, 0.70, 0.85 },
}

local function hash(s)
    local h = 0
    for i = 1, #s do h = (h * 31 + string.byte(s, i)) % 65521 end
    return h
end

function Lines.skillColor(skillId)
    local c = SKILL_COLORS[skillId]
    if not c then
        c = FALLBACK_COLORS[(hash(tostring(skillId)) % #FALLBACK_COLORS) + 1]
        SKILL_COLORS[skillId] = c
    end
    return c[1], c[2], c[3]
end

local WHITE = { 1, 1, 1, 1 }
local SOFT = { 0.85, 0.85, 0.85, 1 }
local FADED = { 0.6, 0.6, 0.6, 0.75 }
local HINT = { 0.6, 0.6, 0.6, 0.9 }
local MET = { 0.45, 0.95, 0.45, 1 }
local UNMET = { 0.55, 0.55, 0.55, 1 }
local HEADER = { 0.95, 0.85, 0.55, 1 }

---------------------------------------------------------------------------
-- Glyphs: use the Unicode mark when the tooltip font has it, else ASCII.
-- The marks live in the UTF-8 translation file, not in Lua source: Kahlua
-- strings are Java strings, so byte escapes like "\226" would not decode as UTF-8.
---------------------------------------------------------------------------

local glyphCache = {}
function Lines.glyph(preferred, fallback)
    local hit = glyphCache[preferred]
    if hit ~= nil then return hit end
    local result = fallback
    if preferred == nil or string.sub(preferred, 1, 5) == "IGUI_" then return fallback end -- translation missing
    pcall(function()
        if getTextManager():MeasureStringX(UIFont.Small, preferred) > 0 then result = preferred end
    end)
    glyphCache[preferred] = result
    return result
end

---------------------------------------------------------------------------
-- Building lines
---------------------------------------------------------------------------

-- A line is { segments = { {text=, r=, g=, b=, a=}, ... }, indent = n }.
local function seg(text, c, r, g, b)
    if r then return { text = text, r = r, g = g, b = b, a = 1 } end
    return { text = text, r = c[1], g = c[2], b = c[3], a = c[4] }
end

local function playerLevel(player, skillId)
    if not player then return 0 end
    local perk = Index.skillPerk(skillId)
    if not perk then return 0 end
    local ok, lvl = pcall(function() return player:getPerkLevel(perk) end)
    return ok and lvl or 0
end

local function roleText(role)
    return getText("IGUI_SkillTags_Role_" .. role)
end

local function levelText(minL, maxL)
    if minL == nil or (minL == 0 and maxL == 0) then return nil end
    if minL == maxL then return getText("IGUI_SkillTags_Level", tostring(minL)) end
    local dash = Lines.glyph(getText("IGUI_SkillTags_GlyphRange"), "-")
    return getText("IGUI_SkillTags_Level", tostring(minL) .. dash .. tostring(maxL))
end

local function countText(role, n)
    if role == Index.ROLE_UNLOCK then
        return getText(n == 1 and "IGUI_SkillTags_Teaches1" or "IGUI_SkillTags_TeachesN", tostring(n))
    elseif role == Index.ROLE_REPAIR then
        return getText(n == 1 and "IGUI_SkillTags_Repairs1" or "IGUI_SkillTags_RepairsN", tostring(n))
    end
    return getText(n == 1 and "IGUI_SkillTags_Recipes1" or "IGUI_SkillTags_RecipesN", tostring(n))
end

local function groupVisible(group, player, onlyMine, hideCooking)
    if hideCooking and group.skillId == "Cooking" then return false end
    if onlyMine and group.skillId ~= Index.GENERAL and playerLevel(player, group.skillId) < 1 then
        return false
    end
    return true
end

local function recipeMet(group, recipe, player, level)
    if group.role == Index.ROLE_UNLOCK then
        if not player or not recipe.recipeId then return false end
        local ok, known = pcall(function() return player:isRecipeKnown(recipe.recipeId) end)
        return ok and known == true
    end
    return level >= (recipe.level or 0)
end

-- Builds the lines for an item. `expanded` = show the recipe list.
-- Returns an array of lines (never nil).
function Lines.build(fullType, player, expanded)
    local lines = {}
    local dashL = Lines.glyph(getText("IGUI_SkillTags_GlyphRule"), "-")
    table.insert(lines, { segments = { seg(dashL .. " " .. getText("IGUI_SkillTags_Header") .. " " .. dashL, HEADER) } })

    local entry = Index.get(fullType)
    if not entry or #entry.groupList == 0 then
        table.insert(lines, { segments = { seg(getText("IGUI_SkillTags_NoUses"), FADED) } })
        return lines
    end

    if entry.common and Options.get("collapseCommon") and not expanded then
        table.insert(lines, { segments = { seg(getText("IGUI_SkillTags_Common", tostring(entry.total)), SOFT) } })
        table.insert(lines, { segments = { seg(getText("IGUI_SkillTags_ShiftHint"), HINT) } })
        return lines
    end

    local onlyMine = Options.get("onlyMySkills")
    local hideCooking = Options.get("hideCookingWithMutie") and Compat.mutieActive()
    local check = Lines.glyph(getText("IGUI_SkillTags_GlyphMet"), "+")
    local cross = Lines.glyph(getText("IGUI_SkillTags_GlyphUnmet"), "x")

    local shown, hidden = 0, 0
    for _, group in ipairs(entry.groupList) do
        if groupVisible(group, player, onlyMine, hideCooking) then
            shown = shown + 1
            local r, g, b = Lines.skillColor(group.skillId)
            local segs = {
                seg(Index.skillName(group.skillId), nil, r, g, b),
                seg("  " .. roleText(group.role), WHITE),
                seg("  " .. countText(group.role, #group.recipes), SOFT),
            }
            local lv = levelText(group.min, group.max)
            if lv then table.insert(segs, seg("  " .. lv, SOFT)) end
            table.insert(lines, { segments = segs })

            if expanded then
                local level = playerLevel(player, group.skillId)
                local n = #group.recipes
                local limit = math.min(n, Lines.MAX_RECIPES_PER_GROUP)
                for i = 1, limit do
                    local rec = group.recipes[i]
                    local met = recipeMet(group, rec, player, level)
                    local text = (met and check or cross) .. " " .. rec.name
                    if (rec.level or 0) > 0 and group.role ~= Index.ROLE_UNLOCK then
                        text = text .. " (" .. getText("IGUI_SkillTags_Level", tostring(rec.level)) .. ")"
                    end
                    table.insert(lines, { indent = 1, segments = { seg(text, met and MET or UNMET) } })
                end
                if n > limit then
                    table.insert(lines, { indent = 1, segments = { seg(getText("IGUI_SkillTags_More", tostring(n - limit)), HINT) } })
                end
            end
        else
            hidden = hidden + 1
        end
    end

    if shown == 0 then
        table.insert(lines, { segments = { seg(getText("IGUI_SkillTags_NoUsesFiltered"), FADED) } })
    end
    if not expanded then
        table.insert(lines, { segments = { seg(getText("IGUI_SkillTags_ShiftHint"), HINT) } })
    end
    return lines
end

---------------------------------------------------------------------------
-- Cache: the same item is hovered for many frames; rebuild at most every 500 ms.
---------------------------------------------------------------------------

local cacheKey, cacheLines, cacheTime = nil, nil, 0

local function now()
    if getTimestampMs then return getTimestampMs() end
    return os.time() * 1000
end

function Lines.isExpanded()
    if Options.get("alwaysExpand") then return true end
    local ok, down = pcall(isShiftKeyDown)
    return ok and down == true
end

function Lines.get(fullType, player)
    local expanded = Lines.isExpanded()
    local key = tostring(fullType) .. (expanded and "|x" or "|c")
    local t = now()
    if key == cacheKey and cacheLines and (t - cacheTime) < 500 then
        return cacheLines
    end
    cacheLines = Lines.build(fullType, player, expanded)
    cacheKey, cacheTime = key, t
    return cacheLines
end

function Lines.clearCache()
    cacheKey, cacheLines = nil, nil
end

return Lines
