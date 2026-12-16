local addonName, PC = ...
local T = PC.Translate or function(text) return text end

local Dungeons = {}
PC:RegisterModule("Dungeons", Dungeons)

local U = PC.Util
local unpack = unpack or table.unpack
local MAP_WIDTH, MAP_HEIGHT = 1002, 668
local VIEW_WIDTH, VIEW_HEIGHT = 732, 488
local MAP_HEADER = 36
local PARCHMENT = "Interface\\EncounterJournal\\UI-EJ-JournalBG"
local BOSS_PIN = {kind="boss"}
local PLAYER_SIZE = 38

local Public = U.IsPublic
local Number = U.IsNumber
local function Text(value) return Public(value) and type(value) == "string" and value or nil end
local function ValidID(value) return Number(value) and value > 0 and value % 1 == 0 end
local function Coordinate(value) return Number(value) and value >= 0 and value <= 1 end
local Read = U.Read
local function Name(record, field)
    if not record then return "" end
    field = field or "name"
    local text = type(U.LocalizedName)=="function" and U.LocalizedName(record,field) or (Text(record[field])) or ""
    if field == "note" and record.approximate then
        local label = T("Approximate location")
        return text ~= "" and text .. " · " .. label or label
    end
    return text
end
local function CanChange() return not PC:IsCombat() end
local function Enabled(key)
    if PC.IsFeatureEnabled then
        return PC:IsFeatureEnabled("enableDungeons") and (not key or PC:IsFeatureEnabled(key))
    end
    return PC.db and PC.db.enableDungeons ~= false
        and (not key or PC.db[key] ~= false)
end
local function BossStop(stop)
    return Public(stop) and type(stop) == "table" and (stop.kind == "boss" or stop.kind == "optional" or stop.kind=="rare"
        or (Public(stop.encounterIDs) and type(stop.encounterIDs) == "table" and #stop.encounterIDs > 0))
end
local function StopEnabled(stop)
    return Public(stop) and type(stop) == "table" and Enabled(BossStop(stop) and "showDungeonBosses" or "showDungeonRoutes")
end

function Dungeons:GetViewSize()
    return self.viewWidth or VIEW_WIDTH, self.viewHeight or VIEW_HEIGHT
end

function Dungeons:GetMapSize()
    local transform = self.mapTransform
    return (transform and transform.width or VIEW_WIDTH) * self.zoom,
        (transform and transform.height or VIEW_HEIGHT) * self.zoom
end

function Dungeons:CanvasPoint(x, y)
    local width, height = self:GetMapSize()
    local transform = self.mapTransform
    return x * width + (transform and transform.x or 0) * self.zoom,
        y * height + (transform and transform.y or 0) * self.zoom
end

-- This only fits the existing source rectangles. Tile pixels/UVs and factual
-- map coordinates stay unchanged, including transparent padding inside tiles.
function Dungeons:ConfigureMapGeometry(dungeon, floor)
    self.mapTransform = nil
    if not self.embeddedLayout then return end
    local left, top, right, bottom = 0, 0, MAP_WIDTH, MAP_HEIGHT
    if floor.artKind == "minimap" and #floor.tiles > 0 then
        left, top, right, bottom = MAP_WIDTH, MAP_HEIGHT, 0, 0
        local function Include(x, y)
            if Number(x) and Number(y) then
                left, top = math.min(left, x), math.min(top, y)
                right, bottom = math.max(right, x), math.max(bottom, y)
            end
        end
        for _, tile in ipairs(floor.tiles) do
            Include(tile[2], tile[3]); Include(tile[2] + tile[4], tile[3] + tile[5])
        end
        -- Keep existing route/entrance annotations in view, even if they lie
        -- outside a tile rectangle. No live location is used to crop artwork.
        for _, route in ipairs(dungeon.routes or {}) do
            for _, list in ipairs({route.stops or {}, route.links or {}}) do
                for _, point in ipairs(list) do
                    if point.floorID == floor.id then Include(point.x * MAP_WIDTH, point.y * MAP_HEIGHT) end
                end
            end
            for _, path in ipairs(route.paths or {}) do
                if path.floorID == floor.id then
                    for index = 1, #path.points - 1, 2 do Include(path.points[index] * MAP_WIDTH, path.points[index + 1] * MAP_HEIGHT) end
                end
            end
        end
        left, top = math.max(0, left), math.max(0, top)
        right, bottom = math.min(MAP_WIDTH, right), math.min(MAP_HEIGHT, bottom)
        if right <= left or bottom <= top then left, top, right, bottom = 0, 0, MAP_WIDTH, MAP_HEIGHT end
    end
    local width, height = self:GetViewSize()
    local padding = floor.artKind == "minimap" and 12 or 0
    local scale = math.min((width - 2 * padding) / (right - left), (height - 2 * padding) / (bottom - top))
    self.mapTransform = {x = (width - (right - left) * scale) / 2 - left * scale,
        y = (height - (bottom - top) * scale) / 2 - top * scale,
        width = MAP_WIDTH * scale, height = MAP_HEIGHT * scale}
end

function Dungeons:HideOwnDisplay()
    if self.frame then self.frame:Hide() end
    if self.journalFrame then self.journalFrame:Hide() end
    if PC.DungeonGuide and PC.DungeonGuide.Close then PC.DungeonGuide:Close() end
    self:HidePlayerOverlay()
    self.pan = nil
    if GameTooltip then
        for _, marker in ipairs(self.markers) do
            if GameTooltip:IsOwned(marker) then GameTooltip:Hide(); break end
        end
    end
end

function Dungeons:ApplySettings()
    if not Enabled() then self:HideOwnDisplay(); return end
    self.engineAttemptFloor = nil
    if not Enabled("showDungeonPlayer") then self:HidePlayerOverlay() end
    if not Enabled("showDungeonBosses") then
        for _, marker in ipairs(self.markers) do if marker.category == "boss" then marker:Hide() end end
        if self.journalFrame and BossStop(self.journalStop) then self.journalFrame:Hide() end
    end
    if not Enabled("showDungeonRoutes") then
        for _, line in ipairs(self.lines) do line:Hide() end
        for _, marker in ipairs(self.markers) do if marker.category == "route" then marker:Hide() end end
        if self.journalFrame and self.journalStop and not BossStop(self.journalStop) then self.journalFrame:Hide() end
    end
    if self.frame and self.frame:IsShown() and CanChange() then self:Render() end
end

function Dungeons:CurrentBossInstance()
    local ok, _, kind, _, _, _, _, _, instanceID = Read(GetInstanceInfo)
    if ok and (Text(kind) == "party" or Text(kind) == "raid") and ValidID(instanceID) then return instanceID end
end

local function RefreshBossDisplay(self)
    if PC.DungeonRares then PC.DungeonRares:UpdateKills() end
    if not Enabled("showDungeonBosses") or not CanChange() then return end
    if self.frame and self.frame:IsShown() then self:Render() end
    if PC.Map and PC.Map.ScheduleRefresh then PC.Map:ScheduleRefresh() end
end

function Dungeons:BossVisit(instanceID)
    local visit = PC.char.dungeonBossKills
    if not visit or visit.instanceID ~= instanceID then
        visit = {instanceID = instanceID, kills = {}}
        PC.char.dungeonBossKills = visit
    end
    return visit
end

local function RememberBossKill(self, encounterID, name)
    if not Enabled() then return end
    encounterID = ValidID(encounterID) and encounterID or nil
    name = Text(name)
    if name == "" then name = nil end
    if not encounterID and not name then return end
    local instanceID = self:CurrentBossInstance()
    if not instanceID then return end
    local kills = self:BossVisit(instanceID).kills
    if (not encounterID or kills[encounterID]) and (not name or kills[name]) then return end
    if encounterID then kills[encounterID] = true end
    if name then kills[name] = true end
    RefreshBossDisplay(self)
end

function Dungeons:Initialize()

    self.data = PC.DungeonData or {dungeons = {}, floors = {}}
    self.byID = {}
    for _, dungeon in ipairs(self.data.dungeons) do self.byID[dungeon.id] = dungeon end
    self.selectedID = self.data.dungeons[1] and self.data.dungeons[1].id
    self.floorIndex, self.routeIndex, self.zoom = 1, 1, 1
    self.textures, self.markers, self.lines = {}, {}, {}
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        -- Existing unprotected position displays can keep moving. The native
        -- renderer consumes its own position; Lua only accepts public values.
        self.pan = nil
        if GameTooltip and self.frame and GameTooltip:IsOwned(self.frame) then GameTooltip:Hide() end
    end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        self:ApplySettings()
    end)
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS"}) do
        PC:RegisterEvent(event, function(_, _, reloading)
            -- The map ID identifies the dungeon, not a particular copy. Only a
            -- UI reload is known to continue the same visit.
            if event == "PLAYER_ENTERING_WORLD" and reloading ~= true then
                PC.char.dungeonBossKills = nil
            end
            self.engineFloorID = nil
            self.engineAttemptFloor = nil
            self:HidePlayerOverlay()
            if self.frame and self.frame:IsShown() then
                if event == "PLAYER_ENTERING_WORLD" and CanChange() then self:Render()
                else self:UpdatePlayer(0, true) end
            end
        end)
    end
    PC:RegisterEvent("ENCOUNTER_END", function(_, id, name, _, _, success)
        if Number(success) and success == 1 then RememberBossKill(self, id, name) end
    end)
    PC:RegisterEvent("BOSS_KILL", function(_, id, name) RememberBossKill(self, id, name) end)
    PC:RegisterEvent("UPDATE_INSTANCE_INFO", function() RefreshBossDisplay(self) end)
    PC:RegisterCallback("SETTINGS_CHANGED", function() self:ApplySettings() end)
end

function Dungeons:List() return self.data.dungeons end
function Dungeons:Get(id)
    if not Text(id) then return end
    return self.byID[id]
end
function Dungeons:GetName(id) return Name(self:Get(id)) end

function Dungeons:GetFloors(id)
    local result, dungeon = {}, self:Get(id)
    if dungeon then
        for _, floorID in ipairs(dungeon.floorIDs) do
            if self.data.floors[floorID] then result[#result + 1] = self.data.floors[floorID] end
        end
    end
    return result
end

function Dungeons:GetRoute(id, index)
    local dungeon = self:Get(id)
    index = index or (id == self.selectedID and self.routeIndex or 1) or 1
    return dungeon and dungeon.routes[index] or nil
end

function Dungeons:GetConfirmedRouteCount(id)
    local count=0
    for _,dungeon in ipairs(id and {self:Get(id)} or self.data.dungeons) do
        for _,route in ipairs(dungeon.routes or {}) do
            if route.confirmed==true then count=count+1 end
        end
    end
    return count
end

function Dungeons:GetEncounters(id, index)
    local route = self:GetRoute(id, index)
    return route and route.stops or {}
end

function Dungeons:GetSummary()
    local raids = 0
    for _, dungeon in ipairs(self:List()) do if dungeon.raid then raids = raids + 1 end end
    return string.format(T("%d dungeons · %d raids"), #self:List() - raids, raids)
end

-- Static map geometry must align the client's renderer with our map artwork.
-- A valid native map ID alone does not establish that the two canvases match.
function Dungeons:GetLocationCapability(floorID)
    if not Enabled() then return nil, T("Dungeons are disabled in settings.") end
    local placement = PC.DungeonPosition and PC.DungeonPosition:GetNativePlacement(floorID)
    local mapID = placement and placement.mapID
    if not ValidID(mapID) then
        return nil, T("Live position is unavailable on this floor.")
    end
    local ok, info = Read(C_Map and C_Map.GetMapInfo, mapID)
    if not ok or not Public(info) or type(info) ~= "table" or not ValidID(info.mapID) or info.mapID ~= mapID then
        return nil, T("This floor has no native position map.")
    end
    local displayOK, hideIcons = Read(C_Map and C_Map.GetMapDisplayInfo, mapID)
    -- This is the stock provider's display preference, not a position value.
    -- Our separately enabled map uses the normal renderer; that renderer still
    -- controls which positions are available. Never inspect a secret flag.
    if not displayOK or not Public(hideIcons) then
        return nil, T("The native map display information is unavailable.")
    end
    return {mapID = mapID, renderer = "native", placement = placement, defaultIconsHidden = hideIcons == true, verified = false}
end

function Dungeons:ConfigurePlayerOverlay(floorID)
    if self.unitFrame then self.unitFrame:Hide() end
    if not Enabled("showDungeonPlayer") then return end
    local capability, reason = self:GetLocationCapability(floorID)
    if not capability or not self.canvas then return nil, reason end
    if not self.unitFrame then
        local ok, frame = Read(CreateFrame, "UnitPositionFrame", nil, self.canvas)
        if not ok or not frame then
            return nil, T("The native position display is unavailable.")
        end
        self.unitFrame = frame
        frame:EnableMouse(false)
        frame:SetFrameLevel(self.canvas:GetFrameLevel() + 2)
    end
    local frame = self.unitFrame
    local placement = capability.placement
    local ok = pcall(function()
        frame:ClearAllPoints()
        local x, y = self:CanvasPoint(placement.x, placement.y)
        local width, height = self:GetMapSize()
        frame:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", x, -y)
        frame:SetSize(placement.width * width, placement.height * height)
        if self.engineFloorID ~= floorID then
            frame:SetUiMapID(capability.mapID)
            frame:ClearUnits()
            frame:AddUnit("player", "UI-WorldMapArrow", PLAYER_SIZE, PLAYER_SIZE, 1, 1, 1, 1, 0, true)
            frame:FinalizeUnits()
        end
        frame:Show()
    end)
    if not ok then
        frame:Hide()
        return nil, T("The native position display is unavailable.")
    end
    self.engineFloorID, self.engineZoom = floorID, self.zoom
    return true, T("Player position: controlled by the client, where supported.")
end

-- A room name describes an area only. Keep its shading below clickable pins.
function Dungeons:ShowRoom(areas)
    if areas == self.roomAreas then return end
    if areas and #areas > #self.roomShading and not CanChange() then areas = nil end
    self.roomAreas = areas
    for _, texture in ipairs(self.roomShading) do texture:Hide() end
    if not areas then return end
    local width, height = self:GetMapSize()
    for i, area in ipairs(areas) do
        local texture = self.roomShading[i]
        if not texture then
            texture = self.canvas:CreateTexture(nil, "OVERLAY", nil, -1)
            texture:SetTexture(132039) -- GradientCircle
            texture:SetTexCoord(.26, .74, .26, .74)
            texture:SetBlendMode("ADD")
            texture:SetVertexColor(1, .68, .08, .42)
            self.roomShading[i] = texture
        end
        local x, y = self:CanvasPoint(area[1], area[2])
        texture:SetPoint("CENTER", self.canvas, "TOPLEFT", x, -y)
        texture:SetSize(math.max(18, area[3] * width * 1.35), math.max(18, area[4] * height * 1.35))
        texture:Show()
    end
end

function Dungeons:HidePlayerOverlay()
    self:ShowRoom(nil)
    if self.playerFrame then self.playerFrame:Hide() end
    if self.unitFrame then self.unitFrame:Hide() end
    self.positionRecord,self.positionMessage = nil,nil
    self.estimateNeeded, self.positionInstanceID = nil, nil
    if PC.DungeonLocator then
        PC.DungeonLocator:Stop()
        PC.DungeonLocator.manualTarget = nil
    end
end

function Dungeons:GetPlayerStatus()
    local loc=PC.DungeonLocator
    local method=self.positionRecord and self.positionRecord.source or (loc and loc:Method()) or "auto"
    local count=method:find("marker",1,true) and loc and loc.visibleCount
    local total=loc and (loc.anchors and #loc.anchors or loc.anchorCount)
    if count and total then count=count.."/"..total end
    local message=self.positionMessage or T("No position in this instance is available.")
    return table.concat({T("Dungeon position"),tostring(self.positionInstanceID or "-"),self.selectedID or "-",
        tostring(self.floorIndex or "-"),method..(count and (" ("..count..")") or ""),
        (message:gsub("[\r\n]+"," · "))}," · ")
end

function Dungeons:UpdateLocator(elapsed)
    local locator = PC.DungeonLocator
    if not locator or not locator.authorized then return end
    if self.frame and self.frame:IsShown() and locator:Method() and self.estimateNeeded and ValidID(self.positionInstanceID) then
        locator:Update(elapsed, self.positionInstanceID)
    else locator:Stop() end
end

function Dungeons:PositionStatus(message)
    message = Text(message) or ""
    if self.positionMessage==message then return end
    self.positionMessage = message
    local prefix = self.renderNote or ""
    self:SetStatus(prefix .. (prefix ~= "" and message ~= "" and " · " or "") .. message)
end

function Dungeons:UpdatePlayer(elapsed, force)
    if self.updatingPlayer then return end
    if not self.frame or not self.frame:IsShown() or not Enabled("showDungeonPlayer") then self:HidePlayerOverlay(); return end
    self.playerElapsed = (self.playerElapsed or 0) + (Number(elapsed) and elapsed or 0)
    if not force and self.playerElapsed < .1 then return end
    self.playerElapsed = 0
    local controller = PC.DungeonPosition
    if not controller then self:HidePlayerOverlay(); return end
    self.updatingPlayer = true
    local location, unavailable = controller:Locate()
    if not location then
        self:HidePlayerOverlay()
        self:PositionStatus(unavailable or T("No position in this instance is available."))
        self.updatingPlayer = nil
        return
    end
    self.positionInstanceID = location.instanceID
    local locator=PC.DungeonLocator
    local method=locator and locator:Method()
    local previousNeed=self.estimateNeeded
    self.estimateNeeded = method and (not location.world or location.world.source=="navigation-markers")
    if location and location.dungeonID and location.floorID and Enabled("dungeonFollowPlayer") and not self.followSuspended and CanChange() then
        local current = self:Get(location.dungeonID)
        if current then
            for index, id in ipairs(current.floorIDs) do
                if id == location.floorID and (self.selectedID ~= current.id or self.floorIndex ~= index) then
                    self:Show(current.id, index, false)
                    break
                end
            end
        end
    end
    local dungeon = self:Get(self.selectedID)
    if not dungeon or dungeon.instanceID~=location.instanceID then self.estimateNeeded=nil end
    local floorID = dungeon and dungeon.floorIDs[self.floorIndex]
    local floor = floorID and self.data.floors[floorID]
    if not floor or #floor.tiles == 0 then
        self:HidePlayerOverlay()
        self.updatingPlayer = nil
        return
    end
    local position, reason = controller:GetPlayer(self.selectedID, floorID, location)
    if location.restricted then
        self.estimateNeeded=nil
        if locator and locator.authorized then locator:Stop(reason) end
    end
    -- A missed sample may keep a dim dot on this floor, never a heading.
    -- An interruption, changed room or ambiguous floor invalidates it.
    local last=self.positionRecord
    if not position and not location.restricted and not location.world and last and last.source=="navigation-markers"
        and locator and locator.active and not locator.blocked and method and not PC:IsCombat()
        and last.instanceID==location.instanceID and last.dungeonID==location.dungeonID
        and last.dungeonID==self.selectedID and last.floorID==floorID and location.floorID==floorID
        and last.mapID==location.mapID and last.subzone==location.subzone and Number(last.time) then
        local age=locator:Now()-last.time
        if age>=0 and age<=2.5 then
            position=last
            last.stale,last.facing,last.angle,last.directionOfTravel=true,nil,nil,nil
        end
    end
    local current = location.dungeonID == self.selectedID and location.floorID == floorID
    self:ShowRoom(not position and current and location.areas or nil)
    if position then
        if position.source~="navigation-markers" then self.estimateNeeded = nil end
        if self.unitFrame then self.unitFrame:Hide() end
        self.positionRecord = position
        local player = self.playerFrame
        player:ClearAllPoints()
        local x, y = self:CanvasPoint(position.x, position.y)
        local width, height = self:GetMapSize()
        player:SetPoint("CENTER", self.canvas, "TOPLEFT", x, -y)
        local angle = controller:GetFacingAngle(floorID, position.facing, width, height)
        player.Arrow:SetShown(Number(angle))
        player.Dot:SetShown(not Number(angle))
        if Number(angle) then player.Arrow:SetRotation(angle) end
        if player.SetAlpha then player:SetAlpha(position.stale and .4 or 1) end
        player:Show()
        self:PositionStatus(position.stale and T("Last estimated position")
            or position.source=="navigation-markers"
            and (position.directionOfTravel and T("Estimated position · direction of travel") or T("Estimated position"))
            or T("Your position"))
    else
        if self.playerFrame then self.playerFrame:Hide() end
        self.positionRecord = nil
        -- Try only the client's own renderer for a real, aligned map in the
        -- current instance. Never use a displayed floor as location evidence.
        local sameInstance = location and dungeon and location.instanceID == dungeon.instanceID
        local engine, engineReason
        if sameInstance and (not location.floorID or location.floorID==floorID)
            and (not location.dungeonID or location.dungeonID==self.selectedID)
            and (not PC:IsCombat() or self.engineFloorID == floorID) then
            if self.engineFloorID == floorID and self.engineZoom == self.zoom and self.unitFrame then
                self.unitFrame:Show();engine = true
            elseif CanChange() and (self.engineAttemptFloor ~= floorID or self.engineAttemptZoom ~= self.zoom) then
                engine, engineReason = self:ConfigurePlayerOverlay(floorID)
                self.engineAttemptFloor, self.engineAttemptZoom, self.engineReason = floorID, self.zoom, engineReason
            else engineReason = self.engineReason end
        end
        if not engine and self.unitFrame then self.unitFrame:Hide() end
        local area
        local room=location.subzone
        if location.dungeonID==self.selectedID and (current or not location.floorID) and room and room~="" then
            area=T("Area").." · "..room
        elseif current then
            area=T("Floor").." · "..Name(floor)
        end
        local status=sameInstance and (location.restricted and reason or method and not location.world and locator:GetSummary())
        if area then status=area..(status and ("\n"..status) or "") end
        self:PositionStatus(status or engine and T("Native position display") or reason or engineReason
            or T("The client supplies no position for this floor."))
    end
    self.updatingPlayer = nil
    if self.estimateNeeded and not previousNeed and locator and locator.TryAutoResume then locator:TryAutoResume() end
end

function Dungeons:FocusPlayer()
    if not Enabled("showDungeonPlayer") or not CanChange() then return end
    self.followSuspended = nil
    local location = PC.DungeonPosition and PC.DungeonPosition:Locate()
    local calculating = PC.DungeonLocator and PC.DungeonLocator:Method() and location and not location.restricted
        and (not location.world or location.world.source=="navigation-markers")
    local started, reason
    if calculating then started, reason = PC.DungeonLocator:Resume() end
    if location and location.dungeonID and location.floorID then
        local dungeon = self:Get(location.dungeonID)
        for index, floorID in ipairs(dungeon and dungeon.floorIDs or {}) do
            if floorID == location.floorID then
                self:Show(dungeon.id, index, false)
                if calculating and not started then return nil, reason end
                return true
            end
        end
    end
    self:UpdatePlayer(0, true)
    if calculating and not started then return nil, reason end
    if calculating then self:SetStatus(PC.DungeonLocator:GetSummary());return true end
    self:SetStatus(T("The current floor could not be determined. Calculated positioning can be enabled under Dungeon position."), true)
end

function Dungeons:ToNativePoint(floorID, x, y)
    if not Coordinate(x) or not Coordinate(y) then return end
    local placement = PC.DungeonPosition and PC.DungeonPosition:GetNativePlacement(floorID)
    if not placement or not Number(placement.width) or not Number(placement.height) or placement.width <= 0 or placement.height <= 0 then return end
    local nativeX, nativeY = (x - placement.x) / placement.width, (y - placement.y) / placement.height
    if Coordinate(nativeX) and Coordinate(nativeY) then return placement.mapID, nativeX, nativeY end
end

local function MatchesEncounter(stop, encounterID)
    if not ValidID(encounterID) then return false end
    for _, id in ipairs(stop.encounterIDs or {}) do if id == encounterID then return true end end
    return false
end

function Dungeons:ApplyVisitKills(instanceID, bosses)
    if #bosses == 0 or self:CurrentBossInstance() ~= instanceID then return end
    local visit = PC.char.dungeonBossKills
    local kills = visit and visit.instanceID == instanceID and visit.kills
    -- Lock data can also identify bosses killed before the player arrived.
    local ok, _, _, count = Read(GetInstanceLockTimeRemaining)
    local locked
    if ok and ValidID(count) then
        for index = 1, math.min(count, 100) do
            local got, name, _, dead = Read(GetInstanceLockTimeRemainingEncounter, index)
            if got and Text(name) and name ~= "" and Public(dead) and dead == true then
                locked = locked or {}
                locked[name] = true
            end
        end
    end
    if not kills and not locked then return end
    for _, boss in ipairs(bosses) do
        local name = Name(boss)
        if (locked and locked[name]) or (kills and kills[name]) then boss.defeated = true end
        for _, encounterID in ipairs(boss.encounterIDs or {}) do
            if kills and kills[encounterID] then boss.defeated = true; break end
        end
    end
end

function Dungeons:GetBosses(id, floorID, forGuide)
    local dungeon = self:Get(id)
    local floor = dungeon and self.data.floors[floorID]
    local result, byEncounter, seen = {}, {}, {}
    if not Enabled(forGuide and "showDungeonJournal" or "showDungeonBosses") or not floor then return result end
    -- Boss visibility is independent of the chosen optional route variant.
    for _, route in ipairs(dungeon.routes) do
        for _, stop in ipairs(route.stops) do
            if stop.floorID == floorID and BossStop(stop) then
                local key = Name(stop) .. ":" .. floorID
                if not seen[key] then
                    local record = {}
                    for field, value in pairs(stop) do record[field] = value end
                    -- These coordinates belong to this bundled artwork. They
                    -- do not depend on the client's optional dungeon-map APIs
                    -- and do not establish native navigation coordinates.
                    local source=self.data.source
                    record.artworkPosition=Public(source) and type(source)=="table"
                        and Public(source.routePositions) and source.routePositions=="artwork-relative"
                        and Coordinate(stop.x) and Coordinate(stop.y) or false
                    result[#result + 1] = record
                    seen[key] = record
                    for _, encounterID in ipairs(stop.encounterIDs or {}) do
                        local first = byEncounter[encounterID]
                        if first then
                            first.sharedEncounter, record.sharedEncounter = true, true
                        else
                            byEncounter[encounterID] = record
                        end
                    end
                end
            end
        end
    end
    -- Prefer exact encounter coordinates/names supplied by the client. The
    -- native map point is projected into the same artwork as the player arrow.
    if floor.nativeMapID and PC.DungeonPosition and CanChange() then
        local ok, encounters = Read(C_EncounterJournal and C_EncounterJournal.GetEncountersOnMap, floor.nativeMapID)
        local instanceOK, journalInstance = Read(C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap, dungeon.instanceID)
        if ok and Public(encounters) and type(encounters) == "table" and instanceOK and ValidID(journalInstance) then
            for index = 1, math.min(#encounters, 100) do
                local native = encounters[index]
                if Public(native) and type(native) == "table" and ValidID(native.encounterID) and Coordinate(native.mapX) and Coordinate(native.mapY) then
                    local infoOK, name, _, journalID, _, _, instanceID, dungeonEncounterID = Read(EJ_GetEncounterInfo, native.encounterID)
                    if infoOK and Text(name) and ValidID(journalID) and journalID == native.encounterID and ValidID(instanceID) and instanceID == journalInstance then
                        local x, y = PC.DungeonPosition:ProjectMapPoint(floorID, floor.nativeMapID, native.mapX, native.mapY)
                        if Coordinate(x) and Coordinate(y) then
                            local record = ValidID(dungeonEncounterID) and byEncounter[dungeonEncounterID]
                            record = record or seen[name .. ":" .. floorID]
                            if not record then
                                record = {id="journal:" .. journalID, floorID=floorID, kind="boss", encounterIDs={}}
                                if ValidID(dungeonEncounterID) then record.encounterIDs[1] = dungeonEncounterID end
                                result[#result + 1] = record
                            end
                            local completeOK, complete = Read(C_EncounterJournal.IsEncounterComplete, journalID)
                            local defeated = completeOK and Public(complete) and complete == true or false
                            if record.sharedEncounter then
                                -- Only the kill is shared. Each boss keeps its own portrait and location.
                                for _, boss in ipairs(result) do
                                    if MatchesEncounter(boss, dungeonEncounterID) then boss.defeated = defeated end
                                end
                            else
                                record.name, record.nameDE = name, name
                                record.x, record.y, record.journalEncounterID = x, y, journalID
                                record.positionConfirmed=true
                                record.defeated=defeated
                                local portraitOK, journalCreatureID, _, _, displayID, iconImage = Read(EJ_GetCreatureInfo, 1, journalID)
                                if portraitOK and ValidID(journalCreatureID) then record.journalCreatureID = journalCreatureID end
                                if portraitOK and ValidID(displayID) then record.displayInfo = displayID end
                                if portraitOK and (ValidID(iconImage) or Text(iconImage)) then record.iconImage = iconImage end
                            end
                        end
                    end
                end
            end
        end
    end
    if not forGuide then self:ApplyVisitKills(dungeon.instanceID, result) end
    return result
end

function Dungeons:IsPublishedEntrance(entrance)
    if not Public(entrance) or type(entrance)~="table" or not Public(entrance.confirmed)
        or not Public(entrance.reference) or entrance.confirmed==false then return false end
    if entrance.confirmed==true then return true end
    local source=self.data and self.data.source
    if not Public(source) or type(source)~="table" or source.entrancePositions~="published-source" then return false end
    if entrance.reference~=true then return true end
    local review=source.researchedSupplement
    local facts=Public(review) and type(review)=="table" and review.sources
    local fact=Public(facts) and type(facts)=="table" and Text(entrance.sourceKey) and facts[entrance.sourceKey]
    return Public(fact) and type(fact)=="table" and Text(fact.name)~=nil and Text(fact.url)~=nil
end

-- Fill only missing entrance artwork from the existing published positions.
-- The map suppresses these beside visible native entrances; they never navigate.
function Dungeons:GetEntranceEntries(mapID)
    local result={}
    if not Enabled() or not ValidID(mapID) then return result end
    for _,dungeon in ipairs(self.data and self.data.dungeons or{})do
        for index,entrance in ipairs(dungeon.entrances or{})do
            if entrance.mapID==mapID and Coordinate(entrance.x) and Coordinate(entrance.y)
                and self:IsPublishedEntrance(entrance)then
                local levels = dungeon.levels
                local range
                if levels and ValidID(levels[1]) and ValidID(levels[2]) and levels[2] >= levels[1] then
                    range = T("Level ") .. levels[1]
                    if levels[2] > levels[1] then range = range .. "–" .. levels[2] end
                end
                result[#result+1]={id="entrance:"..dungeon.id..":"..index,dungeonID=dungeon.id,
                    mapID=mapID,x=entrance.x,y=entrance.y,label=Name(dungeon),kind="entrance",
                    isRaid=dungeon.raid==true,confirmed=true,reference=false,details={range}}
            end
        end
    end
    return result
end

function Dungeons:GetEntries(mapID)
    local result = {}
    if not Enabled() or not ValidID(mapID) or not CanChange() then return result end
    for _, dungeon in ipairs(self:List()) do
        for _, floorID in ipairs(dungeon.floorIDs) do
            local floor = self.data.floors[floorID]
            if Enabled("showDungeonBosses") and floor and floor.nativeMapID == mapID then
                local ok, info = Read(C_Map and C_Map.GetMapInfo, mapID)
                if ok and Public(info) and type(info) == "table" and ValidID(info.mapID) and info.mapID == mapID then
                    for _, stop in ipairs(self:GetBosses(dungeon.id, floorID)) do
                        local _, x, y = self:ToNativePoint(floorID, stop.x, stop.y)
                        if stop.positionConfirmed and x and y then
                            local rare = stop.kind == "rare" and PC.DungeonRares
                            local dead = stop.defeated or rare and rare:Status(stop.id) == "dead"
                            result[#result + 1] = {
                                id = "boss:" .. stop.id, dungeonID = dungeon.id, mapID = mapID,
                                x = x, y = y, label = Name(stop), kind = "boss",
                                reference = false, confirmed=true, defeated = dead,
                                details = dead and {DEAD or "Dead"} or {},
                            }
                        end
                    end
                end
            end
        end
    end
    return result
end

function Dungeons:GetEntrancePoint(id)
    if not Enabled() or not CanChange() then return end
    local dungeon=self:Get(id)
    if not dungeon then return end
    local entrance=dungeon.entrances[1]
    local ok,currentMap=Read(C_Map and C_Map.GetBestMapForUnit,"player")
    if ok and ValidID(currentMap) then
        for _,point in ipairs(dungeon.entrances) do if point.mapID==currentMap then entrance=point;break end end
    end
    if entrance and ValidID(entrance.mapID) then return entrance end
end

-- Read by explicit instance/encounter IDs. Never select a native journal entry
-- as a side effect of browsing our map, and never confuse dungeonEncounterID
-- with journalEncounterID (they are different ID spaces).
function Dungeons:GetEncounterDetails(id, stop, forGuide)
    if forGuide then
        if not Enabled("showDungeonJournal") then return end
    elseif not StopEnabled(stop) then return end
    local dungeon = self:Get(id)
    if not dungeon or not Public(stop) or type(stop) ~= "table" then return end
    local result = {name = Name(stop), note = Name(stop, "note"), abilities = {},
        displayInfo = ValidID(stop.displayInfo) and stop.displayInfo or nil,
        creatureID = ValidID(stop.creatureID) and stop.creatureID or ValidID(stop.npcID) and stop.npcID or nil,
        iconImage = (ValidID(stop.iconImage) or Text(stop.iconImage)) and stop.iconImage or nil}
    if not BossStop(stop) or stop.sharedEncounter then return result end
    if not CanChange() then return result end
    local ok, instanceID = Read(C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap, dungeon.instanceID)
    if not ok or not ValidID(instanceID) or type(EJ_GetEncounterInfoByIndex) ~= "function" then return result end
    for index = 1, 100 do
        local indexOK, name, description, journalID = Read(EJ_GetEncounterInfoByIndex, index, instanceID)
        if not indexOK or not Text(name) or name == "" or not ValidID(journalID) then break end
        local infoOK, nativeName, nativeDescription, confirmedID, _, _, nativeInstanceID, dungeonEncounterID = Read(EJ_GetEncounterInfo, journalID)
        if infoOK and ValidID(confirmedID) and confirmedID == journalID and MatchesEncounter(stop, dungeonEncounterID)
            and ValidID(nativeInstanceID) and nativeInstanceID == instanceID then
            result.name = Text(nativeName) or result.name
            result.description = Text(nativeDescription) or Text(description)
            result.journalEncounterID, result.journalInstanceID = journalID, instanceID
            local creatureOK, journalCreatureID, _, _, displayID, iconImage = Read(EJ_GetCreatureInfo, 1, journalID)
            if creatureOK then
                -- EJ creature-row identities are not NPC template identities.
                if ValidID(journalCreatureID) then result.journalCreatureID = journalCreatureID end
                if ValidID(displayID) then result.displayInfo = displayID end
                if ValidID(iconImage) or Text(iconImage) then result.iconImage = iconImage end
            end
            break
        end
    end
    return result
end

function Dungeons:OpenNativeJournal(id, stop)
    if not Enabled("showDungeonJournal") then return nil, T("Dungeon Guide is disabled.") end
    if not CanChange() then return nil, T("Please try again after combat.") end
    if type(EncounterJournal_OpenJournal) ~= "function" then
        Read(C_AddOns and C_AddOns.LoadAddOn, "Blizzard_EncounterJournal")
    end
    local details = self:GetEncounterDetails(id, stop, true)
    if not details or not ValidID(details.journalEncounterID) or type(EncounterJournal_OpenJournal) ~= "function" then
        return nil, T("The client has no guide entry for this encounter.")
    end
    local ok = Read(EncounterJournal_OpenJournal, nil, details.journalInstanceID, details.journalEncounterID)
    if not ok then return nil, T("The guide could not be opened.") end
    return true
end

function Dungeons:NavigateEntrance(id)
    -- Compatibility entry point: only open the native zone map, never a pin.
    return self:ActivateEntrance(id)
end

function Dungeons:ActivateEntrance(id,anchor)
    if not Enabled() then return nil,T("Dungeon maps are disabled in settings.") end
    if not CanChange() then return nil,T("Please try again after combat.") end
    local entrance=self:GetEntrancePoint(id)
    if not entrance then return nil,T("No entrance map is recorded.") end
    if PC.DungeonMap and type(PC.DungeonMap.Detach)=="function" then PC.DungeonMap:Detach() end
    local ok=Read(C_Map and C_Map.OpenWorldMap or OpenWorldMap,entrance.mapID)
    if ok then return true end
    return nil,T("Open the world map to view the original entrance marker.")
end

function Dungeons:IsStopLocationConfirmed(id,stop)
    if not Public(stop) or type(stop)~="table" then return false end
    if stop.positionConfirmed==true or stop.confirmed==true then return true end
    local dungeon=self:Get(id)
    for _,route in ipairs(dungeon and dungeon.routes or {}) do
        if route.confirmed==true then
            for _,known in ipairs(route.stops or {}) do
                if known.id==stop.id and known.floorID==stop.floorID then return true end
            end
        end
    end
    return false
end

function Dungeons:NavigateStop(id, stop)
    if not StopEnabled(stop) then return nil, T("This map feature is disabled in settings.") end
    if not CanChange() then return nil, T("Please try again after combat.") end
    local dungeon = self:Get(id)
    if not dungeon or not Public(stop) or type(stop) ~= "table" or not Coordinate(stop.x) or not Coordinate(stop.y) then
        return nil, T("This destination is unavailable.")
    end
    local belongs = false
    for _, floorID in ipairs(dungeon.floorIDs) do if stop.floorID == floorID then belongs = true; break end end
    if not belongs then return nil, T("This destination is unavailable.") end
    if not self:IsStopLocationConfirmed(id,stop) then return nil,T("No confirmed location is available for this destination.") end
    local mapID, x, y = self:ToNativePoint(stop.floorID, stop.x, stop.y)
    if not mapID then
        return nil, T("This floor supports static orientation only.")
    end
    if not PC.Waypoints or not PC.Waypoints.NavigatePoint then
        return nil, T("Native navigation is unavailable.")
    end
    return PC.Waypoints:NavigatePoint(mapID, x, y, Name(stop), {kind = "dungeon"})
end

function Dungeons:GetCurrent()
    if not Enabled() then return end
    local location = PC.DungeonPosition and PC.DungeonPosition:Locate()
    if location and location.dungeonID and location.floorID then
        local dungeon = self:Get(location.dungeonID)
        for index, floorID in ipairs(dungeon and dungeon.floorIDs or {}) do
            if floorID == location.floorID then return dungeon.id, index end
        end
    end
    return self:GetCurrentWing()
end

function Dungeons:GetCurrentWing()
    local ok, _, _, _, _, _, _, _, instanceID = Read(GetInstanceInfo)
    if not ok or not ValidID(instanceID) then return end
    local mapOK, mapID = Read(C_Map and C_Map.GetBestMapForUnit, "player")
    local candidates = {}
    for _, dungeon in ipairs(self:List()) do
        if dungeon.instanceID == instanceID then
            candidates[#candidates + 1] = dungeon
            if mapOK and ValidID(mapID) then
                for floorIndex, floorID in ipairs(dungeon.floorIDs) do
                    if floorID == mapID then return dungeon.id, floorIndex end
                end
            end
        end
    end
    -- Room identity remains useful when the player-position overlay is off.
    -- Reuse its static room lookup without requesting player coordinates.
    local controller=PC.DungeonPosition
    if controller and controller.FindRoomFloor then
        local id,floorID=controller:FindRoomFloor(candidates,controller:RoomName())
        local dungeon=id and self:Get(id)
        for index,value in ipairs(dungeon and dungeon.floorIDs or {})do
            if value==floorID then return id,index end
        end
    end
    -- Ambiguous wings remain a deliberate user choice.
    if #candidates == 1 then return candidates[1].id, 1 end
end

local function Button(parent, text, width, point, relative, relativePoint, x, y, action)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetPoint(point, relative or parent, relativePoint or point, x or 0, y or 0)
    button:SetText(text)
    button:SetScript("OnClick", function() if CanChange() and Enabled() then action() end end)
    return button
end

function Dungeons:SetStatus(message, failed)
    if not self.status or not CanChange() then return end
    self.statusMessage = Text(message) or ""
    self.status:SetText(self.statusMessage)
    self.status:SetTextColor(failed and 1 or .8, failed and .35 or .8, failed and .25 or .8)
end

function Dungeons:SelectEncounter(stop)
    if not CanChange() or not StopEnabled(stop) then return end
    self.selectedStop = stop
    local floor = self.data.floors[stop.floorID]
    local text = Name(stop) .. (floor and ("  —  " .. Name(floor)) or "")
    local note = Name(stop, "note")
    if note ~= "" then text = text .. "\n" .. note end
    self.details:SetText(text)
    self.details:SetShown(not self.embeddedLayout)
    self.navigateButton:SetEnabled(self:ToNativePoint(stop.floorID, stop.x, stop.y) ~= nil)
    self.journalButton:SetEnabled(not BossStop(stop) or Enabled("showDungeonJournal"))
    if BossStop(stop) and Enabled("showDungeonJournal") and PC.DungeonGuide then self:ShowEncounterDetails()
    elseif self.embeddedLayout and (not BossStop(stop) or not PC.DungeonGuide) then self:ShowEncounterDetails() end
end

function Dungeons:ShowEncounterDetails()
    if not CanChange() or not StopEnabled(self.selectedStop) then return end
    if BossStop(self.selectedStop) then
        if not Enabled("showDungeonJournal") then return end
        if PC.DungeonGuide and type(PC.DungeonGuide.Open)=="function" then
            return PC.DungeonGuide:Open(self.selectedID,self.selectedStop)
        end
    end
    local details = self:GetEncounterDetails(self.selectedID, self.selectedStop)
    if not details then return end
    if not self.journalFrame then
        local frame = CreateFrame("Frame", "PahnsCodexEncounterWindow", UIParent, "BasicFrameTemplateWithInset")
        self.journalFrame = frame
        frame:SetSize(560, 560)
        frame:SetPoint("CENTER")
        frame:SetClampedToScreen(true)
        frame:SetFrameStrata("DIALOG")
        frame.TitleText:SetText(T("Encounter"))
        if UISpecialFrames then table.insert(UISpecialFrames, "PahnsCodexEncounterWindow") end
        local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 16, -40)
        scroll:SetSize(502, 456)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(498, 456)
        scroll:SetScrollChild(child)
        self.journalBody = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        self.journalBody:SetPoint("TOPLEFT")
        self.journalBody:SetWidth(490)
        self.journalBody:SetJustifyH("LEFT")
        self.journalChild, self.journalScroll = child, scroll
        self.journalNativeButton = Button(frame, T("Open in Blizzard guide"), 210, "BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 16, function()
            local ok, reason = self:OpenNativeJournal(self.journalDungeonID, self.journalStop)
            if not ok then self.journalStatus:SetText(reason) end
        end)
        self.journalStatus = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        self.journalStatus:SetPoint("BOTTOMLEFT", 240, 14)
        self.journalStatus:SetSize(296, 34)
        self.journalStatus:SetJustifyH("LEFT")
        self.journalStatus:SetTextColor(1, .35, .25)
    end
    self.journalFrame.TitleText:SetText(BossStop(self.selectedStop) and T("Encounter") or T("Route point"))
    self.journalNativeButton:SetShown(BossStop(self.selectedStop))
    self.journalDungeonID, self.journalStop = self.selectedID, self.selectedStop
    self.journalStatus:SetText("")
    local parts = {"|cffffd100" .. details.name .. "|r"}
    if details.description and details.description ~= "" then parts[#parts + 1] = details.description end
    if details.note ~= "" then parts[#parts + 1] = details.note end
    for _, ability in ipairs(details.abilities) do
        parts[#parts + 1] = "|cffffd100" .. (ability.title or "") .. "|r\n" .. (ability.description or "")
    end
    self.journalBody:SetText(table.concat(parts, "\n\n"))
    local height = self.journalBody.GetStringHeight and self.journalBody:GetStringHeight() or #parts * 80
    self.journalChild:SetHeight(math.max(456, height + 16))
    self.journalScroll:SetVerticalScroll(0)
    self.journalFrame:Show()
end

function Dungeons:Build()
    if self.frame or not CanChange() or not Enabled() then return end
    local frame = CreateFrame("Frame", "PahnsCodexDungeonsWindow", UIParent)
    self.frame = frame
    -- A separate owned chrome child can be hidden completely when hosted by
    -- the native map, including unnamed template borders and backgrounds.
    local chrome = CreateFrame("Frame", nil, frame, "BasicFrameTemplateWithInset")
    self.windowChrome = chrome
    chrome:SetAllPoints(frame)
    chrome:EnableMouse(false)
    frame.TitleText, frame.CloseButton = chrome.TitleText, chrome.CloseButton
    if chrome.CloseButton then chrome.CloseButton:SetScript("OnClick", function() frame:Hide() end) end
    frame:SetSize(1000, 700)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() if CanChange() then frame:StartMoving() end end)
    frame:SetScript("OnDragStop", function() if CanChange() then frame:StopMovingOrSizing() end end)
    frame.TitleText:SetText((PC.name or "PahnsCodex") .. " — " .. T("Dungeons"))
    if UISpecialFrames then table.insert(UISpecialFrames, "PahnsCodexDungeonsWindow") end

    local list = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    self.dungeonList = list
    list:SetPoint("TOPLEFT", 16, -40)
    list:SetSize(180, 606)
    local listChild = CreateFrame("Frame", nil, list)
    listChild:SetSize(178, math.max(606, #self:List() * 29))
    list:SetScrollChild(listChild)
    for index, dungeon in ipairs(self:List()) do
        local row = Button(listChild, Name(dungeon), 176, "TOPLEFT", listChild, "TOPLEFT", 0, -(index - 1) * 29,
            function() self:Show(dungeon.id, 1) end)
        row:SetHeight(26)
        if row.Text then row.Text:SetFontObject(GameFontNormalSmall) end
    end

    self.heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    self.heading:SetPoint("TOPLEFT", 230, -41)
    self.heading:SetPoint("TOPRIGHT", -170, -41)
    self.heading:SetJustifyH("LEFT")
    self.playerButton = Button(frame, T("My position"), 130, "TOPRIGHT", frame, "TOPRIGHT", -28, -37,
        function() self:FocusPlayer() end)
    self.floorLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.floorLabel:SetPoint("TOPLEFT", 272, -74)
    self.floorLabel:SetWidth(400)
    self.floorLabel:SetJustifyH("LEFT")
    self.floorPrevious = Button(frame, "<", 26, "TOPLEFT", frame, "TOPLEFT", 230, -67, function() self:ChangeFloor(-1) end)
    self.floorNext = Button(frame, ">", 26, "TOPLEFT", frame, "TOPLEFT", 690, -67, function() self:ChangeFloor(1) end)
    self.zoomInButton = Button(frame, "+", 24, "TOPLEFT", frame, "TOPLEFT", 920, -67, function() self:SetZoom(self.zoom * 1.25) end)
    self.zoomOutButton = Button(frame, "−", 24, "TOPLEFT", frame, "TOPLEFT", 948, -67, function() self:SetZoom(self.zoom / 1.25) end)
    self.routeButton = Button(frame, T("Route: off"), 130, "TOPLEFT", frame, "TOPLEFT", 738, -67, function()
        local route=self:GetRoute(self.selectedID)
        if not CanChange() or not Enabled() or not route or route.confirmed~=true then return end
        if PC.SetSetting then
            PC:SetSetting("showDungeonRoutes", not Enabled("showDungeonRoutes"))
        else
            PC.db.showDungeonRoutes = not Enabled("showDungeonRoutes")
            self:Render()
        end
    end)

    local viewport = CreateFrame("ScrollFrame", nil, frame)
    viewport:SetPoint("TOPLEFT", 230, -98)
    viewport:SetSize(VIEW_WIDTH, VIEW_HEIGHT)
    viewport:EnableMouseWheel(true)
    viewport:SetScript("OnMouseWheel", function(_, delta)
        if CanChange() then self:SetZoom(self.zoom * (delta > 0 and 1.25 or .8)) end
    end)
    viewport:EnableMouse(true)
    viewport:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not CanChange() or self.zoom <= 1 then return end
        local x, y = GetCursorPosition()
        self.pan = {x = x, y = y, horizontal = viewport:GetHorizontalScroll(), vertical = viewport:GetVerticalScroll()}
    end)
    viewport:SetScript("OnMouseUp", function() self.pan = nil end)
    viewport:SetScript("OnHide", function() self.pan = nil end)
    viewport:SetScript("OnUpdate", function(_, elapsed)
        if self.pan and CanChange() then
            local x, y = GetCursorPosition()
            local scale = viewport:GetEffectiveScale()
            local width, height = self:GetViewSize()
            local maxX, maxY = width * (self.zoom - 1), height * (self.zoom - 1)
            viewport:SetHorizontalScroll(math.max(0, math.min(maxX, self.pan.horizontal + (self.pan.x - x) / scale)))
            viewport:SetVerticalScroll(math.max(0, math.min(maxY, self.pan.vertical + (y - self.pan.y) / scale)))
        end
        self:UpdateLocator(elapsed)
        self:UpdatePlayer(elapsed)
    end)
    local canvas = CreateFrame("Frame", nil, viewport)
    canvas:SetSize(VIEW_WIDTH, VIEW_HEIGHT)
    local background = viewport:CreateTexture(nil, "BACKGROUND")
    self.mapBackground = background
    background:SetAllPoints()
    -- Existing client parchment behind transparent minimap tiles; this is a
    -- backdrop, not replacement or generated dungeon artwork.
    background:SetTexture(PARCHMENT)
    background:SetTexCoord(.02, .35, .05, .80)
    self.mapEmpty = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    self.mapEmpty:SetPoint("CENTER")
    self.mapEmpty:SetWidth(500)
    self.mapEmpty:SetText(T("No map image is available for this floor."))
    viewport:SetScrollChild(canvas)
    self.viewport, self.canvas, self.roomShading = viewport, canvas, {}
    self.playerFrame = CreateFrame("Frame", nil, canvas)
    self.playerFrame:SetSize(PLAYER_SIZE, PLAYER_SIZE)
    self.playerFrame:SetFrameLevel(canvas:GetFrameLevel() + 5)
    self.playerFrame:EnableMouse(false)
    self.playerFrame.Arrow = self.playerFrame:CreateTexture(nil,"OVERLAY")
    self.playerFrame.Arrow:SetAllPoints()
    if self.playerFrame.Arrow.SetAtlas then self.playerFrame.Arrow:SetAtlas("UI-WorldMapArrow")
    else self.playerFrame.Arrow:SetTexture("Interface\\Minimap\\MinimapArrow") end
    local dot = CreateFrame("Frame", nil, self.playerFrame)
    dot:SetSize(24, 24)
    dot:SetPoint("CENTER")
    dot:EnableMouse(false)
    local function Circle(size, layer, r, g, b)
        local texture = dot:CreateTexture(nil, layer)
        texture:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        texture:SetVertexColor(r, g, b)
        texture:SetSize(size, size)
        texture:SetPoint("CENTER")
    end
    Circle(24, "BACKGROUND", .12, .08, .03)
    Circle(20, "ARTWORK", 1, 1, 1)
    Circle(14, "OVERLAY", 1, .66, .05)
    self.playerFrame.Dot = dot
    self.playerFrame:Hide()

    self.details = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.details:SetPoint("TOPLEFT", 230, -598)
    self.details:SetSize(590, 52)
    self.details:SetJustifyH("LEFT")
    self.details:SetJustifyV("TOP")
    self.navigateButton = Button(frame, T("Navigate"), 130, "TOPRIGHT", frame, "TOPRIGHT", -28, -600, function()
        if not self.selectedStop then return end
        local ok, reason = self:NavigateStop(self.selectedID, self.selectedStop)
        if not ok then self:SetStatus(reason, true) end
    end)
    self.navigateButton:Disable()
    self.journalButton = Button(frame, T("Details"), 130, "TOPRIGHT", frame, "TOPRIGHT", -168, -628,
        function() self:ShowEncounterDetails() end)
    self.journalButton:Disable()
    self.entranceButton = Button(frame, T("Entrance"), 130, "TOPRIGHT", frame, "TOPRIGHT", -28, -628, function()
        local ok, reason = self:ActivateEntrance(self.selectedID,self.entranceButton)
        if not ok then
            self:SetStatus(reason, true)
            if PC.DungeonMap and type(PC.DungeonMap.ShowFailure)=="function" then PC.DungeonMap:ShowFailure(reason,WorldMapFrame or self.entranceButton) end
        end
    end)
    self.routeChoice = Button(frame, T("Next route"), 154, "BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 16, function()
        local dungeon = self:Get(self.selectedID)
        if not CanChange() or not Enabled() or not dungeon or self:GetConfirmedRouteCount(dungeon.id)<2 then return end
        for offset=1,#dungeon.routes do
            local index=(self.routeIndex+offset-1)%#dungeon.routes+1
            if dungeon.routes[index].confirmed==true then
                self.routeIndex=index
                self:Render()
                break
            end
        end
    end)
    self.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.status:SetPoint("BOTTOMLEFT", 230, 14)
    self.status:SetSize(732, 30)
    self.status:SetJustifyH("LEFT")
    frame:SetScript("OnHide",function() self.pan=nil;self:HidePlayerOverlay() end)
    frame:Hide()
end

-- The normal map needs its space for the map itself. Keep the shared canvas
-- and player controller, while temporarily omitting the standalone catalogue
-- and detail footer. Every owned anchor/visibility state is restored on return.
function Dungeons:SetEmbeddedLayout(enabled)
    if not self.frame or not CanChange() then return false end
    enabled = enabled == true
    if enabled == (self.embeddedLayout == true) then return true end
    if not enabled then
        local layout = self.standaloneLayout
        self.embeddedLayout = nil
        self.viewWidth, self.viewHeight, self.mapTransform = nil, nil, nil
        self.frame:SetHitRectInsets(0, 0, 0, 0)
        if layout then
            self.frame:SetSize(layout.width, layout.height)
            self.viewport:SetSize(layout.viewWidth, layout.viewHeight)
            self.floorLabel:SetWidth(layout.floorWidth)
            for _, entry in ipairs(layout.regions) do
                local region = entry.region
                region:ClearAllPoints()
                for _, point in ipairs(entry.points) do region:SetPoint(unpack(point, 1, 5)) end
                region:SetShown(entry.shown)
            end
        end
        self.standaloneLayout = nil
        return true
    end
    local layout = {width=self.frame:GetWidth(), height=self.frame:GetHeight(),
        viewWidth=self.viewport:GetWidth(), viewHeight=self.viewport:GetHeight(), floorWidth=self.floorLabel:GetWidth(), regions={}}
    local function Remember(region)
        if not region then return end
        local points = {}
        local count = type(region.GetNumPoints) == "function" and region:GetNumPoints() or 1
        for index=1,count do points[#points+1] = {region:GetPoint(index)} end
        layout.regions[#layout.regions+1] = {region=region,points=points,shown=region:IsShown()}
    end
    for _, key in ipairs({"dungeonList","heading","playerButton","floorLabel","floorPrevious","floorNext",
        "zoomInButton","zoomOutButton","routeButton","viewport","status","details","navigateButton",
        "journalButton","entranceButton","routeChoice","mapBackground"}) do Remember(self[key]) end
    Remember(self.frame.TitleText)
    Remember(self.frame.CloseButton)
    Remember(self.windowChrome)
    for _,key in ipairs({"Bg","TitleBg","TopTileStreaks","TopLeftCorner","TopRightCorner","BotLeftCorner","BotRightCorner",
        "TopEdge","BottomEdge","LeftEdge","RightEdge","InsetBg","Inset","NineSlice"}) do Remember(self.frame[key]) end
    self.standaloneLayout, self.embeddedLayout = layout, true
    self.frame:SetHitRectInsets(0, 0, 0, 0)
    if self.windowChrome then self.windowChrome:Hide() end
    for _, key in ipairs({"dungeonList","details","navigateButton","journalButton","entranceButton","routeChoice",
        "playerButton","routeButton","status","mapBackground"}) do
        if self[key] then self[key]:Hide() end
    end
    if self.frame.TitleText then self.frame.TitleText:Hide() end
    if self.frame.CloseButton then self.frame.CloseButton:Hide() end
    for _,key in ipairs({"Bg","TitleBg","TopTileStreaks","TopLeftCorner","TopRightCorner","BotLeftCorner","BotRightCorner",
        "TopEdge","BottomEdge","LeftEdge","RightEdge","InsetBg","Inset","NineSlice"}) do
        if self.frame[key] and self.frame[key].Hide then self.frame[key]:Hide() end
    end
    local function Place(region,point,x,y)
        if not region then return end
        region:ClearAllPoints()
        region:SetPoint(point,self.frame,point,x,y)
    end
    -- Leave the same space for the map's top-left control as the chooser.
    Place(self.heading,"TOPLEFT",48,-9)
    self.heading:SetPoint("TOPRIGHT",self.frame,"TOPRIGHT",-434,-9)
    Place(self.zoomInButton,"TOPRIGHT",-404,-5);self.zoomInButton:Show()
    Place(self.zoomOutButton,"TOPRIGHT",-376,-5);self.zoomOutButton:Show()
    Place(self.floorPrevious,"TOPRIGHT",-330,-5)
    Place(self.floorLabel,"TOPRIGHT",-182,-12)
    self.floorLabel:SetWidth(140)
    Place(self.floorNext,"TOPRIGHT",-148,-5)
    Place(self.viewport,"TOPLEFT",0,-MAP_HEADER)
    Place(self.entranceButton,"TOPRIGHT",-12,-5)
    self.entranceButton:Show()
    return true
end

function Dungeons:SetEmbeddedViewport(width, height)
    if not self.embeddedLayout or not CanChange() or not Number(width) or not Number(height)
        or width <= 64 or height <= MAP_HEADER + 24 then return false end
    local viewHeight = height - MAP_HEADER
    local changed = self.viewWidth ~= width or self.viewHeight ~= viewHeight
    self.viewWidth, self.viewHeight = width, viewHeight
    self.frame:SetSize(width, height)
    self.viewport:SetSize(width, viewHeight)
    if changed then
        self.viewport:SetHorizontalScroll(0); self.viewport:SetVerticalScroll(0)
        self.engineFloorID, self.engineZoom, self.engineAttemptFloor = nil, nil, nil
        self:Render()
    end
    return true
end

function Dungeons:ChangeFloor(delta)
    local dungeon = self:Get(self.selectedID)
    if not dungeon then return end
    self:Show(dungeon.id, ((self.floorIndex - 1 + delta) % #dungeon.floorIDs) + 1)
end

function Dungeons:SetZoom(zoom)
    if not Enabled() or not CanChange() or not Number(zoom) then return end
    self.zoom = math.max(1, math.min(4, zoom))
    self:Render()
    local width, height = self:GetViewSize()
    self.viewport:SetHorizontalScroll(math.max(0, math.min(width * (self.zoom - 1), self.viewport:GetHorizontalScroll())))
    self.viewport:SetVerticalScroll(math.max(0, math.min(height * (self.zoom - 1), self.viewport:GetVerticalScroll())))
end

-- Presentation facts are resolved separately from route/native encounter
-- records. In particular, a creature/NPC ID is never used as a display ID.
function Dungeons:GetBossPortrait(dungeonID, record)
    if not Public(record) or type(record)~="table" then return nil end
    if ValidID(record.displayInfo) then return {displayID=record.displayInfo} end
    if ValidID(record.iconImage) or Text(record.iconImage) and record.iconImage~="" then
        -- Native encounter illustrations are 2:1 images. A round marker
        -- takes an undistorted centre square when no display portrait exists.
        return {texture=record.iconImage,texCoord={.25,.75,0,1}}
    end
    local data=PC.Data
    if not Public(data) or type(data)~="table" then return nil end
    local art=data.GuideArt
    local recordID=Text(record.id)
    local journals=data.GuideBosses
    local refs=Text(dungeonID) and Public(journals) and type(journals)=="table" and journals[dungeonID]
    local ref=recordID and Public(refs) and type(refs)=="table" and refs[recordID]
    local npcID=ValidID(record.creatureID) and record.creatureID or ValidID(record.npcID) and record.npcID
    if not npcID and Public(ref) and type(ref)=="table" then npcID=ValidID(ref.portraitCreatureID) and ref.portraitCreatureID or ValidID(ref.creatureID) and ref.creatureID end
    local current=Public(data.GuideNPCs) and type(data.GuideNPCs)=="table" and npcID and data.GuideNPCs[npcID]
    if Public(current) and type(current)=="table" and current.confirmed==true and ValidID(current.creatureID) and current.creatureID==npcID and ValidID(current.displayID) then
        return {displayID=current.displayID}
    end
    if not Public(art) or type(art)~="table" then return nil end
    local bosses=Public(art.bosses) and type(art.bosses)=="table" and art.bosses
    local portrait=npcID and bosses and bosses[npcID]
    if not Public(portrait) or type(portrait)~="table" then
        local routes=Text(dungeonID) and Public(art.routeBosses) and type(art.routeBosses)=="table" and art.routeBosses[dungeonID]
        local route=recordID and Public(routes) and type(routes)=="table" and routes[recordID]
        -- A verified route identity can fill an absent loot-catalog identity,
        -- but must never replace an explicitly different current NPC identity.
        if Public(route) and type(route)=="table" and ValidID(route.creatureID)
            and (not npcID or npcID==route.creatureID) then portrait=route else return nil end
    end
    if portrait.confirmed~=true then return nil end
    local displayID=ValidID(portrait.displayID) and portrait.displayID
    local texture=(ValidID(portrait.texture) or Text(portrait.texture) and portrait.texture~="") and portrait.texture
    if not displayID and not texture then return nil end
    local coords=portrait.texCoord
    local crop
    if Public(coords) and type(coords)=="table" then
        crop={}
        for index=1,4 do
            if not Number(coords[index]) or coords[index]<0 or coords[index]>1 then crop=nil;break end
            crop[index]=coords[index]
        end
        if crop and (crop[1]>=crop[2] or crop[3]>=crop[4]) then crop=nil end
    end
    return {displayID=displayID,texture=texture,texCoord=crop}
end

function Dungeons:AcquireMarker(index)
    local marker = self.markers[index]
    if not marker then
        marker = CreateFrame("Button", nil, self.canvas)
        marker:SetSize(22, 22)
        marker.Icon = marker:CreateTexture(nil, "ARTWORK")
        marker.Icon:SetAllPoints()
        if type(marker.CreateMaskTexture)=="function" and type(marker.Icon.AddMaskTexture)=="function" then
            marker.Mask=marker:CreateMaskTexture(nil,"ARTWORK")
            marker.Mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            marker.Mask:SetAllPoints(marker.Icon);marker.Icon:AddMaskTexture(marker.Mask)
            marker.maskAttached=true
        end
        marker.Border=marker:CreateTexture(nil,"OVERLAY")
        marker.Border:SetAllPoints();marker.Border:SetTexture("Interface\\EncounterJournal\\UI-EncounterJournalTextures")
        marker.Border:SetTexCoord(.84960938,.97070313,.42871094,.48828125)
        marker.Text = marker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        marker.Text:SetPoint("CENTER")
        self.markers[index] = marker
    end
    return marker
end

function Dungeons:UpdateBossMarker(marker)
    local record, scale = marker.record, marker.scaleFactor
    local rare = record.kind == "rare" and PC.DungeonRares
    local state = rare and rare:Status(record.id)
    local dead = marker.category == "boss" and (record.defeated == true or state == "dead")
    marker.dead = dead
    if PC.DungeonRares then PC.DungeonRares:SetRing(marker, not dead and state == "live") end
    if marker.Icon.SetDesaturated then marker.Icon:SetDesaturated(dead) end
    if dead and not marker.Dead then
        marker.Dead = marker:CreateTexture(nil, "OVERLAY", nil, 2)
        marker.Dead:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        marker.Dead:SetPoint("BOTTOMRIGHT", marker, "BOTTOMRIGHT")
    end
    if marker.Dead then
        marker.Dead:SetSize(18 * scale, 18 * scale)
        marker.Dead:SetShown(dead)
    end
end

function Dungeons:DrawMarker(index, record, label, icon, action)
    local marker = self:AcquireMarker(index)
    local boss = BossStop(record)
    marker.category = boss and "boss" or (record.kind and "route" or "transition")
    marker.record = record
    local transition=marker.category=="transition"
    local scale=boss and PC.Map and PC.Map.GetPinScale and PC.Map:GetPinScale(BOSS_PIN) or 1
    marker:SetSize((boss and 32 or (transition and 25 or 22))*scale,(boss and 32 or (transition and 24 or 22))*scale)
    if marker.Mask and type(marker.Icon.RemoveMaskTexture)=="function" then
        if boss and not marker.maskAttached then marker.Icon:AddMaskTexture(marker.Mask);marker.maskAttached=true
        elseif not boss and marker.maskAttached then marker.Icon:RemoveMaskTexture(marker.Mask);marker.maskAttached=false end
    end
    marker.Icon:ClearAllPoints()
    if boss then marker.Icon:SetSize(23*scale,23*scale);marker.Icon:SetPoint("CENTER")
    else marker.Icon:SetAllPoints() end
    marker.Border:SetShown(boss)
    marker:ClearAllPoints()
    local x, y = self:CanvasPoint(record.x, record.y)
    marker:SetPoint("CENTER", self.canvas, "TOPLEFT", x, -y)
    local portrait=boss and self:GetBossPortrait(self.selectedID,record)
    if transition then
        -- Recycled boss surfaces must not repaint over the native map-link art.
        marker.Icon.pahnPortraitBinding=nil
        marker.Icon:SetTexture(nil);marker.Icon:SetTexCoord(0,1,0,1)
        local ok,result=false
        if type(marker.Icon.SetAtlas)=="function" then ok,result=pcall(marker.Icon.SetAtlas,marker.Icon,"poi-door",false)end
        if not ok or result==false then marker.Icon:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")end
        marker.Icon:Show()
    else
        PC.Portraits:Apply(marker.Icon,marker,portrait and portrait.displayID,
            portrait and portrait.texture,portrait and portrait.texCoord,icon)
    end
    marker.scaleFactor = scale
    self:UpdateBossMarker(marker)
    marker.Text:SetText(transition and "" or label or "")
    marker:SetScript("OnClick", function() if CanChange() and Enabled() then action() end end)
    marker:SetScript("OnEnter", function()
        if not CanChange() or not Enabled() or not GameTooltip then return end
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(Name(record) ~= "" and Name(record) or label, 1, .82, 0)
        if marker.dead then GameTooltip:AddLine(DEAD or "Dead", 1, .36, .3)
        elseif PC.DungeonRares and record.kind == "rare" then PC.DungeonRares:Tooltip(record) end
        local note = Name(record, "note")
        if note ~= "" then GameTooltip:AddLine(note, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    marker:SetScript("OnLeave", function()
        if GameTooltip and GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    end)
    marker:Show()
end

-- Bosses are drawn first. Trim an overlapping button at the midpoint
-- so the portrait stays clickable without moving either marker.
local function FitMarkerClicks(markers, count, bossCount, width, height)
    for i = 1, count do
        local marker = markers[i]
        local halfWidth, halfHeight = marker:GetWidth() / 2, marker:GetHeight() / 2
        local left, right, top, bottom = 0, 0, 0, 0
        local limit = i <= bossCount and count or bossCount
        for j = 1, limit do
            local other = markers[j].record
            local dx = (other.x - marker.record.x) * width
            local dy = (other.y - marker.record.y) * height
            local x, y = math.abs(dx), math.abs(dy)
            if x <= halfWidth and y <= halfHeight then
                if x > y then
                    if dx < 0 then left = math.max(left, halfWidth - x / 2)
                    else right = math.max(right, halfWidth - x / 2) end
                elseif dy < 0 then top = math.max(top, halfHeight - y / 2)
                elseif dy > 0 then bottom = math.max(bottom, halfHeight - y / 2) end
            end
        end
        marker:SetHitRectInsets(left, right, top, bottom)
    end
end

function Dungeons:Render()
    if not Enabled() then self:HideOwnDisplay(); return end
    if not self.frame or not CanChange() then return end
    local dungeon = self:Get(self.selectedID)
    local floorID = dungeon and dungeon.floorIDs[self.floorIndex]
    local floor = floorID and self.data.floors[floorID]
    if not floor then return end
    self.pan = nil
    self.heading:SetText(self.embeddedLayout and Name(dungeon) or Name(dungeon) .. string.format(T("  (level %d–%d)"), dungeon.levels[1], dungeon.levels[2]))
    self.floorLabel:SetText(self.floorIndex .. "/" .. #dungeon.floorIDs .. "  " .. Name(floor))
    local entrance = dungeon.entrances[1]
    self.entranceButton:SetText(entrance and entrance.locationType == "approach" and T("Access") or T("Entrance"))
    self.entranceButton:SetEnabled(entrance~=nil and ValidID(entrance.mapID) and Coordinate(entrance.x) and Coordinate(entrance.y) and CanChange())
    self:ConfigureMapGeometry(dungeon, floor)
    self:ShowRoom(nil)
    local width, height = self:GetViewSize()
    local mapWidth, mapHeight = self:GetMapSize()
    self.canvas:SetSize(width * self.zoom, height * self.zoom)
    local route = self:GetRoute(dungeon.id)
    local showBosses = Enabled("showDungeonBosses") and not PC.db.quietView
    local showRoutes = route and route.confirmed==true and Enabled("showDungeonRoutes") and not PC.db.quietView
    self.routeButton:SetText(Enabled("showDungeonRoutes") and T("Route: on") or T("Route: off"))
    self.routeButton:SetShown(not self.embeddedLayout and route~=nil and route.confirmed==true)
    local routeChoices=self:GetConfirmedRouteCount(dungeon.id)
    self.routeChoice:SetShown(not self.embeddedLayout and routeChoices>1)
    self.routeChoice:SetEnabled(routeChoices>1)
    self.playerButton:SetShown(Enabled("showDungeonPlayer") and not self.embeddedLayout)
    if self.embeddedLayout then
        local multiple = #dungeon.floorIDs > 1
        self.floorPrevious:SetShown(multiple); self.floorNext:SetShown(multiple); self.floorLabel:SetShown(multiple)
    end
    self.playerButton:SetEnabled(Enabled("showDungeonPlayer"))
    local selectedVisible = self.selectedStop and not PC.db.quietView and StopEnabled(self.selectedStop)
    self.details:SetShown((showBosses or selectedVisible) and not self.embeddedLayout)
    if not selectedVisible then self.navigateButton:Disable(); self.journalButton:Disable() end
    if selectedVisible then
        self.navigateButton:SetEnabled(self:IsStopLocationConfirmed(dungeon.id,self.selectedStop) and self:ToNativePoint(self.selectedStop.floorID, self.selectedStop.x, self.selectedStop.y) ~= nil)
        self.journalButton:SetEnabled(not BossStop(self.selectedStop) or Enabled("showDungeonJournal"))
    end
    for _, texture in ipairs(self.textures) do texture:Hide() end
    for _, marker in ipairs(self.markers) do marker:Hide() end
    for _, line in ipairs(self.lines) do line:Hide() end
    local _,scale=Read(self.canvas.GetEffectiveScale,self.canvas)
    local overlap=floor.artKind=="minimap" and 1/(Number(scale) and scale>0 and scale or 1) or 0
    local missing = #floor.tiles == 0 and 1 or 0
    self.mapEmpty:SetShown(#floor.tiles == 0)
    for index, tile in ipairs(floor.tiles) do
        local texture = self.textures[index]
        if not texture then
            texture = self.canvas:CreateTexture(nil, "ARTWORK")
            -- Adjacent rotated tiles share fractional edges; snap neither edge.
            if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
            if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
            self.textures[index] = texture
        end
        texture:ClearAllPoints()
        local x, y = self:CanvasPoint(tile[2] / MAP_WIDTH, tile[3] / MAP_HEIGHT)
        -- One physical pixel of overlap closes filtered tile-edge gaps.
        texture:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", x-overlap, -y+overlap)
        texture:SetSize(tile[4] / MAP_WIDTH * mapWidth+2*overlap, tile[5] / MAP_HEIGHT * mapHeight+2*overlap)
        texture:SetDrawLayer("ARTWORK", math.max(-8, math.min(7, tile[14])))
        -- Rotated minimap tiles extend beyond their image. Keep that area
        -- transparent instead of stretching edge pixels across adjacent tiles.
        local wrap=floor.artKind=="minimap" and "CLAMPTOBLACKADDITIVE" or nil
        local available = texture:SetTexture(tile[1],wrap,wrap,"TRILINEAR") ~= false
        if not available then missing = missing + 1 end
        texture:SetTexCoord(unpack(tile, 6, 13))
        texture:SetShown(available)
    end
    local markerIndex, lineIndex = 0, 0
    if #floor.tiles > 0 and showBosses then
        for _, stop in ipairs(self:GetBosses(dungeon.id, floorID)) do
            if stop.positionConfirmed or stop.artworkPosition then
                markerIndex = markerIndex + 1
                self:DrawMarker(markerIndex, stop, "", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", function() self:SelectEncounter(stop) end)
            end
        end
    end
    local bossCount = markerIndex
    if #floor.tiles > 0 and route then
        if showRoutes then
            for _, stop in ipairs(route.stops) do
                if stop.floorID == floorID and not BossStop(stop) then
                    markerIndex = markerIndex + 1
                    self:DrawMarker(markerIndex, stop, "", "Interface\\Icons\\INV_Misc_Map_01", function() self:SelectEncounter(stop) end)
                end
            end
        end
        for _, link in ipairs(not PC.db.quietView and route.links or {}) do
            if link.floorID == floorID then
                markerIndex = markerIndex + 1
                local destination = self.data.floors[link.toFloorID]
                local display = {x = link.x, y = link.y, name = T(("To ")) .. Name(destination)}
                self:DrawMarker(markerIndex, display, "", nil, function()
                    for index, id in ipairs(dungeon.floorIDs) do if id == link.toFloorID then self:Show(dungeon.id, index); break end end
                end)
            end
        end
        if showRoutes then
            for _, path in ipairs(route.paths) do
                if path.floorID == floorID and self.canvas.CreateLine then
                    for index = 1, #path.points - 3, 2 do
                        lineIndex = lineIndex + 1
                        local line = self.lines[lineIndex]
                        if not line then line = self.canvas:CreateLine(nil, "OVERLAY"); self.lines[lineIndex] = line end
                        line:SetThickness(path.kind == "main" and 3 or 2)
                        line:SetColorTexture(1, .78, .2, .8)
                        local x1, y1 = self:CanvasPoint(path.points[index], path.points[index + 1])
                        local x2, y2 = self:CanvasPoint(path.points[index + 2], path.points[index + 3])
                        line:SetStartPoint("TOPLEFT", self.canvas, x1, -y1)
                        line:SetEndPoint("TOPLEFT", self.canvas, x2, -y2)
                        line:Show()
                    end
                end
            end
        end
    end
    FitMarkerClicks(self.markers, markerIndex, bossCount, mapWidth, mapHeight)
    local status = ""
    if floor.referenceCalibration and not floor.referenceCalibration.verifiedInClient then
        status = T("Map alignment: confirm in game. ")
    end
    if showRoutes then
        status = T(("Reference route")) .. (route and Name(route) ~= "" and ": " .. Name(route) or "") .. ". " .. status
    end
    if missing > 0 then status = T(("Some map images are unavailable. ")) .. status end
    self.renderNote, self.positionMessage = status, nil
    self:SetStatus(status)
    self:UpdatePlayer(0, true)
end

function Dungeons:Show(id, floorIndex, manual)
    if not Enabled() then return nil, T("Dungeons are disabled in settings.") end
    if not CanChange() then return nil, T("Please try again after combat.") end
    local dungeon = self:Get(id)
    if not dungeon then return nil, T("Unknown dungeon.") end
    if #dungeon.floorIDs==0 then return nil,T("No map image is available for this floor.") end
    self:Build()
    if self.selectedID ~= id then self.routeIndex = 1 end
    self.selectedID = id
    self.followSuspended = manual ~= false and true or nil
    self.engineAttemptFloor = nil
    self.floorIndex = Number(floorIndex) and math.max(1, math.min(#dungeon.floorIDs, math.floor(floorIndex))) or 1
    self.zoom = 1
    self.selectedStop = nil
    self.details:SetText(T("Select a boss marker for details."))
    self.navigateButton:Disable()
    self.journalButton:Disable()
    self.viewport:SetHorizontalScroll(0)
    self.viewport:SetVerticalScroll(0)
    self.frame:Show()
    self:Render()
    if PC.UI and PC.UI.frame then PC.UI.frame:Hide() end
    return true
end

function Dungeons:Open(id)
    if not Enabled() then return nil, T("Dungeons are disabled in settings.") end
    if not CanChange() then return nil, T("Please try again after combat.") end
    local host=PC.DungeonMap
    if not host or type(host.OpenDungeon)~="function" then
        return nil,T("The world map is unavailable.")
    end
    local currentID
    if not id then currentID=self:GetCurrent() end
    return host:OpenDungeon(id or currentID or self.selectedID)
end
