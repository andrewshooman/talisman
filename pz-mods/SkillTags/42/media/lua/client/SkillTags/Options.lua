-- SkillTags: mod options (B42 PZAPI.ModOptions). Falls back to defaults if the API is missing.
local Log = require("SkillTags/Log")

local Options = {}

local DEFAULTS = {
    showTooltip    = true,
    showBadges     = true,
    collapseCommon = true,
    onlyMySkills   = false,
    alwaysExpand   = false,
    hideCookingWithMutie = true,
    highlightKey   = 0, -- 0 = unbound
}
Options.DEFAULTS = DEFAULTS

local modOptions = nil

local function create()
    if not (PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.create) then
        Log.once("nomodoptions", "PZAPI.ModOptions not found; using default options")
        return
    end
    local ok, err = pcall(function()
        local o = PZAPI.ModOptions:create("SkillTags", getText("UI_SkillTags_Title"))
        o:addTitle(getText("UI_SkillTags_Title"))
        o:addDescription(getText("UI_SkillTags_Description"))
        o:addTickBox("showTooltip", getText("UI_SkillTags_OptTooltip"), DEFAULTS.showTooltip, getText("UI_SkillTags_OptTooltip_tooltip"))
        o:addTickBox("showBadges", getText("UI_SkillTags_OptBadges"), DEFAULTS.showBadges, getText("UI_SkillTags_OptBadges_tooltip"))
        o:addTickBox("collapseCommon", getText("UI_SkillTags_OptCollapse"), DEFAULTS.collapseCommon, getText("UI_SkillTags_OptCollapse_tooltip"))
        o:addTickBox("onlyMySkills", getText("UI_SkillTags_OptOnlyMine"), DEFAULTS.onlyMySkills, getText("UI_SkillTags_OptOnlyMine_tooltip"))
        o:addTickBox("alwaysExpand", getText("UI_SkillTags_OptExpand"), DEFAULTS.alwaysExpand, getText("UI_SkillTags_OptExpand_tooltip"))
        o:addTickBox("hideCookingWithMutie", getText("UI_SkillTags_OptMutie"), DEFAULTS.hideCookingWithMutie, getText("UI_SkillTags_OptMutie_tooltip"))
        o:addKeyBind("highlightKey", getText("UI_SkillTags_OptHotkey"), DEFAULTS.highlightKey, getText("UI_SkillTags_OptHotkey_tooltip"))
        modOptions = o
    end)
    if not ok then
        Log.error("could not create mod options: " .. tostring(err))
        modOptions = nil
    end
end

function Options.get(id)
    if modOptions then
        local ok, value = pcall(function()
            local opt = modOptions:getOption(id)
            return opt and opt:getValue()
        end)
        if ok and value ~= nil then return value end
    end
    return DEFAULTS[id]
end

create()

return Options
