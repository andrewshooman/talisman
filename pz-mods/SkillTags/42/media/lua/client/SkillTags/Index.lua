-- SkillTags: item -> crafting uses index.
-- Built once (on game start, or lazily on the first lookup) and cached; hover code only reads tables.
local Log = require("SkillTags/Log")

local Index = {}

Index.COMMON_THRESHOLD = 25
Index.GENERAL = "General"

Index.ROLE_TOOL = "TOOL"
Index.ROLE_MATERIAL = "MATERIAL"
Index.ROLE_REPAIR = "REPAIR"
Index.ROLE_UNLOCK = "UNLOCK"

local ROLE_ORDER = { TOOL = 1, MATERIAL = 2, REPAIR = 3, UNLOCK = 4 }

-- Public state, filled by Index.build().
Index.built = false
Index.byItem = {}      -- fullType -> entry (see newEntry)
Index.skills = {}      -- skillId -> { id, name, perk }
Index.skillList = {}   -- array of skillIds that have at least one item, sorted by name (General last)
Index.stats = {}

local function jsize(list)
    if list == nil then return 0 end
    return list:size()
end

-- Calls fn(element) for each element of a Java List/ArrayList/LinkedList.
local function jeach(list, fn)
    local n = jsize(list)
    for i = 0, n - 1 do
        fn(list:get(i))
    end
end

local function skillFromPerk(perk)
    if perk == nil then return nil end
    local id = tostring(perk:getId())
    if not Index.skills[id] then
        local name = id
        local ok, n = pcall(function() return perk:getName() end)
        if ok and n and n ~= "" then name = tostring(n) end
        Index.skills[id] = { id = id, name = name, perk = perk }
    end
    return id
end

local function generalSkill()
    local id = Index.GENERAL
    if not Index.skills[id] then
        Index.skills[id] = { id = id, name = getText("IGUI_SkillTags_General"), perk = nil }
    end
    return id
end

local function newEntry()
    return {
        groups = {},     -- key "skill|role" -> group
        groupList = nil, -- sorted array of groups (made in finalize)
        skills = {},     -- skillId -> number of uses (for highlight and badges)
        recipeSet = {},  -- crafting recipe keys already counted for this item
        total = 0,       -- distinct crafting recipes (TOOL/MATERIAL) the item takes part in
        common = false,
        primarySkill = nil,
        skillCount = 0,
    }
end

-- Records that item `fullType` takes part in a recipe.
-- source: unique key for the recipe or fixing; name: display name; level: required level (0 if none);
-- recipeId: craft recipe name, used for "known" checks on UNLOCK lines.
local function addUse(fullType, skillId, role, source, name, level, recipeId)
    if fullType == nil or skillId == nil then return end
    local entry = Index.byItem[fullType]
    if not entry then
        entry = newEntry()
        Index.byItem[fullType] = entry
    end

    local key = skillId .. "|" .. role
    local group = entry.groups[key]
    if not group then
        group = { skillId = skillId, role = role, recipes = {}, recipeSet = {}, min = nil, max = nil }
        entry.groups[key] = group
    end

    if not group.recipeSet[source] then
        group.recipeSet[source] = true
        level = level or 0
        table.insert(group.recipes, { name = name, level = level, recipeId = recipeId })
        if group.min == nil or level < group.min then group.min = level end
        if group.max == nil or level > group.max then group.max = level end
        entry.skills[skillId] = (entry.skills[skillId] or 0) + 1
    end

    if (role == Index.ROLE_TOOL or role == Index.ROLE_MATERIAL) and not entry.recipeSet[source] then
        entry.recipeSet[source] = true
        entry.total = entry.total + 1
    end
end
Index._addUse = addUse

-- Returns array of { skillId, level } for a craft recipe. Order of preference:
-- SkillRequired entries, else xpAward skills at level 0, else General.
local function recipeSkills(recipe)
    local out, seen = {}, {}
    local n = recipe:getRequiredSkillCount() or 0
    for i = 0, n - 1 do
        local rs = recipe:getRequiredSkill(i)
        local id = rs and skillFromPerk(rs:getPerk())
        if id and not seen[id] then
            seen[id] = true
            table.insert(out, { skillId = id, level = rs:getLevel() or 0 })
        end
    end
    if #out == 0 then
        local xn = recipe:getXPAwardCount() or 0
        for i = 0, xn - 1 do
            local xa = recipe:getXPAward(i)
            local id = xa and skillFromPerk(xa:getPerk())
            if id and not seen[id] then
                seen[id] = true
                table.insert(out, { skillId = id, level = 0 })
            end
        end
    end
    if #out == 0 then
        table.insert(out, { skillId = generalSkill(), level = 0 })
    end
    return out
end
Index._recipeSkills = recipeSkills

local function recipeDisplayName(recipe)
    local ok, name = pcall(function() return recipe:getTranslationName() end)
    if ok and name and name ~= "" then return tostring(name) end
    return tostring(recipe:getName())
end

-- ResourceType may not be exposed as a Lua global, so compare by name first.
local function isItemInput(input)
    local rt = input:getResourceType()
    if rt == nil then return true end
    if tostring(rt) == "Item" then return true end
    return ResourceType ~= nil and rt == ResourceType.Item
end

local function indexCraftRecipe(recipe)
    local recipeName = tostring(recipe:getName())
    local source = "C:" .. recipeName
    local display = recipeDisplayName(recipe)
    local skills = recipeSkills(recipe)

    jeach(recipe:getInputs(), function(input)
        if not isItemInput(input) then return end
        if input:isAcceptsAnyItem() then return end
        local role = (input:isKeep() or input:isTool()) and Index.ROLE_TOOL or Index.ROLE_MATERIAL
        jeach(input:getPossibleInputItems(), function(item)
            local fullType = tostring(item:getFullName())
            for _, s in ipairs(skills) do
                addUse(fullType, s.skillId, role, source, display, s.level, recipeName)
            end
        end)
    end)
end

-- Fixer names in scripts may be "DuctTape" or "Base.DuctTape". GUESSED format, see NOTES.md.
local function resolveItemName(name)
    if name == nil then return nil end
    name = tostring(name)
    local sm = getScriptManager()
    local item = sm:getItem(name)
    if item == nil and not string.find(name, ".", 1, true) then
        item = sm:getItem("Base." .. name)
    end
    if item == nil then return nil end
    return tostring(item:getFullName())
end

local function itemDisplayName(fullType)
    local item = fullType and getScriptManager():getItem(fullType)
    if item then
        local ok, n = pcall(function() return item:getDisplayName() end)
        if ok and n then return tostring(n) end
    end
    return fullType
end

local function indexFixer(fixing, fixer, source, display)
    if fixer == nil then return end
    local fullType = resolveItemName(fixer:getFixerName())
    if fullType == nil then
        Index.stats.unresolvedFixers = (Index.stats.unresolvedFixers or 0) + 1
        return
    end
    local any = false
    jeach(fixer:getFixerSkills(), function(fs)
        local perk = Perks.FromString(tostring(fs:getSkillName()))
        local id = perk and skillFromPerk(perk)
        if id then
            any = true
            addUse(fullType, id, Index.ROLE_REPAIR, source, display, fs:getSkillLevel() or 0, nil)
        end
    end)
    if not any then
        addUse(fullType, generalSkill(), Index.ROLE_REPAIR, source, display, 0, nil)
    end
end

local function indexFixing(fixing)
    local name = tostring(fixing:getName())
    local source = "F:" .. name
    local display = name
    local required = fixing:getRequiredItem()
    if jsize(required) > 0 then
        local first = resolveItemName(required:get(0))
        local label = first and itemDisplayName(first) or tostring(required:get(0))
        if jsize(required) > 1 then label = label .. ", ..." end
        display = getText("IGUI_SkillTags_RepairOf", label)
    end
    jeach(fixing:getFixers(), function(fixer)
        indexFixer(fixing, fixer, source, display)
    end)
    indexFixer(fixing, fixing:getGlobalItem(), source, display)
end

local function indexLiterature(item)
    local learned = item:getLearnedRecipes()
    if jsize(learned) == 0 then return end
    local fullType = tostring(item:getFullName())
    local sm = getScriptManager()
    jeach(learned, function(recipeName)
        recipeName = tostring(recipeName)
        local recipe = sm:getCraftRecipe(recipeName)
        local display, skills = recipeName, nil
        if recipe then
            display = recipeDisplayName(recipe)
            skills = recipeSkills(recipe)
        else
            skills = { { skillId = generalSkill(), level = 0 } }
        end
        for _, s in ipairs(skills) do
            addUse(fullType, s.skillId, Index.ROLE_UNLOCK, "L:" .. recipeName, display, s.level, recipeName)
        end
    end)
end

-- Runs fn(x) for each element, each in its own pcall. Failures are counted and the first few are logged.
local function safeEach(list, label, fn, nameOf)
    local done, failed = 0, 0
    jeach(list, function(x)
        local ok, err = pcall(fn, x)
        if ok then
            done = done + 1
        else
            failed = failed + 1
            if failed <= 5 then
                local who = "?"
                pcall(function() who = tostring(nameOf(x)) end)
                Log.error(label .. " '" .. who .. "' skipped: " .. tostring(err))
            end
        end
    end)
    if failed > 5 then
        Log.error(label .. ": " .. (failed - 5) .. " more failures not shown")
    end
    return done, failed
end

local function finalize()
    local skillUsed = {}
    local count = 0
    for _, entry in pairs(Index.byItem) do
        count = count + 1
        local list = {}
        for _, g in pairs(entry.groups) do
            table.sort(g.recipes, function(a, b)
                if a.level ~= b.level then return a.level < b.level end
                return a.name < b.name
            end)
            g.recipeSet = nil
            table.insert(list, g)
        end
        table.sort(list, function(a, b)
            local an = Index.skills[a.skillId].name
            local bn = Index.skills[b.skillId].name
            local ag, bg = a.skillId == Index.GENERAL, b.skillId == Index.GENERAL
            if ag ~= bg then return bg end -- General last
            if an ~= bn then return an < bn end
            return ROLE_ORDER[a.role] < ROLE_ORDER[b.role]
        end)
        entry.groupList = list
        entry.recipeSet = nil
        entry.common = entry.total >= Index.COMMON_THRESHOLD

        -- Primary skill (badge colour): most uses, ties broken by id; General only if nothing else.
        local best, bestN, n = nil, -1, 0
        for skillId, uses in pairs(entry.skills) do
            n = n + 1
            skillUsed[skillId] = true
            if skillId ~= Index.GENERAL and (uses > bestN or (uses == bestN and skillId < best)) then
                best, bestN = skillId, uses
            end
        end
        entry.primarySkill = best or (entry.skills[Index.GENERAL] and Index.GENERAL) or nil
        entry.skillCount = n
    end

    local list = {}
    for id in pairs(skillUsed) do table.insert(list, id) end
    table.sort(list, function(a, b)
        local ag, bg = a == Index.GENERAL, b == Index.GENERAL
        if ag ~= bg then return bg end
        return Index.skills[a].name < Index.skills[b].name
    end)
    Index.skillList = list
    Index.stats.items = count
end

function Index.reset()
    Index.built = false
    Index.byItem = {}
    Index.skills = {}
    Index.skillList = {}
    Index.stats = {}
end

function Index.build()
    if Index.built then return end
    Index.reset()
    Index.built = true -- set first, so a failing build is not retried every frame

    local t0 = getTimestampMs and getTimestampMs() or 0
    local sm = getScriptManager()
    local seenRecipes = {}
    local function craftOnce(recipe)
        local name = tostring(recipe:getName())
        if seenRecipes[name] then return end
        seenRecipes[name] = true
        indexCraftRecipe(recipe)
    end
    local function nameOf(x) return x:getName() end

    local nR, fR = 0, 0
    local ok, err = pcall(function()
        nR, fR = safeEach(sm:getAllCraftRecipes(), "recipe", craftOnce, nameOf)
    end)
    if not ok then Log.error("getAllCraftRecipes failed: " .. tostring(err)) end

    local nB, fB = 0, 0
    ok, err = pcall(function()
        nB, fB = safeEach(sm:getAllBuildableRecipes(), "build recipe", craftOnce, nameOf)
    end)
    if not ok then Log.error("getAllBuildableRecipes failed: " .. tostring(err)) end

    local nF, fF = 0, 0
    ok, err = pcall(function()
        nF, fF = safeEach(sm:getAllFixing(ArrayList.new()), "fixing", indexFixing, nameOf)
    end)
    if not ok then Log.error("getAllFixing failed: " .. tostring(err)) end

    local nL, fL = 0, 0
    ok, err = pcall(function()
        nL, fL = safeEach(sm:getAllItems(), "literature item", indexLiterature, function(x) return x:getFullName() end)
    end)
    if not ok then Log.error("getAllItems failed: " .. tostring(err)) end

    ok, err = pcall(finalize)
    if not ok then Log.error("finalize failed: " .. tostring(err)) end

    local t1 = getTimestampMs and getTimestampMs() or 0
    Log.info(string.format(
        "index built: %d recipes (%d failed), %d fixings (%d failed), %d items scanned for literature (%d failed), %d items indexed, %d skills, %d unresolved fixer names, %d ms",
        nR + nB, fR + fB, nF, fF, nL, fL, Index.stats.items or 0, #Index.skillList,
        Index.stats.unresolvedFixers or 0, t1 - t0))
end

-- Returns the entry for an item full type ("Base.Needle"), or nil if it has no crafting uses.
function Index.get(fullType)
    if not Index.built then Index.build() end
    return Index.byItem[fullType]
end

function Index.skillName(skillId)
    local s = Index.skills[skillId]
    return s and s.name or tostring(skillId)
end

function Index.skillPerk(skillId)
    local s = Index.skills[skillId]
    return s and s.perk
end

return Index
