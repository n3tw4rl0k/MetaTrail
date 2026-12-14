local _, addon = ...

-- Spawn GUIDs differ, but the NPC ID is shared by all copies of the creature.
local function creatureID(guid)
    if not issecretvalue(guid) and type(guid) == "string" then
        return guid:match("^Creature%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    end
end

addon.creatureID = creatureID

local function creatureKey(id, level)
    if id and not issecretvalue(level) and level > 0 then return id .. ":" .. level end
end

-- Classic's level bands for the XP reduction on lower-level enemies.
local lowerLevelBands = {
    {7, 5}, {9, 6}, {11, 7}, {15, 8}, {19, 9}, {29, 11},
    {39, 12}, {44, 13}, {49, 14}, {54, 15}, {59, 16},
}

-- Highest gray mob level while leveling in Forever.
local function grayLevel(playerLevel)
    if playerLevel <= 5 then return 0 end
    if playerLevel < 40 then return playerLevel - 5 - math.floor(playerLevel / 10) end
    return playerLevel - 1 - math.floor(playerLevel / 5)
end

local function estimateSoloXP(playerLevel, mobLevel, rank)
    if mobLevel <= grayLevel(playerLevel) then return 0 end
    local difference = mobLevel - playerLevel
    local xp
    if difference < 0 then
        local divisor = 17
        for _, band in ipairs(lowerLevelBands) do
            if playerLevel <= band[1] then
                divisor = band[2]
                break
            end
        end
        -- Forever uses the lower-level enemy's level for the base reward.
        xp = (45 + 5 * mobLevel) * (divisor + difference) / divisor
    else
        xp = (45 + 5 * playerLevel) * (20 + math.min(difference, 4)) / 20
    end
    if rank == "elite" or rank == "rareelite" or rank == "worldboss" then
        xp = xp * 2
    end
    return math.max(0, math.floor(xp + 0.5))
end

local soloRewards, groupRewards, killCounts
local previousLevel, previousXP, previousRest
local lastTargetGUID, lastTargetKey
local pending

local function snapshot()
    previousLevel = UnitLevel("player")
    previousXP = UnitXP("player")
    previousRest = GetXPExhaustion() or 0
    if not soloRewards or MetaTrailDB.level ~= previousLevel then
        MetaTrailDB.level = previousLevel
        soloRewards = {}
        MetaTrailDB.rewards = soloRewards
        groupRewards = {}
    end
end

local function finishBatch()
    local batch = pending
    pending = nil
    local gain = UnitXP("player") - previousXP
    if batch.key and not batch.ambiguous and batch.xpChanges == 1 and gain > 0
        and previousLevel == UnitLevel("player") then
        -- The blue section of the XP bar includes both base and bonus XP.
        local restUsed = math.max(0, previousRest - (GetXPExhaustion() or 0))
        local base = gain - math.floor(restUsed / 2)
        if base > 0 then
            local rewards = IsInGroup() and groupRewards or soloRewards
            rewards[batch.key] = base
        end
    end
    snapshot()
end

local function recordPersonalKill(batch, attackerGUID, victimGUID, id)
    if not id or issecretvalue(attackerGUID) or not attackerGUID then return end
    local player = UnitGUID("player")
    if issecretvalue(player) or attackerGUID ~= player then
        local pet = UnitGUID("pet")
        if issecretvalue(pet) or attackerGUID ~= pet then return end
    end
    -- Deduplicate death notifications within this XP batch, including area kills.
    if not batch.counted then batch.counted = {} end
    if batch.counted[victimGUID] then return end
    batch.counted[victimGUID] = true
    killCounts[id] = (killCounts[id] or 0) + 1
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, first, victimGUID)
    if event == "PLAYER_LOGIN" then
        if type(MetaTrailDB) ~= "table" then MetaTrailDB = {} end
        if type(MetaTrailDB.kills) ~= "table" then MetaTrailDB.kills = {} end
        killCounts = MetaTrailDB.kills
        if type(MetaTrailDB.rewards) == "table" then
            soloRewards = MetaTrailDB.rewards
        end
        groupRewards = {}
        snapshot()
        for _, name in ipairs({ "PLAYER_TARGET_CHANGED", "PARTY_KILL", "PLAYER_XP_UPDATE",
            "UPDATE_EXHAUSTION", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "GROUP_ROSTER_UPDATE" }) do
            self:RegisterEvent(name)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Keep the previous target if the client clears it as the mob dies.
        local guid = UnitGUID("target")
        if not issecretvalue(guid) and guid then
            lastTargetGUID = guid
            lastTargetKey = creatureKey(creatureID(guid), UnitLevel("target"))
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        groupRewards = {}
        if pending then pending.ambiguous = true end
    else
        if event == "PLAYER_XP_UPDATE" and first ~= "player" then return end
        -- XP and the kill notification can arrive in either order. Only learn
        -- from one identified kill and one XP gain, ignoring quest hand-ins.
        if not pending then
            pending = { xpChanges = 0, lastXP = previousXP }
            C_Timer.After(0.4, finishBatch)
        end
        if event == "PARTY_KILL" then
            local id = creatureID(victimGUID)
            recordPersonalKill(pending, first, victimGUID, id)
            if pending.sawKill then pending.ambiguous = true end
            pending.sawKill = true
            if not issecretvalue(victimGUID) and victimGUID then
                if victimGUID == lastTargetGUID then
                    pending.key = lastTargetKey
                else
                    local unit = UnitTokenFromGUID(victimGUID)
                    if not issecretvalue(unit) and unit then
                        pending.key = creatureKey(id, UnitLevel(unit))
                    end
                end
            end
        elseif event == "PLAYER_XP_UPDATE" then
            local current = UnitXP("player")
            if current ~= pending.lastXP then
                pending.xpChanges = pending.xpChanges + 1
                pending.lastXP = current
            end
        elseif event == "QUEST_TURNED_IN" or event == "PLAYER_LEVEL_UP" then
            pending.ambiguous = true
        end
    end
end)

local function displayedUnit(tooltip, data)
    local info = tooltip:GetPrimaryTooltipInfo()
    if issecretvalue(info) or not info or not canaccesstable(info) then return end
    if info ~= tooltip:GetProcessingTooltipInfo() or issecretvalue(info.getterName) then return end
    if info.getterName == "GetWorldCursor" then return "mouseover" end
    if info.getterName == "GetUnit" then
        local args = info.getterArgs
        if not issecretvalue(args) and args and canaccesstable(args) then return args[1] end
    end
    if not issecretvalue(data) and data and canaccesstable(data) and not issecretvalue(data.guid) and data.guid then
        return UnitTokenFromGUID(data.guid)
    end
end

addon.petDropLines = {}

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
    if tooltip ~= GameTooltip or tooltip:IsForbidden() or not soloRewards then return end
    local unit = displayedUnit(tooltip, data)
    if issecretvalue(unit) or not unit then return end
    local controlled = UnitPlayerControlled(unit)
    if issecretvalue(controlled) or controlled then return end
    local id = creatureID(UnitGUID(unit))
    local petDrop = addon.petDropLines[id]
    if petDrop then tooltip:AddLine(petDrop, 0.8, 0.92, 0.72) end
    local attackable, dead = UnitCanAttack("player", unit), UnitIsDead(unit)
    if issecretvalue(attackable) or issecretvalue(dead) then return end
    if id and (attackable or (dead and killCounts[id])) then
        tooltip:AddLine(("Your kills: %d"):format(killCounts[id] or 0), 0.80, 0.92, 0.72)
    end
    if not attackable or dead or UnitIsTapDenied(unit) then return end
    if not GameRulesUtil.CanShowExperienceBar() then return end

    local remaining = UnitXPMax("player") - UnitXP("player")
    if remaining <= 0 then return end
    local _, creatureType = UnitCreatureType(unit)
    if canaccessvalue(creatureType) and (creatureType == 8 or creatureType == 11 or creatureType == 12) then return end
    local playerLevel, mobLevel = UnitLevel("player"), UnitLevel(unit)
    if issecretvalue(playerLevel) or issecretvalue(mobLevel) then return end
    if not playerLevel or playerLevel <= 0 or not mobLevel or mobLevel <= 0 then return end
    local key = creatureKey(id, mobLevel)
    local grouped = IsInGroup()
    local sameLevel = playerLevel == previousLevel
    local groupXP = grouped and sameLevel and groupRewards[key]
    local soloXP = sameLevel and soloRewards[key]
    local base = groupXP or soloXP or estimateSoloXP(playerLevel, mobLevel, UnitClassification(unit))
    if base <= 0 then
        tooltip:AddLine("No kill XP", 0.65, 0.65, 0.65)
        return
    end
    local bonus = math.floor((GetXPExhaustion() or 0) / 2)
    local nextKillXP = base + math.min(base, bonus)
    local kills = math.ceil(math.max(remaining / 2, remaining - bonus) / base)
    local label = grouped and not groupXP and "Solo estimate: " or ""
    local count = kills == 1 and "kill" or "kills"
    tooltip:AddLine(("%s~%d XP  ·  ~%d %s to level %d"):format(label, nextKillXP, kills, count, playerLevel + 1),
        0.55, 0.85, 1)
end)
