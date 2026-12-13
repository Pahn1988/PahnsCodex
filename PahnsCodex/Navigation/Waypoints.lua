local addonName, PC = ...
local T = PC.Translate or function(text) return text end
local U = PC.Util
local W = {}
PC:RegisterModule("Waypoints", W)

local S = {
    combat = T("Destinations cannot be changed in combat."),
    invalid = T("Choose a valid map and coordinates between 0 and 100."),
    limit = T("Up to 200 destinations can be saved."),
    missing = T("This destination is no longer saved."),
    unsupported = T("Native waypoint navigation is unavailable for this map."),
    unavailable = T("The destination could not be activated."),
    label = T("Custom destination"),
    disabled = T("Custom waypoints are disabled."),
    featureDisabled = T("This navigation feature is disabled."),
}

local function Valid(mapID, x, y)
    return U.IsInteger(mapID) and mapID > 0 and U.IsNumber(x) and U.IsNumber(y)
        and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function Enabled()
    if type(PC.IsFeatureEnabled) == "function" then return PC:IsFeatureEnabled("enableWaypoints") end
    return not PC.db or PC.db.enableWaypoints ~= false
end

local function EntryFeature(entry)
    if type(entry)~="table"or entry.id~=0 then return "enableWaypoints"end
    if entry.kind=="quest"and U.IsInteger(entry.questID)and entry.questID>0
        and((type(entry.destinationID)=="string"and entry.destinationID~="")or(U.IsInteger(entry.destinationID)and entry.destinationID>0))
        and type(entry.stage)=="string"and entry.stage~=""then
        return "enableQuests"
    end
    if entry.kind=="vendor"or entry.kind=="trainer"or entry.kind=="drop"or entry.kind=="object"
        or entry.kind=="container"or entry.kind=="questsource"or entry.kind=="quest"then return "enableProfessions"end
    if entry.kind=="boss"or entry.kind=="dungeon"or entry.kind=="entrance"then return "enableDungeons"end
    return "enableWaypoints"
end

function W:IsEntryEnabled(entry)
    local key=EntryFeature(entry)
    if type(PC.IsFeatureEnabled)=="function"then return PC:IsFeatureEnabled(key)end
    return not PC.db or PC.db[key]~=false
end

function W:ReleaseOwnership()
    local changed=self.activeID~=nil or self.ownedPoint~=nil or self.transient~=nil
    self.activeID,self.ownedPoint,self.transient=nil,nil,nil
    if changed then PC:Fire("WAYPOINTS_CHANGED")end
end

-- Observe identity changes on demand, including an explicit external choice of
-- the very same coordinates. Never replace native functions or clear that choice.
function W:ObserveNativeChoices()
    if type(hooksecurefunc)~="function"then return end
    self.nativeChoiceHooks=self.nativeChoiceHooks or{}
    for _,definition in ipairs({{C_Map,"SetUserWaypoint"},{C_Map,"ClearUserWaypoint"},{C_SuperTrack,"SetSuperTrackedUserWaypoint"}})do
        local api,name=definition[1],definition[2]
        local hooks=api and self.nativeChoiceHooks[api]
        if api and type(api[name])=="function"and not(hooks and hooks[name])then
            local ok=pcall(hooksecurefunc,api,name,function()
                local expected=self.expectedMutation
                if self.settingPoint and expected and expected.api==api and expected.name==name and not expected.observed then
                    expected.observed=true;return
                end
                if self.settingPoint then self.foreignMutation=true end
                self:ReleaseOwnership()
            end)
            if ok then
                hooks=hooks or{};hooks[name]=true;self.nativeChoiceHooks[api]=hooks
            end
        end
    end
end

local function Mutate(self,api,name,...)
    self.expectedMutation={api=api,name=name}
    local ok,result=pcall(api[name],...)
    self.expectedMutation=nil
    return ok and U.IsPublic(result)and result~=false
end

local MAX_ID = 2147483647
local function PositiveID(value)
    return U.IsInteger(value) and value > 0 and value <= MAX_ID and value or nil
end

local function Metadata(value)
    value = U.IsPublic(value) and type(value) == "table" and value or {}
    return {
        kind = U.Text(value.kind, "custom"), questID = PositiveID(value.questID),
        sourceID = PositiveID(value.sourceID),
        destinationID = PositiveID(value.destinationID) or (U.IsPublic(value.destinationID)
            and type(value.destinationID) == "string" and value.destinationID or nil),
        objectiveType = U.Text(value.objectiveType), objectiveID = PositiveID(value.objectiveID),
        stage = U.Text(value.stage),
    }
end

function W:Initialize()
    local clean, seen, nextID = {}, {}, 1
    local saved = type(PC.char.waypoints) == "table" and PC.char.waypoints or {}
    for _, entry in ipairs(saved) do
        if U.IsPublic(entry) and type(entry) == "table" and Valid(entry.mapID, entry.x, entry.y) and #clean < 200 then
            local id = entry.id
            if not PositiveID(id) or id == MAX_ID or seen[id] then
                if not PositiveID(nextID) or seen[nextID] then
                    nextID = 1
                    while seen[nextID] do nextID = nextID + 1 end
                end
                id = nextID
            end
            seen[id] = true
            nextID = math.max(nextID, id + 1)
            clean[#clean + 1] = {
                id = id, mapID = entry.mapID, x = entry.x, y = entry.y,
                label = U.CleanLabel(entry.label, S.label),
                kind = U.Text(entry.kind, "custom"),
                questID = U.IsInteger(entry.questID) and entry.questID > 0 and entry.questID or nil,
            }
        end
    end
    PC.char.waypoints = clean
    PC.char.nextWaypointID = nextID
    -- Never restore/replace the user's native tracking target on login.
    self.activeID = nil
    self.ownedPoint = nil
    self.transient = nil
    self.settingPoint = nil
    self.expectedMutation,self.foreignMutation=nil,nil
    self.pendingDisable = nil
    PC:RegisterEvent("USER_WAYPOINT_UPDATED", function() self:CheckOwnership() end)
    PC:RegisterEvent("SUPER_TRACKING_CHANGED", function() self:CheckOwnership() end)
    PC:RegisterCallback("SETTINGS_CHANGED", function() self:ApplySettings() end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() if self.pendingDisable then self:ApplySettings() end end)
end

function W:ApplySettings()
    local active=self:PeekActive()
    if (active and self:IsEntryEnabled(active))or(not active and Enabled())then self.pendingDisable = nil; return end
    if PC:IsCombat() then self.pendingDisable = true; return end
    self.pendingDisable = nil
    if self.activeID ~= nil or self.ownedPoint then
        local ok = self:ClearActive()
        if not ok then self.pendingDisable = true end
    else self.transient = nil end
end

function W:List()
    return PC.char.waypoints
end

function W:Find(id)
    if id == 0 and self.transient then return self.transient end
    for index, entry in ipairs(self:List()) do
        if entry.id == id then return entry, index end
    end
end

-- A quest/source destination is not a permanent saved waypoint. Selecting it
-- once uses the normal user-waypoint API; no polling of alternate targets.
function W:NavigatePoint(mapID, x, y, label, metadata)
    if PC:IsCombat() then return nil, S.combat end
    if not Valid(mapID,x,y) then return nil, S.invalid end
    metadata = Metadata(metadata)
    local entry = {id=0,mapID=mapID,x=x,y=y,label=U.CleanLabel(label,S.label),
        kind=U.Text(metadata.kind,"custom"),questID=metadata.questID,sourceID=metadata.sourceID,
        destinationID=metadata.destinationID,objectiveType=metadata.objectiveType,
        objectiveID=metadata.objectiveID,stage=metadata.stage}
    return self:ActivateEntry(entry)
end

function W:Add(mapID, x, y, label, metadata)
    if not Enabled() then return nil, S.disabled end
    if PC:IsCombat() then return nil, S.combat end
    if not Valid(mapID, x, y) then return nil, S.invalid end
    if #self:List() >= 200 then return nil, S.limit end
    if C_Map and type(C_Map.GetMapInfo) == "function" then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if not ok or not U.IsPublic(info) or not info then return nil, S.invalid end
    end
    metadata = Metadata(metadata)
    local id = PC.char.nextWaypointID
    if not PositiveID(id) or self:Find(id) then
        id = 1
        while self:Find(id) do id = id + 1 end
    end
    PC.char.nextWaypointID = id + 1
    local entry = {
        id = id, mapID = mapID, x = x, y = y,
        label = U.CleanLabel(label, S.label),
        kind = U.Text(metadata.kind, "custom"),
        questID = U.IsInteger(metadata.questID) and metadata.questID > 0 and metadata.questID or nil,
    }
    table.insert(self:List(), entry)
    PC:Fire("WAYPOINTS_CHANGED")
    return entry
end

local function Coordinates(point)
    if not U.IsPublic(point) or type(point) ~= "table" then return end
    if not U.IsPublic(point.position) or not point.position then return end
    local ok, x, y = pcall(function() return point.position:GetXY() end)
    if ok and Valid(point.uiMapID, x, y) then return point.uiMapID, x, y end
end

local function NativeMatches(expected)
    if not expected then return false end
    if not C_Map or type(C_Map.GetUserWaypoint) ~= "function"then return nil end
    local ok, point = pcall(C_Map.GetUserWaypoint)
    if not ok or not U.IsPublic(point)then return nil end
    if point==nil then return false end
    local mapID, x, y = Coordinates(point)
    if not mapID then return nil end
    return mapID == expected.mapID and U.IsNumber(x) and U.IsNumber(y)
        and math.abs(x - expected.x) < 0.000001 and math.abs(y - expected.y) < 0.000001
end

local function IsTracking()
    if not C_SuperTrack or type(C_SuperTrack.IsSuperTrackingUserWaypoint) ~= "function" then return nil end
    local ok, value = pcall(C_SuperTrack.IsSuperTrackingUserWaypoint)
    if ok and U.IsPublic(value) and type(value) == "boolean" then return value end
end

function W:OwnsNativeWaypoint()
    return NativeMatches(self.ownedPoint)
end

function W:CheckOwnership(force)
    if self.settingPoint or not self.activeID then return end
    if not force and not self:IsEntryEnabled(self:PeekActive())then return end
    local tracking,matches=IsTracking(),self:OwnsNativeWaypoint()
    if tracking==false or matches==false then
        self.activeID, self.ownedPoint, self.transient = nil, nil, nil
        PC:Fire("WAYPOINTS_CHANGED")
        return false
    end
    if tracking==true and matches==true then return true end
end

function W:Activate(id)
    if not Enabled() then return nil, S.disabled end
    if PC:IsCombat() then return nil, S.combat end
    local entry = self:Find(id)
    if not entry then return nil, S.missing end
    return self:ActivateEntry(entry)
end

-- Commit addon state only after both native operations have succeeded. In
-- particular, replacing transient id 0 must never relabel the previous target.
function W:ActivateEntry(entry)
    if PC:IsCombat() then return nil, S.combat end
    if not U.IsPublic(entry) or type(entry) ~= "table" or not Valid(entry.mapID, entry.x, entry.y)
        or not U.IsPublic(entry.id) or (entry.id ~= 0 and not PositiveID(entry.id)) then return nil, S.invalid end
    if not self:IsEntryEnabled(entry)then return nil,EntryFeature(entry)=="enableWaypoints"and S.disabled or S.featureDisabled end
    self:CheckOwnership()
    if not C_Map or type(C_Map.SetUserWaypoint) ~= "function"
        or type(C_Map.GetUserWaypoint) ~= "function"
        or type(C_Map.ClearUserWaypoint) ~= "function"
        or not C_SuperTrack or type(C_SuperTrack.SetSuperTrackedUserWaypoint) ~= "function"
        or type(CreateVector2D) ~= "function" then return nil, S.unsupported end
    if type(C_Map.CanSetUserWaypointOnMap) == "function" then
        local ok, allowed = pcall(C_Map.CanSetUserWaypointOnMap, entry.mapID)
        if not ok or not U.IsPublic(allowed) or allowed ~= true then return nil, S.unsupported end
    end
    local previous, previousVector
    local got, existing = pcall(C_Map.GetUserWaypoint)
    if not got or not U.IsPublic(existing) then return nil, S.unavailable end
    if existing ~= nil then
        local oldMap, oldX, oldY = Coordinates(existing)
        if not oldMap then return nil, S.unavailable end
        previous = {mapID = oldMap, x = oldX, y = oldY}
        local vectorOK
        vectorOK, previousVector = pcall(CreateVector2D, oldX, oldY)
        if not vectorOK or not U.IsPublic(previousVector) or not previousVector then return nil, S.unavailable end
    end
    local wasTracking = IsTracking()
    if wasTracking == nil then return nil, S.unavailable end
    local vectorOK, vector = pcall(CreateVector2D, entry.x, entry.y)
    if not vectorOK or not U.IsPublic(vector) or not vector then return nil, S.unavailable end
    local candidate = {mapID = entry.mapID, x = entry.x, y = entry.y}
    local oldID, oldOwned, oldTransient = self.activeID, self.ownedPoint, self.transient
    self:ObserveNativeChoices()
    self.settingPoint = true
    self.foreignMutation=nil
    local ok = Mutate(self,C_Map,"SetUserWaypoint",{
        uiMapID = entry.mapID, position = vector,
    })
    if ok and not self.foreignMutation and NativeMatches(candidate) then
        ok=Mutate(self,C_SuperTrack,"SetSuperTrackedUserWaypoint",true)
    else ok = false end
    if not ok or self.foreignMutation or not NativeMatches(candidate) or IsTracking() ~= true then
        -- Roll back only if the still-current destination is ours.
        if not self.foreignMutation and NativeMatches(candidate) then
            -- A failed setter can have taken effect before it raised an error.
            -- Undo only our own user-waypoint tracking, never another target.
            if not wasTracking and IsTracking() == true then
                Mutate(self,C_SuperTrack,"SetSuperTrackedUserWaypoint",false)
            end
            if NativeMatches(candidate) then
                if previous then
                    Mutate(self,C_Map,"SetUserWaypoint",{uiMapID = previous.mapID, position = previousVector})
                else
                    Mutate(self,C_Map,"ClearUserWaypoint")
                end
            end
        end
        self.settingPoint = nil
        if not self.foreignMutation and oldID ~= nil and NativeMatches(oldOwned) and IsTracking() == true then
            self.activeID, self.ownedPoint, self.transient = oldID, oldOwned, oldTransient
        else
            self.activeID, self.ownedPoint, self.transient = nil, nil, nil
        end
        PC:Fire("WAYPOINTS_CHANGED")
        return nil, S.unavailable
    end
    self.activeID, self.ownedPoint = entry.id, candidate
    self.transient = entry.id == 0 and entry or nil
    self.settingPoint = nil
    PC:Fire("WAYPOINTS_CHANGED")
    return true
end

function W:PeekActive()
    return self.activeID and self:Find(self.activeID) or nil
end

function W:GetActive()
    local active=self:PeekActive()
    if active and not self:IsEntryEnabled(active)then return nil end
    if self:CheckOwnership()~=true then return nil end
    return self:PeekActive()
end

function W:ClearActive()
    if PC:IsCombat() then return nil, S.combat end
    local verified=self:CheckOwnership(true)
    if self.activeID~=nil and verified==nil then return nil,S.unavailable end
    if self:OwnsNativeWaypoint() then
        if not C_Map or type(C_Map.ClearUserWaypoint) ~= "function" then return nil, S.unavailable end
        self.settingPoint = true
        self.foreignMutation=nil
        Mutate(self,C_Map,"ClearUserWaypoint")
        self.settingPoint = nil
        if self.foreignMutation then return nil,S.unavailable end
        if self:OwnsNativeWaypoint() then return nil, S.unavailable end
    end
    self.activeID, self.ownedPoint, self.transient = nil, nil, nil
    PC:Fire("WAYPOINTS_CHANGED")
    return true
end

function W:Remove(id)
    if not Enabled() then return nil, S.disabled end
    if PC:IsCombat() then return nil, S.combat end
    local entry, index = self:Find(id)
    if not entry then return nil, S.missing end
    if id == 0 then return self:ClearActive() end
    if self.activeID == id then
        local ok, reason = self:ClearActive()
        if not ok then return nil, reason end
    end
    table.remove(self:List(), index)
    PC:Fire("WAYPOINTS_CHANGED")
    return true
end

function W:Next()
    if not Enabled() then return nil, S.disabled end
    if PC:IsCombat() then return nil,S.combat end
    local list=self:List()
    if #list==0 then return nil,S.missing end
    local index
    if self.activeID then local _; _,index=self:Find(self.activeID) end
    if not index then return self:Activate(list[1].id) end
    if index>=#list then return self:ClearActive() end
    return self:Activate(list[index+1].id)
end

function W:Move(id, delta)
    if not Enabled() then return nil, S.disabled end
    if PC:IsCombat() then return nil, S.combat end
    local _, index = self:Find(id)
    if not index or not U.IsInteger(delta) then return nil, S.missing end
    local list = self:List()
    local target = U.Clamp(index + delta, 1, #list)
    if target ~= index then
        local entry = table.remove(list, index)
        table.insert(list, target, entry)
        PC:Fire("WAYPOINTS_CHANGED")
    end
    return true
end
