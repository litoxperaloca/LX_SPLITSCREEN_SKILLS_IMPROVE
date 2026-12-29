--[[
    LX_SPLITSCREEN_SKILLS_IMPROVE

    Every local character (player 1, 2, 3 or 4 in split-screen) is brought up to a skill floor,
    once per character. Four groups, each with its own level, and a percentage per player: whoever
    plays less can get the whole floor and the veteran half of it, or nothing.

    - Levels are only ever RAISED. A character who is already higher keeps what they have.
    - Uses the same path as the game's own debug menu (setPerkLevelDebug + setXPToLevel),
      which fires LevelPerk, so the game auto-learns the recipes for those levels.
    - The applied floor is stored in the character's modData: reloading never repeats it.
      A new character (after dying, for instance) gets it again.
    - Raise the floor in the mod options and the characters in play top up right away; lowering it
      never takes anything away.
]]

LXSkillsImprove = LXSkillsImprove or {}
local M = LXSkillsImprove

local STATE = "LX_SkillsImprove"            -- md[STATE] = { [group] = floor already applied }
local LEGACY_V2 = "LX_SkillsImprove_v2"     -- characters from v2.0.0 (combat 10 / craft 5)

M.GROUPS = {
    combat = { "Strength", "Fitness", "Aiming", "Reloading" },
    melee = { "Axe", "Blunt", "SmallBlunt", "LongBlade", "SmallBlade", "Spear", "Maintenance",
        "Nimble", "Lightfoot", "Sneak", "Sprinting" },
    craft = { "Woodwork", "MetalWelding", "Electricity", "Mechanics", "Masonry", "Blacksmith", "Carving",
        "Tailoring", "Pottery", "Glassmaking", "Butchering" },
    survival = { "Doctor", "Cooking", "Farming", "Husbandry", "Fishing", "PlantScavenging", "Trapping",
        "Tracking", "FlintKnapping" },
}
M.ORDER = { "combat", "melee", "craft", "survival" }

M.opt = {
    enabled = true,
    floor = { combat = 10, melee = 0, craft = 5, survival = 0 },
    percent = { [0] = 100, 100, 100, 100 },
}
local opt = M.opt

local function log(msg) print("[LX_SkillsImprove] " .. tostring(msg)) end

-- The level a group gets for that player: 50% of 5 is 3, not 2.
function M.floorFor(group, playerNum)
    return math.floor(opt.floor[group] * opt.percent[playerNum] / 100 + 0.5)
end

-- Raises every perk in 'names' to 'level'. Never lowers. Returns how many were raised.
local function raise(player, names, level)
    local raised = 0
    for _, name in ipairs(names) do
        local perk = Perks[name]
        if not perk then
            log("skill not present in this build: " .. name)
        elseif player:getPerkLevel(perk) < level then
            player:setPerkLevelDebug(perk, level)
            player:getXp():setXPToLevel(perk, level)
            raised = raised + 1
        end
    end
    return raised
end

function M.improve(player, playerNum)
    if not opt.enabled then return end
    local md = player:getModData()
    local applied = md[STATE]
    if type(applied) ~= "table" then
        applied = md[LEGACY_V2] and { combat = 10, craft = 5 } or {}
        md[STATE] = applied
    end

    local raised = 0
    for _, group in ipairs(M.ORDER) do
        local level = M.floorFor(group, playerNum)
        if (applied[group] or 0) < level then
            raised = raised + raise(player, M.GROUPS[group], level)
            applied[group] = level
        end
    end
    if raised == 0 then return end

    getScriptManager():checkAutoLearn(player) -- recipes that are learned automatically at a given level
    HaloTextHelper.addGoodText(player, getText("UI_LXSI_halo") .. " (" .. raised .. ")")
    log("player " .. (playerNum + 1) .. ": " .. raised .. " skill(s) raised")
end

local Spawn = require "LXSI_Spawn"
Spawn.onReady(M.improve)

-- ---------------------------------------------------------------- options
if PZAPI and PZAPI.ModOptions then
    local o = PZAPI.ModOptions:create("LXSplitSkills", getText("UI_LXSI_name"))
    o:addDescription(getText("UI_LXSI_desc"))
    o:addSeparator()
    local tEnabled = o:addTickBox("ENABLED", getText("UI_LXSI_enable"), true, getText("UI_LXSI_enable_tip"))
    local floors, percents, all = {}, {}, {}
    for _, group in ipairs(M.ORDER) do
        floors[group] = o:addSlider(string.upper(group), getText("UI_LXSI_" .. group), 0, 10, 1, opt.floor[group],
            getText("UI_LXSI_" .. group .. "_tip"))
        table.insert(all, floors[group])
    end
    o:addSeparator()
    for n = 0, 3 do
        percents[n] = o:addSlider("PLAYER_" .. (n + 1), getText("UI_LXSI_player", tostring(n + 1)), 0, 100, 10, 100,
            getText("UI_LXSI_player_tip"))
        table.insert(all, percents[n])
    end

    local function setSlidersEnabled(on)
        for _, s in ipairs(all) do s:setEnabled(on == true) end
    end

    o.apply = function()
        opt.enabled = tEnabled:getValue() == true
        for _, group in ipairs(M.ORDER) do opt.floor[group] = floors[group]:getValue() end
        for n = 0, 3 do opt.percent[n] = percents[n]:getValue() end
        setSlidersEnabled(opt.enabled)
        Spawn.eachReady(M.improve) -- in play: no need to wait for the next spawn
    end

    -- onChange runs on the click, BEFORE the options screen writes the new value into the
    -- option (MainOptions does that in its own apply()), so getValue() would still hand back
    -- the previous one here. Use the value we are given, and only touch the greying: the real
    -- settings are read in apply(), which PZAPI calls right after committing every value.
    tEnabled.onChange = function(_, value) setSlidersEnabled(value) end

    -- PZAPI does not call apply() on load: force it on menu entry and on game start.
    Events.OnMainMenuEnter.Add(function() o:apply() end)
    Events.OnGameStart.Add(function() o:apply() end)
end
