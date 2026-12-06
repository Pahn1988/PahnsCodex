-- Run with a Lua interpreter from the project root. No WoW client required.
local modulePath = "PahnsCodex/Quests/Quests.lua"
local tests, assertions = 0, 0
local SECRET = {}

local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end

local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(initialNativeSelection, initialSettings)
    local state = { combat = false, inside = false, playerMap = 37, waypointCalls = 0, trackCalls = 0,
        questReads = 0, positionReads = 0, instanceReads = 0, combatReads = 0, selected = initialNativeSelection or 0 }
    local rows = {
        { title = "Elwynn", isHeader = true, isHidden = false },
        { title = "A tracked quest", questID = 100, level = 10, isHeader = false, isHidden = false },
        { title = "An untracked quest", questID = 101, level = 12, isHeader = false, isHidden = false },
        { title = "A hidden quest", questID = 102, level = 12, isHeader = false, isHidden = true },
        { title = "Secret ID", questID = SECRET, level = 12, isHeader = false, isHidden = false },
    }
    local watched = { [100] = 0 }
    local events, callbacks, timers = {}, {}, {}
    GetLocale = function() return "enUS" end
    UnitGUID, UnitName = nil, nil
    UnitLevel, UnitClass, UnitRace, GetQuestGreenRange = nil, nil, nil, nil
    hooksecurefunc, QuestLogTitleButton_OnClick, QuestMapLogTitleButton_OnClick = nil, nil, nil
    IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown, IsModifiedClick = nil, nil, nil, nil
    GetQuestLogSelection, GetQuestIDFromLogIndex = nil, nil
    IsInInstance = function() state.instanceReads = state.instanceReads + 1; return state.inside, state.inside and "party" or "none" end
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    OpenWorldMap, OpenQuestLog, QuestMapFrame_OpenToQuestDetails, EventRegistry = nil, nil, nil, nil
    C_Map = { GetBestMapForUnit = function() state.positionReads = state.positionReads + 1; return state.playerMap end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() state.questReads = state.questReads + 1; return #rows, 2 end,
        GetInfo = function(index) state.questReads = state.questReads + 1; return rows[index] end,
        IsComplete = function(id) state.questReads = state.questReads + 1; return id == 101 end,
        GetQuestWatchType = function(id) state.questReads = state.questReads + 1; return watched[id] end,
        GetQuestObjectives = function(id)
            state.questReads = state.questReads + 1
            return { { text = "Public objective" }, { text = SECRET }, SECRET }
        end,
        AddQuestWatch = function(id)
            state.trackCalls = state.trackCalls + 1
            watched[id] = 0
            return true
        end,
        RemoveQuestWatch = function(id) watched[id] = nil end,
        GetNextWaypoint = function(id)
            state.waypointCalls = state.waypointCalls + 1
            return 37, id == 100 and 0.25 or 0.75, 0.5
        end,
    }
    C_SuperTrack = {
        SetSuperTrackedQuestID = function(id) state.selected = id end,
        GetSuperTrackedQuestID = function() return state.selected end,
    }
    local PC = { Util = {}, db = initialSettings or {questCurrentZoneOnly=false}, char = {} }
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value)
        return value ~= SECRET and type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
    end
    function PC:RegisterModule(_, module) self.module = module end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(topic, callback) callbacks[topic] = callback end
    function PC:Fire(topic, ...) if callbacks[topic] then callbacks[topic](...) end end
    function PC:IsCombat() state.combatReads = state.combatReads + 1; return state.combat end
    function PC:ReportError(context, message) error(context .. ": " .. message) end
    assert(loadfile(modulePath))("PahnsCodex", PC)
    -- Module load itself must not query current game state.
    equal(state.waypointCalls, 0, "no map reads at load")
    PC.module:Initialize()
    return PC, state, rows, watched, events, timers
end

do
    local PC = setup()
    local list = PC.Quests:List()
    equal(#list, 2, "only public visible quests included")
    equal(list[1].id, 100, "questlog order preserved")
    equal(list[2].id, 101, "second quest included")
    check(list[1].isWatched, "watch type zero still means tracked")
    check(list[2].isComplete, "completion copied")
    equal(#list[1].objectives, 1, "secret objective omitted")
    equal(list[1].objectives[1], "Public objective", "public objective copied")
    equal(PC.Quests:GetSummary(), "2 quests · 1 tracked", "summary")
    tests = tests + 1
end

do
    local PC, state = setup()
    local pins = PC.Quests:GetEntries(37)
    equal(#pins, 2, "all accepted current-zone quests shown by default")
    equal(pins[1].questID, 100, "tracked accepted quest pinned")
    equal(pins[2].questID, 101, "unwatched accepted quest also pinned")
    check(pins[2].isComplete, "ready-to-turn-in state preserved")
    equal(pins[1].x, 0.25, "explicit public coordinate retained")
    check(PC.Quests:Navigate(101), "native navigation succeeds")
    equal(state.selected, 101, "native supertrack receives chosen quest ID")
    equal(PC.Quests:GetActive().id, 101, "active quest is explicit user choice")
    pins = PC.Quests:GetEntries(37)
    equal(#pins, 2, "explicit selection keeps other accepted quests visible")
    check(pins[2].isSelected, "explicit quest pin carries highlight flag")
    state.selected = 0
    PC.Quests:Refresh()
    equal(PC.Quests:GetActive().id, 101, "unrelated native target changes do not silently select a different local quest")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events = setup()
    C_QuestLog.GetNextWaypoint = function()
        state.waypointCalls = state.waypointCalls + 1
        return 47, 0.25, 0.5
    end
    PC.db.questCurrentZoneOnly=true
    equal(#PC.Quests:GetEntries(47), 0, "enabled current-zone filter hides other-zone quest pins")
    equal(state.waypointCalls, 0, "wrong displayed zone does not query quest destinations")
    equal(#PC.Quests:GetEntries(13), 0, "continent map also has no inherited quest pins")
    state.playerMap = 47
    events.ZONE_CHANGED_NEW_AREA()
    equal(#PC.Quests:GetEntries(47), 2, "accepted pins become visible after player actually enters destination zone")
    state.playerMap = 37
    PC.db.questCurrentZoneOnly = false
    equal(#PC.Quests:GetEntries(47), 2, "explicit current-zone opt-out can show accepted quests elsewhere")
    PC.db.questCurrentZoneOnly = true
    state.playerMap = SECRET
    equal(#PC.Quests:GetEntries(47), 0, "secret player map is not compared")
    state.playerMap = nil
    equal(#PC.Quests:GetEntries(47), 0, "unknown actual map never falls back to displayed map")
    tests = tests + 1
end

do
    local PC, state = setup(100)
    PC.db.questDisplayMode = "selected"
    equal(PC.Quests:GetActive(), nil, "native startup supertracking is not an explicit PahnsCodex selection")
    equal(#PC.Quests:GetEntries(37), 0, "selected-only mode starts uncluttered")
    equal(state.waypointCalls, 0, "selected-only mode does not query unselected quest destinations")
    check(PC.Quests:Select(101), "intentional row selection succeeds")
    equal(state.selected, 100, "row selection itself leaves native arrow alone")
    local pins = PC.Quests:GetEntries(37)
    equal(#pins, 1, "only explicitly selected quest shown")
    equal(pins[1].questID, 101, "selected pin has correct quest")
    check(pins[1].isSelected, "selected pin is highlighted")
    check(PC.Quests:ClearSelection(), "selection can be cleared")
    equal(#PC.Quests:GetEntries(37), 0, "clearing returns to uncluttered map")
    equal(state.selected, 100, "clearing local selection preserves native target")
    tests = tests + 1
end

do
    local PC = setup()
    PC.db.questDisplayMode = "watched"
    equal(#PC.Quests:GetEntries(37), 1, "optional watched mode excludes untracked accepted quest")
    check(PC.Quests:Select(101), "untracked quest can be explicitly selected")
    equal(#PC.Quests:GetEntries(37), 1, "watched mode does not admit an untracked selection")
    check(PC.Quests:Untrack(101), "untracking is separate from selection")
    equal(PC.Quests:GetActive().id, 101, "untracking does not discard intentional selection")
    PC.Quests:ClearSelection()
    equal(#PC.Quests:GetEntries(37), 1, "clearing selection restores watched-only pins")
    tests = tests + 1
end

do
    local PC, state = setup()
    C_QuestLog.GetNextWaypoint = function(id)
        state.waypointCalls = state.waypointCalls + 1
        return 47, id == 100 and 0.25 or 0.75, 0.5
    end
    PC.db.questCurrentZoneOnly=true
    equal(#PC.Quests:GetEntries(47), 0, "cross-zone passive pins stay hidden")
    PC.Quests:Select(101)
    equal(#PC.Quests:GetEntries(47),0,"selection does not bypass the current-zone filter")
    PC.db.questCurrentZoneOnly=false;PC.db.questDisplayMode="selected"
    local pins = PC.Quests:GetEntries(47)
    equal(#pins, 1, "zone opt-out permits deliberate remote selection")
    equal(pins[1].questID, 101, "selection-only mode does not leak other quests")
    check(pins[1].isSelected, "cross-zone selected quest marked")
    equal(state.selected, 0, "viewing selection does not start native navigation")
    PC.Quests:ClearSelection()
    equal(#PC.Quests:GetEntries(47), 0, "cross-zone exception ends on clear")
    tests = tests + 1
end

do
    local PC, state = setup()
    local openedMap, pingedQuest, detailsQuest
    OpenWorldMap = function(mapID) openedMap = mapID end
    EventRegistry = { TriggerEvent = function(_, topic, questID)
        if topic == "MapCanvas.PingQuestID" then pingedQuest = questID end
    end }
    check(PC.Quests:ShowOnMap(101), "explicit public destination can open native map")
    equal(openedMap, 37, "opens public destination map")
    equal(pingedQuest, nil, "addon map requests do not invoke native Lua quest callbacks")
    equal(state.selected, 0, "showing map does not start native arrow")
    C_QuestLog.GetNextWaypoint = nil
    QuestMapFrame_OpenToQuestDetails = function() error("must not write native focused quest") end
    PC.UI={ShowQuestDetails=function(_,questID) detailsQuest=questID;return true end}
    check(PC.Quests:ShowOnMap(100), "existing own quest view handles missing coordinates")
    equal(detailsQuest, 100, "own view receives explicit quest ID")
    equal(PC.Quests:GetActive().id, 100, "map action records explicit selection")
    tests = tests + 1
end

do
    local PC, state = setup()
    state.inside = true
    equal(#PC.Quests:GetEntries(37), 0, "no own quest coordinates in instances")
    equal(state.waypointCalls, 0, "coordinate API never called in instance")
    check(PC.Quests:Navigate(100), "native selection remains available in instances")
    equal(state.selected, 100, "native selection left to game")
    tests = tests + 1
end

do
    local PC, state = setup()
    C_QuestLog.GetNextWaypoint = nil
    equal(#PC.Quests:GetEntries(37), 0, "no invented coordinate fallback")
    check(PC.Quests:Navigate(101), "native selection works without readable coordinate API")
    equal(state.selected, 101, "correct native target")
    C_QuestLog.GetNextWaypoint = function() return 37, SECRET, 0.5 end
    equal(#PC.Quests:GetEntries(37), 0, "secret coordinate not interpreted")
    C_QuestLog.GetNextWaypoint = function() return 37, 2, 0.5 end
    equal(#PC.Quests:GetEntries(37), 0, "invalid normalized coordinate rejected")
    tests = tests + 1
end

do
    local PC, state = setup()
    state.combat = true
    local ok, reason = PC.Quests:Track(101)
    check(not ok and type(reason) == "string", "combat returns readable failure")
    equal(state.trackCalls, 0, "no watch mutation in combat")
    check(not PC.Quests:Navigate(101), "no supertrack mutation in combat")
    equal(state.selected, 0, "native target unchanged")
    equal(#PC.Quests:GetEntries(37), 0, "no coordinate reads in combat")
    equal(state.waypointCalls, 0, "coordinate API not called in combat")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup()
    check(not PC.Quests:Track(SECRET), "secret quest ID rejected")
    check(not PC.Quests:Navigate(999), "quest outside log rejected")
    equal(state.trackCalls, 0, "invalid quest never sent to native API")
    check(PC.Quests:Track(101), "tracking valid quest")
    check(watched[101] ~= nil, "native quest watch updated")
    check(PC.Quests:Untrack(101), "untracking supports nil-returning native API")
    check(watched[101] == nil, "native quest watch removed")
    events.QUEST_LOG_UPDATE()
    events.QUEST_LOG_UPDATE()
    equal(#timers, 1, "event burst schedules one refresh")
    table.remove(rows, 3)
    timers[1]()
    equal(PC.Quests:Get(101), nil, "removed quest is no longer in cached log")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup()
    state.combat = true
    events.QUEST_LOG_UPDATE()
    equal(#timers, 0, "refresh deferred during combat")
    state.combat = false
    events.PLAYER_REGEN_ENABLED()
    equal(#timers, 1, "deferred refresh scheduled after combat")
    timers[1]()
    equal(#PC.Quests:List(), 2, "deferred refresh completed")
    tests = tests + 1
end

local function addCatalog(PC)
    PC.Data = { Quests = {
        [100] = {
            coverage = "observed", source = "test fixture",
            starts = { { mapID = 37, x = .9, y = .9, npcID = 9 } },
            ends = { { mapID = 47, x = .8, y = .8, npcID = 77, label = "Quest receiver" } },
            objectives = {
                { type = "monster", id = 1, label = "Wolf", points = { { mapID = 37, x = .1, y = .1 } } },
                { type = "monster", id = 2, label = "Boar", points = {
                    { mapID = 37, x = .2, y = .2 }, { mapID = 47, x = .3, y = .3 },
                } },
                { type = "item", id = 3, label = "Pelt", points = { { mapID = 37, x = .4, y = .4 } } },
            },
        },
        [999] = {
            objectives = { { type = "monster", id = 4, label = "Unaccepted quest target",
                points = { { mapID = 37, x = .5, y = .5 } } } },
        },
    } }
    C_QuestLog.GetNextWaypoint = nil
    C_QuestLog.GetQuestObjectives = function(id)
        if id == 100 then
            return {
                { type = "monster", text = "Wolf slain: 1/1", finished = true },
                { type = "monster", text = "Boar slain: 0/1", finished = false },
                { type = "item", text = "Pelt: 0/3", finished = false },
            }
        end
        return {}
    end
    PC.Quests:Refresh()
end

do
    local PC, state = setup()
    addCatalog(PC)
    PC.db.questDisplayMode = "selected"
    PC.db.questCurrentZoneOnly=true
    PC.Quests:Select(100)
    local pins = PC.Quests:GetEntries(37)
    equal(#pins, 2, "static catalog supplies several unfinished objective pins without native waypoints")
    equal(pins[1].objectiveID, 2, "completed wolf objective removed by unique native name match")
    equal(pins[2].objectiveID, 3, "unfinished item objective retained")
    equal(pins[1].catalogCoverage, "observed", "source confidence retained")
    equal(#PC.Quests:GetEntries(47),0,"selected static objective respects the current-zone filter")
    PC.db.questCurrentZoneOnly=false
    equal(#PC.Quests:GetEntries(47), 1, "zone opt-out shows the selected static objective")
    equal(state.waypointCalls, 0, "static catalog needs no native waypoint calls")
    equal(#PC.Quests:GetDestinations(999), 0, "unaccepted catalog quest never becomes active")
    tests = tests + 1
end

do
    local PC = setup()
    addCatalog(PC)
    C_QuestLog.IsComplete = function(id) return id == 100 end
    PC.Quests:Refresh()
    PC.Quests:Select(100)
    equal(#PC.Quests:GetEntries(37), 0, "completed quest no longer shows old objective routes")
    local pins = PC.Quests:GetEntries(47)
    equal(#pins, 1, "ready quest shows recorded hand-in NPC")
    equal(pins[1].stage, "turnin", "hand-in phase marked")
    equal(pins[1].npcID, 77, "actual hand-in NPC retained")
    equal(pins[1].details[1], "Turn in quest", "hand-in action clearly labelled")
    tests = tests + 1
end

do
    local PC = setup()
    addCatalog(PC)
    PC.Data.Quests[100].objectives = {
        { type = "monster", id = 1, points = { { mapID = 37, x = .1, y = .1 } } },
        { type = "monster", id = 2, points = { { mapID = 37, x = .2, y = .2 } } },
    }
    C_QuestLog.GetQuestObjectives = function()
        return {
            { type = "monster", text = "Localized name A", finished = true },
            { type = "monster", text = "Localized name B", finished = false },
        }
    end
    PC.Quests:Refresh()
    equal(#PC.Quests:GetDestinations(100), 2, "ambiguous grouped source order never hides wrong objective")
    PC.Data.Quests[100].objectives[1].index = 1
    PC.Data.Quests[100].objectives[1].indexVerified = true
    PC.Quests:Refresh()
    local destinations = PC.Quests:GetDestinations(100)
    equal(#destinations, 1, "documented native objective index can hide completed source")
    equal(destinations[1].objectiveID, 2, "only unfinished source retained")
    tests = tests + 1
end

do
    local PC, state = setup()
    addCatalog(PC)
    state.inside = true
    PC.Quests:Select(100)
    equal(#PC.Quests:GetEntries(37), 2, "recorded static points remain visible inside instance")
    equal(state.waypointCalls, 0, "instance never queries native quest coordinates")
    local openedMap
    OpenWorldMap = function(mapID) openedMap = mapID end
    check(PC.Quests:ShowOnMap(100), "static quest source opens native map even without public next waypoint")
    equal(openedMap, 37, "static source map selected")
    tests = tests + 1
end

do
    local PC, state = setup()
    addCatalog(PC)
    local active, cleared, chosen = nil, 0, nil
    PC.GetPlayerPosition = function() return 37, .39, .39 end
    PC.Waypoints = {
        NavigatePoint = function(_, mapID, x, y, label, metadata)
            active = { mapID = mapID, x = x, y = y, label = label }
            for key, value in pairs(metadata) do active[key] = value end
            chosen = active
            return true
        end,
        GetActive = function() return active end,
        ClearActive = function() cleared = cleared + 1; active = nil; return true end,
    }
    check(PC.Quests:Navigate(100), "static quest navigation works independently of readable native waypoints")
    equal(chosen.objectiveID, 3, "default navigation chooses nearby actual point in current map")
    equal(chosen.kind, "quest", "transient target identifies quest ownership")
    check(type(chosen.destinationID) == "string", "transient target carries source identity")
    equal(state.selected, 0, "static target does not require native quest supertracking")
    local supplied = PC.Quests:GetDestinations(100)[1]
    check(PC.Quests:Navigate(100, supplied), "clicked point overrides default nearest point")
    equal(chosen.objectiveID, 2, "clicked actual objective used")
    C_QuestLog.GetQuestObjectives = function()
        return {
            { type = "monster", text = "Wolf slain: 1/1", finished = true },
            { type = "monster", text = "Boar slain: 1/1", finished = true },
            { type = "item", text = "Pelt: 0/3", finished = false },
        }
    end
    PC.Quests:Refresh()
    equal(cleared, 1, "completed objective stops its owned stale transient arrow")
    equal(active, nil, "no automatic jump to next target")
    check(not PC.Quests:Navigate(100, supplied), "stale completed target cannot be reactivated")
    active = { kind = "custom", mapID = 37, x = .8, y = .8 }
    PC.Quests:Refresh()
    equal(cleared, 1, "unrelated custom target survives quest refresh")
    tests = tests + 1
end

do
    local PC = setup()
    addCatalog(PC)
    PC.Data.Quests[100].objectives = {
        { type = "item", id = 3, label = "Pelt", points = { { mapID = 37, x = .4, y = .4 } } },
    }
    C_QuestLog.GetQuestObjectives = function()
        return { { type = "item", text = "Pelt: 3/3", finished = false, numFulfilled = 3, numRequired = 3 } }
    end
    PC.Quests:Refresh()
    equal(#PC.Quests:GetDestinations(100), 1, "explicit native unfinished flag overrides equal counters")
    C_QuestLog.GetQuestObjectives = function()
        return { { type = "item", text = "Pelt: 3/3", numFulfilled = 3, numRequired = 3 } }
    end
    PC.Quests:Refresh()
    equal(#PC.Quests:GetDestinations(100), 0, "public counters can establish completion when finished flag absent")
    tests = tests + 1
end

do
    local PC = setup()
    addCatalog(PC)
    PC.Data.Quests[100].objectives = {
        { type = "event", index = 1, indexVerified = true,
            points = { { mapID = 37, x = .1, y = .1, approximate = true } } },
        { type = "event", index = 2, indexVerified = true,
            points = { { mapID = 37, x = .2, y = .2, approximate = true } } },
    }
    C_QuestLog.GetQuestObjectives = function()
        return {
            { type = "monster", text = "Localized source A", finished = true },
            { type = "item", text = "Localized source B", finished = false },
        }
    end
    PC.Quests:Refresh()
    local destinations = PC.Quests:GetDestinations(100)
    equal(#destinations, 1, "verified observed index works when source entity type is unknown")
    equal(destinations[1].objectiveIndex, 2, "unfinished native index preserved")
    check(destinations[1].isApproximate, "observed approximate area explicitly marked")
    equal(destinations[1].details[#destinations[1].details], "Approximate objective area", "approximate area not presented as exact entity location")
    tests = tests + 1
end

do
    local catalogFile = io.open("PahnsCodex/Data/Quests.lua", "r")
    if catalogFile then
        catalogFile:close()
        local PC, state, rows = setup()
        assert(loadfile("PahnsCodex/Quests/QuestPoints.lua"))("PahnsCodex", PC)
        assert(loadfile("PahnsCodex/Data/Quests.lua"))("PahnsCodex", PC)
        local count = 0
        local checkedPoints = {}
        local function checkPoint(point, kind)
            point=PC:GetQuestPoint(point)
            if checkedPoints[point] then return end
            checkedPoints[point] = true
            check(type(point.mapID) == "number" and point.x >= 0 and point.x <= 1
                and point.y >= 0 and point.y <= 1, "bundled " .. kind .. " point normalized")
        end
        for _, quest in pairs(PC.Data.Quests) do
            count = count + 1
            for _, point in ipairs(quest.starts or {}) do
                checkPoint(point, "start")
            end
            for _, point in ipairs(quest.ends or {}) do
                checkPoint(point, "hand-in")
            end
            for _, objective in ipairs(quest.objectives or {}) do
                for _, point in ipairs(objective.points or {}) do
                    checkPoint(point, "objective")
                end
            end
        end
        equal(count, PC.Data.QuestCatalog.questCount, "bundled catalog count matches provenance")
        local source = PC.Data.Quests[788]
        check(source and #source.objectives > 0 and #source.ends == 0, "quest metadata remains while uncertain hand-in coordinates are excluded")
        rows[2].questID, rows[2].title = 788, "Localized accepted quest"
        C_QuestLog.GetNextWaypoint = nil
        C_QuestLog.IsComplete = function() return false end
        C_QuestLog.GetQuestObjectives = function()
            return { { type = "monster", text = "Mottled Boar slain: 0/10", finished = false } }
        end
        state.playerMap = 37
        PC.Quests:Refresh()
        PC.Quests:Select(788)
        local pins = PC.Quests:GetEntries(state.playerMap)
        equal(#pins,0,"unconfirmed source positions are absent when the native waypoint is unavailable")
        C_QuestLog.IsComplete = function(id) return id == 788 end
        PC.Quests:Refresh()
        local destinations = PC.Quests:GetDestinations(788)
        equal(#destinations,0,"unconfirmed hand-in coordinates are not invented")
        tests = tests + 1
    end
end

do
    local PC = setup()
    addCatalog(PC)
    PC.Data.Quests[100].objectives = {
        { type = "monster", id = 1, label = "English target A", count = 3,
            points = { { mapID = 37, x = .1, y = .1 } } },
        { type = "monster", id = 2, label = "English target B", count = 5,
            points = { { mapID = 37, x = .2, y = .2 } } },
    }
    C_QuestLog.GetQuestObjectives = function()
        return {
            { type = "monster", text = "Deutsches Ziel B", finished = false, numFulfilled = 2, numRequired = 5 },
            { type = "monster", text = "Deutsches Ziel A", finished = true, numFulfilled = 3, numRequired = 3 },
        }
    end
    PC.Quests:Refresh()
    local destinations = PC.Quests:GetDestinations(100)
    equal(#destinations, 1, "unique type/count matches localized objectives without source-order assumption")
    equal(destinations[1].objectiveID, 2, "correct unfinished source survives reordered native objectives")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup()
    addCatalog(PC)
    GetLocale = function() return "deDE" end
    PC.Quests:InitializeNameCache()
    PC.Data.Quests[100].objectives = {
        { type = "monster", id = 1, label = "Timber Wolf", count = 3,
            points = { { mapID = 37, x = .1, y = .1, npcID = 1, label = "Timber Wolf" } } },
        { type = "monster", id = 2, label = "Young Boar", count = 3,
            points = { { mapID = 37, x = .2, y = .2, npcID = 2, label = "Young Boar" } } },
    }
    C_QuestLog.GetQuestObjectives = function()
        return {
            { type = "monster", text = "Waldwolf getötet: 3/3", finished = true, numRequired = 3 },
            { type = "monster", text = "Junger Eber getötet: 0/3", finished = false, numRequired = 3 },
        }
    end
    PC.Quests:Refresh()
    equal(#PC.Quests:GetDestinations(100), 2, "unencountered ambiguous translated source names retained conservatively")
    local guidCalls, nameCalls = 0, 0
    UnitGUID = function(unit) guidCalls = guidCalls + 1; return "Creature-0-1-0-1-1-00000001" end
    UnitName = function(unit) nameCalls = nameCalls + 1; return "Waldwolf", "ignored realm" end
    events.PLAYER_TARGET_CHANGED()
    check(#timers > 0, "new relevant visible NPC name schedules refresh")
    for _, callback in ipairs(timers) do callback() end
    local destinations = PC.Quests:GetDestinations(100)
    equal(#destinations, 1, "observed public localized NPC name identifies completed German objective")
    equal(destinations[1].objectiveID, 2, "unmatched unfinished German objective remains")
    equal(PC.char.questNPCNames.entries[1].name, "Waldwolf", "localized NPC name persisted locally")
    equal(PC.char.questNPCNames.entries[1].realm, nil, "no realm/player identity stored")
    state.combat = true
    local prior = guidCalls
    check(not PC.Quests:ObserveNPCName("target"), "no NPC capture during combat")
    equal(guidCalls, prior, "combat capture never calls UnitGUID")
    state.combat, state.inside = false, true
    check(not PC.Quests:ObserveNPCName("target"), "no NPC capture in instances")
    equal(guidCalls, prior, "instance capture never calls UnitGUID")
    state.inside = false
    UnitGUID = function() return SECRET end
    local beforeNames = nameCalls
    check(not PC.Quests:ObserveNPCName("target"), "secret GUID not parsed")
    equal(nameCalls, beforeNames, "secret GUID never leads to name read")
    UnitGUID = function() return "Player-1234-00000001" end
    check(not PC.Quests:ObserveNPCName("target"), "player GUID never captured")
    equal(nameCalls, beforeNames, "player names not queried")
    check(not PC.Quests:ObserveNPCName("nameplate1"), "no broad/nameplate scan entrypoint")
    tests = tests + 1
end

do
    local PC = setup()
    UnitName = function() return "Observed creature" end
    for id = 1, 600 do
        UnitGUID = function() return "Creature-0-1-0-1-" .. id .. "-00000001" end
        check(PC.Quests:ObserveNPCName("mouseover"), "new public NPC name observed")
    end
    local count = 0
    for _ in pairs(PC.char.questNPCNames.entries) do count = count + 1 end
    equal(count, 512, "localized observed-name cache is bounded")
    equal(PC.Quests:GetObservedName(1), nil, "oldest cached NPC removed")
    equal(PC.Quests:GetObservedName(600), "Observed creature", "most recent cached NPC kept")
    GetLocale = function() return "deDE" end
    PC.Quests:InitializeNameCache()
    equal(PC.Quests:GetObservedName(600), nil, "other-locale cache is not used for matching")
    tests = tests + 1
end

do
    local PC, state = setup()
    local hooks, installed = {}, 0
    local shift, control, alt, chatLink = false, false, false, false
    local selectedIndex = 3
    hooksecurefunc = function(name, callback) hooks[name] = callback; installed = installed + 1 end
    QuestLogTitleButton_OnClick = function() end
    QuestMapLogTitleButton_OnClick = function() end
    GetQuestLogSelection = function() return selectedIndex end
    GetQuestIDFromLogIndex = function(index) return index == 3 and 101 or nil end
    IsShiftKeyDown = function() return shift end
    IsControlKeyDown = function() return control end
    IsAltKeyDown = function() return alt end
    IsModifiedClick = function(kind) return chatLink end
    PC.Quests:InstallNativeQuestHooks()
    PC.Quests:InstallNativeQuestHooks()
    equal(installed, 2, "native click hooks attach once per explicit click function")
    hooks.QuestLogTitleButton_OnClick({ isHeader = false }, "LeftButton")
    equal(PC.Quests:GetActive().id, 101, "classic click uses native post-click log selection")
    equal(state.selected, 0, "native log selection does not start navigation")
    PC.Quests:ClearSelection()
    hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton")
    equal(PC.Quests:GetActive().id, 100, "modern click uses clicked quest ID")
    local function remainsBlank(callback, message)
        PC.Quests:ClearSelection()
        callback()
        equal(PC.Quests:GetActive(), nil, message)
    end
    remainsBlank(function() hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "RightButton") end,
        "right click/context menu does not select map quest")
    remainsBlank(function()
        shift = true; hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton"); shift = false
    end, "shift/watch shortcut does not select map quest")
    remainsBlank(function()
        control = true; hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton"); control = false
    end, "control shortcut does not select map quest")
    remainsBlank(function()
        alt = true; hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton"); alt = false
    end, "alt shortcut does not select map quest")
    remainsBlank(function()
        chatLink = true; hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton"); chatLink = false
    end, "chat linking does not select map quest")
    remainsBlank(function() hooks.QuestLogTitleButton_OnClick({ isHeader = true }, "LeftButton") end,
        "classic header click does not adopt previous quest")
    remainsBlank(function() hooks.QuestMapLogTitleButton_OnClick({ questID = SECRET }, "LeftButton") end,
        "secret clicked ID ignored")
    remainsBlank(function() hooks.QuestMapLogTitleButton_OnClick({ questID = 999 }, "LeftButton") end,
        "quest outside accepted log ignored")
    remainsBlank(function()
        selectedIndex = SECRET; hooks.QuestLogTitleButton_OnClick({}, "LeftButton"); selectedIndex = 3
    end, "secret native selection index ignored")
    PC.Quests:ClearSelection()
    state.combat = true
    hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton")
    equal(PC.Quests:GetActive(), nil, "combat click does not change own selection")
    state.combat = false
    check(hooks["C_QuestLog.SetSelectedQuest"] == nil and hooks.QuestMapFrame_ShowQuestDetails == nil,
        "no background selection/details hook installed")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup(100)
    local hooks, installed = {}, 0
    hooksecurefunc = function(name, callback) hooks[name] = callback; installed = installed + 1 end
    QuestMapLogTitleButton_OnClick = function() end
    events.ADDON_LOADED("ADDON_LOADED", "Blizzard_WorldMap")
    events.ADDON_LOADED("ADDON_LOADED", "OtherAddon")
    equal(installed, 1, "late-loaded native quest log gets one hook")
    events.SUPER_TRACKING_CHANGED()
    for _, callback in ipairs(timers) do callback() end
    equal(PC.Quests:GetActive(), nil, "background native tracking refresh does not adopt a quest")
    hooks.QuestMapLogTitleButton_OnClick({ questID = 101 }, "LeftButton")
    equal(PC.Quests:GetActive().id, 101, "late-loaded user click selects chosen quest")
    local reloaded = setup(100)
    equal(reloaded.Quests:GetActive(), nil, "reload starts without an implicit explicit selection")
    tests = tests + 1
end

do
    for _, settings in ipairs({ { enableQuests = false }, { enabled = false } }) do
        local PC, state, rows, watched, events, timers = setup(100, settings)
        local hookCalls, unitCalls = 0, 0
        hooksecurefunc = function() hookCalls = hookCalls + 1 end
        QuestMapLogTitleButton_OnClick = function() end
        UnitGUID = function() unitCalls = unitCalls + 1; return "Creature-0-1-0-1-1-00000001" end
        UnitName = function() unitCalls = unitCalls + 1; return "Visible creature" end
        PC.GetPlayerPosition = function() error("disabled feature read player coordinates") end
        equal(#PC.Quests:List(), 0, "disabled startup returns no accepted quest list")
        equal(PC.Quests:Get(100), nil, "disabled lookup does not expose cached gameplay state")
        equal(#PC.Quests:GetEntries(37), 0, "disabled startup produces no map pins")
        equal(#PC.Quests:GetDestinations(100), 0, "disabled startup reads no destinations")
        equal(PC.Quests:ChooseDestination(100), nil, "disabled choice never queries current position")
        equal(PC.Quests:GetPublicWaypoint(100), nil, "disabled public waypoint read skipped")
        check(not PC.Quests:ReadWatched(100), "disabled watched read skipped")
        equal(#PC.Quests:ReadObjectives(100), 0, "disabled objective read skipped")
        check(not PC.Quests:Select(101), "disabled selection rejected")
        check(not PC.Quests:Navigate(101), "disabled navigation rejected")
        check(not PC.Quests:Track(101), "disabled tracking rejected")
        check(not PC.Quests:Untrack(100), "disabled untracking rejected")
        check(not PC.Quests:ClearSelection(), "disabled clear does not change stored choice")
        check(not PC.Quests:ShowOnMap(101), "disabled map opening rejected")
        check(not PC.Quests:ObserveNPCName("target"), "disabled observed-name capture skipped")
        PC.Quests:InitializeNameCache()
        PC.Quests:InstallNativeQuestHooks()
        PC.Quests:OnNativeQuestClick("modern", { questID = 101 }, "LeftButton")
        PC.Quests:OnNativeQuestClick("classic", {}, "LeftButton")
        PC.Quests:ReconcileNavigation()
        PC.Quests:Refresh()
        for event, callback in pairs(events) do callback(event, 100) end
        PC:Fire("SETTINGS_CHANGED", "showQuestPins", true)
        for _, callback in ipairs(timers) do callback() end
        equal(state.questReads, 0, "disabled startup and events never read quest APIs")
        equal(state.positionReads, 0, "disabled startup and events never read player map")
        equal(state.instanceReads, 0, "disabled startup and events never read instance state")
        equal(state.combatReads, 0, "disabled idle feature performs no combat polling")
        equal(state.waypointCalls, 0, "disabled startup and events never read quest coordinates")
        equal(state.trackCalls, 0, "disabled startup does not mutate watched quests")
        equal(state.selected, 100, "disabled actions preserve existing native tracking")
        equal(hookCalls, 0, "disabled startup does not attach native observers")
        equal(unitCalls, 0, "disabled target events never read visible NPCs")
        equal(PC.char.questNPCNames, nil, "disabled startup creates no persisted cache")
        equal(#timers, 0, "disabled events schedule no refresh work")
    end
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup(100)
    check(PC.Quests:Select(101), "selection exists before disabling")
    local savedEntries, savedCache = PC.Quests.entries, PC.char.questNPCNames
    events.QUEST_LOG_UPDATE()
    local questReads, mapReads, instanceReads, combatReads = state.questReads, state.positionReads, state.instanceReads, state.combatReads
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED", "enableQuests", false)
    for _, callback in ipairs(timers) do callback() end
    equal(state.questReads, questReads, "already scheduled refresh reads no quest state after disable")
    equal(state.positionReads, mapReads, "disable leaves player map unread")
    equal(state.instanceReads, instanceReads, "disable leaves instance state unread")
    equal(state.combatReads, combatReads, "disable without owned navigation performs no combat read")
    equal(PC.Quests.entries, savedEntries, "disable preserves cached accepted entries")
    equal(PC.Quests.explicitQuestID, 101, "disable preserves explicit local choice")
    equal(PC.char.questNPCNames, savedCache, "disable preserves saved localized NPC names")
    equal(PC.Quests:GetActive(), nil, "disabled feature exposes no active overlay selection")
    equal(#PC.Quests:List(), 0, "disabled list stays hidden")
    rows[#rows + 1] = { title = "Newly accepted while disabled", questID = 103, isHeader = false, isHidden = false }
    PC.db.enableQuests = true
    PC:Fire("SETTINGS_CHANGED", "enableQuests", true)
    equal(#PC.Quests:List(), 3, "reenabling refreshes current accepted quests")
    equal(PC.Quests:GetActive().id, 101, "still-accepted local selection returns after reenabling")
    equal(state.selected, 100, "reenabling does not resume or change native navigation")
    tests = tests + 1
end

do
    local PC, state = setup()
    addCatalog(PC)
    local active, cleared, navigated, activeReads = nil, 0, 0, 0
    PC.Waypoints = {
        NavigatePoint = function(_, mapID, x, y, label, metadata)
            navigated = navigated + 1
            active = { id = 0, mapID = mapID, x = x, y = y, label = label }
            for key, value in pairs(metadata) do active[key] = value end
            return true
        end,
        PeekActive = function() return active end,
        GetActive = function() activeReads = activeReads + 1; return active end,
        ClearActive = function() cleared = cleared + 1; active = nil; return true end,
    }
    check(PC.Quests:Navigate(100), "owned transient route exists before disable")
    local beforeReads = activeReads
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED", "enableQuests", false)
    equal(cleared, 1, "disabling clears this feature's own transient quest route")
    equal(activeReads, beforeReads, "disable inspects local ownership without native active reads")
    equal(PC.Quests.explicitQuestID, 100, "stopping navigation preserves highlighted quest")
    equal(PC.Quests.navigationQuestID, nil, "disabled route is not kept for automatic resume")
    PC.db.enableQuests = true
    PC:Fire("SETTINGS_CHANGED", "enableQuests", true)
    PC.Quests:List()
    equal(navigated, 1, "reenabling never navigates automatically")
    equal(active, nil, "reenabling leaves stopped native arrow stopped")
    check(PC.Quests:Navigate(100), "fresh intentional click may resume route")
    active = { id = 0, kind = "custom", questID = 100, mapID = 37, x = .8, y = .8 }
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED", "enableQuests", false)
    equal(cleared, 1, "disabling preserves unrelated custom target")
    equal(active.kind, "custom", "unrelated target remains active")
    tests = tests + 1
end

do
    local PC, state = setup(nil, { questClickSelection = false })
    local hooks, installed = {}, 0
    hooksecurefunc = function(name, callback) hooks[name] = callback; installed = installed + 1 end
    QuestMapLogTitleButton_OnClick = function() end
    PC.Quests:InstallNativeQuestHooks()
    equal(installed, 0, "quest click selection can be disabled independently")
    equal(#PC.Quests:List(), 2, "disabling native click selection keeps accepted quest feature available")
    PC.db.questClickSelection = true
    PC:Fire("SETTINGS_CHANGED", "questClickSelection", true)
    equal(installed, 1, "enabling click selection attaches observer lazily")
    hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton")
    equal(PC.Quests:GetActive().id, 100, "enabled native click selects quest")
    PC.db.questClickSelection = false
    PC:Fire("SETTINGS_CHANGED", "questClickSelection", false)
    local reads = state.questReads
    hooks.QuestMapLogTitleButton_OnClick({ questID = 101 }, "LeftButton")
    equal(state.questReads, reads, "disabled installed observer returns before gameplay lookup")
    equal(PC.Quests.explicitQuestID, 100, "disabled observer preserves prior local selection")
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED", "enableQuests", false)
    hooks.QuestMapLogTitleButton_OnClick({ questID = 101 }, "LeftButton")
    equal(PC.Quests.explicitQuestID, 100, "whole feature disable also gates existing hooks")
    tests = tests + 1
end

do
    local PC, state, rows, watched, events, timers = setup(100)
    addCatalog(PC)
    check(PC.Quests:Select(101), "explicit selection exists before presentation changes")
    local entries = PC.Quests.entries
    local destinations = entries[1].catalogDestinations
    local reads, builds, notifications = state.questReads, 0, 0
    local build = PC.Quests.BuildCatalogDestinations
    PC.Quests.BuildCatalogDestinations = function(self, quest)
        builds = builds + 1
        return build(self, quest)
    end
    PC:RegisterCallback("QUESTS_CHANGED", function() notifications = notifications + 1 end)
    for _, change in ipairs({
        { "showMinimapButton", false }, { "trainerClassBackground", false },
        { "navigationScale", 1.2 }, { "showWorldMarker", false },
        { "pinScale", 1.2 }, { "recipeDisplayMode", "all" },
        { "showDungeonPins", false }, { "fogOpacity", .5 },
        { "showCoordinates", false }, { "mapScale", 1.2 },
    }) do
        PC.db[change[1]] = change[2]
        PC:Fire("SETTINGS_CHANGED", change[1], change[2])
        equal(#timers, 0, "unrelated preference schedules no quest refresh: " .. change[1])
        equal(PC.Quests:List(), entries, "unrelated preference retains accepted-quest cache: " .. change[1])
    end
    equal(state.questReads, reads, "ten presentation changes perform no quest API reads")
    equal(builds, 0, "ten presentation changes rebuild no recorded destinations")
    equal(entries[1].catalogDestinations, destinations, "recorded destinations retain their identity and information")
    equal(notifications, 0, "unrelated settings emit no redundant quest-state notification")
    equal(PC.Quests:GetActive().id, 101, "presentation changes preserve intentional selection")
    equal(state.selected, 100, "presentation changes preserve native foreign navigation")

    -- A later actual watch/log event must still invalidate the retained cache.
    watched[101] = 0
    rows[#rows + 1] = { title = "New accepted quest", questID = 103, isHeader = false, isHidden = false }
    events.QUEST_WATCH_LIST_CHANGED()
    events.QUEST_LOG_UPDATE()
    equal(#timers, 1, "real quest events still coalesce after unrelated preferences")
    table.remove(timers, 1)()
    equal(#PC.Quests:List(), 3, "actual quest event includes newly accepted quest")
    check(PC.Quests:Get(101).isWatched, "actual watch change refreshes live watch state")
    equal(builds, 3, "real event rebuilds each accepted quest exactly once")
    equal(notifications, 1, "real quest update notifies presentation once")
    tests = tests + 1
end

do
    local PC, state, _, _, _, timers = setup(100)
    PC.db.questCurrentZoneOnly=true
    local entries, reads = PC.Quests.entries, state.questReads
    local notifications = 0
    PC:RegisterCallback("QUESTS_CHANGED", function() notifications = notifications + 1 end)
    PC.db.questDisplayMode = "watched"
    PC:Fire("SETTINGS_CHANGED", "questDisplayMode", "watched")
    local pins = PC.Quests:GetEntries(37)
    equal(#pins, 1, "watched filter changes immediately without a quest-state rebuild")
    equal(pins[1].questID, 100, "watched filter uses retained native watch information")
    PC.db.questDisplayMode = "selected"
    PC:Fire("SETTINGS_CHANGED", "questDisplayMode", "selected")
    equal(#PC.Quests:GetEntries(37), 0, "selected-only filter is immediately quiet")
    check(PC.Quests:Select(101), "selection remains available after display changes")
    pins = PC.Quests:GetEntries(37)
    equal(#pins, 1, "explicit selection is immediately reflected in selected-only mode")
    equal(pins[1].questID, 101, "selected-only filter shows the requested quest")
    PC.Quests:ClearSelection()
    PC.db.questDisplayMode = "active"
    PC:Fire("SETTINGS_CHANGED", "questDisplayMode", "active")
    C_QuestLog.GetNextWaypoint = function() return 47, .2, .3 end
    equal(#PC.Quests:GetEntries(47), 0, "current-zone restriction stays active")
    PC.db.questCurrentZoneOnly = false
    PC:Fire("SETTINGS_CHANGED", "questCurrentZoneOnly", false)
    equal(#PC.Quests:GetEntries(47), 2, "current-zone opt-out changes pins immediately")
    PC.db.questCurrentZoneOnly = true
    PC:Fire("SETTINGS_CHANGED", "questCurrentZoneOnly", true)
    equal(#PC.Quests:GetEntries(47), 0, "restoring current-zone restriction hides other-zone pins immediately")
    equal(PC.Quests.entries, entries, "display filters retain the accepted-quest cache")
    equal(state.questReads, reads, "filtering does not reread accepted quests or objective state")
    equal(#timers, 0, "display changes queue no accepted-quest refresh")
    equal(notifications, 2, "only explicit selection and clearing emit quest-state notifications")
    equal(state.selected, 100, "display filtering never changes native navigation")
    tests = tests + 1
end

do
    local PC, state, _, _, _, timers = setup(nil, { questClickSelection = false })
    local hooks, installed = {}, 0
    hooksecurefunc = function(name, callback) hooks[name] = callback; installed = installed + 1 end
    QuestMapLogTitleButton_OnClick = function() end
    local entries, reads = PC.Quests.entries, state.questReads
    PC.db.questClickSelection = true
    PC:Fire("SETTINGS_CHANGED", "questClickSelection", true)
    equal(installed, 1, "click-selection preference installs the skipped observer")
    equal(PC.Quests.entries, entries, "installing an observer retains accepted-quest state")
    equal(state.questReads, reads, "installing an observer does not reread quests")
    equal(#timers, 0, "click preference schedules no quest refresh")
    hooks.QuestMapLogTitleButton_OnClick({ questID = 100 }, "LeftButton")
    equal(PC.Quests:GetActive().id, 100, "new observer handles intentional clicks immediately")
    PC.db.questClickSelection = false
    PC:Fire("SETTINGS_CHANGED", "questClickSelection", false)
    hooks.QuestMapLogTitleButton_OnClick({ questID = 101 }, "LeftButton")
    equal(PC.Quests:GetActive().id, 100, "disabling click selection gates existing observer immediately")
    equal(state.questReads, reads, "click preference changes and clicks use retained quest state")
    equal(#timers, 0, "disabling observer schedules no quest refresh")
    tests = tests + 1
end

do
    local PC, state, rows, _, _, timers = setup()
    local entries = PC.Quests.entries
    rows[#rows + 1] = { title = "Present after bulk reset", questID = 103, isHeader = false, isHidden = false }
    PC:Fire("SETTINGS_CHANGED")
    equal(#timers, 1, "nil-key bulk settings reset retains full refresh contract")
    check(PC.Quests.dirty, "bulk reset invalidates accepted quest state")
    table.remove(timers, 1)()
    equal(#PC.Quests:List(), 3, "bulk reset captures current accepted quests")
    check(PC.Quests.entries ~= entries, "bulk reset replaces stale accepted-quest cache")
    local reads = state.questReads
    PC.db.enabled = false
    PC:Fire("SETTINGS_CHANGED", "enabled", false)
    equal(#PC.Quests:List(), 0, "keyed master disable immediately hides quest state")
    equal(state.questReads, reads, "master disable performs no quest API reads")
    PC.db.enabled = true
    PC:Fire("SETTINGS_CHANGED", "enabled", true)
    equal(#PC.Quests:List(), 3, "keyed master enable refreshes accepted quests")
    equal(state.selected, 0, "bulk reset and master settings start no navigation")
    tests = tests + 1
end

do
    local PC,state,rows,watched,events,timers=setup()
    PC.Data={Quests={[100]={coverage="observed",objectives={{type="monster",id=1,
        points={{mapID=37,x=.2,y=.3,npcID=1}}}},ends={}}}}
    PC.Quests:Refresh()
    local original=PC.Quests.byID[100].catalogDestinations
    local rebuilds=0
    local build=PC.Quests.BuildCatalogDestinations
    PC.Quests.BuildCatalogDestinations=function(self,...)
        rebuilds=rebuilds+1;return build(self,...)
    end
    for i=1,30 do events.QUEST_LOG_UPDATE()end
    equal(#timers,1,"redundant quest-log events coalesce")
    PC.Quests:List()
    equal(rebuilds,0,"unchanged native quest state reuses objective placements")
    equal(PC.Quests.byID[100].catalogDestinations,original,"unchanged placements retain identity")
    timers[1]()
    equal(rebuilds,0,"an early cache read consumes the pending refresh only once")
    C_QuestLog.GetQuestObjectives=function()return{{text="Changed objective",type="monster",finished=false,numFulfilled=1,numRequired=2}}end
    events.QUEST_LOG_UPDATE();timers[#timers]()
    check(rebuilds>0,"actual quest progress still rebuilds relevant placements")
    equal(PC.Quests.byID[100].objectives[1],"Changed objective","real objective progress reaches the UI")
    tests=tests+1
end

do
    local PC,state,rows,watched,events,timers=setup()
    PC.Data={Quests={[100]={coverage="observed",objectives={{type="monster",id=1,
        points={{mapID=37,x=.2,y=.3,npcID=1}}}},ends={}}}}
    PC.Quests:Refresh()
    local original=PC.Quests.byID[100].catalogDestinations
    local builds=0;local build=PC.Quests.BuildCatalogDestinations
    PC.Quests.BuildCatalogDestinations=function(self,...)
        builds=builds+1;return build(self,...)
    end
    for index=1,20 do
        events.ZONE_CHANGED_INDOORS();events.ZONE_CHANGED()
        PC.Quests:List()
    end
    equal(builds,0,"unchanged doorway/subzone events rebuild no accepted-quest placements")
    equal(PC.Quests.byID[100].catalogDestinations,original,"accepted quest destination identity survives doorway changes")
    watched[101]=0;events.ZONE_CHANGED_INDOORS();PC.Quests:List()
    check(builds>0,"a real watch-state change found during a doorway event is still applied")
    check(PC.Quests.byID[101].isWatched,"actual watch changes remain visible")
    tests=tests+1
end
do
    local PC,state,rows,watched,events=setup(nil,{questDisplayMode="active",questCurrentZoneOnly=false})
    for i=#rows,1,-1 do rows[i]=nil end
    for i=1,33 do rows[i]={questID=2000+i,title="Accepted "..i,isHeader=false,isHidden=false} end
    C_QuestLog.IsComplete=function()return false end
    C_QuestLog.GetQuestObjectives=function()return {{text="Actual remaining objective",type="item",numRequired=1,numFulfilled=0,finished=false}}end
    C_QuestLog.GetNextWaypoint=function()error("generic fallback is unnecessary when map data exists")end
    local mapReads,waypointReads=0,0
    local firstX=.025
    C_QuestLog.GetQuestsOnMap=function(id)
        mapReads=mapReads+1;equal(id,37,"native map query is explicitly addressed")
        local out={}
        for n=1,32 do out[#out+1]={questID=2000+n,mapID=37,x=n==1 and firstX or n/40,y=.4,isQuestStart=false}end
        out[#out+1]=out[1]
        out[#out+1]={questID=99999,mapID=37,x=.2,y=.3,isQuestStart=false}
        out[#out+1]={questID=2033,mapID=47,x=.1,y=.2,isQuestStart=false}
        out[#out+1]={questID=SECRET,mapID=37,x=.1,y=.2}
        return out
    end
    C_QuestLog.GetNextWaypointForMap=function(id,map)
        waypointReads=waypointReads+1;equal(id,2033,"per-map fallback fills only the missing accepted quest")
        equal(map,37,"per-map waypoint belongs to requested map");return .9,.7
    end
    PC.Quests:Refresh()
    local entries=PC.Quests:GetEntries(37)
    equal(#entries,33,"all 33 accepted quests appear even when none are watched and generic waypoints are absent")
    local ids={};for _,entry in ipairs(entries)do check(not ids[entry.questID],"duplicate native rows never duplicate a quest target");ids[entry.questID]=true end
    equal(entries[33].nativeMethod,"GetNextWaypointForMap","the separate native map-waypoint API fills the final target")
    PC.Quests:GetEntries(37);equal(mapReads,1,"stable refresh reuses one map snapshot");equal(waypointReads,1,"map-specific fallback is cached too")
    local changed=0;PC:RegisterCallback("QUESTS_CHANGED",function()changed=changed+1 end)
    events.QUEST_POI_UPDATE();equal(changed,0,"unchanged native POI events do not rebuild map pins")
    firstX=.1;events.QUEST_POI_UPDATE();equal(changed,1,"changed native POIs update the visible map once")
    equal(PC.Quests:GetEntries(37)[1].x,.1,"updated point replaces its old position")
    equal(state.trackCalls,0,"passive map coverage never tracks quests")
    equal(state.selected,0,"passive map coverage never changes native supertracking")
    tests=tests+1
end

do
    local PC,state,rows,watched,events=setup(nil,{questDisplayMode="active",questCurrentZoneOnly=false})
    C_QuestLog.IsComplete=function()return false end
    C_QuestLog.GetNextWaypoint=function()return nil end
    C_QuestLog.GetQuestObjectives=function(id)return {{text="First task",type="monster",finished=true},{text="Second task",type="item",finished=false}}end
    PC.Data={Quests={[100]={coverage="observed",objectives={{index=1,indexVerified=true,points={{mapID=37,x=.1,y=.2,confirmed=true}}}}}}}
    C_QuestLog.GetNextWaypointForMap=function(id,map)if id==100 and map==37 then return .6,.7 end end
    PC.Quests:Refresh()
    local entries=PC.Quests:GetEntries(37)
    equal(#entries,1,"one recorded completed task cannot hide another unfinished native map task")
    equal(entries[1].x,.6,"unfinished task uses its real native map coordinate")
    C_QuestLog.GetQuestObjectives=function()return {{text="All done",type="item",finished=true}}end
    PC.Quests:Refresh();equal(#PC.Quests:GetEntries(37),0,"stale native positions cannot revive fully completed objectives")
    C_QuestLog.IsComplete=function(id)return id==100 end
    PC.Quests:Refresh();entries=PC.Quests:GetEntries(37)
    equal(#entries,1,"completed quest still displays its native turn-in")
    equal(entries[1].stage,"turnin","turn-in is not mislabeled as an unfinished objective")
    tests=tests+1
end

do
    local PC,state=setup(nil,{questDisplayMode="active",questCurrentZoneOnly=false})
    C_QuestLog.GetNextWaypoint=function()return nil end
    C_QuestLog.GetNextWaypointForMap=function(id,map)
        if id==100 and map==37 then return .3,.4 end
        return SECRET,.5
    end
    C_QuestLog.GetQuestsOnMap=function(map)return {{questID=100,mapID=47,x=.8,y=.8},{questID=101,mapID=map,x=SECRET,y=.4},{questID=100,mapID=map,x=.1,y=.2,isQuestStart=true}}end
    local points=PC.Quests:GetDestinations(100,37)
    equal(#points,1,"wrong-map, restricted and quest-start rows do not become active objective positions")
    equal(points[1].x,.3,"only explicitly addressed valid native coordinates survive")
    for map=40,49 do PC.Quests:GetEntries(map)end
    local count=0;for _ in pairs(PC.Quests.nativeMapPoints)do count=count+1 end
    check(count<=4,"browsing many maps retains at most four native snapshots")
    state.combat=true
    equal(#PC.Quests:GetEntries(37),0,"combat display guard stays intact")
    tests=tests+1
end


do
    local PC,state=setup()
    PC.Data={Quests={[100]={coverage="observed",objectives={{index=1,indexVerified=true,type="item",id=90,
        points={{mapID=37,x=.1,y=.2,confirmed=true},{mapID=37,x=.8,y=.9,confirmed=true}}}}}}}
    C_QuestLog.GetQuestObjectives=function()return {{text="One remaining task",type="item",finished=false}}end
    C_QuestLog.IsComplete=function()return false end
    PC.Quests:Refresh()
    local points=PC.Quests:GetEntries(37)
    local native
    for _,p in ipairs(points)do if p.questID==100 and p.nativeMethod then native=p end end
    check(native,"full source coverage does not suppress the client's main native target")
    equal(native.x,.25,"main native marker retains actual waypoint x")
    local navigated
    PC.Waypoints={NavigatePoint=function(_,map,x,y,label,metadata)navigated={map=map,x=x,y=y};return true end}
    check(PC.Quests:Navigate(100,native),"main native marker remains explicitly navigable alongside recorded sources")
    equal(navigated.x,.25,"main marker navigation uses its exact public point")
    C_QuestLog.GetNextWaypoint=nil
    points=PC.Quests:GetEntries(37)
    for _,p in ipairs(points)do check(not p.nativeMethod,"removing an API does not keep its cached native target alive")end
    tests=tests+1
end

print(string.format("quests: %d scenarios, %d assertions passed", tests, assertions))
