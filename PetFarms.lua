local _, addon = ...
local pets, petDropLines = addon.farmPets, addon.petDropLines
local farmsByNPC = {}
local questieDB, zoneDB, renderer
local minimapSetting, plateSetting

local function dropLine(pet, id)
    if pet.container then return "Pet: " .. pet.name .. " (open " .. pet.container .. ")" end
    local rate = addon.whelpRates[id]
    return rate and ("Pet: %s (~%g%% drop)"):format(pet.name, rate) or ("Pet: " .. pet.name)
end

local function indexSource(pet, id)
    local farms = farmsByNPC[id] or {}
    farmsByNPC[id] = farms
    farms[#farms + 1] = pet
    local key, line = tostring(id), dropLine(pet, id)
    petDropLines[key] = petDropLines[key] and (petDropLines[key] .. "\n" .. line) or line
end

for _, pet in ipairs(pets) do
    for id in pairs(pet.sources) do indexSource(pet, id) end
end

local function petIcon(pet)
    -- GetItemIconByID can resolve an item before the player learns the pet.
    return C_Item.GetItemIconByID(pet.item) or "Interface\\Icons\\INV_Misc_Foot_Centaur"
end

local function collectPoints(pet)
    local points, byLocation = {}, {}
    local function add(area, x, y, kind, body, npcID)
        if type(x) ~= "number" or type(y) ~= "number" or x < 0 or y < 0 or x > 100 or y > 100 then return end
        local key = ("%d/%g/%g"):format(area, x, y)
        local point = byLocation[key]
        if not point then
            local mapID = zoneDB:GetUiMapIdByAreaId(area)
            if not mapID or mapID == 0 then return end
            point = { area = area, mapID = mapID, x = x, y = y, kind = kind, lines = {}, npcByLine = {}, pet = pet }
            byLocation[key] = point
            points[#points + 1] = point
        end
        if point.npcByLine[body] then return end
        point.npcByLine[body] = tostring(npcID)
        point.lines[#point.lines + 1] = body
    end
    for id, fallbackName in pairs(pet.sources) do
        local name = questieDB.QueryNPCSingle(id, "name") or fallbackName
        local low = questieDB.QueryNPCSingle(id, "minLevel")
        local high = questieDB.QueryNPCSingle(id, "maxLevel")
        if low and low > 0 then
            name = ("%s (Lv %s)"):format(name, high and high > low and (low .. "-" .. high) or low)
        end
        local body = name
        if addon.whelpRates[id] then body = body .. ("  ~%g%% drop"):format(addon.whelpRates[id]) end
        if pet.notes and pet.notes[id] then body = body .. "\n" .. pet.notes[id] end
        for area, locations in pairs(questieDB.QueryNPCSingle(id, "spawns") or {}) do
            for _, xy in ipairs(locations) do
                if xy[1] == -1 and xy[2] == -1 then
                    -- Questie's instance sentinel provides no position inside.
                    local dungeon = zoneDB:GetLocalizedDungeonName(area) or C_Map.GetAreaInfo(area)
                    for _, entrance in ipairs(zoneDB:GetDungeonLocation(area) or {}) do
                        add(entrance[1], entrance[2], entrance[3], "Instance entrance",
                            name .. " — inside " .. (dungeon or "the instance"), id)
                    end
                else
                    add(area, xy[1], xy[2], "Known spawn", body, id)
                end
            end
        end
        local extras = pet.sightings and pet.sightings[id]
        for _, xy in ipairs(extras or {}) do
            add(extras.area, xy[1], xy[2], "Reported farming area", body, id)
        end
    end
    return points
end

local function showPin(pin)
    local tip = pin.data.ManualTooltipData
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:SetText(tip.Title)
    for _, line in ipairs(tip.Body) do
        GameTooltip:AddLine(line, 0.86, 0.94, 0.81, true)
        local id = pin.npcByLine[line]
        if id then
            GameTooltip:AddLine(("Your kills: %d"):format(MetaTrailDB.kills[id] or 0), 0.8, 0.92, 0.72)
        end
    end
    GameTooltip:Show()
end

local function hidePin(pin)
    if GameTooltip:IsOwned(pin) then GameTooltip:Hide() end
end

-- Questie's OnMapChanged hook rescales every HBD world pin and refreshes
-- its glow. Farming icons scale with the map and have no glow layer.
local function getIconScale() return 1 end
local function noGlow() end

local function newPin(point, mini)
    local pin = CreateFrame("Frame", nil, mini and Minimap or UIParent)
    pin:Hide()
    local size = mini and 14 or 13
    pin:SetSize(size, size)
    if mini then pin:SetFrameLevel(Minimap:GetFrameLevel() + 3) end
    pin:SetMouseClickEnabled(false)
    pin:SetMouseMotionEnabled(true)
    pin:SetScript("OnEnter", showPin)
    pin:SetScript("OnLeave", hidePin)
    pin:SetScript("OnHide", hidePin)
    if not point.data then
        local zone = C_Map.GetAreaInfo(point.area) or ("Area " .. point.area)
        local lines = { ("%s · %s (%.1f, %.1f)"):format(point.kind, zone, point.x, point.y) }
        for _, line in ipairs(point.lines) do lines[#lines + 1] = line end
        if point.pet.container then lines[#lines + 1] = "Loot and open " .. point.pet.container .. "." end
        point.data = { Id = "MetaTrail" .. point.pet.item, Type = "manual", GetIconScale = getIconScale,
            ManualTooltipData = { Title = point.pet.name, Body = lines, disableShiftToRemove = true } }
    end
    -- Questie's own hover handler also inspects icons registered with HBDPins.
    pin.data, pin.miniMapIcon, pin.AreaID = point.data, mini, point.area
    pin.npcByLine = point.npcByLine
    pin.isManualIcon, pin.GlowUpdate = true, noGlow
    pin.UiMapID, pin.x, pin.y = point.mapID, point.x, point.y
    pin.texture = pin:CreateTexture(nil, "ARTWORK")
    pin.texture:SetAllPoints()
    pin.texture:SetTexture(petIcon(point.pet))
    pin.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    pin.texture.r, pin.texture.g, pin.texture.b, pin.texture.a = 1, 1, 1, 1
    return pin
end

local function refreshMaps(pet)
    if not renderer then return end
    local world = pet.setting:GetValue()
    local mini = world and minimapSetting:GetValue()
    if world and not pet.points then pet.points = collectPoints(pet) end
    if world ~= pet.worldVisible then
        if world then
            for _, p in ipairs(pet.points) do
                p.world = p.world or newPin(p, false)
                renderer:AddWorldMapIconMap(pet, p.world, p.mapID, p.x / 100, p.y / 100, HBD_PINS_WORLDMAP_SHOW_WORLD)
            end
        elseif pet.worldVisible then
            renderer:RemoveAllWorldMapIcons(pet)
        end
        pet.worldVisible = world
    end
    if mini ~= pet.miniVisible then
        if mini then
            for _, p in ipairs(pet.points) do
                p.mini = p.mini or newPin(p, true)
                renderer:AddMinimapIconMap(pet, p.mini, p.mapID, p.x / 100, p.y / 100, false, false)
            end
        elseif pet.miniVisible then
            renderer:RemoveAllMinimapIcons(pet)
        end
        pet.miniVisible = mini
    end
end

-- A nameplate is a visible screen-space unit. Store its token only while it
-- is on screen and clear our decorations before Blizzard reuses the plate.
local plateIcons, candidatePlates = {}, {}

local function clearPlate(unit)
    local plate = candidatePlates[unit]
    if not plate then return end
    candidatePlates[unit] = nil
    if not plate:IsForbidden() then
        for _, icon in ipairs(plateIcons[plate] or {}) do icon:Hide() end
    end
end

local function updatePlate(unit)
    clearPlate(unit)
    if not plateSetting or not plateSetting:GetValue() then return end
    local id = addon.creatureID(UnitGUID(unit))
    local farms = id and farmsByNPC[tonumber(id)]
    if not farms then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or plate:IsForbidden() then return end
    candidatePlates[unit] = plate
    local dead, attackable = UnitIsDead(unit), UnitCanAttack("player", unit)
    if issecretvalue(dead) or issecretvalue(attackable) or dead or not attackable then return end
    local shown = 0
    for _, pet in ipairs(farms) do
        if pet.setting and pet.setting:GetValue() then
            shown = shown + 1
            local icons = plateIcons[plate] or {}
            plateIcons[plate] = icons
            local icon = icons[shown]
            if not icon then
                icon = plate:CreateTexture(nil, "OVERLAY")
                icons[shown] = icon
                icon:SetSize(18, 18)
                icon:SetPoint("LEFT", plate, "RIGHT", 3 + 19 * (shown - 1), 0)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            icon:SetTexture(petIcon(pet))
            icon:Show()
        end
    end
end

local function refreshPlates()
    for unit in pairs(candidatePlates) do clearPlate(unit) end
    if not plateSetting:GetValue() then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        if not plate:IsForbidden() then
            local unit = plate:GetUnit()
            if not issecretvalue(unit) and unit then updatePlate(unit) end
        end
    end
end

local function migrateWhelpSettings(db)
    if db.petFarmsMigrated then return end
    for _, pet in ipairs(pets) do
        local enabled, hasLegacy = false, false
        for id in pairs(pet.sources) do
            if addon.whelpRates[id] then
                hasLegacy = true
                local key = id == 4324 and "showWhelpSpawns" or ("showWhelpSpawns" .. id)
                if db[key] == true or (id == 4324 and db[key] == nil) then enabled = true end
            end
        end
        local key = "trackPet" .. pet.item
        if hasLegacy and db[key] == nil then db[key] = enabled end
    end
    db.petFarmsMigrated = true
end

local function onLogin()
    if type(MetaTrailDB) ~= "table" then MetaTrailDB = {} end
    migrateWhelpSettings(MetaTrailDB)
    local category = Settings.RegisterVerticalLayoutCategory("MetaTrail")
    local function checkbox(key, label, default, description, changed)
        local setting = Settings.RegisterAddOnSetting(category, "MetaTrail_" .. key, key,
            MetaTrailDB, "boolean", label, default)
        setting:SetValueChangedCallback(changed)
        Settings.CreateCheckbox(category, setting, description)
        return setting
    end
    minimapSetting = checkbox("farmMinimap", "Known spawns on the minimap", true,
        "Show nearby farming locations for the pets selected below. The world map also shows distant zones. Map pins use Questie.",
        function() for _, pet in ipairs(pets) do refreshMaps(pet) end end)
    plateSetting = checkbox("farmNameplates", "Pet icons on enemy nameplates", true,
        "Mark living farm targets when their enemy nameplates are visible. Toggle enemy nameplates with the game's nameplate key.",
        refreshPlates)
    for _, pet in ipairs(pets) do
        pet.setting = checkbox("trackPet" .. pet.item, pet.name, pet.item == 10822, pet.guide, function()
            refreshMaps(pet)
            refreshPlates()
        end)
    end
    Settings.RegisterAddOnCategory(category)
    SLASH_METATRAIL1 = "/metatrail"
    SlashCmdList.METATRAIL = function(message)
        if (message or ""):lower():match("^%s*kills%s*$") then
            local total, types = 0, 0
            for _, count in pairs(MetaTrailDB.kills or {}) do
                total = total + count
                types = types + 1
            end
            print(("MetaTrail — %d personal kills across %d creature types on this character."):format(total, types))
        else
            Settings.OpenToCategory(category:GetID())
        end
    end
    refreshPlates()
    if Questie and Questie.API and Questie.API.RegisterOnReady then
        Questie.API.RegisterOnReady(function()
            questieDB = QuestieLoader:ImportModule("QuestieDB")
            zoneDB = QuestieLoader:ImportModule("ZoneDB")
            renderer = QuestieLoader:ImportModule("HBDPins")
            for _, pet in ipairs(pets) do
                -- Include additional drop sources if an updated QuestieDB knows them.
                for _, id in ipairs(questieDB.QueryItemSingle(pet.lootItem or pet.item, "npcDrops") or {}) do
                    if not pet.sources[id] then
                        pet.sources[id] = questieDB.QueryNPCSingle(id, "name") or ("NPC " .. id)
                        indexSource(pet, id)
                    end
                end
                refreshMaps(pet)
            end
            refreshPlates()
        end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UNIT_HEALTH")
events:RegisterEvent("UNIT_FLAGS")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        onLogin()
    elseif event == "PLAYER_REGEN_ENABLED" and plateSetting then
        refreshPlates()
    elseif not issecretvalue(unit) and unit then
        if event == "NAME_PLATE_UNIT_ADDED" then
            updatePlate(unit)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            clearPlate(unit)
        elseif candidatePlates[unit] then
            updatePlate(unit)
        end
    end
end)
