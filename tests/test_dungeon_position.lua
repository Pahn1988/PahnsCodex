-- Public dungeon positions, exact floor evidence and image-space alignment.
-- These stubs establish API behavior, not actual availability inside the client.
local scenarios, assertions = 0, 0
local SECRET = {}
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function close(actual, expected, message)
    check(type(actual) == "number" and math.abs(actual - expected) < .000001,
        (message or "numeric mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function setup(settings, realData)
    local state = {instanceID = 9001, instanceType = "party", mapID = 101, north = 50, west = 100, z = 0,
        worldInstanceID = 9001, facing = 0, locale = "enUS", subzone = "", queries = 0, positionReads = 0,
        instanceReads = 0, cornerReads = 0, mapPositionReads = 0, writes = 0,
        nativeBounds = {[101] = {0, 0, 100, 200}, [102] = {40, 0, 140, 200}, [201] = {0, 0, 100, 100}, [202] = {200, 200, 300, 300}}}
    local events, callbacks = {}, {}
    local PC = {Util = {}, db = {enabled = true, enableDungeons = true, showDungeonPlayer = true}}
    for key, value in pairs(settings or {}) do PC.db[key] = value end
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value) return value ~= SECRET and type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge end
    function PC:RegisterModule(name, module) self[name] = module end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(topic, callback) callbacks[topic] = callback end
    function PC:IsFeatureEnabled(key) return self.db.enabled ~= false and self.db[key] ~= false end
    function PC:IsCombat() return state.combat == true end
    function PC:GetPlayerPosition() error("outdoor-only core helper is not the dungeon API") end
    PC.DungeonData = {
        floors = {
            [101] = {id = 101, nativeMapID = 101, world = {0, 0, 100, 200}},
            [102] = {id = 102, nativeMapID = 102, world = {40, 0, 140, 200}},
            [1000001] = {id = 1000001, world = {0, 0, 100, 200}, affine = {.01, 0, 0, 0, -.005, 1}},
            [201] = {id = 201, nativeMapID = 201, world = {0, 0, 100, 100}},
            [202] = {id = 202, nativeMapID = 202, world = {200, 200, 300, 300}},
        },
        dungeons = {
            {id = "one", instanceID = 9001, floorIDs = {101, 102}, rooms = {
                {names = {enUS = "Upper Hall", deDE = "Obere Halle"}, floorIDs = {102}},
                {names = {enUS = "Stairs", deDE = "Treppe"}, floorIDs = {101, 102}},
            }},
            {id = "rotated", instanceID = 9002, floorIDs = {1000001}, rooms = {}},
            {id = "wing-a", instanceID = 9003, floorIDs = {201}, rooms = {}},
            {id = "wing-b", instanceID = 9003, floorIDs = {202}, rooms = {}},
        },
    }
    if realData then assert(loadfile("PahnsCodex/Data/Dungeons.lua"))("PahnsCodex", PC) end
    local function query() state.queries = state.queries + 1 end
    GetLocale = function() query(); return state.locale end
    GetInstanceInfo = function()
        query(); state.instanceReads = state.instanceReads + 1
        return "Instance", state.instanceType, 1, "Normal", 5, 0, false, state.instanceID
    end
    UnitPosition = function(unit)
        query(); state.positionReads = state.positionReads + 1
        equal(unit, "player", "only own unit coordinates are read")
        if state.noWorld then return nil end
        return state.north, state.west, state.z, state.worldInstanceID
    end
    GetSubZoneText = function() query(); return state.subzone end
    GetPlayerFacing = function() query(); return state.facing end
    CreateVector2D = function(x, y) return {GetXY = function() return x, y end} end
    C_Map = {
        GetBestMapForUnit = function(unit) query(); equal(unit, "player", "only player map is queried"); return state.mapID end,
        GetMapInfo = function(mapID)
            query()
            if state.mapInfoSecret then return SECRET end
            if state.nativeBounds[mapID] or state.nativeTransform then return {mapID = mapID} end
        end,
        GetPlayerMapPosition = function(mapID, unit)
            query(); state.mapPositionReads = state.mapPositionReads + 1
            equal(unit, "player", "map API only locates player")
            if state.secretMapPosition then return SECRET end
            if state.mapPosition then return CreateVector2D(state.mapPosition[1], state.mapPosition[2]) end
        end,
        GetWorldPosFromMapPos = function(mapID, vector)
            query(); state.cornerReads = state.cornerReads + 1
            if state.noGeometry then return nil end
            if state.secretGeometry then return SECRET, SECRET end
            local x, y = vector:GetXY()
            local north, west
            if state.nativeTransform then north, west = state.nativeTransform(x, y)
            else
                local b = state.nativeBounds[mapID]
                if not b then return nil end
                north, west = b[3] - y * (b[3] - b[1]), b[4] - x * (b[4] - b[2])
            end
            return state.geometryWorldID or state.instanceID, CreateVector2D(north, west)
        end,
    }
    local function forbidden() state.writes = state.writes + 1; error("no position reconstruction or gameplay changes") end
    C_Map.SetUserWaypoint, C_Map.ClearUserWaypoint = forbidden, forbidden
    C_Navigation = {GetDistance = forbidden, GetTargetState = forbidden}
    SetCVar, SendChatMessage, RunMacroText = forbidden, forbidden, forbidden
    assert(loadfile("PahnsCodex/Dungeons/DungeonPosition.lua"))("PahnsCodex", PC)
    equal(state.queries, 0, "module loading is lazy")
    PC.DungeonPosition:Initialize()
    equal(state.queries, 0, "initialization only indexes static data")
    return PC, state, events, callbacks
end

do
    local PC, state = setup()
    local p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(p.x, .5, "public world west coordinate projects to actual image X")
    close(p.y, .5, "public world north coordinate projects to actual image Y")
    equal(p.source, "UnitPosition", "ordinary native source identified")
    equal(p.floorEvidence, "native-map", "native floor identity is used")
    equal(p.facing, 0, "zero facing remains valid")
    close(p.angle, 0, "north points up on north-up image")
    state.north, state.west = 20, 10
    p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(p.x, .95, "movement updates X")
    close(p.y, .8, "movement updates Y")
    equal(state.writes, 0, "reading coordinates never writes a waypoint or samples distance")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.combat = true
    local sample = assert(PC.DungeonPosition:Locate())
    local reads = state.positionReads + state.instanceReads
    local p = assert(PC.DungeonPosition:GetPlayer("one", 101, sample))
    equal(state.positionReads + state.instanceReads, reads, "one update reuses one actual position sample")
    close(p.x, .5, "public coordinate remains readable during combat")
    equal(sample.world.z, 0, "a legitimate zero Z value is not treated as absent")
    equal(state.writes, 0, "combat position display changes no gameplay state")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.mapID, state.subzone = 9999, "Stairs"
    local location = assert(PC.DungeonPosition:Locate())
    equal(location.dungeonID, "one", "instance known even with overlapping floors")
    equal(location.floorID, nil, "multi-floor room and overlapping XY do not guess an active floor")
    equal(PC.DungeonPosition:GetPlayer("one", 101, location), nil, "manually displayed floor is not proof of actual floor")
    state.subzone, state.locale = "Obere Halle", "deDE"
    PC.DungeonPosition.locale = nil
    location = assert(PC.DungeonPosition:Locate())
    equal(location.floorID, 102, "exact localized single-floor room resolves floor")
    equal(location.floorEvidence, "subzone", "room evidence is retained")
    equal(PC.DungeonPosition:GetPlayer("one", 101, location), nil, "player is hidden when browsing another floor")
    local p = assert(PC.DungeonPosition:GetPlayer("one", 102, location))
    close(p.y, .9, "room floor uses its own image rectangle")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.mapID, state.north = 9999, 10
    local p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    equal(p.floorEvidence, "world-bounds", "only uniquely containing floor can resolve unregistered map")
    close(p.y, .9, "unique-floor projection")
    state.instanceID, state.worldInstanceID, state.north, state.west = 9003, 9003, 250, 250
    local location = assert(PC.DungeonPosition:Locate())
    equal(location.dungeonID, "wing-b", "same-instance wings resolve from unique matching geometry")
    equal(PC.DungeonPosition:GetPlayer("wing-a", 201, location), nil, "selected wing cannot replace actual wing evidence")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.instanceID, state.worldInstanceID, state.mapID, state.north, state.west = 9002, 9002, 9999, 25, 50
    local p = assert(PC.DungeonPosition:GetPlayer("rotated", 1000001))
    close(p.x, .25, "synthetic floor uses static affine north coefficient")
    close(p.y, .75, "synthetic floor uses static affine west coefficient")
    close(p.angle, -math.pi / 2, "north-facing player rotates with the original rotated map")
    equal(PC.DungeonPosition:GetNativePlacement(1000001), nil, "synthetic ID never passed off as a native map")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.noWorld, state.mapPosition = true, {.25, .75}
    local p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(p.x, .25, "normal public map position fallback X")
    close(p.y, .75, "normal public map position fallback Y")
    equal(p.source, "C_Map.GetPlayerMapPosition", "map position source remains explicit")
    state.nativeTransform = function(x, y) return 100 - x * 100, 200 - y * 200 end
    p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(p.x, .75, "native rotated coordinates reproject into the actual drawn map")
    close(p.y, .25, "native rotated coordinates do not become raw image coordinates")
    equal(PC.DungeonPosition:GetNativePlacement(101), nil, "rotated native map cannot be stretched onto a mismatched image")
    scenarios = scenarios + 1
end

do
    local PC, state, events = setup()
    local placement = assert(PC.DungeonPosition:GetNativePlacement(101))
    close(placement.x, 0, "matching native map origin X")
    close(placement.y, 0, "matching native map origin Y")
    close(placement.width, 1, "matching native map width")
    close(placement.height, 1, "matching native map height")
    equal(state.cornerReads, 3, "three public static corners establish alignment")
    equal(PC.DungeonPosition:GetNativePlacement(101), placement, "static geometry uses cache")
    equal(state.cornerReads, 3, "cached geometry performs no repeated client queries")
    state.nativeBounds[101] = {-50, -100, 150, 300}
    events.PLAYER_ENTERING_WORLD()
    placement = assert(PC.DungeonPosition:GetNativePlacement(101))
    close(placement.x, -.5, "native crop has correct normalized X offset")
    close(placement.y, -.5, "native crop has correct normalized Y offset")
    close(placement.width, 2, "native crop must be scaled, not blindly SetAllPoints")
    close(placement.height, 2, "native crop height")
    equal(state.positionReads, 0, "static alignment never asks for live positions")
    scenarios = scenarios + 1
end

do
    local PC, state, events = setup()
    state.noGeometry = true
    equal(PC.DungeonPosition:GetNativePlacement(101), nil, "missing static data does not invent alignment")
    local reads = state.cornerReads
    equal(PC.DungeonPosition:GetNativePlacement(101), nil, "missing capability result cached")
    equal(state.cornerReads, reads, "negative capability does not poll on every frame")
    state.noGeometry = false; events.PLAYER_MAP_CHANGED()
    check(PC.DungeonPosition:GetNativePlacement(101), "native map change retries previously unavailable geometry")
    state.geometryWorldID = 42; events.NEW_WMO_CHUNK()
    equal(PC.DungeonPosition:GetNativePlacement(101), nil, "static geometry must belong to the source instance coordinate space")
    equal(PC.DungeonPosition:ProjectMapPoint(101, 101, .5, .5), nil, "wrong-world static map point rejected")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.worldInstanceID = 1
    equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "outdoor coordinates are never drawn inside an instance")
    state.worldInstanceID, state.north = 9001, SECRET
    equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "secret world coordinate rejected before arithmetic")
    state.north, state.z = 50, SECRET
    equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "partly restricted world record is not used")
    state.noWorld, state.secretMapPosition = true, true
    equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "secret map vector never inspected")
    state.secretGeometry = true
    equal(PC.DungeonPosition:GetNativePlacement(101), nil, "secret static geometry is not compared or projected")
    state.instanceID = SECRET
    equal(PC.DungeonPosition:Locate(), nil, "secret actual instance ID is never indexed")
    equal(state.writes, 0, "nil/secret positions never trigger hidden-position recovery")
    scenarios = scenarios + 1
end

do
    for _, key in ipairs({"enabled", "enableDungeons"}) do
        local PC, state = setup({[key] = false})
        equal(PC.DungeonPosition:Locate(), nil, "disabled controller has no location")
        equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "disabled controller has no player")
        equal(PC.DungeonPosition:GetNativePlacement(101), nil, "disabled static geometry skipped")
        equal(PC.DungeonPosition:ProjectMapPoint(101, 101, .5, .5), nil, "disabled static point lookup skipped")
        equal(state.queries, 0, "master/module off causes no client reads")
    end
    local PC, state = setup({showDungeonPlayer = false})
    equal(PC.DungeonPosition:Locate(), nil, "player display off skips current context")
    equal(PC.DungeonPosition:GetPlayer("one", 101), nil, "player display off skips current point")
    equal(state.queries, 0, "player display off does not read actual unit state")
    check(PC.DungeonPosition:GetNativePlacement(101), "static boss-map alignment remains available with own player off")
    equal(state.positionReads + state.instanceReads, 0, "static alignment is independent from player tracking")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.facing = math.pi / 2
    local p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(p.angle, math.pi / 2, "west faces left on north-up image")
    state.facing = math.pi
    p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    close(math.abs(p.angle), math.pi, "south faces down")
    state.facing = SECRET
    p = assert(PC.DungeonPosition:GetPlayer("one", 101))
    equal(p.facing, nil, "restricted facing does not remove a separately public position")
    equal(p.angle, nil, "no invented heading from secret facing")
    equal(PC.DungeonPosition:GetFacingAngle(101, SECRET, 1002, 668), nil, "pure heading math rejects secret arguments")
    equal(PC.DungeonPosition:GetFacingAngle(101, 0, SECRET, 668), nil, "secret canvas size is never tested for truthiness or used in arithmetic")
    equal(PC.DungeonPosition:GetFacingAngle(101, 0, 0, 668), nil, "zero-size canvas has no direction")
    equal(PC.DungeonPosition:GetPlayer(SECRET, 101), nil, "secret caller dungeon ID is not indexed")
    equal(PC.DungeonPosition:GetPlayer("one", SECRET), nil, "secret caller floor ID is not compared")
    scenarios = scenarios + 1
end

do
    local PC, state = setup()
    state.instanceType = "none"
    equal(PC.DungeonPosition:Locate(), nil, "outdoor map never becomes a dungeon location")
    equal(state.positionReads, 0, "outdoor state does not read dungeon world coordinates")
    state.instanceType, state.instanceID, state.worldInstanceID = "raid", 999999, 999999
    local location = assert(PC.DungeonPosition:Locate())
    equal(location.instanceID, 999999, "unknown real instance identity can be reported honestly")
    equal(location.dungeonID, nil, "unknown instance receives no invented catalog match")
    equal(PC.DungeonPosition:GetPlayer("one", 101, location), nil, "unknown instance cannot draw a selected dungeon position")
    scenarios = scenarios + 1
end

do
    local PC = setup(nil, true)
    local floors, affine, rooms = 0, 0, 0
    for floorID, floor in pairs(PC.DungeonData.floors) do
        floors = floors + 1
        check(type(floor.world) == "table" and #floor.world == 4, "every imported floor retains its static world rectangle")
        if floor.affine then affine = affine + 1; equal(#floor.affine, 6, "complete affine projection") end
        local north, west
        if not floor.affine then
            north, west = (floor.world[1] + floor.world[3]) / 2, (floor.world[2] + floor.world[4]) / 2
            local x, y = PC.DungeonPosition:Project(floorID, north, west)
            close(x, .5, "real rectangle centre X")
            close(y, .5, "real rectangle centre Y")
        end
        check(PC.DungeonPosition:Projection(floorID) ~= nil, "every real floor has a valid projection")
    end
    for _, dungeon in ipairs(PC.DungeonData.dungeons) do
        local owned = {}; for _, floorID in ipairs(dungeon.floorIDs) do owned[floorID] = true end
        for _, room in ipairs(dungeon.rooms) do
            rooms = rooms + 1
            check(type(room.names.enUS) == "string", "native room fact retains source name")
            for _, floorID in ipairs(room.floorIDs) do check(owned[floorID], "room references only its own dungeon floors") end
        end
    end
    equal(floors, 88, "all real floors imported")
    equal(affine, 17, "rotated floor projections retained")
    equal(rooms, 216, "all usable localized room facts retained")
    scenarios = scenarios + 1
end

do
    local PC,state=setup()
    state.noWorld,state.mapID=true,nil
    local current={north=10,west=20,z=15,instanceID=9001,error=.1,time=1,source="navigation-markers"}
    local reads=0
    PC.DungeonLocator={GetFix=function(_,instanceID)
        reads=reads+1;equal(instanceID,9001,"derived locator requested for actual current instance")
        return current
    end}
    local sample=assert(PC.DungeonPosition:Locate())
    equal(sample.floorID,101,"derived coordinates still need a uniquely containing real floor")
    equal(sample.floorEvidence,"world-bounds","calculation does not turn displayed floor into evidence")
    equal(sample.world.source,"navigation-markers","derived world sample keeps its provenance")
    local player=assert(PC.DungeonPosition:GetPlayer("one",101,sample))
    equal(player.source,"navigation-markers","player marker identifies a calculated source")
    close(player.x,.9,"derived world west transforms through the normal artwork projection")
    close(player.y,.9,"derived world north transforms through the normal artwork projection")
    equal(reads,1,"one derived sample is reused without a second locator read")
    current=nil
    equal(PC.DungeonPosition:GetPlayer("one",101),nil,"expired or unavailable GPS fix never keeps a stale marker")
    current={north=SECRET,west=20,z=15,instanceID=9001,error=.1,time=1}
    equal(PC.DungeonPosition:GetPlayer("one",101),nil,"secret derived fields are refused before projection")
    current={north=10,west=20,z=15,instanceID=9002,error=.1,time=1}
    equal(PC.DungeonPosition:GetPlayer("one",101),nil,"another instance's derived fix is rejected")
    state.noWorld,state.mapID=false,101
    local before=reads
    player=assert(PC.DungeonPosition:GetPlayer("one",101))
    equal(player.source,"UnitPosition","ordinary direct public coordinates take priority over calculated data")
    equal(reads,before,"available direct position does not request a GPS fix")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.noWorld,state.mapID,state.mapPosition=true,9999,{.9,.9}
    state.nativeBounds[9999]={0,0,100,200}
    local sample=PC.DungeonPosition:Locate()
    equal(sample.floorID,101,"new current map identity resolves through its own instance")
    equal(sample.world.source,"C_Map.GetPlayerMapPosition")
    state.geometryWorldID=1
    equal(PC.DungeonPosition:Locate().world,nil,"a portal on an outside map never supplies a player's position")
    state.geometryWorldID=nil;state.mapPosition={0,0}
    equal(PC.DungeonPosition:Locate().world,nil,"zero placeholder is not a position")
    scenarios=scenarios+1
end

print(string.format("DungeonPosition: %d scenarios, %d assertions passed", scenarios, assertions))
