local _, PC = ...
local T = PC.Translate or function(text) return text end
local Fishing = {}
PC:RegisterModule("Fishing", Fishing)
local U = PC.Util
local SKILL_ID = 356

local function enabled()
    if type(PC.IsFeatureEnabled) == "function" then return PC:IsFeatureEnabled("showFishing") end
    local settings = PC.db or {}
    return settings.enabled ~= false and settings.showFishing ~= false
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function publicTable(value)
    return U.IsPublic(value) and type(value) == "table" and value or nil
end
local function number(value)
    return U.IsNumber(value) and value >= -10000 and value <= 10000 and value or nil
end
local function id(value)
    return U.IsNumber(value) and value > 0 and value % 1 == 0 and value or nil
end
local function text(value)
    return U.IsPublic(value) and type(value) == "string" and value ~= "" and value or nil
end
local function areaName(areaID, fallback)
    local name = C_Map and call(C_Map.GetAreaInfo, areaID)
    name = text(name)
    return U.CleanLabel(name, fallback)
end

-- Reading the skill by its numeric ID works with any client language and does
-- not expand headers, select a profession, change a filter or open a window.
function Fishing:GetSkill()
    if not enabled() then return nil end
    local record = C_SkillInfo and publicTable(call(C_SkillInfo.GetSkillLineInfoByID, SKILL_ID))
    if record and id(record.skillID) == SKILL_ID then
        local rank, maximum = number(record.rank), number(record.maxRank)
        if rank and rank >= 0 then
            local temporary, modifier = number(record.tempPoints), number(record.modifier)
            local effective
            if temporary and modifier then effective = math.max(0, rank + temporary + modifier) end
            return { learned=rank > 0, rank=rank, maxRank=maximum,
                tempPoints=temporary, modifier=modifier, effectiveRank=effective,
                bonusesComplete=false, source="C_SkillInfo" }
        end
    end
    -- Legacy clients explicitly return fishing in the fourth profession slot.
    -- Do not infer identity from an English profession label.
    local _, _, _, fishing = call(GetProfessions)
    if id(fishing) then
        local _, _, rank, maximum, _, _, skillID = call(GetProfessionInfo, fishing)
        rank, maximum = number(rank), number(maximum)
        if id(skillID) == SKILL_ID and rank and rank >= 0 then
            -- This API does not establish all temporary equipment/lure bonuses.
            return { learned=rank > 0, rank=rank, maxRank=maximum, source="GetProfessionInfo" }
        end
    end
    return { learned=nil }
end

function Fishing:BuildLookup()
    if not enabled() then return end
    self.byMap = {}
    local data = PC.Data and PC.Data.Fishing
    local areas = PC.Data and PC.Data.Areas
    if type(data) ~= "table" or type(areas) ~= "table" then return end
    local ordered = {}
    for areaID in pairs(data.zones or {}) do ordered[#ordered + 1] = areaID end
    local observations = data.observations and data.observations.zones or {}
    for areaID in pairs(observations) do
        if not data.zones[areaID] then ordered[#ordered + 1] = areaID end
    end
    table.sort(ordered)
    for _, areaID in ipairs(ordered) do
        local area, reference = areas[areaID], data.zones[areaID]
        local mapID = area and id(area.uiMapID)
        -- Multiple names for the same instance must agree before sharing a map.
        if mapID then
            local existing = self.byMap[mapID]
            if existing == nil then
                self.byMap[mapID] = areaID
            elseif existing ~= false and existing ~= areaID then
                local other = data.zones[existing]
                if not other or not reference or observations[existing] or observations[areaID]
                    or other.min ~= reference.min or other.full ~= reference.full then self.byMap[mapID] = false end
            end
        end
    end
end

local function copyObservation(record, source, currentSubzone)
    if type(record) ~= "table" then return nil end
    local scopeName
    if id(record.scopeAreaID) then
        scopeName = areaName(record.scopeAreaID, record.scopeName)
        -- A named coast is not evidence for every lake in its parent zone.
        if currentSubzone and currentSubzone ~= scopeName then return nil end
    end
    local result = { recommended=record.recommended, reports=record.reports, date=record.date,
        skillStep=record.skillStep, scopeAreaID=record.scopeAreaID, scopeName=scopeName,
        locationsUnspecified=record.locationsUnspecified, samples={}, cleanCaught=0,
        exactThresholdKnown=false, verifiedForever=false, isObservation=true,
        source=source.source, sourceRevision=source.sourceRevision, sourceVersion=source.version,
        sourceURL=source.sourceURL .. "/blob/" .. source.sourceRevision .. "/" .. record.sourceFile,
        skillBasis=source.skillBasis }
    for _, sample in ipairs(record.samples or {}) do
        local copy = {}
        for key, value in pairs(sample) do copy[key] = value end
        result.samples[#result.samples + 1] = copy
        if number(sample.skillMin) and sample.skillMin >= record.recommended and sample.escaped == 0
            and number(sample.caught) then result.cleanCaught = result.cleanCaught + sample.caught end
    end
    return result
end

function Fishing:GetInfo(mapID, overview)
    if not enabled() then return nil end
    if PC.IsFeatureEnabled and not PC:IsFeatureEnabled("showFishing") then return nil end
    if not id(mapID) then return nil end
    if not self.byMap then self:BuildLookup() end
    local areaID = self.byMap[mapID]
    if not areaID then return nil end
    local data = PC.Data.Fishing
    local zone = data.zones[areaID]
    local observationSource = data.observations
    local recorded = observationSource and observationSource.zones and observationSource.zones[areaID]
    local zoneName = areaName(areaID, zone and zone.name or recorded and recorded.name)
    local selected, selectedArea = zone, areaID
    local currentMap = C_Map and call(C_Map.GetBestMapForUnit, "player")
    -- A continent hover describes the viewed zone, independent of where the
    -- player happens to stand. Scoped observations keep their named coast.
    local currentSubzone = not overview and id(currentMap) == mapID and text(call(GetSubZoneText)) or nil
    local observation = copyObservation(recorded, observationSource, currentSubzone)
    local guide = observationSource and observationSource.guide
    local guideZone = guide and guide.zones and guide.zones[areaID]
    if observation and guideZone then
        observation.guideSource, observation.guideURL = guide.source, guide.sourceURL
        observation.guideMin, observation.guideFull = guideZone.min, guideZone.full
        observation.guideConflict = guideZone.full ~= observation.recommended
    end
    local exceptions = {}
    for subzoneID, reference in pairs(data.subzones or {}) do
        if reference.parentAreaID == areaID then
            local name = areaName(subzoneID, reference.name)
            exceptions[#exceptions + 1] = { areaID=subzoneID, name=name, min=reference.min, full=reference.full }
            -- Compare only localized public names, and only on the actual map.
            if currentSubzone and currentSubzone == name then
                selected, selectedArea = reference, subzoneID
            end
        end
    end
    table.sort(exceptions, function(a,b) return a.areaID < b.areaID end)
    local guideCatalog=PC.Data.FishingGuideCatalog
    local published=PC.Data.FishingGuideZones and PC.Data.FishingGuideZones[selectedArea]
    local sourceVerified=guideCatalog and guideCatalog.sourceVerified==true and published and published.sourceVerified==true
    if not sourceVerified and not observation then return nil end
    return { mapID=mapID, areaID=selectedArea, zoneAreaID=areaID,
        name=selected and areaName(selectedArea, selected.name) or zoneName, zoneName=zoneName,
        min=sourceVerified and published.min or nil, full=sourceVerified and published.full or nil, isSubzone=selectedArea ~= areaID,
        exceptions=exceptions, skill=self:GetSkill(), isReference=false, verifiedForever=false,sourceVerified=sourceVerified==true,
        observation=observation, source=sourceVerified and (published.sourceName or "Wowhead") or observation and observation.source,
        sourceURL=sourceVerified and (published.sourceURL or guideCatalog.sourceURL) or observation and observation.sourceURL }
end

function Fishing:GetSummary(mapID)
    local info = self:GetInfo(mapID)
    if not info then return nil end
    if not info.sourceVerified and not info.observation then return nil end
    
    local observation = info.observation
    local summary
    if info.sourceVerified then
        summary = string.format(T("Fishing %d–%d"), info.min, info.full)
    elseif observation then
        summary = string.format(T("Fishing: suggested about %d (Forever observation, %d catches/0 escaped)"),
            observation.recommended, observation.cleanCaught)
        if observation.scopeName then summary = summary .. " (" .. observation.scopeName .. ")" end
        if observation.guideConflict then
            summary = summary .. string.format(T(" · Wowhead guide %d"), observation.guideFull)
        end
    end
    local skill = info.skill
    if skill.learned == true then
        if skill.effectiveRank then
            -- The native skill line does not establish every equipped bonus.
            -- Do not compare this reported subtotal to a guaranteed threshold.
            summary = summary .. string.format(T(" · reported %d"), skill.effectiveRank)
        elseif skill.rank then
            summary = summary .. string.format(T(" · base %d"), skill.rank)
        end
    elseif skill.learned == false then
        summary = summary .. T(" · not learned")
    end
    return summary
end

function Fishing:Initialize()
    self:BuildLookup()
    local function changed()
        if enabled() then PC:Fire("FISHING_CHANGED") end
    end
    PC:RegisterEvent("SKILL_LINES_CHANGED", changed)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", changed)
    PC:RegisterEvent("ZONE_CHANGED", changed)
    PC:RegisterEvent("ZONE_CHANGED_NEW_AREA", changed)
    PC:RegisterCallback("SETTINGS_CHANGED", function()
        if enabled() then
            if not self.byMap then self:BuildLookup() end
            changed()
        end
    end)
end
