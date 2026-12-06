local addonName, PC = ...

-- A small badge on an existing OUTDOOR NPC nameplate. This module never enables
-- nameplates, changes CVars, modifies native nameplate scripts or hit-test points,
-- queries positions, or displays observations as proof that a recipe is missing.
local NPCs = { units = {}, badges = {}, dirty = true }
PC:RegisterModule("NPCs", NPCs)

local U = PC.Util
local MAX_PLATES = 200
local ICON = "Interface\\GossipFrame\\GossipGossipIcon"

local function read(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function public(value)
    return U.IsPublic(value)
end

local function number(value)
    return U.IsNumber(value)
end

local function unitToken(value)
    return public(value) and type(value) == "string" and value:match("^nameplate%d+$") and value or nil
end

local function npcIDFromGUID(guid)
    if not public(guid) or type(guid) ~= "string" then return nil end
    local kind = guid:match("^([^-]+)")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    local id = tonumber(guid:match("^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-"))
    return number(id) and id > 0 and id % 1 == 0 and id or nil
end

local function usableFrame(frame)
    if not public(frame) or (type(frame) ~= "table" and type(frame) ~= "userdata") then return false end
    if type(frame.IsForbidden) == "function" then
        local ok, forbidden = read(frame.IsForbidden, frame)
        if not ok or not public(forbidden) or forbidden ~= false then return false end
    end
    return true
end

function NPCs:IsBlocked()
    if PC.db and (PC.db.enabled==false or PC.db.enableProfessions==false or PC.db.showNPCIcons==false) then return true end
    if PC.IsFeatureEnabled and not PC:IsFeatureEnabled("enableProfessions") then return true end
    if PC:IsCombat() then return true end
    if type(PC.IsInInstance) == "function" then return PC:IsInInstance() end
    local ok, inside = read(IsInInstance)
    return not ok or not public(inside) or inside ~= false
end

function NPCs:HideBadge(badge, expectedUnit)
    if not badge or (expectedUnit and badge.pahnUnit ~= expectedUnit) then return end
    -- These are our own unprotected children. Never manipulate a forbidden or
    -- unexpectedly protected frame, including while cleaning up a recycled plate.
    if usableFrame(badge) then
        local ok, protected = true, false
        if type(badge.IsProtected) == "function" then ok, protected = read(badge.IsProtected, badge) end
        if ok and public(protected) and protected == false and type(badge.Hide) == "function" then
            badge:Hide()
        end
    end
    badge.pahnUnit, badge.pahnNPCID = nil, nil
end

function NPCs:HideAll()
    if self.allHidden then return end
    for _, badge in pairs(self.badges) do self:HideBadge(badge) end
    self.allHidden=true
end

function NPCs:RemoveUnit(unit)
    unit = unitToken(unit)
    if not unit then return end
    local binding = self.units[unit]
    if binding then self:HideBadge(binding.badge, unit) end
    self.units[unit] = nil
end

function NPCs:GetOffers(npcID)
    local catalog = PC.Professions
    if not catalog or type(catalog.GetNPCOffers) ~= "function" then return nil end
    local ok, offers = read(catalog.GetNPCOffers, catalog, npcID)
    if not ok or not public(offers) or type(offers) ~= "table" then return nil end
    local result = { count = 0, learnable = false, professionIDs = {} }
    local professions,classes,sourceKinds={},{},{}
    for index = 1, math.min(#offers, 512) do
        local offer = offers[index]
        -- Require positive evidence from the knowledge/catalog layer. In
        -- particular nil/unknown is never treated as false/unlearned here.
        if public(offer) and type(offer) == "table" and public(offer.known) and offer.known == false
            and public(offer.confirmed) and offer.confirmed == true
            and public(offer.kind) and (offer.kind == "recipe" or offer.kind == "training") then
            result.count = result.count + 1
            if public(offer.learnable) and offer.learnable == true then result.learnable = true end
            if number(offer.professionID) and offer.professionID>0 and offer.professionID%1==0 then
                professions[offer.professionID]=true
            end
            if number(offer.classID) and offer.classID>0 and offer.classID%1==0 then classes[offer.classID]=true end
            if public(offer.sourceKind) and (offer.sourceKind=="trainer" or offer.sourceKind=="vendor") then
                sourceKinds[offer.sourceKind]=true
            elseif offer.kind=="training" then sourceKinds.trainer=true end
        end
    end
    for professionID in pairs(professions) do result.professionIDs[#result.professionIDs+1]=professionID end
    table.sort(result.professionIDs)
    if #result.professionIDs==1 then result.professionID=result.professionIDs[1] end
    local classCount=0
    for classID in pairs(classes) do classCount=classCount+1;result.classID=classID end
    if classCount~=1 then result.classID=nil end
    if sourceKinds.trainer and not sourceKinds.vendor then result.kind="trainer"
    elseif sourceKinds.vendor and not sourceKinds.trainer then result.kind="vendor" end
    result.serviceType=result.kind=="trainer" and (result.classID and "class-training" or "profession-training")
        or result.kind=="vendor" and "recipe-vendor" or nil
    return result.count > 0 and result or nil
end

function NPCs:ApplyIcon(badge,offers)
    local texture=badge.Icon
    if type(texture.SetTexCoord)=="function" then texture:SetTexCoord(0,1,0,1) end
    local fallback=offers.kind=="trainer" and "Interface\\GossipFrame\\TrainerGossipIcon"
        or offers.kind=="vendor" and "Interface\\GossipFrame\\VendorGossipIcon" or ICON
    local renderer=PC.Sources and PC.Sources.GetMapPresentation
    local ok,presentation=read(renderer,PC.Sources,offers)
    if ok and public(presentation) and type(presentation)=="table" then
        local value=presentation.texture
        if public(value) and (type(value)=="string" or number(value) and value>0) then
            texture:SetTexture(value)
            local coords=presentation.texCoord
            if public(coords) and type(coords)=="table" and type(texture.SetTexCoord)=="function" then
                local valid=true
                for index=1,4 do if not number(coords[index]) or coords[index]<0 or coords[index]>1 then valid=false;break end end
                if valid then texture:SetTexCoord(coords[1],coords[2],coords[3],coords[4]) end
            end
            return
        end
    end
    texture:SetTexture(fallback)
end

function NPCs:GetBadge(plate)
    local badge = self.badges[plate]
    if badge then return usableFrame(badge) and badge or nil end
    if self:IsBlocked() or not usableFrame(plate) or type(CreateFrame) ~= "function" then return nil end
    local ok, created = read(CreateFrame, "Frame", nil, plate)
    if not ok or not usableFrame(created) then return nil end
    if type(created.IsProtected) == "function" then
        local protectedOK, protected = read(created.IsProtected, created)
        if not protectedOK or not public(protected) or protected ~= false then return nil end
    end
    badge = created
    badge:SetSize(18, 18)
    badge:SetPoint("BOTTOM", plate, "TOP", 0, 6)
    badge:EnableMouse(false)
    if type(badge.SetFrameLevel) == "function" and type(plate.GetFrameLevel) == "function" then
        local got, level = read(plate.GetFrameLevel, plate)
        if got and number(level) then badge:SetFrameLevel(level + 10) end
    end
    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(ICON)
    badge.Icon = icon
    badge:Hide()
    self.badges[plate] = badge
    return badge
end

function NPCs:UpdateUnit(unit)
    unit = unitToken(unit)
    if not unit then return end
    local previous = self.units[unit]
    local blocked=self:IsBlocked()
    if blocked then
        self:HideAll()
        -- Keep the token so an out-of-combat/settings refresh can revisit it.
        self.units[unit] = previous or {}
        self.dirty = true
        return
    end
    local plateOK, plate = read(C_NamePlate and C_NamePlate.GetNamePlateForUnit, unit, false)
    if not plateOK or not usableFrame(plate) then self:RemoveUnit(unit); return end
    local existingBadge = self.badges[plate]
    if existingBadge and existingBadge.pahnUnit ~= unit then self:HideBadge(existingBadge) end
    if previous and previous.plate ~= plate then self:HideBadge(previous.badge, unit) end
    local reactionOK, reaction = read(UnitReaction, "player", unit)
    if not reactionOK or not number(reaction) or reaction < 4 then self:RemoveUnit(unit); return end
    local playerOK, isPlayer = read(UnitIsPlayer, unit)
    if playerOK and (not public(isPlayer) or isPlayer ~= false) then self:RemoveUnit(unit); return end
    local guidOK, guid = read(UnitGUID, unit)
    local npcID = guidOK and npcIDFromGUID(guid) or nil
    if not npcID then self:RemoveUnit(unit); return end
    local offers = self:GetOffers(npcID)
    if not offers then
        if previous then self:HideBadge(previous.badge, unit) end
        self.units[unit] = { plate = plate, npcID = npcID }
        return
    end
    local badge = self:GetBadge(plate)
    if not badge then self.units[unit] = { plate = plate, npcID = npcID }; return end
    -- A native plate can be recycled before the old token's removal event is
    -- received. Tag ownership; late cleanup must not hide the new NPC's badge.
    badge.pahnUnit, badge.pahnNPCID = unit, npcID
    self:ApplyIcon(badge,offers)
    badge.Icon:SetVertexColor(offers.learnable and 0.4 or 1, offers.learnable and 1 or 0.82, offers.learnable and 0.4 or 0.25)
    badge:Show()
    self.allHidden=false
    self.units[unit] = { plate = plate, npcID = npcID, badge = badge }
end

function NPCs:DiscoverVisibleUnits()
    if self:IsBlocked() then return end
    local ok, plates = read(C_NamePlate and C_NamePlate.GetNamePlates)
    if not ok or not public(plates) or type(plates) ~= "table" then return end
    local count = 0
    for _, plate in pairs(plates) do
        count = count + 1
        if count > MAX_PLATES then break end
        if usableFrame(plate) then
            local got, unit = read(plate.GetUnit, plate)
            if not got then unit = plate.unitToken end
            unit = unitToken(unit)
            if unit then self.units[unit] = self.units[unit] or {} end
        end
    end
end

function NPCs:Refresh()
    self.refreshPending = false
    if self:IsBlocked() then self:HideAll(); self.dirty = true; return end
    self.dirty = false
    if PC.db.showNPCIcons == false then self:HideAll(); return end
    self:DiscoverVisibleUnits()
    local units = {}
    for unit in pairs(self.units) do units[#units + 1] = unit end
    for _, unit in ipairs(units) do self:UpdateUnit(unit) end
end

function NPCs:ScheduleRefresh()
    self.dirty = true
    if self:IsBlocked() then self:HideAll(); return end
    if self.refreshPending then return end
    if C_Timer and type(C_Timer.After) == "function" then
        self.refreshPending = true
        C_Timer.After(0.1, function() self:Refresh() end)
    else
        self:Refresh()
    end
end

function NPCs:Initialize()
    -- Friendly NPC nameplates must already be enabled by the player. We neither
    -- change that preference nor request forbidden nameplates from the API.
    PC:RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit) self:UpdateUnit(unit) end)
    PC:RegisterEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit) self:RemoveUnit(unit) end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function() self:HideAll(); self.dirty = true end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() self:ScheduleRefresh() end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() self:ScheduleRefresh() end)
    PC:RegisterEvent("ZONE_CHANGED_NEW_AREA", function() self:ScheduleRefresh() end)
    PC:RegisterEvent("UNIT_FACTION", function(_, unit)
        if unitToken(unit) then self:UpdateUnit(unit) end
    end)
    for _, topic in ipairs({"SOURCES_CHANGED", "PROFESSIONS_CHANGED", "PROFESSION_CATALOG_CHANGED"}) do
        PC:RegisterCallback(topic, function() self:ScheduleRefresh() end)
    end
    local settings={enabled=true,enableProfessions=true,showNPCIcons=true,observeSources=true,
        recipeDisplayMode=true,showVendorSources=true,showTrainerSources=true}
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if key==nil or public(key) and type(key)=="string" and settings[key] then self:ScheduleRefresh() end
    end)
    self:ScheduleRefresh()
end
