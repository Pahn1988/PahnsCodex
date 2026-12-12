-- Native quest-navigation ownership is session-local and independent of watch
-- state, the selected quest highlight and Waypoints' transient coordinates.
local tests, assertions = 0, 0
local SECRET = setmetatable({}, { __eq = function() error("secret compared") end })
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(initialID)
    local state = { id = initialID or 0, kind = initialID and 1 or nil, reads = 0, sets = 0,
        hooks = 0, combat = false, watchChanges = 0, notifications = 0 }
    local events, callbacks = {}, {}
    local PC = { Util = {}, db = {}, char = {} }
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic = function(value) return not rawequal(value, SECRET) end
    PC.Util.IsNumber = function(value)
        return not rawequal(value, SECRET) and type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
    end
    function PC:RegisterModule() end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(topic, callback) callbacks[topic] = callback end
    function PC:Fire(topic, ...)
        if topic == "NAVIGATION_CHANGED" then state.notifications = state.notifications + 1 end
        if callbacks[topic] then callbacks[topic](...) end
    end
    function PC:IsCombat() return state.combat end
    GetLocale = function() return "enUS" end
    IsInInstance = function() return false, "none" end
    UnitGUID, UnitName, C_Timer = nil, nil, nil
    QuestLogTitleButton_OnClick, QuestMapLogTitleButton_OnClick = nil, nil
    OpenWorldMap, OpenQuestLog, QuestMapFrame_OpenToQuestDetails, EventRegistry = nil, nil, nil, nil
    C_Map = { GetBestMapForUnit = function() return 37 end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return 2, 2 end,
        GetInfo = function(index)
            return { questID = index == 1 and 100 or 101, title = "Quest " .. index, isHeader = false, isHidden = false }
        end,
        IsComplete = function() return false end,
        GetQuestObjectives = function() return {} end,
        GetQuestWatchType = function() return 0 end,
        AddQuestWatch = function() state.watchChanges = state.watchChanges + 1 end,
        RemoveQuestWatch = function() state.watchChanges = state.watchChanges + 1 end,
        GetNextWaypoint = function() return 37, .25, .5 end,
    }
    Enum = { SuperTrackingType = { Quest = 1, UserWaypoint = 2, MapPin = 3 } }
    C_SuperTrack = {
        GetSuperTrackedQuestID = function()
            state.reads = state.reads + 1
            if state.readError then error("getter unavailable") end
            return state.secretID and SECRET or state.id
        end,
        GetHighestPrioritySuperTrackingType = function()
            state.reads = state.reads + 1
            return state.secretKind and SECRET or state.kind
        end,
        IsSuperTrackingQuest = function()
            state.reads = state.reads + 1
            return state.kind == 1
        end,
        SetSuperTrackedQuestID = function(id)
            state.sets = state.sets + 1
            local failure = state.failNext
            state.failNext = nil
            if failure == "errorBefore" then error("setter rejected") end
            if failure == "falseBefore" then return false end
            if failure ~= "noop" then state.id, state.kind = id, id > 0 and 1 or nil end
            if state.afterSet then state.afterSet(id) end
            if failure == "errorAfter" then error("setter failed after change") end
            if failure == "falseAfter" then return false end
            if failure == "secretResult" then return SECRET end
        end,
        SetSuperTrackedMapPin = function() state.kind = 3 end,
        SetSuperTrackedUserWaypoint = function() state.kind = 2 end,
        SetSuperTrackedContent = function() state.kind = 4 end,
        SetSuperTrackedVignette = function() state.kind = 5 end,
        ClearAllSuperTracked = function() state.id, state.kind = 0, nil end,
        ClearSuperTrackedMapPin = function() state.kind = nil end,
        ClearSuperTrackedContent = function() state.kind = nil end,
    }
    hooksecurefunc = function(api, name, callback)
        check(type(api) == "table" and type(name) == "string" and type(callback) == "function", "secure table posthook")
        state.hooks = state.hooks + 1
        local original = api[name]
        api[name] = function(...)
            local result = original(...)
            callback(...)
            return result
        end
    end
    assert(loadfile("PahnsCodex/Quests/Quests.lua"))("PahnsCodex", PC)
    PC.Quests:Initialize()
    return PC, state, events
end

do
    local PC, state = setup(100)
    equal(state.hooks, 0, "no navigation hooks before an intentional Navigate")
    local reads = state.reads
    equal(PC.Quests:GetNavigationTarget(), nil, "foreign login quest is never adopted")
    equal(state.reads, reads, "empty owned state needs no native reads")
    check(PC.Quests:Select(101), "highlight can be selected")
    check(PC.Quests:StopNavigation(), "stopping without an owned route is harmless")
    equal(state.id, 100, "selection and Stop preserve foreign login route")
    equal(state.sets, 0, "no setter used without ownership")
    tests = tests + 1
end

do
    local PC, state = setup()
    check(PC.Quests:Navigate(101), "explicit native Navigate succeeds")
    check(state.hooks >= 8, "mutator observers installed on demand")
    local target = PC.Quests:GetNavigationTarget()
    equal(target.id, 101, "owned native quest exposed")
    equal(target.title, "Quest 2", "UI receives display title")
    target.id = 999
    equal(PC.Quests:GetNavigationTarget().id, 101, "caller cannot alter owned record")
    local hookCount = state.hooks
    check(PC.Quests:Navigate(100), "own route can be intentionally replaced")
    equal(state.hooks, hookCount, "observers are not duplicated")
    equal(PC.Quests:GetNavigationTarget().id, 100, "new route owns only chosen quest")
    check(PC.Quests:StopNavigation(), "explicit Stop clears owned quest")
    equal(state.id, 0, "native quest cleared through ordinary quest setter")
    equal(PC.Quests:GetNavigationTarget(), nil, "successful Stop releases ownership")
    equal(PC.Quests:GetActive().id, 100, "Stop preserves local quest highlight")
    equal(state.watchChanges, 0, "Navigate and Stop preserve watch list")
    check(state.notifications > 0, "navigation observers notify UI")
    tests = tests + 1
end

for _, method in ipairs({ "SetSuperTrackedQuestID", "SetSuperTrackedMapPin", "SetSuperTrackedUserWaypoint",
    "SetSuperTrackedContent", "SetSuperTrackedVignette", "ClearAllSuperTracked", "ClearSuperTrackedMapPin", "ClearSuperTrackedContent" }) do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "own route exists before external " .. method)
    C_SuperTrack[method](100)
    local id, kind, sets = state.id, state.kind, state.sets
    equal(PC.Quests:GetNavigationTarget(), nil, "external mutator releases local ownership: " .. method)
    check(PC.Quests:StopNavigation(), "Stop after external choice is harmless")
    equal(state.id, id, "Stop preserves external quest state")
    equal(state.kind, kind, "Stop preserves external target type")
    equal(state.sets, sets, "Stop never clears a same-ID external choice")
    tests = tests + 1
end

do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "native route exists")
    state.kind = 2 -- A native change need not invoke a public setter.
    equal(PC.Quests:GetNavigationTarget(), nil, "higher-priority waypoint invalidates stale quest ID")
    check(PC.Quests:StopNavigation(), "Stop does not remove foreign higher-priority route")
    equal(state.id, 100, "stale stored quest ID is left alone")
    tests = tests + 1
end

do
    local PC, state = setup()
    C_SuperTrack.GetHighestPrioritySuperTrackingType = nil
    check(PC.Quests:Navigate(100), "public boolean getter can prove quest priority")
    equal(PC.Quests:GetNavigationTarget().id, 100, "boolean ownership fallback")
    state.kind = 3
    equal(PC.Quests:GetNavigationTarget(), nil, "boolean false rejects stale quest ID")
    tests = tests + 1
end

for _, failure in ipairs({ "errorBefore", "falseBefore", "noop", "errorAfter", "falseAfter", "secretResult" }) do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "valid prior own route for " .. failure)
    state.failNext = failure
    local ok, reason = PC.Quests:Navigate(101)
    check(not ok and type(reason) == "string", "failed setter reports failure: " .. failure)
    equal(state.id, 100, "failed setter preserves/restores valid prior native route")
    equal(PC.Quests:GetNavigationTarget().id, 100, "failed setter preserves valid prior own UI")
    equal(PC.Quests:GetActive().id, 100, "failed replacement preserves quest highlight")
    tests = tests + 1
end

do
    local PC, state = setup()
    hooksecurefunc = nil
    check(PC.Quests:Navigate(100), "native selection remains usable without secure observer support")
    equal(PC.Quests:GetNavigationTarget(), nil, "unobservable external same-ID choices preclude owned Stop")
    local sets = state.sets
    check(PC.Quests:StopNavigation(), "unowned route is left untouched")
    equal(state.sets, sets, "missing observer never authorizes clearing a native target")
    tests = tests + 1
end

do
    local PC, state = setup()
    C_SuperTrack.GetHighestPrioritySuperTrackingType, C_SuperTrack.IsSuperTrackingQuest = nil, nil
    check(PC.Quests:Navigate(100), "legacy client native selection remains available")
    equal(PC.Quests:GetNavigationTarget(), nil, "quest ID without active kind never proves ownership")
    equal(state.id, 100, "legacy selection still reaches game API")
    tests = tests + 1
end

do
    local PC, state = setup()
    state.combat = true
    equal(PC.Quests:StartNativeNavigation(100), nil, "native helper also gates combat")
    equal(state.sets, 0, "combat helper does not set native target")
    state.combat = false
    PC.db.enableQuests = false
    local reads = state.reads
    equal(PC.Quests:StartNativeNavigation(100), nil, "native helper also respects the quest setting")
    equal(state.reads, reads, "disabled native helper does not query game")
    equal(state.sets, 0, "disabled native helper does not set target")
    tests = tests + 1
end

for _, failure in ipairs({ "errorBefore", "falseBefore", "noop", "errorAfter", "falseAfter" }) do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "own native route exists for clear " .. failure)
    state.failNext = failure
    local ok, reason = PC.Quests:StopNavigation()
    check(not ok and type(reason) == "string", "clear failure surfaced: " .. failure)
    equal(state.id, 100, "failed clear preserves/restores valid prior route")
    equal(PC.Quests:GetNavigationTarget().id, 100, "failed clear retains owned Stop control")
    check(PC.Quests:StopNavigation(), "clear may be retried intentionally")
    equal(state.id, 0, "successful retry clears only own route")
    tests = tests + 1
end

for _, flag in ipairs({ "secretID", "secretKind", "readError" }) do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "route established before protected getter")
    state[flag] = true
    local sets = state.sets
    equal(PC.Quests:GetNavigationTarget(), nil, "unknown protected state is not exposed")
    check(not PC.Quests:StopNavigation(), "unknown state cannot be cleared")
    equal(state.sets, sets, "unknown state uses no mutation")
    state[flag] = false
    equal(PC.Quests:GetNavigationTarget().id, 100, "temporary read failure retains proven local origin")
    tests = tests + 1
end

do
    local PC, state, events = setup()
    check(PC.Quests:Navigate(100), "route exists before disabling quests")
    state.combat = true
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED")
    equal(state.id, 100, "combat defers own native cleanup")
    local reads = state.reads
    for index = 1, 5 do
        equal(PC.Quests:GetNavigationTarget(), nil, "disabled owned getter is inert")
        check(not PC.Quests:StopNavigation(), "disabled manual Stop is gated")
        events.SUPER_TRACKING_CHANGED()
    end
    equal(state.reads, reads, "disabled steady state performs no tracking reads")
    state.combat = false
    events.PLAYER_REGEN_ENABLED()
    equal(state.id, 0, "deferred disable clears still-owned native route")
    local sets = state.sets
    PC.db.enableQuests = true
    PC:Fire("SETTINGS_CHANGED")
    equal(state.sets, sets, "reenabling never resumes native navigation")
    equal(PC.Quests:GetActive().id, 100, "disable keeps quest selection")
    tests = tests + 1
end

do
    local PC, state, events = setup()
    check(PC.Quests:Navigate(100), "own route exists before deferred cleanup")
    state.combat = true
    PC.db.enableQuests = false
    PC:Fire("SETTINGS_CHANGED")
    C_SuperTrack.SetSuperTrackedQuestID(100)
    local sets = state.sets
    state.combat = false
    events.PLAYER_REGEN_ENABLED()
    equal(state.id, 100, "deferred cleanup preserves same-ID external intent")
    equal(state.sets, sets, "deferred cleanup does not clear foreign route")
    tests = tests + 1
end

do
    local PC, state = setup()
    check(PC.Quests:Navigate(100), "owned route exists before reentrant foreign choice")
    state.afterSet = function(id)
        if id == 101 then
            state.afterSet = nil
            C_SuperTrack.SetSuperTrackedQuestID(101)
        end
    end
    check(not PC.Quests:StartNativeNavigation(101), "external same-ID setter during mutation wins")
    equal(state.id, 101, "external reentrant choice preserved")
    equal(PC.Quests:GetNavigationTarget(), nil, "reentrant choice never adopted as owned")
    local sets = state.sets
    PC.Quests:StopNavigation()
    equal(state.sets, sets, "Stop preserves external reentrant target")
    tests = tests + 1
end

do
    local PC, state = setup(101)
    local shown, point
    PC.Map = { ShowPoint = function(_, record) shown = (shown or 0) + 1; point = record; return true end }
    PC.db.quietView, PC.db.showQuests = true, false
    check(PC.Quests:ShowOnMap(100), "explicit quest inspection uses common map preview")
    equal(shown, 1, "only one exact destination is previewed")
    equal(point.questID, 100, "preview keeps accepted quest identity")
    equal(point.kind, "quest", "quest preview retains parent feature")
    equal(point.mapID, 37, "preview uses public destination map")
    equal(point.x, .25, "preview keeps exact public x")
    equal(point.y, .5, "preview keeps exact public y")
    equal(point.label, "Quest 1", "preview uses quest display title")
    equal(PC.Quests:GetActive().id, 100, "inspection preserves explicit local selection")
    equal(state.id, 101, "inspection preserves a foreign native quest target")
    equal(state.sets, 0, "inspection performs no native tracking mutation")
    equal(state.hooks, 0, "inspection installs no navigation ownership hooks")
    check(PC.db.quietView and not PC.db.showQuests, "inspection preserves passive display preferences")
    tests = tests + 1
end

do
    local PC, state = setup()
    PC.Data = { Quests = { [100] = { coverage = "observed", objectives = {
        {type = "monster", id = 42, points = {{mapID = 47, x = .32, y = .64, approximate = true}}},
    } } } }
    PC.Quests:Refresh()
    local point
    PC.Map = { ShowPoint = function(_, record) point = record; return true end }
    check(PC.Quests:ShowOnMap(100), "validated static reference is preferred to a conflicting generic native waypoint")
    equal(point.mapID, 47, "static destination map retained")
    equal(point.x, .32, "static x retained")
    equal(point.y, .64, "static y retained")
    check(not point.reference and point.confirmed and point.isApproximate, "observed area remains confirmed without claiming exact NPC position")
    equal(point.objectiveID, 42, "static objective identity retained")
    equal(point.stage, "objective", "static stage retained")
    equal(point.destinationID, PC.Quests:GetDestinations(100)[1].destinationID,
        "preview identity remains valid for deliberate later navigation")
    equal(state.sets, 0, "static map inspection never starts navigation")
    tests = tests + 1
end

do
    local PC, state = setup()
    local fallback = 0
    PC.Map = { ShowPoint = function() return nil, "Exact marker unavailable" end }
    OpenWorldMap = function() fallback = fallback + 1 end
    QuestMapFrame_OpenToQuestDetails = function() fallback = fallback + 1 end
    local shown, reason = PC.Quests:ShowOnMap(100)
    check(not shown, "a real preview failure is returned")
    equal(reason, "Exact marker unavailable", "real preview failure reason is preserved")
    equal(fallback, 0, "failed exact preview does not claim success through a blank map")
    equal(state.sets, 0, "preview failure leaves tracking unchanged")
    PC.db.enableQuests = false
    check(not PC.Quests:ShowOnMap(100), "disabled quest feature rejects inspection")
    PC.db.enableQuests = true; state.combat = true
    check(not PC.Quests:ShowOnMap(100), "combat rejects inspection before map mutation")
    tests = tests + 1
end

do
    local PC, state = setup(101)
    local previewed, details = 0, nil
    C_QuestLog.GetNextWaypoint = nil
    PC.Map = { ShowPoint = function() previewed = previewed + 1 end }
    QuestMapFrame_OpenToQuestDetails = function()error("must not write native focused quest")end
    PC.UI={ShowQuestDetails=function(_,id)details=id;return true end}
    check(PC.Quests:ShowOnMap(100), "own quest details remain available without readable coordinates")
    equal(details, 100, "own quest details open for the explicit quest")
    equal(previewed, 0, "no invented point is passed to map preview")
    equal(state.id, 101, "own quest details preserve foreign tracking")
    equal(state.sets, 0, "own quest details fallback never starts navigation")
    tests = tests + 1
end

do
    local PC, state = setup(101)
    PC.Data = { Quests = { [100] = { objectives = {
        {type = "monster", id = 42, label = "Wolf", points = {{mapID = 47, x = .3, y = .6}}},
    } } } }
    C_QuestLog.GetQuestObjectives = function()
        return {{type = "monster", text = "Wolf: 1/1", finished = true}}
    end
    PC.Quests:Refresh()
    local previews, maps, details = 0, 0, nil
    PC.Map = { ShowPoint = function() previews = previews + 1; return true end }
    OpenWorldMap = function() maps = maps + 1 end
    QuestMapFrame_OpenToQuestDetails = function()error("must not write native focused quest")end
    PC.UI={ShowQuestDetails=function(_,id)details=id;return true end}
    check(PC.Quests:ShowOnMap(100), "own quest details can inspect a quest whose recorded objective is complete")
    equal(previews, 0, "a generic native waypoint does not resurrect a completed recorded objective")
    equal(maps, 0, "current common-preview host does not claim success through an unmarked map")
    equal(details, 100, "quest with no remaining validated point uses own quest details")
    equal(state.sets, 0, "details fallback preserves navigation")
    tests = tests + 1
end

print(string.format("quest navigation: %d scenarios, %d assertions passed", tests, assertions))
