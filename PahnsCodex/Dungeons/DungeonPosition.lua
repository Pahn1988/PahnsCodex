local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- The static projection uses the same image space as our bosses/routes.
-- Direct public positions can fall back to the separately enabled locator's
-- public measurements. Secret values are never used or converted.
local Position = {}
PC:RegisterModule("DungeonPosition", Position)
local U = PC.Util
local WIDTH, HEIGHT = 1002, 668
local Public = U.IsPublic
local Number = U.IsNumber
local function ID(value) return Number(value) and value > 0 and value % 1 == 0 end
local function Text(value) return Public(value) and type(value) == "string" and value or nil end
local function Table(value) return Public(value) and type(value) == "table" and value or nil end
local Read = U.Read
local function Enabled(player)
    if PC.IsFeatureEnabled then
        return PC:IsFeatureEnabled("enableDungeons") and (not player or PC:IsFeatureEnabled("showDungeonPlayer"))
    end
    return PC.db and PC.db.enableDungeons ~= false
        and (not player or PC.db.showDungeonPlayer ~= false)
end
local function Inside(x, y) return Number(x) and Number(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 end
local function Atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    if x > 0 then return math.atan(y / x) end
    if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
    if y > 0 then return math.pi / 2 end
    if y < 0 then return -math.pi / 2 end
    return 0
end

function Position:ReadLocale()
    if self.locale then return end
    -- Match room names in the client language.
    local ok, locale = Read(GetLocale)
    self.locale = ok and Text(locale) or "enUS"
end

function Position:Projection(floorID)
    local floor = ID(floorID) and self.data and self.data.floors[floorID]
    if not Table(floor) then return end
    local affine = Table(floor.affine)
    if affine then
        for index = 1, 6 do if not Number(affine[index]) then return end end
        if math.abs(affine[1] * affine[5] - affine[2] * affine[4]) < 1e-18 then return end
        return affine[1], affine[2], affine[3], affine[4], affine[5], affine[6]
    end
    local world = Table(floor.world)
    if not world then return end
    for index = 1, 4 do if not Number(world[index]) then return end end
    local height, width = world[3] - world[1], world[4] - world[2]
    if height <= 0 or width <= 0 then return end
    return 0, -1 / width, world[4] / width, -1 / height, 0, world[3] / height
end

function Position:Project(floorID, north, west)
    if not Number(north) or not Number(west) then return end
    local a, b, c, d, e, f = self:Projection(floorID)
    if not a then return end
    local x, y = a * north + b * west + c, d * north + e * west + f
    if Number(x) and Number(y) then return x, y end
end

function Position:GetFacingAngle(floorID, facing, width, height)
    if not Number(facing) or not Public(width) or not Public(height) then return end
    width, height = width or WIDTH, height or HEIGHT
    if not Number(width) or not Number(height) or width <= 0 or height <= 0 then return end
    local a, b, _, d, e = self:Projection(floorID)
    if not a then return end
    local north, west = math.cos(facing), math.sin(facing)
    local dx, dy = (a * north + b * west) * width, -(d * north + e * west) * height
    if not Number(dx) or not Number(dy) or dx * dx + dy * dy <= 0 then return end
    return Atan2(-dx, dy)
end

-- A public coordinate can belong to the right instance but lie outside
-- every floor we can draw. Only a usable point should preempt the next source.
local function OnMappedFloor(self, point)
    if not point then return end
    local candidates = self.byInstance[point.instanceID]
    if not candidates then return end
    local dungeonID, floorID, overlaps = self:FindWorldFloor(candidates, point)
    if floorID or overlaps then return point, nil, dungeonID, floorID end
end

function Position:ReadWorld(instanceID,mapID)
    local ok, north, west, z, worldInstanceID = Read(UnitPosition, "player")
    if ok and not (Public(north) and Public(west) and Public(z) and Public(worldInstanceID)) then return nil,true end
    if ok and Number(north) and Number(west) and Number(z) and ID(worldInstanceID) and worldInstanceID == instanceID
        and not (north==0 and west==0) then
        local point, _, dungeonID, floorID = OnMappedFloor(self,
            {north=north, west=west, z=z, instanceID=instanceID, source="UnitPosition"})
        if point then return point,nil,dungeonID,floorID end
    end
    local point, restricted, dungeonID, floorID = self:ReadMapWorld(instanceID,mapID)
    if point or restricted then return point,restricted,dungeonID,floorID end
    local got, miniID = Read(C_Minimap and C_Minimap.GetUiMapID)
    if got and ID(miniID) and miniID ~= mapID then
        point,restricted,dungeonID,floorID = self:ReadMapWorld(instanceID,miniID)
        if point then point.source="C_Minimap.GetUiMapID" end
        if point or restricted then return point,restricted,dungeonID,floorID end
    end
    local fix=PC.DungeonLocator and PC.DungeonLocator:GetFix(instanceID)
    if Table(fix) and Number(fix.north) and Number(fix.west) and ID(fix.instanceID)
        and fix.instanceID==instanceID and Text(fix.source)=="navigation-markers" then return OnMappedFloor(self,fix) end
end

function Position:FindNativeFloor(candidates, mapID)
    if not ID(mapID) then return end
    local foundDungeon, foundFloor
    for _, dungeon in ipairs(candidates) do
        for _, floorID in ipairs(dungeon.floorIDs) do
            local floor = self.data.floors[floorID]
            if floor and floor.nativeMapID == mapID then
                if foundFloor and (foundFloor ~= floorID or foundDungeon ~= dungeon.id) then return end
                foundDungeon, foundFloor = dungeon.id, floorID
            end
        end
    end
    return foundDungeon, foundFloor
end

function Position:RoomName()
    local got, name = Read(GetSubZoneText)
    if got and not Public(name) then return end
    if not got or not name or name == "" then got, name = Read(GetMinimapZoneText) end
    return got and Text(name) or nil
end

function Position:FindRoomFloor(candidates,subzone,knownFloor)
    if not subzone or subzone == "" then return end
    local foundDungeon, foundFloor, areas
    for _, dungeon in ipairs(candidates) do
        for _, room in ipairs(dungeon.rooms or {}) do
            local names = room.names or {}
            local name = names[self.locale] or names.enUS or room.name
            if name ~= subzone and room.areaID and C_Map and type(C_Map.GetAreaInfo) == "function" then
                local got, nativeName = Read(C_Map.GetAreaInfo, room.areaID)
                if got and Text(nativeName) then name = nativeName end
            end
            if name == subzone then
                for _, floorID in ipairs(room.floorIDs or {}) do
                    if not knownFloor or knownFloor == floorID then
                        if foundFloor and (foundFloor ~= floorID or foundDungeon ~= dungeon.id) then return end
                        foundDungeon, foundFloor, areas = dungeon.id, floorID, room.areas
                    end
                end
            end
        end
    end
    if foundFloor then return foundDungeon, foundFloor, areas end
    -- A name shared with a multi-floor instance cannot identify its first floor.
    for _, dungeon in ipairs(candidates) do
        local single = #dungeon.floorIDs == 1
        local instanceName = U.LocalizedName and U.LocalizedName(dungeon) or dungeon.name
        for _, floorID in ipairs(dungeon.floorIDs) do
            local floor = self.data.floors[floorID]
            local name = floor and (U.LocalizedName and U.LocalizedName(floor) or floor.name)
            if (name == subzone and name ~= instanceName) or (single and instanceName == subzone) then
                if foundFloor then return end
                foundDungeon, foundFloor = dungeon.id, floorID
            end
        end
    end
    return foundDungeon, foundFloor
end

function Position:FindWorldFloor(candidates, world)
    if not world then return end
    local foundDungeon, foundFloor
    for _, dungeon in ipairs(candidates) do
        for _, floorID in ipairs(dungeon.floorIDs) do
            local x, y = self:Project(floorID, world.north, world.west)
            if Inside(x, y) then
                if foundFloor and (foundFloor ~= floorID or foundDungeon ~= dungeon.id) then return nil, nil, true end
                foundDungeon, foundFloor = dungeon.id, floorID
            end
        end
    end
    return foundDungeon, foundFloor
end

local function InSections(self, world, floorID, areas)
    local x, y = self:Project(floorID, world.north, world.west)
    if not Inside(x, y) then return false end
    for _, box in ipairs(areas) do
        if math.abs(x - box[1]) <= box[3] / 2 and math.abs(y - box[2]) <= box[4] / 2 then return true end
    end
    return false
end

-- The temple map extends past its rooms. A point above a mapped temple
-- room still needs a specific room name or a native floor ID.
local function OverlapsRoom(self, dungeon, world)
    for _, room in ipairs(dungeon.rooms) do
        local floorID = room.floorIDs[1]
        if floorID ~= dungeon.courtyard.floorID and room.areas and InSections(self, world, floorID, room.areas) then return true end
    end
    return false
end

-- A sample can identify the actual instance even when its floor/position is
-- unavailable. It is safe to reuse this exact sample during one display update.
function Position:Locate()
    if not Enabled(true) then return nil, T("Player display is disabled.") end
    self:ReadLocale()
    local ok, instanceName, instanceType, _, _, _, _, _, instanceID = Read(GetInstanceInfo)
    if not ok or (Text(instanceType) ~= "party" and Text(instanceType) ~= "raid" and Text(instanceType) ~= "scenario")
        or not ID(instanceID) then
        self.lastSample = nil
        return nil, T("You are not in a supported instance.")
    end
    local candidates = self.byInstance[instanceID] or {}
    if candidates[1] and candidates[1].outdoorsOnly then
        local known, outside = Read(IsOutdoors)
        if not known or not Public(outside) or outside ~= true then
            self.lastSample = nil
            return nil, T("No map image is available for this floor.")
        end
    end
    local got, mapID = Read(C_Map and C_Map.GetBestMapForUnit, "player")
    mapID = got and ID(mapID) and mapID or nil
    local world,restricted,worldDungeon,worldFloor = self:ReadWorld(instanceID,mapID)
    if world and world.playerMapID then mapID=world.playerMapID end
    local subzone = self:RoomName()
    local dungeon = #candidates == 1 and candidates[1]
    local zoneOnly = dungeon and subzone and subzone ~= "" and
        (subzone == Text(instanceName) or subzone == dungeon.name or subzone == dungeon.nameDE)
    local dungeonID, floorID = self:FindNativeFloor(candidates, mapID)
    local evidence = floorID and "native-map" or nil
    local areas
    if not floorID or not world then
        local wing, floor, sections = self:FindRoomFloor(candidates,subzone,floorID)
        if zoneOnly and not sections then
            local read, area = Read(GetAreaText)
            if read and Text(area) and area ~= subzone then
                local id, level, bounds = self:FindRoomFloor(candidates,area,floorID)
                if bounds then
                    wing, floor, sections = id, level, bounds
                    subzone, zoneOnly = area, false
                end
            end
        end
        if not floorID and floor then dungeonID, floorID, evidence = wing, floor, "subzone" end
        if wing == dungeonID and floor == floorID then areas = sections end
    end
    if not floorID then
        dungeonID, floorID = worldDungeon, worldFloor
        evidence = floorID and "world-bounds" or nil
    end
    if not floorID and #candidates==1 and #candidates[1].floorIDs==1 then
        dungeonID,floorID,evidence=candidates[1].id,candidates[1].floorIDs[1],"single-floor"
    end
    local yard = zoneOnly and dungeon.courtyard
    if yard and world and not floorID and InSections(self, world, yard.floorID, yard.areas)
        and not OverlapsRoom(self, dungeon, world) then
        dungeonID, floorID, evidence = dungeon.id, yard.floorID, "courtyard"
    end
    local sample = {instanceID = instanceID, mapID = mapID, world = world, subzone=subzone, areas=areas, restricted=restricted,
        dungeonID = dungeonID or (#candidates == 1 and candidates[1].id or nil),
        floorID = floorID, floorEvidence = evidence, source = evidence or "unknown"}
    self.lastSample = sample
    return sample
end

local function VectorXY(vector)
    if not Public(vector) then return nil,nil,true end
    if type(vector)~="table" and type(vector)~="userdata" then return end
    local ok, x, y = pcall(function() return vector:GetXY() end)
    if ok and not (Public(x) and Public(y)) then return nil,nil,true end
    if ok and Number(x) and Number(y) then return x, y end
end

function Position:MapToWorld(mapID, x, y)
    if not Enabled() or not ID(mapID) or not Number(x) or not Number(y) then return end
    local made, vector = Read(CreateVector2D, x, y)
    if not made or not Public(vector) or not vector then return end
    local ok, continentID, world = Read(C_Map and C_Map.GetWorldPosFromMapPos, mapID, vector)
    if not ok or not Number(continentID) or continentID < 0 or continentID % 1 ~= 0 then return end
    local north, west = VectorXY(world)
    if north then return continentID, north, west end
end

function Position:ReadMapWorld(instanceID,mapID)
    if not ID(mapID) then return end
    local got,point=Read(C_Map and C_Map.GetPlayerMapPosition,mapID,"player")
    if not got then return end
    local u,v,restricted=VectorXY(point)
    if restricted then return nil,true end
    if not Inside(u,v) or (u==0 and v==0) then return end
    local id,north,west=self:MapToWorld(mapID,u,v)
    if id==instanceID then
        return OnMappedFloor(self, {north=north,west=west,instanceID=id,playerMapID=mapID,source="C_Map.GetPlayerMapPosition"})
    end
end

function Position:ProjectMapPoint(floorID, mapID, x, y)
    if not Enabled() or not ID(floorID) or not ID(mapID) or not Inside(x, y) then return end
    local floor = self.data.floors[floorID]
    if not floor or floor.nativeMapID ~= mapID then return end
    local worldID, north, west = self:MapToWorld(mapID, x, y)
    if not worldID or not self.floorInstances[floorID] or not self.floorInstances[floorID][worldID] then return end
    return self:Project(floorID, north, west)
end

function Position:ReadNativePlacement(floorID)
    local floor = ID(floorID) and self.data.floors[floorID]
    local mapID = floor and floor.nativeMapID
    if not ID(mapID) then return nil, T("No native map exists for this floor.") end
    local ok, info = Read(C_Map and C_Map.GetMapInfo, mapID)
    if not ok or not Table(info) or not ID(info.mapID) or info.mapID ~= mapID then
        return nil, T("The native map is unavailable.")
    end
    local worldID, n0, w0 = self:MapToWorld(mapID, 0, 0)
    local rightID, nr, wr = self:MapToWorld(mapID, 1, 0)
    local bottomID, nb, wb = self:MapToWorld(mapID, 0, 1)
    if not worldID or worldID ~= rightID or worldID ~= bottomID
        or not self.floorInstances[floorID] or not self.floorInstances[floorID][worldID] then
        return nil, T("Native map alignment is unavailable.")
    end
    local x0, y0 = self:Project(floorID, n0, w0)
    local xr, yr = self:Project(floorID, nr, wr)
    local xb, yb = self:Project(floorID, nb, wb)
    if not Number(x0) or not Number(y0) or not Number(xr) or not Number(yr) or not Number(xb) or not Number(yb)
        or math.abs(yr - y0) > .00001 or math.abs(xb - x0) > .00001 then
        return nil, T("This native map is rotated against the dungeon image.")
    end
    local width, height = xr - x0, yb - y0
    if width <= 0 or height <= 0 or width > 100 or height > 100 or math.abs(x0) > 100 or math.abs(y0) > 100 then
        return nil, T("Native map alignment is invalid.")
    end
    return {mapID = mapID, x = x0, y = y0, x0 = x0, y0 = y0, width = width, height = height,
        source = "native", geometryVerified = true}
end

function Position:GetNativePlacement(floorID)
    if not Enabled() then return nil, T("Dungeons are disabled.") end
    self:ReadLocale()
    if not ID(floorID) then return nil end
    local cached = self.geometry[floorID]
    if cached then return cached.value, cached.reason end
    local value, reason = self:ReadNativePlacement(floorID)
    self.geometry[floorID] = {value = value, reason = reason}
    return value, reason
end

function Position:GetPlayer(dungeonID, displayedFloorID, location)
    if not Enabled(true) then return nil, T("Player display is disabled.") end
    if not Text(dungeonID) or dungeonID == "" or not ID(displayedFloorID) then return nil end
    local sample
    if Table(location) and location == self.lastSample then sample = location else sample = self:Locate() end
    local dungeon = self.byDungeon[dungeonID]
    if not sample or not dungeon or sample.instanceID ~= dungeon.instanceID
        or sample.dungeonID and sample.dungeonID ~= dungeonID then
        return nil, T("You are not in the displayed dungeon.")
    end
    if not sample.dungeonID or not sample.floorID then
        return nil, T("The current floor is not confirmed.")
    end
    if sample.floorID ~= displayedFloorID then
        return nil, T("You are on a different floor.")
    end
    if sample.restricted then return nil, T("The client is not providing a public player position.") end
    local x, y, source
    if sample.world then
        x, y = self:Project(sample.floorID, sample.world.north, sample.world.west)
        if Inside(x, y) then source = sample.world.source or "UnitPosition" else x, y = nil, nil end
    end
    if not source or source=="navigation-markers" then
        local floor = self.data.floors[sample.floorID]
        local mapID = floor and floor.nativeMapID
        if ID(mapID) then
            local ok, vector = Read(C_Map and C_Map.GetPlayerMapPosition, mapID, "player")
            local u,v,restricted
            if ok then u,v,restricted=VectorXY(vector) end
            if restricted then
                sample.restricted=true
                return nil,T("The client is not providing a public player position.")
            end
            if Inside(u, v) and not (u==0 and v==0) then
                local px,py=self:ProjectMapPoint(sample.floorID,mapID,u,v)
                if not Inside(px, py) then
                    local placement=self:GetNativePlacement(sample.floorID)
                    if placement then px,py=placement.x+u*placement.width,placement.y+v*placement.height end
                end
                if Inside(px,py) then x,y,source=px,py,"C_Map.GetPlayerMapPosition" end
            end
        end
    end
    if not source then
        return nil, T("The client is not providing a public player position.")
    end
    local got, facing = Read(GetPlayerFacing)
    facing = got and Number(facing) and facing or nil
    local travel=not facing and source=="navigation-markers" and sample.world.travel
    if Number(travel) then facing=travel end
    return {dungeonID = dungeonID, floorID = sample.floorID, x = x, y = y, facing = facing,
        directionOfTravel=Number(travel), subzone=sample.subzone, mapID=sample.mapID,
        angle = self:GetFacingAngle(sample.floorID, facing, WIDTH, HEIGHT), source = source,
        floorEvidence = sample.floorEvidence, instanceID = sample.instanceID,
        error = sample.world and sample.world.error, time = sample.world and sample.world.time}
end

function Position:InvalidateGeometry()
    self.geometry, self.lastSample = {}, nil
end

function Position:Initialize()
    self.data = PC.DungeonData or {dungeons = {}, floors = {}}
    self.byDungeon, self.byInstance, self.geometry, self.floorInstances = {}, {}, {}, {}
    for _, dungeon in ipairs(self.data.dungeons) do
        self.byDungeon[dungeon.id] = dungeon
        local instances = self.byInstance[dungeon.instanceID] or {}
        instances[#instances + 1] = dungeon
        self.byInstance[dungeon.instanceID] = instances
        for _, floorID in ipairs(dungeon.floorIDs) do
            local instancesForFloor = self.floorInstances[floorID] or {}
            instancesForFloor[dungeon.instanceID] = true
            self.floorInstances[floorID] = instancesForFloor
        end
    end
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_MAP_CHANGED", "ZONE_CHANGED_NEW_AREA", "NEW_WMO_CHUNK", "ADDON_LOADED"}) do
        PC:RegisterEvent(event, function() self:InvalidateGeometry() end)
    end
    PC:RegisterCallback("SETTINGS_CHANGED", function() self.lastSample = nil end)
end
